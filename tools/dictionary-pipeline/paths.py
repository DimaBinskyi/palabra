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
FREQ_WORDS = BASE / "es_50k.txt"  # hermitdave/FrequencyWords es 2018, see docs/legal/
AI_FILL = PIPELINE / "ai_fill.tsv"  # hand-authored, committed, not regenerable
AI_LEVELS = PIPELINE / "ai_levels.tsv"  # (text, pos, level) — ALL lemmas
AI_FILL_V3 = PIPELINE / "ai_fill_v3.tsv"  # (text, pos, gloss) — new-lemma gaps
AI_SENSE_FILL = PIPELINE / "ai_sense_fill.tsv"  # (text, pos, gloss) — the 121 empty senses
AI_EXAMPLES = PIPELINE / "ai_examples.tsv"  # (text, pos, es_marked, ru)
AI_TAGS = PIPELINE / "ai_tags.tsv"  # (text, pos, slug[,slug...])
TOPICS = PIPELINE / "topics.tsv"  # slug -> label_ru, committed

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
NEW_DICT_RU = BASE / "new_dict_ru.jsonl"  # new lemmas WITH ru-Wikt glosses
NEW_GAPS = BASE / "new_gaps.tsv"  # new lemmas needing AI translation
FREQ_GLOBAL = BASE / "freq_global.tsv"  # text -> global rank, ALL lemmas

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
