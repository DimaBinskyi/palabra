#!/usr/bin/env python3
"""Filesystem layout shared by every dictionary-pipeline stage.

The pipeline works in a scratch directory that lives deliberately OUTSIDE the
repo: it holds ~30MB of downloaded open data, OCR text and (upstream of that)
copyrighted textbook scans, none of which may ever be committed. Every stage
used to hardcode that directory as a string, which meant the pipeline could only
run on one machine and the "reproducible" claim in the README was not true.

Override with `PALABRA_BUILD=/some/dir`. Hand-authored source data
(`ai_fill.tsv`) is read from the repo, not from the scratch directory, because it
is the only input a rebuild cannot regenerate.

stdlib only, by pipeline convention.
"""
import os
from pathlib import Path

#: Scratch directory for downloaded open data, OCR output and intermediates.
BASE = Path(os.environ.get("PALABRA_BUILD") or Path.home() / "Downloads" / "Palabra_build")

#: Repo root: tools/dictionary-pipeline/paths.py -> tools/dictionary-pipeline -> tools -> repo.
REPO = Path(__file__).resolve().parents[2]

#: Where the shipped artifacts land. `build_all.sh` copies into here; nothing else does.
ASSETS = REPO / "app" / "assets" / "dictionary"

#: This directory — hand-authored source data and the stage scripts themselves.
PIPELINE = Path(__file__).resolve().parent

# --- inputs -----------------------------------------------------------------
PDF_SRC = Path(os.environ.get("PALABRA_PDFS") or Path.home() / "Downloads" / "Palabra_PDFS")
OCR_DIR = BASE / "ocr"
LEMMA_LIST = BASE / "lemmatization-es.txt"  # michmech/lemmatization-lists, ODbL
RU_WIKT = BASE / "ru_wikt_es.jsonl"  # ru-Wiktionary via kaikki.org, CC BY-SA
AI_FILL = PIPELINE / "ai_fill.tsv"  # hand-authored, committed, not regenerable

# --- intermediates ----------------------------------------------------------
ALL_WORDS = BASE / "all_words.tsv"
CANDIDATES = BASE / "candidates.tsv"
LEMMAS = BASE / "lemmas.tsv"
DROPPED = BASE / "dropped.tsv"
DICT_RU = BASE / "dict_ru.jsonl"
GAPS_TRUE = BASE / "gaps_true.tsv"
CLEAN_GAPS = BASE / "clean_gaps.tsv"
GAP_NAMES = BASE / "gap_names.tsv"
GAP_JUNK = BASE / "gap_junk.tsv"
NEW_LEMMAS = BASE / "new_lemmas.tsv"

# --- outputs ----------------------------------------------------------------
DB = BASE / "dictionary.sqlite"
SEED_INBOX = BASE / "seed_inbox.tsv"
ASSET_DB = ASSETS / "dictionary.sqlite"
ASSET_SEED = ASSETS / "seed_inbox.tsv"


def require(path):
    """Return `path` as a str, or exit with the hint that actually unblocks you.

    A stage that dies on `FileNotFoundError` deep inside a loop tells you which
    file is missing but not that `PALABRA_BUILD` is how you fix it.
    """
    p = Path(path)
    if not p.exists():
        raise SystemExit(
            f"missing input: {p}\n"
            f"  build directory is {BASE} (set PALABRA_BUILD to change it)\n"
            f"  see tools/dictionary-pipeline/README.md for how to obtain it"
        )
    return str(p)


def ensure_base():
    """Create the scratch directory if a stage is about to write into it."""
    BASE.mkdir(parents=True, exist_ok=True)
    return BASE
