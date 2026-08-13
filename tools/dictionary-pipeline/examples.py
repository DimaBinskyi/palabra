#!/usr/bin/env python3
"""Harvest usage examples from ru-Wiktionary into the bundle's `example` table.

Every example is attached to a SENSE, not to a lemma: `banco` = "bank" and
`banco` = "bench" need different sentences, and a sentence shown under the wrong
meaning is worse than no sentence at all. The join key is the exact
`(lemma.text, sense.gloss)` pair, because the gloss strings in the bundle are
verbatim copies of the ones in the dump.

The bold span ru-Wiktionary marks on the target word becomes `blank_start` /
`blank_end`, which is what makes a sentence cloze-ready. Those offsets are the
single most fragile thing here: the source text is NFC-normalised and
whitespace-collapsed before it is stored, so each offset is remapped through an
exact source->clean index map and then verified by re-cleaning the source span
and comparing strings. A silent off-by-one would blank the wrong word forever.

Runs after `build_sqlite.py` and `conjugate.py`; self-tests the whole corpus
before it writes anything, exactly like `conjugate.py`.
"""
import json, re, sqlite3, unicodedata

import paths

MAX_CHARS = 160          # longer than this is a paragraph, not a prompt
MIN_CHARS = 10
MIN_WORDS = 2
MAX_PER_SENSE = 3
DATA_SOURCE = "open-data"

#: Wiki markup Wiktextract failed to strip. A prompt containing `{{` is a bug on
#: screen, and one sentence is not worth the repair machinery.
MARKUP_LITERALS = ("{{", "}}", "[[", "]]")
MARKUP_TAG = re.compile(r"</?[A-Za-z]")


def has_markup(s):
    return any(m in s for m in MARKUP_LITERALS) or bool(MARKUP_TAG.search(s))


def _chunk_bounds(s):
    """Yield (start, end) of each starter + combining-marks run.

    NFC only ever composes a starter with the combining marks that follow it, so
    normalising run by run is identical to normalising the whole string — and it
    is the only way to keep an exact source-index -> output-index map.
    """
    n, i = len(s), 0
    while i < n:
        j = i + 1
        while j < n and unicodedata.combining(s[j]):
            j += 1
        yield i, j
        i = j


def clean(raw):
    """NFC-normalise and collapse whitespace, returning (text, starts, ends).

    `starts[i]` is where source character `i` begins in the cleaned string;
    `ends[i]` is where the run containing it ends. Both arrays have one extra
    entry so a source offset equal to `len(raw)` maps to the end of the result.
    """
    n = len(raw)
    starts = [0] * (n + 1)
    ends = [0] * (n + 1)
    out = []
    pos = 0
    pending_space = False
    for a, b in _chunk_bounds(raw):
        piece = unicodedata.normalize("NFC", raw[a:b])
        # Soft hyphens and other format characters are invisible but they shift
        # every offset after them, so they go the same way as whitespace runs.
        dropped = piece.isspace() or all(unicodedata.category(ch) == "Cf" for ch in piece)
        if dropped:
            pending_space = pending_space or (piece.isspace() and bool(out))
            width = 0
        else:
            if pending_space:
                out.append(" ")
                pos += 1
                pending_space = False
            out.append(piece)
            width = len(piece)
        for i in range(a, b):
            starts[i] = pos
            ends[i] = pos + width
        pos += width
    starts[n] = ends[n] = pos
    return "".join(out), starts, ends


def clean_text(raw):
    return clean(raw)[0] if raw else ""


def remap_span(raw, span, text, starts, ends):
    """Map a source bold span onto the cleaned text, or return None.

    Returns None rather than raising for spans that are simply unusable (empty,
    whitespace-only, not starting on a letter). A span that survives all of that
    but does not round-trip is a bug in the mapping, not bad data, and raises.
    """
    a, b = span
    if not (0 <= a < b <= len(raw)):
        return None
    while a < b and raw[a].isspace():
        a += 1
    while b > a and raw[b - 1].isspace():
        b -= 1
    if a >= b:
        return None
    start, end = starts[a], ends[b - 1]
    if not (0 <= start < end <= len(text)):
        return None
    expected = clean_text(raw[a:b])
    if text[start:end] != expected:
        raise AssertionError(
            f"bold-offset remap broken: {text[start:end]!r} != {expected!r} in {text!r}"
        )
    if not text[start].isalpha():
        return None
    return start, end


def is_usable(text):
    """The filters that decide whether a sentence can be a review prompt."""
    if not (MIN_CHARS <= len(text) <= MAX_CHARS):
        return False
    if len(text.split(" ")) < MIN_WORDS:
        return False
    if has_markup(text):
        return False
    # A Cyrillic character means the "Spanish" field actually holds the
    # translation — the prompt would give the answer away.
    return not any("Ѐ" <= ch <= "ӿ" for ch in text)


def has_astral(*values):
    """True if anything here needs a UTF-16 surrogate pair.

    Python indexes by code point and Dart by UTF-16 code unit, so a single astral
    character would shift every blank offset after it by one on the app side.
    """
    return any(ord(ch) > 0xFFFF for v in values if v for ch in v)


def load_senses(cur):
    """(lemma_text, gloss) -> sense row, plus the set of lemma texts we care about."""
    by_key = {}
    rows = cur.execute(
        "SELECT s.id, s.lemma_id, s.gloss, s.order_index, l.text "
        "FROM sense s JOIN lemma l ON l.id = s.lemma_id"
    ).fetchall()
    for sid, lid, gloss, order_index, text in rows:
        if not gloss:
            continue  # 121 senses ship with an empty gloss; nothing to key on
        key = (text, gloss)
        # A handful of lemmas repeat a gloss across senses. Lowest order_index
        # wins so the choice is stable across rebuilds.
        if key not in by_key or order_index < by_key[key][2]:
            by_key[key] = (sid, lid, order_index)
    return by_key, {r[4] for r in rows}


def harvest(by_key, words):
    """Walk the dump and return {sense_id: [candidate, ...]} plus drop counts."""
    found = {}
    drops = {"unmatched_sense": 0, "filtered": 0, "duplicate": 0, "astral": 0,
             "no_text": 0, "unusable_blank": 0}
    with open(paths.require(paths.RU_WIKT), encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line:
                continue
            entry = json.loads(line)
            word = (entry.get("word") or "").strip().lower()
            if word not in words:
                continue
            for sense in entry.get("senses") or []:
                examples = sense.get("examples") or []
                if not examples:
                    continue
                hit = next((by_key[(word, g)] for g in sense.get("glosses") or []
                            if (word, g) in by_key), None)
                if hit is None:
                    drops["unmatched_sense"] += len(examples)
                    continue
                sense_id, lemma_id, _ = hit
                bucket = found.setdefault(sense_id, [])
                for example in examples:
                    raw = example.get("text") or ""
                    if not raw:
                        drops["no_text"] += 1
                        continue
                    text, starts, ends = clean(raw)
                    if not is_usable(text):
                        drops["filtered"] += 1
                        continue
                    translation = clean_text(example.get("translation"))
                    if has_markup(translation):
                        translation = ""  # keep the prompt, drop the broken gloss
                    ref = clean_text(example.get("ref"))
                    if has_astral(text, translation, ref):
                        drops["astral"] += 1
                        continue
                    if any(c["text"] == text for c in bucket):
                        drops["duplicate"] += 1
                        continue
                    blank = None
                    for span in example.get("bold_text_offsets") or []:
                        blank = remap_span(raw, span, text, starts, ends)
                        if blank:
                            break
                    if not blank and example.get("bold_text_offsets"):
                        drops["unusable_blank"] += 1
                    bucket.append({
                        "sense_id": sense_id, "lemma_id": lemma_id, "text": text,
                        "translation": translation or None, "ref": ref or None,
                        "blank": blank,
                    })
    return found, drops


def rank(found):
    """Flatten to ordered rows: order_index 0 is the best prompt for the sense.

    Shortest translated sentence with a usable blank first — that is exactly the
    one `ClozeBuilder` should reach for, so the app never has to re-sort.
    """
    rows = []
    for sense_id in sorted(found):
        ordered = sorted(
            found[sense_id],
            key=lambda c: (c["translation"] is None, c["blank"] is None,
                           len(c["text"]), c["text"]),
        )[:MAX_PER_SENSE]
        for i, c in enumerate(ordered):
            blank = c["blank"]
            rows.append((
                f"{sense_id}_e{i}", sense_id, c["lemma_id"], c["text"],
                c["translation"], blank[0] if blank else None,
                blank[1] if blank else None, c["ref"], i, DATA_SOURCE,
            ))
    return rows


def selftest(rows, by_sense_id):
    """Verify the whole corpus before a single row is written."""
    bad = []
    seen_ids = set()
    per_sense = {}
    for (eid, sense_id, lemma_id, text, translation, bs, be, ref, order_index,
         _source) in rows:
        if eid in seen_ids:
            bad.append(f"duplicate id {eid}")
        seen_ids.add(eid)
        if eid != f"{sense_id}_e{order_index}":
            bad.append(f"id/order mismatch {eid} vs order_index {order_index}")
        if sense_id not in by_sense_id:
            bad.append(f"unknown sense_id {sense_id}")
        elif by_sense_id[sense_id] != lemma_id:
            bad.append(f"lemma_id {lemma_id} does not own sense {sense_id}")
        if not is_usable(text):
            bad.append(f"{eid}: text fails the prompt filters")
        if text != unicodedata.normalize("NFC", text) or text != " ".join(text.split()):
            bad.append(f"{eid}: text is not NFC + whitespace-collapsed")
        if has_astral(text, translation, ref):
            bad.append(f"{eid}: astral code point (Dart UTF-16 offsets would shift)")
        if (bs is None) != (be is None):
            bad.append(f"{eid}: half a blank ({bs}, {be})")
        elif bs is not None:
            if not (0 <= bs < be <= len(text)):
                bad.append(f"{eid}: blank {bs}..{be} out of range for len {len(text)}")
            elif not text[bs:be].strip() or not text[bs].isalpha():
                bad.append(f"{eid}: blank {text[bs:be]!r} is not a word")
        per_sense.setdefault(sense_id, []).append(order_index)
    for sense_id, indices in per_sense.items():
        if sorted(indices) != list(range(len(indices))):
            bad.append(f"{sense_id}: order_index not contiguous ({sorted(indices)})")
        if len(indices) > MAX_PER_SENSE:
            bad.append(f"{sense_id}: {len(indices)} examples exceeds the cap")
    for message in bad[:20]:
        print(f"  FAIL {message}")
    print(f"self-test: {len(rows) - len(bad)}/{len(rows)} example rows passed")
    return not bad


def print_card(cur, word):
    """Show what a lemma actually looks like after the harvest."""
    if not cur.execute("SELECT 1 FROM lemma WHERE text = ?", (word,)).fetchone():
        # `de`, `que`, `la` … never made it into the bundle: extract_words.py
        # filters trivial function words out of the learner candidate list.
        print(f"  {word} — not in the bundle (filtered as a function word)")
        return
    rows = cur.execute(
        "SELECT s.gloss, e.text, e.translation, e.blank_start, e.blank_end "
        "FROM example e JOIN sense s ON s.id = e.sense_id "
        "JOIN lemma l ON l.id = e.lemma_id "
        "WHERE l.text = ? ORDER BY e.sense_id, e.order_index", (word,)).fetchall()
    print(f"  {word} — {len(rows)} example(s)")
    for gloss, text, translation, bs, be in rows:
        blank = f"[{text[bs:be]}]" if bs is not None else "[no blank]"
        print(f"    ({gloss}) {text} {blank}")
        if translation:
            print(f"      -> {translation}")


def main():
    con = sqlite3.connect(paths.require(paths.DB))
    cur = con.cursor()
    by_key, words = load_senses(cur)
    by_sense_id = dict(cur.execute("SELECT id, lemma_id FROM sense").fetchall())

    found, drops = harvest(by_key, words)
    rows = rank(found)
    if not selftest(rows, by_sense_id):
        raise SystemExit("ABORT: self-test failed, not writing examples")

    cur.execute("DROP TABLE IF EXISTS example")
    cur.executescript("""
    CREATE TABLE example (
      id TEXT PRIMARY KEY,
      sense_id TEXT NOT NULL, lemma_id TEXT NOT NULL,
      text TEXT NOT NULL, translation TEXT,
      blank_start INTEGER, blank_end INTEGER,
      ref TEXT, order_index INTEGER NOT NULL, data_source TEXT NOT NULL);
    CREATE INDEX idx_example_sense ON example(sense_id);
    CREATE INDEX idx_example_lemma ON example(lemma_id);
    """)
    cur.executemany("INSERT INTO example VALUES (?,?,?,?,?,?,?,?,?,?)", rows)

    n_blank = sum(1 for r in rows if r[5] is not None)
    n_translated = sum(1 for r in rows if r[4])
    n_senses = len({r[1] for r in rows})
    n_lemmas = len({r[2] for r in rows})
    for k, v in [("examples", str(len(rows))),
                 ("examples_with_blank", str(n_blank)),
                 ("examples_with_translation", str(n_translated)),
                 ("example_senses", str(n_senses)),
                 ("example_lemmas", str(n_lemmas))]:
        cur.execute("INSERT OR REPLACE INTO meta VALUES (?,?)", (k, v))
    con.commit()

    print(f"examples {len(rows)} across {n_senses} senses / {n_lemmas} lemmas")
    print(f"  with a blank {n_blank}   with a translation {n_translated}")
    print(f"  dropped: {drops}")
    for word in ("casa", "tan", "de"):
        print_card(cur, word)
    con.close()


if __name__ == "__main__":
    main()
