# Dictionary pipeline (dev-time)

Builds the bundled es→ru dictionary (`app/assets/dictionary/dictionary.sqlite`) and the
starting-Inbox seed (`app/assets/dictionary/seed_inbox.tsv`) from scanned Spanish
textbooks. Runs **at development time only** — nothing here ships in the app or runs
at runtime. See the design spec:
`docs/superpowers/specs/2026-07-10-free-bundled-architecture-design.md`.

Everything is free and local: no servers, no paid APIs, no runtime cost.

## Prerequisites (macOS)

- `tesseract` + Spanish data: `brew install tesseract` then the `spa` traineddata
  (e.g. `curl -L .../tessdata_fast/raw/main/spa.traineddata -o $(brew --prefix)/share/tessdata/spa.traineddata`)
- `pdftoppm`, `pdfinfo`, `pdftotext` (poppler): `brew install poppler`
- `python3` (stdlib only — no external packages)

## Working directory

The scripts currently hardcode `BASE = ~/Downloads/Palabra_build` (dev convenience).
Put the input PDFs in `~/Downloads/Palabra_PDFS/` and run from there. (TODO:
parameterize `BASE` before this becomes a repeatable CI step.) Copyrighted textbook
PDFs are intentionally **not** committed.

## Downloaded open data (not committed — see .gitignore)

- **Lemmatization** — michmech/lemmatization-lists `lemmatization-es.txt`
  (`https://raw.githubusercontent.com/michmech/lemmatization-lists/master/lemmatization-es.txt`), ODbL.
- **es→ru glosses** — Russian Wiktionary via kaikki.org (Wiktextract), Spanish subset:
  `https://kaikki.org/ruwiktionary/Испанский/kaikki.org-dictionary-Испанский.jsonl`, CC BY-SA.

## Stages (run in order)

1. `run_ocr.sh` — render each scanned PDF page to 300dpi grayscale and OCR with
   Tesseract `spa`; one `.txt` per book in `ocr/`.
2. `extract_words.py` — tokenize Spanish words, corpus-frequency count →
   `all_words.tsv`, `candidates.tsv`.
3. `lemmatize.py` — lightweight michmech lemmatization + validation (estimate only).
4. `build_dict2.py` — **accurate build**: lemmatize through ru-Wiktionary's own forms
   (michmech fallback), attach ru glosses/POS/IPA → `dict_ru.jsonl` + `gaps_true.tsv`.
5. `filter_gaps.py` — drop names/OCR-junk from gaps → `clean_gaps.tsv`.
6. `refine_gaps.py` — bucket clean gaps (folded / fragment / grammar / new).
7. `ai_fill.tsv` — **hand-authored** es→ru translations for genuine content-word gaps
   the open data lacked (`ordenador`, `paella`, reflexive verbs, …). Source data — kept.
8. `build_sqlite.py` — merge open-data + ai-filled, rank by frequency, emit
   `dictionary.sqlite` (schema: `lemma` + `sense` + `meta`) and `seed_inbox.tsv`.
9. `conjugate.py` — generate presente-indicative forms (rule-based + curated
   irregular/stem-change maps, self-tested) → adds a `conjugation` table.

## Current output (2026-07-10)

`dictionary.sqlite`: 2920 lemmas (2716 open-data + 204 ai-filled), 5272 senses,
plus 2850 presente conjugation forms across 475 verbs, ~1.25MB, CC BY-SA. Frequency
ranking from the A1/A2 textbooks. `seed_inbox.tsv`: 2920 Inbox candidates.
Conjugation skips ~10 non-infinitive verb entries (OCR noise) + 2 accent/reflexive
edge cases (`freír`, `irse`). MVP is presente only; other tenses are future work.
