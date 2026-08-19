#!/usr/bin/env python3
"""Insert AI-generated examples for lemmas the ru-Wiktionary pass left bare.

The «» markers in ai_examples.tsv become blank_start/blank_end after being
stripped — offsets are computed against the exact stored string and verified
by slicing it back out, the same paranoia examples.py applies to remapped
bold spans. Attached to the lemma's FIRST non-empty sense: an AI sentence was
written for the word's most common meaning, which is what order_index 0 is.

Runs AFTER examples.py (the ru-Wiktionary pass gets first claim on a lemma).
"""
import sqlite3

import paths


def main():
    con = sqlite3.connect(paths.require(paths.DB))
    cur = con.cursor()

    have = {r[0] for r in cur.execute("SELECT DISTINCT lemma_id FROM example")}
    first_sense = {}
    for sid, lid, gloss in cur.execute(
            "SELECT id, lemma_id, gloss FROM sense ORDER BY lemma_id, order_index"):
        if lid not in first_sense and gloss.strip():
            first_sense[lid] = sid
    lemma_by_key = {}
    for lid, text, pos in cur.execute("SELECT id, text, part_of_speech FROM lemma"):
        lemma_by_key.setdefault((text, pos or "unknown"), lid)
        lemma_by_key.setdefault((text, "unknown"), lid)

    rows, skipped = [], 0
    skip_reasons = {"unknown_lemma": 0, "already_exampled": 0, "no_sense": 0}
    with open(paths.require(paths.AI_EXAMPLES), encoding="utf-8") as fh:
        for line in fh:
            line = line.rstrip("\n")
            if not line:
                continue
            text, pos, es, ru = line.split("\t")
            lid = lemma_by_key.get((text.strip().lower(), pos.strip()))
            if lid is None:
                skipped += 1
                skip_reasons["unknown_lemma"] += 1
                continue
            if lid in have:
                skipped += 1
                skip_reasons["already_exampled"] += 1
                continue
            if lid not in first_sense:
                skipped += 1
                skip_reasons["no_sense"] += 1
                continue
            a, b = es.index("«"), es.index("»")
            clean = es[:a] + es[a + 1:b] + es[b + 1:]
            start, end = a, b - 1
            assert clean[start:end] == es[a + 1:b], f"offset broke for {text}"
            rows.append((f"{lid}_ai_e0", first_sense[lid], lid, clean, ru,
                         start, end, None, 0, "ai-filled"))
            have.add(lid)

    cur.executemany("INSERT INTO example VALUES (?,?,?,?,?,?,?,?,?,?)", rows)
    total = cur.execute("SELECT COUNT(*) FROM example").fetchone()[0]
    total_ai = cur.execute(
        "SELECT COUNT(*) FROM example WHERE data_source='ai-filled'").fetchone()[0]
    cur.execute("INSERT OR REPLACE INTO meta VALUES ('examples_ai', ?)", (str(total_ai),))
    cur.execute("INSERT OR REPLACE INTO meta VALUES ('examples', ?)", (str(total),))
    # examples.py wrote these four before this script's inserts existed, so they
    # went stale the moment a single AI example landed. Recomputed straight from
    # the example table — the same source examples_bundle_test.dart's manifest
    # contract test reads — so they stay correct no matter how many stages ran.
    for key, sql in (
            ("examples_with_blank",
             "SELECT COUNT(*) FROM example WHERE blank_start IS NOT NULL"),
            ("examples_with_translation",
             "SELECT COUNT(*) FROM example WHERE translation IS NOT NULL"),
            ("example_senses", "SELECT COUNT(DISTINCT sense_id) FROM example"),
            ("example_lemmas", "SELECT COUNT(DISTINCT lemma_id) FROM example")):
        value = cur.execute(sql).fetchone()[0]
        cur.execute("INSERT OR REPLACE INTO meta VALUES (?, ?)", (key, str(value)))
    con.commit()
    con.close()
    print(f"ai examples: {len(rows)} inserted, {skipped} skipped, {total} total")
    print(f"  skip breakdown: {skip_reasons}")


if __name__ == "__main__":
    main()
