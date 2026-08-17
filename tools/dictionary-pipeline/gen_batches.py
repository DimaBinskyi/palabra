#!/usr/bin/env python3
"""Emit batch input files for the five AI TSVs.

Each batch is a plain word list (one `text<TAB>pos` per line, 100 rows) under
$PALABRA_BUILD/ai_batches/<kind>/batch_NNN.tsv. The orchestrator hands one
batch + the matching prompt from PROMPTS.md to one subagent; outputs are
concatenated into the committed TSVs and validated by merge_ai.py.

Kinds:
  levels    — EVERY lemma (old bundle + new inventory): needs a CEFR level
  fill      — new_gaps.tsv: needs an es->ru gloss (-> ai_fill_v3.tsv)
  sensefill — bundle lemmas whose only sense gloss is empty (-> ai_sense_fill.tsv)
  examples  — every inventory lemma WITHOUT a ru-Wikt example (-> ai_examples.tsv)
  tags      — EVERY lemma (-> ai_tags.tsv)

Row order within a kind is each source's own stable order (old: frequency_rank,
a dense 1..2920 ranking; new/gaps: inventory.py's fixed write order), so
re-running this script against unchanged upstream files reproduces
byte-identical batches. That matters because Task 4 hands numbered batches to
numbered subagents; a reshuffle between runs would silently swap which
subagent judged which word.

Note on `examples`: the already-exampled set is looked up by TEXT alone (the
ru-Wiktionary example harvest has no notion of the AI TSVs' (text, pos) key).
Checked against the committed bundle: no text there has one POS with an
example and a different POS without one, and no gap/new-inventory word
collides in TEXT with an exampled old word — so text-level exclusion neither
over- nor under-excludes on this data. The printed line below is the audit
trail if that ever stops being true.
"""
import json, sqlite3

import paths

BATCH = 100


def write_batches(kind, rows):
    """Write `rows` as batch_NNN.tsv, first deleting any batches already there.

    Clearing first (not just overwriting) makes regeneration idempotent when
    the row count shrinks or grows between runs — otherwise a stale trailing
    batch_0NN.tsv from a longer previous run would silently survive and get
    fed to a subagent alongside the new, shorter set.
    """
    d = paths.BASE / "ai_batches" / kind
    d.mkdir(parents=True, exist_ok=True)
    for old in d.glob("batch_*.tsv"):
        old.unlink()
    for n in range(0, len(rows), BATCH):
        with open(d / f"batch_{n // BATCH:03d}.tsv", "w", encoding="utf-8") as out:
            out.writelines(f"{t}\t{p}\n" for t, p in rows[n:n + BATCH])
    print(f"{kind}: {len(rows)} rows -> {(len(rows) + BATCH - 1) // BATCH} batches")


def main():
    con = sqlite3.connect(f"file:{paths.require(paths.ASSET_DB)}?mode=ro", uri=True)
    old = con.execute(
        "SELECT text, part_of_speech FROM lemma ORDER BY frequency_rank"
    ).fetchall()
    empty = con.execute(
        """SELECT l.text, l.part_of_speech FROM lemma l
           JOIN sense s ON s.lemma_id = l.id
           GROUP BY l.id HAVING MAX(LENGTH(TRIM(s.gloss))) = 0"""
    ).fetchall()
    exampled = {r[0] for r in con.execute(
        "SELECT DISTINCT l.text FROM lemma l JOIN example e ON e.lemma_id = l.id"
    )}
    con.close()

    new = []
    with open(paths.require(paths.NEW_DICT_RU), encoding="utf-8") as fh:
        for line in fh:
            e = json.loads(line)
            new.append((e["word"], e["pos"]))
    with open(paths.require(paths.NEW_GAPS), encoding="utf-8") as fh:
        gaps = [(w.strip(), "unknown") for w in fh if w.strip()]

    everything = [(t, p or "unknown") for t, p in old] + new + gaps
    write_batches("levels", everything)
    write_batches("fill", gaps)
    write_batches("sensefill", [(t, p or "unknown") for t, p in empty])
    examples_rows = [(t, p) for t, p in everything if t not in exampled]
    write_batches("examples", examples_rows)
    print(f"  examples: {len(exampled)} bundle texts already have a ru-Wiktionary "
          f"example; excluded {len(everything) - len(examples_rows)} of "
          f"{len(everything)} rows by TEXT match")
    write_batches("tags", everything)


if __name__ == "__main__":
    main()
