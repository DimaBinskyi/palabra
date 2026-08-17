#!/usr/bin/env python3
"""Validate the hand-committed / AI-generated TSVs before build_sqlite.py v3.

Fails loudly (non-zero exit) on the first structural problem: these files are
committed inputs, and a malformed row silently dropped is a word silently
missing from the bundle. Every failure names the file, the line (or word) and
the offending value so the fix is a one-line lookup, not a bisection.
"""
import json, sqlite3, sys

import paths

LEVELS = {"A1", "A2", "B1", "B2", "C1", "C2"}


def rows(path, ncols):
    """Parse a committed TSV, checking column count and (text, pos) uniqueness."""
    seen = set()
    out = []
    with open(paths.require(path), encoding="utf-8") as fh:
        for i, line in enumerate(fh, 1):
            line = line.rstrip("\n")
            if not line:
                continue
            parts = line.split("\t")
            if len(parts) != ncols:
                sys.exit(f"{path.name}:{i}: expected {ncols} cols, got {len(parts)}: {line!r}")
            key = (parts[0].strip().lower(), parts[1].strip().lower())
            if key in seen:
                sys.exit(f"{path.name}:{i}: duplicate key {key}")
            seen.add(key)
            out.append([p.strip() for p in parts])
    return out


def main():
    slugs = {r[0] for r in rows(paths.TOPICS, 2)}
    if len(slugs) != 25:
        sys.exit(f"{paths.TOPICS.name}: expected 25 slugs, got {len(slugs)}")

    levels = rows(paths.AI_LEVELS, 3)
    for t, p, lv in levels:
        if lv not in LEVELS:
            sys.exit(f"{paths.AI_LEVELS.name}: bad level {lv!r} for {t}\t{p}")
    level_of = {(t, p): lv for t, p, lv in levels}

    with open(paths.require(paths.NEW_GAPS), encoding="utf-8") as fh:
        gap_texts = {w.strip() for w in fh if w.strip()}

    def resolved_level(t, p):
        """(text,pos) lookup, with a NARROW (text,"unknown") fallback for gaps only.

        gen_batches.py feeds new_gaps.tsv words into the levels/tags/examples
        batches with a placeholder pos="unknown" (their real POS is not known
        until ai_fill_v3.tsv judges it). The `fill` prompt tells the model to
        REPLACE that placeholder with the real POS it judges, so ai_fill_v3.tsv
        (and hence `need`, below) carries e.g. (word, "noun") while
        ai_levels.tsv still has that same word keyed as (word, "unknown"). An
        exact-match lookup here would flag every one of the ~2.3k gap words as
        "missing a level" even though build_sqlite.py's own level_of() falls
        back to "unknown" and finds them fine — so this validator needs the
        same fallback for that population.

        Unlike build_sqlite.py's level_of(), the fallback is gated on
        `t in gap_texts`: this validator is the LAST line of defence before
        build_sqlite.py trusts these files, so it must not let a stray
        (text, "unknown") row paper over a genuinely missing level for some
        other, non-gap lemma.
        """
        lv = level_of.get((t, p))
        if lv is None and t in gap_texts:
            lv = level_of.get((t, "unknown"))
        return lv

    # Every lemma that will be in the bundle needs a level: old bundle + new.
    con = sqlite3.connect(f"file:{paths.require(paths.ASSET_DB)}?mode=ro", uri=True)
    need = {(t, p or "unknown") for t, p in
            con.execute("SELECT text, part_of_speech FROM lemma")}
    con.close()
    with open(paths.require(paths.NEW_DICT_RU), encoding="utf-8") as fh:
        for line in fh:
            e = json.loads(line)
            need.add((e["word"], e["pos"]))
    fills = rows(paths.AI_FILL_V3, 3)
    for t, p, g in fills:
        if not g:
            sys.exit(f"{paths.AI_FILL_V3.name}: empty gloss for {t}\t{p}")
        need.add((t, p))
    missing = {k for k in need if resolved_level(*k) is None}
    if missing:
        sys.exit(f"{paths.AI_LEVELS.name}: {len(missing)} lemmas missing a level, e.g. "
                 f"{sorted(missing)[:5]}")

    for t, p, g in rows(paths.AI_SENSE_FILL, 3):
        if not g:
            sys.exit(f"{paths.AI_SENSE_FILL.name}: empty gloss for {t}\t{p}")

    for t, p, es, ru in rows(paths.AI_EXAMPLES, 4):
        if es.count("«") != 1 or es.count("»") != 1 or es.index("«") > es.index("»"):
            sys.exit(f"{paths.AI_EXAMPLES.name}: bad «» span for {t}\t{p}: {es!r}")
        if not ru:
            sys.exit(f"{paths.AI_EXAMPLES.name}: empty translation for {t}\t{p}")

    for t, p, tags in rows(paths.AI_TAGS, 3):
        bad = [s for s in tags.split(",") if s not in slugs]
        if bad:
            sys.exit(f"{paths.AI_TAGS.name}: unknown slugs {bad} for {t}\t{p}")

    dist = {lv: 0 for lv in sorted(LEVELS)}
    for k in need:
        dist[resolved_level(*k)] += 1
    print("ok:", " ".join(f"{lv}={n}" for lv, n in dist.items()))
    print(f"ok: {len(fills)} gap fills, levels for all {len(need)} lemmas")


if __name__ == "__main__":
    main()
