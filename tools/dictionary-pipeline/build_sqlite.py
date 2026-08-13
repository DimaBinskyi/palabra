#!/usr/bin/env python3
"""Package the es->ru dictionary into a read-only dictionary.sqlite bundle.

Merges open-data entries (dict_ru.jsonl) + ai-filled entries (ai_fill.tsv),
ranks by corpus frequency, and writes a schema aligned with DATA_MODEL.md
(lemma + sense), plus a meta/manifest table. Also emits seed_inbox.tsv — the
starting Inbox candidate list (every bundled lemma came from the textbooks).

Bundle v2 adds grammatical `lemma.gender`, derived twice and cross-checked (see
`derive_gender`). Lemma ids stay positional (`lem_{rank:05d}`) and MUST NOT move:
sense ids, example ids and every row already captured on the owner's device hang
off them, so `build_all.sh` gates each rebuild against the committed bundle.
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
}

#: Nouns whose ending lies about their gender. The values are the truth, not a
#: veto, so the cross-check still has something to compare against.
SUFFIX_EXCEPTIONS = {
    # masculine despite -a
    "día": "m", "mediodía": "m", "yoga": "m", "cada": "m", "contra": "m",
    # feminine despite -o / -ambre
    "mano": "f", "foto": "f", "moto": "f", "hambre": "f",
    # genuinely both (el/la), which is the fact a learner actually needs
    "belga": "c", "guía": "c", "radio": "c", "vista": "c", "mañana": "c",
    "naranja": "c", "policía": "c",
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

    cat_gender = load_category_gender()
    ok, cross_checked = selftest_gender(ordered, cat_gender)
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
      gender TEXT, ipa TEXT, frequency_rank INTEGER, data_source TEXT, in_seed INTEGER
    );
    CREATE TABLE sense (
      id TEXT PRIMARY KEY, lemma_id TEXT, gloss TEXT, order_index INTEGER,
      data_source TEXT
    );
    CREATE INDEX idx_lemma_text ON lemma(text);
    CREATE INDEX idx_sense_lemma ON sense(lemma_id);
    """)

    n_sense = 0
    n_nouns = 0
    genders = {"m": 0, "f": 0, "c": 0}
    for rank, e in enumerate(ordered, 1):
        lid = f"lem_{rank:05d}"
        gender = derive_gender(e["word"], e["pos"], cat_gender)
        if "noun" in (e["pos"] or ""):
            n_nouns += 1
        if gender:
            genders[gender] += 1
        cur.execute("INSERT INTO lemma VALUES (?,?,?,?,?,?,?,?,?)",
                    (lid, e["word"], "es", e["pos"], gender, e["ipa"], rank,
                     e["data_source"], 1))
        for i, g in enumerate(e["glosses"] or [""]):
            cur.execute("INSERT INTO sense VALUES (?,?,?,?,?)",
                        (f"{lid}_s{i}", lid, g, i, e["data_source"]))
            n_sense += 1

    n_open = sum(1 for e in ordered if e["data_source"] == "open-data")
    n_ai = sum(1 for e in ordered if e["data_source"] == "ai-filled")
    n_gender = sum(genders.values())
    for k, v in [
        ("schema_version", "2"), ("bundle_version", "2"), ("built_at", built_at()),
        ("lang", "es"), ("gloss_lang", "ru"),
        ("lemmas", str(len(ordered))), ("senses", str(n_sense)),
        ("open_data", str(n_open)), ("ai_filled", str(n_ai)),
        ("nouns", str(n_nouns)), ("gender_filled", str(n_gender)),
        ("gender_masculine", str(genders["m"])), ("gender_feminine", str(genders["f"])),
        ("gender_common", str(genders["c"])), ("gender_cross_checked", str(cross_checked)),
        ("source", "es->ru: Russian Wiktionary via kaikki.org (Wiktextract), CC BY-SA; "
                   "frequency from Nuevo/en marcha A1-A2 textbooks; ai-filled glosses by LLM"),
        ("example_source", "Usage examples: Russian Wiktionary via kaikki.org "
                           "(Wiktextract), CC BY-SA 4.0"),
        ("license", "CC BY-SA 4.0 (Wiktionary-derived data)"),
    ]:
        cur.execute("INSERT INTO meta VALUES (?,?)", (k, v))

    con.commit()

    # seed inbox candidate list (word, pos, gloss, freq, rank, source)
    with open(paths.SEED_INBOX, "w", encoding="utf-8") as out:
        for rank, e in enumerate(ordered, 1):
            g = "; ".join(e["glosses"][:2]) if e["glosses"] else ""
            out.write(f"{e['word']}\t{e['pos']}\t{g}\t{e['freq']}\t{rank}\t{e['data_source']}\n")

    size = os.path.getsize(paths.DB)
    print(f"dictionary.sqlite written: {size/1024:.0f} KB")
    print(f"  lemmas {len(ordered)}  (open-data {n_open}, ai-filled {n_ai})")
    print(f"  senses {n_sense}")
    print(f"  gender {n_gender}/{n_nouns} nouns "
          f"(m {genders['m']}, f {genders['f']}, common {genders['c']})")
    print(f"seed_inbox.tsv: {len(ordered)} candidates")
    con.close()


if __name__ == "__main__":
    main()
