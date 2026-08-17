# Dictionary pipeline (dev-time)

Builds the bundled es→ru dictionary (`app/assets/dictionary/dictionary.sqlite`) from scanned
Spanish textbooks plus open data. Runs **at development time only** — nothing here ships in
the app or runs at runtime, and the app itself makes no network calls ever. See the design
spec: `docs/superpowers/specs/2026-07-10-free-bundled-architecture-design.md`.

Everything is free and local: no servers, no paid APIs, no runtime cost.

## Prerequisites (macOS)

- `tesseract` + Spanish data: `brew install tesseract` then the `spa` traineddata
  (e.g. `curl -L .../tessdata_fast/raw/main/spa.traineddata -o $(brew --prefix)/share/tessdata/spa.traineddata`)
- `pdftoppm`, `pdfinfo`, `pdftotext` (poppler): `brew install poppler`
- `sqlite3` CLI (ships with macOS) — `build_all.sh` uses it for the lemma-id gate
- `python3` (stdlib only — no external packages)

## Working directory

Everything lives in one scratch directory, resolved by `paths.py`:

| Env var | Default | Holds |
|---|---|---|
| `PALABRA_BUILD` | `~/Downloads/Palabra_build` | downloaded open data, OCR text, intermediates, the built `dictionary.sqlite` |
| `PALABRA_PDFS` | `~/Downloads/Palabra_PDFS` | the scanned textbooks |

It is deliberately outside the repo: it holds ~30MB of bulky open data and copyrighted
textbook scans, none of which may be committed. The only hand-authored input a rebuild cannot
regenerate — `ai_fill.tsv` — lives in **this** directory and is read from here, not from the
scratch directory.

`paths.require(...)` fails with the `PALABRA_BUILD` hint rather than a bare
`FileNotFoundError`, so a missing input tells you how to fix it.

## Downloaded open data (not committed — see .gitignore)

- **Lemmatization** — michmech/lemmatization-lists `lemmatization-es.txt`
  (`https://raw.githubusercontent.com/michmech/lemmatization-lists/master/lemmatization-es.txt`), ODbL.
  Dev-time only: nothing ODbL-derived reaches the shipped bundle, which keeps the artifact
  under a single share-alike licence (CC BY-SA 4.0).
- **es→ru glosses + usage examples** — Russian Wiktionary via kaikki.org (Wiktextract),
  Spanish subset:
  `https://kaikki.org/ruwiktionary/Испанский/kaikki.org-dictionary-Испанский.jsonl`, CC BY-SA.
  Save it as `$PALABRA_BUILD/ru_wikt_es.jsonl`.
- **Word frequency (subtitles)** — hermitdave/FrequencyWords Spanish 2018 list
  (`https://raw.githubusercontent.com/hermitdave/FrequencyWords/master/content/2018/es/es_50k.txt`),
  MIT — see `docs/legal/FREQUENCYWORDS.md`. Save it as `$PALABRA_BUILD/es_50k.txt`. Dev-time
  only: the raw list never ships, it feeds the v3 inventory stage (`inventory.py`).

## Stages

Stages 1–7 are the corpus pass and are re-run only when the textbooks or the open data
change. Stages 8–10 are the bundle build and are wrapped by `build_all.sh`.

1. `run_ocr.sh` — render each scanned PDF page to 300dpi grayscale and OCR with
   Tesseract `spa`; one `.txt` per book in `$PALABRA_BUILD/ocr/`.
2. `extract_words.py` — tokenize Spanish words, corpus-frequency count →
   `all_words.tsv`, `candidates.tsv`.
3. `lemmatize.py` — lightweight michmech lemmatization + validation (estimate only).
4. `build_dict2.py` — **accurate build**: lemmatize through ru-Wiktionary's own forms
   (michmech fallback), attach ru glosses/POS/IPA → `dict_ru.jsonl` + `gaps_true.tsv`.
5. `filter_gaps.py` — drop names/OCR-junk from gaps → `clean_gaps.tsv`.
6. `refine_gaps.py` — bucket clean gaps (folded / fragment / grammar / new).
7. `ai_fill.tsv` — **hand-authored** es→ru translations for genuine content-word gaps
   the open data lacked (`ordenador`, `paella`, reflexive verbs, …). Source data — kept.
8. `build_sqlite.py` — merge open-data + ai-filled, rank by frequency, derive grammatical
   gender, emit `dictionary.sqlite` (`meta` + `lemma` + `sense`) and `seed_inbox.tsv`.
9. `conjugate.py` — generate the FULL paradigm, all 25 tenses (rule-based +
   curated irregular maps, self-tested) → `conjugation` table.
10. `examples.py` — harvest usage examples from the ru-Wiktionary dump → `example` table.

```sh
./build_all.sh      # stages 8-10 + the lemma-id gate + the copy into app/assets/
```

### `build_all.sh` and the lemma-id gate

`build_all.sh` exists for its last step. Every earlier version of the pipeline wrote
`dictionary.sqlite` into the scratch directory and stopped there, so a "rebuilt" bundle
silently never reached `app/assets/` and the app kept shipping the previous one.

Before it copies anything it runs a **hard gate**: `SELECT id, text FROM lemma ORDER BY id`
must be identical to the bundle currently committed under `app/assets/dictionary/`. Lemma ids
are positional (`lem_00042` is whatever ranked 42nd), and sense ids, conjugation ids, example
ids and every row already captured on a real device all derive from them. A reshuffled
ranking would silently re-point all of that at different words, with no server and no sync to
repair it from. The gate aborts before the copy; nothing is overwritten.

Adding columns, tables and rows is fine. Changing the *ranking* is a data migration.

### Grammatical gender (`build_sqlite.py`)

`lemma.gender` is `m` / `f` / `c` (common — `el/la`), null for non-nouns and for nouns where
neither derivation is confident. It is derived **twice**:

1. ru-Wiktionary's own category tags (`Мужской род/es` …) — authoritative, but silent on
   ~26% of our nouns and on everything that came from `ai_fill.tsv`;
2. the ending, with a curated exception list for the nouns whose ending lies (`día`, `mano`,
   `hambre`, …) and a deliberate "undecidable" set (`-ma`/`-ta`/`-pa`/`-or`/`-ura`/`-e`).

The build **aborts** unless the two agree everywhere both have an opinion. That cross-check is
the point: it is what keeps the ending rule honest as the bundle grows, and it is why the
exception list holds truths rather than vetoes. Two ru-Wiktionary category errors are
corrected by hand in `CATEGORY_FIX`, each with its reason.

Words carrying both a masculine and a feminine tag (`capital`, `frente`, `mar`, `orden`, …)
become `c`, because "el/la" is exactly the fact a learner needs.

### Usage examples (`examples.py`)

Each example attaches to a **sense**, not a lemma, keyed on the exact `(lemma.text,
sense.gloss)` pair — `banco` = "bank" and `banco` = "bench" need different sentences, and a
sentence under the wrong meaning is worse than none. Senses with an empty gloss (121 of them)
have no key and get nothing.

Filters: drop >160 chars (a paragraph, not a prompt), <10 chars or <2 words, leftover wiki
markup, any Cyrillic in the Spanish field, exact duplicates per sense; cap 3 per sense.
Within a sense the order is `(has_translation, has_blank, length)`, so `order_index = 0` is
the shortest translated sentence with a usable blank — the one the cloze builder wants.

`blank_start` / `blank_end` (end exclusive) come from ru-Wiktionary's bold span on the target
word. Those offsets are the fragile part: the text is NFC-normalised and whitespace-collapsed
before storage, so each offset is remapped through an exact source→clean index map and then
**verified by re-cleaning the source span and comparing strings**. A mismatch raises rather
than shrugging, because a silent off-by-one would blank the wrong word forever.

Self-tests run over the whole corpus before a single row is written, and abort the write:
ids unique and matching `<sense_id>_e<n>`, every `sense_id` real and owned by its `lemma_id`,
`order_index` contiguous and capped, blanks in range and starting on a letter, text still
NFC + whitespace-collapsed, and **no code point above U+FFFF anywhere** — Python indexes by
code point and Dart by UTF-16 code unit, so one astral character would shift every later
blank offset on the app side.

## Deliberately not built

- **`lemma_form` / a runtime form index.** Cut together with PDF import. It would be derived
  from the ODbL lemmatization list, which would add a second, incompatible share-alike
  obligation to the shipped artifact.
- **`ipa_fill.py` (espeak-ng).** A build-time binary dependency for a cosmetic gap; 1438
  lemmas already carry IPA from Wiktionary.

## Current output (2026-08-13, bundle v2)

`app/assets/dictionary/dictionary.sqlite` — 1,413,120 bytes (~1.35 MB), `schema_version = 2`,
CC BY-SA 4.0. Frequency ranking comes from the owner's *Nuevo español en marcha* A1–A2
textbooks, so it means "frequent in those textbooks", not "frequent in Spanish".

| | |
|---|---|
| lemmas | 2920 (2716 open-data + 204 ai-filled) |
| senses | 5272, of which 121 have an empty gloss |
| gender | 1695 of 1924 nouns (868 m, 807 f, 20 common); 1004 nouns cross-checked, 0 disagreements |
| conjugations | 58471 forms across 477 of 485 verb lemmas — 25 tenses, 122 forms per verb, 5557 flagged irregular |
| examples | 512 across 494 senses / 360 lemmas — 352 with a blank, 498 with a translation |

Conjugation skips the 8 non-infinitive verb entries the OCR left behind (`hablado`, `fueron`,
`serán`, …); every real infinitive conjugates, reflexives and accented ones included. The
25 tenses are the five simple indicative, the four subjunctive, both imperatives, all nine
compound tenses and the five non-finite forms. `is_irregular` is **per form**, computed by
generating each slot twice — once with the curated tables, once with only the regular endings
and the sound-preserving spelling rules — so `tengo` is flagged and `tenemos` is not.

Weather verbs (`llover`, `nevar`) are restricted to the third person singular: `yo lluevo` is
not a word and a word card that printed it would be teaching something false.

The table costs 7MB of the 8.4MB bundle (1.7MB gzipped, which is what ships over the wire).
Row ids are compact codes (`lem_00002_ipr1sg`) because they are pipeline-internal — the app's
`SeedImporter` mints a fresh UUID for every row it copies, so no user database ever references
one; spelling the tense out inside 58 000 primary keys cost 2.5MB for nothing.

Every number above is also in the bundle's own `meta` table — read it from there rather than
from this file:

```sh
sqlite3 app/assets/dictionary/dictionary.sqlite 'SELECT key, value FROM meta ORDER BY key'
```

`seed_inbox.tsv` is still written into the build directory as a pipeline artifact, but it is
**not** shipped: its gloss column is a `;`-join, so `ir` reads "идти; ехать" where the bundle
has three separate senses. The first-run import reads the bundle instead.
