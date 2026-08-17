# CEFR word levels: catalog expansion and level-based introduction

**Date:** 2026-08-17 · **Status:** approved by owner (this session) · **Supersedes:** the
frequency-band seed import as the primary way catalog words enter learning. Capture and the
Inbox are untouched.

## What changes, in one paragraph

The bundle grows from 2 920 textbook-derived lemmas to roughly 8 000 lemmas covering CEFR
levels A1–C2, each carrying a level, a global frequency rank, topic tags and an example
sentence. In the app, the user selects any set of levels (multi-select); words from the
selected levels flow **directly into the FSRS introduction queue** (bypassing the Inbox),
paced by the existing daily-new-unit limit, ordered by global frequency across all selected
levels. The Inbox and triage remain exclusively for words captured from real life. This is a
deliberate positioning shift — the "quiet archive" gains a course-like catalog channel — and
gets its own DECISIONS.md entry.

## Owner decisions (grilled 2026-08-17)

1. **Inventory scope:** curated CEFR-sized catalog (~8k lemmas), not a full dictionary dump.
2. **Feed model:** endless feed, no fixed batches; words not yet memorised keep coming back
   (this is existing FSRS behaviour); a per-day new-word limit stays configurable in settings.
3. **Levels:** multi-select. Words from all enabled levels interleave, most frequent first.
4. **Migration:** merge — existing lemmas get levels, learning progress is preserved,
   unmatched words get an auto-assigned level.
5. **Translations:** AI-generated in batches with a verification pass — *on top of* the
   existing ru-Wiktionary layer, which stays primary where it has coverage.
6. **Per-word data:** lemma, senses (ru), POS, gender, CEFR level, example sentence (es+ru),
   topic tags, frequency rank.
7. **Known words:** no "already know" button; answering correctly retires them (FSRS).
8. **Triage:** level words bypass the Inbox and enter the paced introduction queue directly.

## Section 1 — Data pipeline (dev-time only, nothing ships)

### New open-data input

- **Global frequency:** Hermit Dave *FrequencyWords* (OpenSubtitles-derived) Spanish list.
  Licence is CC-BY-SA-compatible; verify the exact licence file at download time and record
  it in `docs/legal/`. Downloaded to `$PALABRA_BUILD`, never committed.
- Existing inputs unchanged: ru-Wiktionary via kaikki.org (CC BY-SA, shipped layer),
  michmech lemmatization (ODbL, dev-time only, must not reach the bundle).

### Inventory build

- Keep all existing 2 920 lemmas. The **lemma-id gate stands**: existing ids are frozen;
  new lemmas append at id 2 921+.
- New lemma candidates: top of the FrequencyWords list, lemmatized (ru-Wikt forms first,
  michmech fallback — same as `build_dict2.py`), minus proper nouns, OCR-style junk,
  non-Spanish tokens, and lemmas already present. Cut at ~8–9k total (wherever the level
  distribution below lands; the exact number is read from `meta`, never promised).
- **`freq_global`** — new column on `lemma`, rank 1 = most frequent in the subtitle corpus,
  computed for **all** lemmas including the original 2 920. The textbook-based
  `frequency_rank` is kept untouched (existing tests and legacy top-up still read it).

### AI-generated files (committed to `tools/dictionary-pipeline/`)

All four follow the `ai_fill.tsv` precedent: hand-auditable TSVs, the only inputs a rebuild
cannot regenerate. They are produced by orchestrated subagent batches with a separate
verification pass (a second agent re-checks every row; disagreements go to a third vote).

| File | Contents | Notes |
|---|---|---|
| `ai_levels.tsv` | lemma → A1/A2/B1/B2/C1/C2 | Calibrated against frequency anchors (e.g. top-500 skews A1); spot-check sample reviewed by owner. Self-produced → no licence contamination from PCIC/KELLY, which are **not** used. |
| `ai_fill_v3.tsv` (new file) | es→ru senses for new lemmas with no ru-Wikt gloss | ru-Wiktionary stays primary where present. A separate file, NOT an extension of `ai_fill.tsv`: `build_sqlite.py` feeds `ai_fill.tsv` into the original ranking pool, so appending there would reshuffle ranks 1–2920 and trip the lemma-id gate. |
| `ai_sense_fill.tsv` (new file) | glosses for the 121 currently-empty senses of existing lemmas | Applied in place of the empty gloss; does not add lemmas. |
| `ai_examples.tsv` | one es+ru example per lemma lacking a Wiktionary example | Example vocabulary must not exceed the word's own level. |
| `ai_tags.tsv` | topic tags from a controlled vocabulary (~25 topics) | Multi-tag allowed. |

Expected level distribution (guideline, not a gate): A1 ~700 · A2 ~900 · B1 ~1800 ·
B2 ~2500 · C1 ~2000 · C2 ~1000+.

### Bundle build v3

- `build_sqlite.py`: merge open data + all AI files; emit `lemma.level`,
  `lemma.freq_global`, a `topic` table + `lemma_topic` join (normalised, mirrors the
  existing sense-level example design), examples for new lemmas.
- `conjugate.py`: unchanged logic; new verbs automatically receive the full 25-tense
  paradigm (rule-based + curated irregulars).
- `meta` table gains counts for levels/topics; README numbers keep being read from `meta`.
- Data gates (build fails otherwise): no lemma without a level; no sense-less lemma marked
  `in_seed`; no empty glosses among importable lemmas; every new verb has a paradigm;
  example sentences parse as (es, ru) pairs.
- `BundledDictionary.supportedSchemaVersion` / `bundleVersion` gates bump to 3
  (`app/lib/src/data/dictionary/bundled_dictionary.dart:50,57`).
- Size: the shipped bundle is **8.4 MB** today (the 58 471-row conjugation table dominates:
  477 verbs × 122 forms). Tripling lemmas roughly triples verbs, so expect ~20–25 MB.
  Acceptable for an offline app, but the number is read from the artifact, not promised.

## Section 2 — App schema and UX

### Bundle read side

- `LocalDictionaryProvider` learns to read `level`, `freq_global`, topics, examples for the
  new lemmas. Read-only, no behavioural change for capture lookup.

### User DB (Drift, schema v3 → v4)

The user DB is already at drift `schemaVersion => 3` (`app/lib/src/data/db/app_database.dart:57`);
this work bumps it to 4, ships `drift_schemas/drift_schema_v4.json` and a `test/migration_test.dart`
case — mandatory here because there is no sync: a bad migration destroys the user's only copy.

- New settings state: the set of enabled levels (empty by default).
- New per-level import cursor: highest `freq_global` already introduced from that level
  (the level-scoped analogue of `seed_imported_rank`, which stays as legacy).
- **`LevelImportService`:** when a level is enabled (or the queue runs dry), it pulls the
  next importable lemmas — `level IN (enabled) AND freq_global > cursor`, skipping lemmas
  already present in the user DB **and lemmas in `DismissedLemmas`** — and creates
  `LearningUnit(status: active)` scheduled by the existing `IntroductionScheduler` (so the
  daily-new-unit limit and the conjugation cascade keep working unchanged). Source kind:
  catalog (the seed importer's `sourceNote` 'Nuevo español en marcha A1–A2' does not apply).
- **`ReviewQueue` fresh tier:** tier-2 ordering switches its key from `frequency_rank` to
  `freq_global`, unranked last (`app/lib/src/data/review_queue.dart:806-836`) — this is what
  makes "most frequent first across all enabled levels" true in the actual session.
- Bypassing the Inbox is a deliberate exception to "nothing enters SRS without a decision":
  the decision is enabling the level. Captured words keep the Inbox flow.

### UX

- **Levels screen:** six level cards with checkboxes and progress ("learned X of Y"),
  toggleable at any time. Progress counts live on this screen only — «Мои слова» keeps its
  documented no-mastery-bars rule (`dictionary_screen.dart:33`). Disabling a level stops new introductions from it; units already
  introduced keep their FSRS state and keep being reviewed.
- **First launch:** replaces «500 самых частых / Все 2920 / Пока ничего» with level
  selection (+ «пока ничего»).
- **Bundle browser:** gains level and topic filters; manual add of any single word remains.
- **Capture:** untouched.

## Section 3 — Migration, testing, work plan

### Copy truthfulness

The app enforces honest copy with `test/copy_truthfulness_test.dart`: every string must say
«в учебниках A1–A2», never «самых частых слов испанского» (because `pizza` sits at ~rank
1500 in the textbook corpus). Real per-word levels and a real global-frequency corpus change
what is truthful: ARB strings and that test are updated together, and the new copy must
state the actual provenance (subtitle-corpus frequency; AI-assigned CEFR levels).

### Migration (user DB v3 → v4)

- Existing `LearningUnit`s keep FSRS state; their level comes from the bundle by lemma id.
- Level import skips lemmas that already have a unit — no duplicates, progress preserved.
- Users who previously imported by frequency band simply see those words already active;
  the per-level cursor starts at 0 and the skip rule handles overlap.
- `DECISIONS.md` entry: positioning shift, Inbox bypass rationale, licence audit note.

### Testing (against the real shipped bundle, per project convention)

- Bundle: level present on every lemma, distribution sanity, no empty importable glosses,
  new-verb paradigms, example integrity, `meta` counts match reality.
- App: v3→v4 migration, `LevelImportService` pacing + dedupe + dismissed-lemma skip +
  multi-level interleaving by `freq_global`, level disable semantics, first-launch flow,
  browser filters, updated copy-truthfulness strings.

### Work plan (orchestrated)

1. **Data generation first** (longest): subagent batches for the four AI files +
   verification passes.
2. In parallel: pipeline changes (`build_sqlite.py` v3, inventory stage, gates).
3. Then: Drift schema v3 + `LevelImportService` + migration.
4. Then: UI (levels screen, first launch, browser filters).
5. Gate: full test suite + `flutter analyze` + rebuilt bundle passes the lemma-id gate.

## Risks

- **Licence:** PCIC/KELLY deliberately unused; levels are self-produced (AI + frequency).
  FrequencyWords licence recorded in `docs/legal/` at download time. Bundle stays single-licence CC BY-SA 4.0.
- **AI level quality:** CEFR assignment is judgement; mitigated by frequency anchors,
  verification votes and an owner spot-check before the bundle is rebuilt.
- **Bundle regeneration:** the id gate protects old ids; the append path is the only new
  write shape and gets its own test.
