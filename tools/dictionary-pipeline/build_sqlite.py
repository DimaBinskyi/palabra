#!/usr/bin/env python3
"""Package the es->ru dictionary into a read-only dictionary.sqlite bundle.

Bundle v3 is an append-only merge of two pools:
  - the frozen prefix: open-data entries (dict_ru.jsonl) + ai-filled entries
    (ai_fill.tsv), ranked by corpus frequency exactly as bundle v2 did. These
    keep their positional ids (`lem_{rank:05d}`, rank 1..2920), in_seed=1 and
    frequency_rank = that rank. Lemma ids in this pool MUST NOT move: sense
    ids, example ids and every row already captured on the owner's device
    hang off them, so `build_all.sh` gates each rebuild against the committed
    bundle to confirm this prefix is byte-identical.
  - the appended inventory: new lemmas from inventory.py (new_dict_ru.jsonl +
    ai_fill_v3.tsv), ordered among themselves by `freq_global` and given ids
    lem_02921+, in_seed=0, frequency_rank NULL. These may reorder freely
    between rebuilds; only their position AFTER the frozen prefix is fixed.

Every lemma (both pools) gets `lemma.level` (TEXT NOT NULL, from
ai_levels.tsv — the build aborts if one is missing) and `lemma.freq_global`
(INTEGER, from freq_global.tsv). `topic`/`lemma_topic` attach 0-3 controlled-
vocabulary tags per lemma from ai_tags.tsv. The ~121 frozen-prefix lemmas
whose only sense had an empty gloss get that sense repaired from
ai_sense_fill.tsv, and only the repaired sense's `data_source` flips to
'ai-filled' — everything else keeps whatever it already had.

Writes a schema aligned with DATA_MODEL.md (lemma + sense + topic +
lemma_topic), plus a meta/manifest table. Also emits seed_inbox.tsv — the
starting Inbox candidate list, still only the frozen-prefix 2920 (every
bundled lemma in there came from the textbooks; the appended inventory did
not and must not grow this list).

Bundle v2's grammatical `lemma.gender`, derived twice and cross-checked (see
`derive_gender`), is unchanged and now runs over both pools together.
"""
import json, os, sqlite3, time

import paths

# --- grammatical gender -----------------------------------------------------
# Gender is one of the densest error classes for a Russian speaker, so it is
# worth deriving properly rather than leaving the column null forever.
#
# Two independent derivations, cross-checked before the write:
#   1. ru-Wiktionary's own category tags — authoritative, but silent on ~26% of
#      our nouns (and on everything that came from ai_fill.tsv).
#   2. the ending, with a curated exception list — fills that gap.
# `selftest_gender` aborts the build if the two ever disagree, which is what
# keeps derivation 2 honest as the bundle grows.

CAT_GENDER = {"Мужской род/es": "m", "Женский род/es": "f", "Общий род/es": "c"}

#: Verified ru-Wiktionary category errors. Keep this list short and justified.
CATEGORY_FIX = {
    "sueldo": "m",  # ru-Wikt tags «Женский род»; it is «el sueldo» in both senses
    "guía": "c",    # ru-Wikt only tags the masculine «гид»; el guía / la guía both exist
    "inventario": "m",       # ru-Wikt tags «Женский род»; it is «el inventario»
    "confrontación": "f",    # ru-Wikt tags «Мужской род»; -ción is reliably «la confrontación»
    "boa": "f",              # ru-Wikt's «m» covers the rarer garment sense; «la boa» (snake) is standard
    "camarada": "c",         # ru-Wikt only tags the masculine; el camarada / la camarada both exist
    "psiquiatra": "c",       # ru-Wikt only tags the masculine; el/la psiquiatra both exist
    "vigía": "c",            # ru-Wikt only tags the masculine; el/la vigía both exist
    "cólera": "c",           # ru-Wikt only tags the masculine; la cólera (anger) / el cólera (disease)
}

#: Nouns whose ending lies about their gender. The values are the truth, not a
#: veto, so the cross-check still has something to compare against.
SUFFIX_EXCEPTIONS = {
    # masculine despite -a
    "día": "m", "mediodía": "m", "yoga": "m", "cada": "m", "contra": "m",
    # masculine despite -a: borrowed titles/animals, Greek -arca
    "sha": "m", "patriarca": "m", "califa": "m", "koala": "m", "impala": "m",
    # masculine despite -sis (counter-examples to the FEM_ENDINGS "sis" rule)
    "análisis": "m", "éxtasis": "m", "psicoanálisis": "m",
    # feminine despite -o / -ambre
    "mano": "f", "foto": "f", "moto": "f", "hambre": "f",
    # genuinely both (el/la), which is the fact a learner actually needs
    "belga": "c", "guía": "c", "radio": "c", "vista": "c", "mañana": "c",
    "naranja": "c", "policía": "c",
    "camarada": "c", "psiquiatra": "c", "vigía": "c",
    "cólera": "c",     # la cólera (anger) / el cólera (disease)
    "calavera": "c",   # la calavera (skull) / el calavera (rake)
}

FEM_ENDINGS = ("ción", "sión", "dad", "tad", "tud", "umbre", "eza", "ncia", "sis", "itis")
MASC_ENDINGS = ("aje", "ambre", "ismo")
#: Endings that carry no reliable signal — Greek-origin -ma/-ta/-pa are masculine
#: while cama/carta/capa are feminine, and -or/-ura/-e split both ways. Guessing
#: here would trade correctness for coverage, which is the wrong trade for a fact
#: the app states as if it were certain.
UNDECIDABLE_ENDINGS = ("ma", "ta", "pa", "ura", "or", "e")


def gender_from_categories(names):
    """Gender implied by an entry's ru-Wiktionary categories, or None."""
    tags = {CAT_GENDER[n] for n in names if n in CAT_GENDER}
    if not tags:
        return None
    # `capital`, `frente`, `orden`, `mar` … carry both tags because the two
    # genders are two different words. 'c' ("el/la") is the useful answer.
    return next(iter(tags)) if len(tags) == 1 else "c"


def gender_from_suffix(word):
    """Gender implied by the ending, or None when the ending is not decisive."""
    if word in SUFFIX_EXCEPTIONS:
        return SUFFIX_EXCEPTIONS[word]
    if word.endswith(FEM_ENDINGS):
        return "f"
    if word.endswith(MASC_ENDINGS):
        return "m"
    if word.endswith(UNDECIDABLE_ENDINGS):
        return None
    if word.endswith("a"):
        return "f"
    if word.endswith("o"):
        return "m"
    return None


def load_category_gender():
    """word -> gender from the ru-Wiktionary dump, merged across its POS entries."""
    tags_by_word = {}
    with open(paths.require(paths.RU_WIKT), encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line:
                continue
            d = json.loads(line)
            w = (d.get("word") or "").strip().lower()
            if not w:
                continue
            names = (c.get("name", "") for c in d.get("categories") or [])
            tags_by_word.setdefault(w, set()).update(n for n in names if n in CAT_GENDER)
    return {w: gender_from_categories(names) for w, names in tags_by_word.items()}


def derive_gender(word, pos, cat_gender):
    """Final gender for a lemma: categories first, ending as the fallback.

    Gated on the lemma being a noun — gender is a noun property, and a stray
    category on a pronoun would otherwise surface in the UI as a fact.
    """
    if "noun" not in (pos or ""):
        return None
    return CATEGORY_FIX.get(word) or cat_gender.get(word) or gender_from_suffix(word)


def selftest_gender(entries, cat_gender):
    """Abort unless the two derivations agree everywhere both have an opinion."""
    checked = 0
    bad = []
    for e in entries:
        w, pos = e["word"], e["pos"]
        if "noun" not in (pos or ""):
            continue
        c = CATEGORY_FIX.get(w) or cat_gender.get(w)
        s = gender_from_suffix(w)
        if not c or not s:
            continue
        checked += 1
        if c != s:
            bad.append((w, c, s))
    for w, c, s in bad:
        print(f"  FAIL gender {w}: categories={c} suffix={s}")
    print(f"gender self-test: {checked - len(bad)}/{checked} cross-checked nouns agree")
    return not bad, checked


def corpus_freq():
    f = {}
    with open(paths.require(paths.CANDIDATES), encoding="utf-8") as fh:
        for line in fh:
            w, c = line.rstrip("\n").split("\t"); f[w] = int(c)
    return f


def tsv_map(path, ncols):
    """(text, pos) -> last column, for the committed AI TSVs."""
    m = {}
    with open(paths.require(path), encoding="utf-8") as fh:
        for line in fh:
            line = line.rstrip("\n")
            if not line:
                continue
            parts = line.split("\t")
            assert len(parts) == ncols, f"{path}: {line!r}"
            # Lowercase text (not pos): normalizes the key to the same
            # (text, pos) identity used across all the AI TSVs, so a lookup
            # built from `entries`/`extra` always matches regardless of case.
            m[(parts[0].strip().lower(), parts[1].strip())] = parts[-1].strip()
    return m


def freq_global_ranks():
    """text -> global frequency rank (1 = most frequent), for every lemma."""
    m = {}
    with open(paths.require(paths.FREQ_GLOBAL), encoding="utf-8") as fh:
        for line in fh:
            w, r = line.rstrip("\n").split("\t")
            m[w] = int(r)
    return m


def new_entries():
    """New-lemma entries: ru-Wikt glossed + AI-filled gaps, deduped."""
    out = {}
    with open(paths.require(paths.NEW_DICT_RU), encoding="utf-8") as fh:
        for line in fh:
            e = json.loads(line)
            out[e["word"]] = {"word": e["word"], "pos": e["pos"], "ipa": e["ipa"],
                              "glosses": e["glosses"], "data_source": "open-data"}
    with open(paths.require(paths.AI_FILL_V3), encoding="utf-8") as fh:
        for line in fh:
            line = line.rstrip("\n")
            if not line:
                continue
            w, pos, gloss = line.split("\t")
            w = w.strip().lower()
            if w in out:
                continue  # open-data wins, same rule as ai_fill.tsv
            out[w] = {"word": w, "pos": pos, "ipa": "",
                      "glosses": [gloss], "data_source": "ai-filled"}
    return out


def built_at():
    """UTC build stamp; SOURCE_DATE_EPOCH pins it so two builds can be diffed."""
    epoch = os.environ.get("SOURCE_DATE_EPOCH")
    stamp = int(epoch) if epoch else time.time()
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(stamp))


def main():
    cf = corpus_freq()
    entries = {}  # word -> dict

    with open(paths.require(paths.DICT_RU), encoding="utf-8") as fh:
        for line in fh:
            e = json.loads(line)
            entries[e["word"]] = {
                "word": e["word"], "pos": e.get("pos", ""), "ipa": e.get("ipa", ""),
                "glosses": e.get("glosses", []), "freq": e.get("freq", 0),
                "data_source": "open-data",
            }

    with open(paths.require(paths.AI_FILL), encoding="utf-8") as fh:
        for line in fh:
            line = line.rstrip("\n")
            if not line:
                continue
            w, pos, gloss = line.split("\t")
            w = w.strip().lower()
            if w in entries:
                continue  # open-data wins
            entries[w] = {"word": w, "pos": pos, "ipa": "",
                          "glosses": [gloss], "freq": cf.get(w, 1),
                          "data_source": "ai-filled"}

    ordered = sorted(entries.values(), key=lambda e: -e["freq"])

    extra = new_entries()
    # A new lemma that duplicates an old TEXT is fine (different POS) but an
    # exact old (text) match came from inventory.py filtering old TEXTS, so
    # any collision here is a bug upstream.
    collisions = {e["word"] for e in ordered} & set(extra)
    assert not collisions, f"new lemmas collide with bundle: {sorted(collisions)[:5]}"

    fg = freq_global_ranks()
    levels = tsv_map(paths.AI_LEVELS, 3)
    sense_fill = tsv_map(paths.AI_SENSE_FILL, 3)
    tags = tsv_map(paths.AI_TAGS, 3)
    # New lemmas order among THEMSELVES by global frequency; ids append after
    # lem_02920 and must never interleave with the frozen prefix.
    extra_ordered = sorted(extra.values(),
                           key=lambda e: fg.get(e["word"], 10**9))  # unknown freq -> sorts to the end

    def level_of(e):
        lv = levels.get((e["word"], e["pos"])) or levels.get((e["word"], "unknown"))
        if lv is None:
            raise SystemExit(f"ABORT: no CEFR level for {e['word']} ({e['pos']})")
        return lv

    cat_gender = load_category_gender()
    ok, cross_checked = selftest_gender(ordered + extra_ordered, cat_gender)
    if not ok:
        raise SystemExit("ABORT: gender self-test failed, not writing DB")

    paths.ensure_base()
    if os.path.exists(paths.DB):
        os.remove(paths.DB)
    con = sqlite3.connect(paths.DB)
    cur = con.cursor()
    cur.executescript("""
    CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT);
    CREATE TABLE lemma (
      id TEXT PRIMARY KEY, text TEXT, language TEXT, part_of_speech TEXT,
      gender TEXT, ipa TEXT, frequency_rank INTEGER, data_source TEXT,
      in_seed INTEGER, level TEXT NOT NULL, freq_global INTEGER
    );
    CREATE TABLE sense (
      id TEXT PRIMARY KEY, lemma_id TEXT, gloss TEXT, order_index INTEGER,
      data_source TEXT
    );
    CREATE TABLE topic (id INTEGER PRIMARY KEY, slug TEXT UNIQUE, label_ru TEXT NOT NULL);
    CREATE TABLE lemma_topic (
      lemma_id TEXT NOT NULL, topic_id INTEGER NOT NULL,
      PRIMARY KEY (lemma_id, topic_id)
    );
    CREATE INDEX idx_lemma_text ON lemma(text);
    CREATE INDEX idx_lemma_level_freq ON lemma(level, freq_global);
    CREATE INDEX idx_sense_lemma ON sense(lemma_id);
    """)

    topic_id = {}
    with open(paths.require(paths.TOPICS), encoding="utf-8") as fh:
        for i, line in enumerate(fh, 1):
            slug, label = line.rstrip("\n").split("\t")
            cur.execute("INSERT INTO topic VALUES (?,?,?)", (i, slug, label))
            topic_id[slug] = i

    n_sense = n_nouns = n_filled_senses = 0
    genders = {"m": 0, "f": 0, "c": 0}
    level_counts = {lv: 0 for lv in ("A1", "A2", "B1", "B2", "C1", "C2")}

    def write_lemma(rank_id, e, frequency_rank, in_seed):
        nonlocal n_sense, n_nouns, n_filled_senses
        lid = f"lem_{rank_id:05d}"
        gender = derive_gender(e["word"], e["pos"], cat_gender)
        if "noun" in (e["pos"] or ""):
            n_nouns += 1
        if gender:
            genders[gender] += 1
        lv = level_of(e)
        level_counts[lv] += 1
        cur.execute("INSERT INTO lemma VALUES (?,?,?,?,?,?,?,?,?,?,?)",
                    (lid, e["word"], "es", e["pos"], gender, e["ipa"],
                     frequency_rank, e["data_source"], in_seed,
                     lv, fg.get(e["word"])))

        # A lemma whose ONLY senses are empty glosses (the open-data 121) gets
        # its entire sense list replaced by the AI repair; everything else
        # keeps whatever data_source it already had. `repaired` records which
        # case happened so the per-row INSERT below does not have to
        # re-derive it from the (now possibly overwritten) `glosses`.
        glosses = e["glosses"] or [""]
        repaired = False
        if all(not g.strip() for g in glosses):
            fixed = sense_fill.get((e["word"], e["pos"])) \
                or sense_fill.get((e["word"], "unknown"))
            if fixed:
                glosses = [fixed]
                repaired = True
                n_filled_senses += 1
        for i, g in enumerate(glosses):
            cur.execute("INSERT INTO sense VALUES (?,?,?,?,?)",
                        (f"{lid}_s{i}", lid, g, i,
                         "ai-filled" if repaired else e["data_source"]))
            n_sense += 1

        slugs = tags.get((e["word"], e["pos"])) or tags.get((e["word"], "unknown")) or ""
        for slug in filter(None, slugs.split(",")):
            cur.execute("INSERT OR IGNORE INTO lemma_topic VALUES (?,?)",
                        (lid, topic_id[slug]))

    for rank, e in enumerate(ordered, 1):
        write_lemma(rank, e, rank, 1)          # frozen prefix: ids = old ranks
    for i, e in enumerate(extra_ordered, len(ordered) + 1):
        write_lemma(i, e, None, 0)             # appended: no textbook rank, not in_seed

    total = len(ordered) + len(extra_ordered)
    n_open = sum(1 for e in ordered + extra_ordered if e["data_source"] == "open-data")
    n_ai = total - n_open
    n_gender = sum(genders.values())
    meta_rows = [
        ("schema_version", "3"), ("bundle_version", "3"), ("built_at", built_at()),
        ("lang", "es"), ("gloss_lang", "ru"),
        ("lemmas", str(total)), ("senses", str(n_sense)),
        # The frozen textbook prefix's own count, now that `lemmas` means the
        # whole catalog: the app's «из учебника» copy (capture, settings,
        # onboarding) needs the seed-only number, not the catalog total.
        ("seed_lemmas", str(len(ordered))),
        ("open_data", str(n_open)), ("ai_filled", str(n_ai)),
        ("nouns", str(n_nouns)), ("gender_filled", str(n_gender)),
        ("gender_masculine", str(genders["m"])), ("gender_feminine", str(genders["f"])),
        ("gender_common", str(genders["c"])), ("gender_cross_checked", str(cross_checked)),
        ("empty_senses_filled", str(n_filled_senses)),
        ("topics", str(len(topic_id))),
        ("freq_corpus", "hermitdave-frequencywords-es-2018 (OpenSubtitles)"),
        ("source", "es->ru: Russian Wiktionary via kaikki.org (Wiktextract), CC BY-SA; "
                   "inventory & freq_global from OpenSubtitles frequency list; "
                   "textbook frequency_rank from Nuevo/en marcha A1-A2; "
                   "ai-filled glosses, CEFR levels, topics and examples by LLM"),
        ("example_source", "Usage examples: Russian Wiktionary via kaikki.org "
                           "(Wiktextract), CC BY-SA 4.0; ai-generated where absent"),
        ("license", "CC BY-SA 4.0 (Wiktionary-derived data)"),
    ] + [(f"count_level_{lv.lower()}", str(n)) for lv, n in level_counts.items()]
    for k, v in meta_rows:
        cur.execute("INSERT INTO meta VALUES (?,?)", (k, v))

    con.commit()

    # seed inbox candidate list (word, pos, gloss, freq, rank, source)
    with open(paths.SEED_INBOX, "w", encoding="utf-8") as out:
        for rank, e in enumerate(ordered, 1):
            g = "; ".join(e["glosses"][:2]) if e["glosses"] else ""
            out.write(f"{e['word']}\t{e['pos']}\t{g}\t{e['freq']}\t{rank}\t{e['data_source']}\n")

    size = os.path.getsize(paths.DB)
    print(f"dictionary.sqlite written: {size/1024:.0f} KB")
    print(f"  lemmas {total} ({len(ordered)} frozen prefix, {len(extra_ordered)} appended) "
          f"(open-data {n_open}, ai-filled {n_ai})")
    print(f"  senses {n_sense}  (empty senses repaired: {n_filled_senses})")
    print(f"  gender {n_gender}/{n_nouns} nouns "
          f"(m {genders['m']}, f {genders['f']}, common {genders['c']})")
    print(f"  levels: " + " ".join(f"{lv}={level_counts[lv]}" for lv in level_counts))
    print(f"  topics: {len(topic_id)}")
    print(f"seed_inbox.tsv: {len(ordered)} candidates")
    con.close()


if __name__ == "__main__":
    main()
