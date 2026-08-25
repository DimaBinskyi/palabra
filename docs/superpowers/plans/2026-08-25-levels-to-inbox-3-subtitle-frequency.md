# Subtitle Frequency Everywhere (Plan 3 of 3) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every sort, tiebreak, rank label and distractor lookup keys on `freq_global` (the subtitle-corpus rank covering all 9000 bundle lemmas) instead of `frequency_rank` (the retired textbook rank, NULL for 6080 of them). The last «учебник» mentions leave the copy.

**Architecture:** Mechanical re-keying with honest copy. `frequency_rank` STAYS as a column and entity field where it is pure data plumbing; what changes is which column drives ordering and display. The distractor pool re-keys `aroundRank` on `freq_global`, which also fixes a real review-quality bug: catalog-only targets currently return `const []` from the two nearest-frequency rungs. Owner decision: full switch, including displays and distractors.

**Depends on:** Plans 1–2 on `feature/levels-to-inbox`.

## Conventions

Same as Plans 1–2. Additionally: every copy change must satisfy `copy_truthfulness_test.dart` — frequency claims name «субтитр…» now that the textbook is gone.

---

### Task 1: User-DB sorts and tiebreaks

**Files:**
- Modify: `app/lib/src/data/triage_repository.dart`, `app/lib/src/data/vocabulary_repository.dart`, `app/lib/src/data/review_queue.dart`
- Modify: `app/lib/src/l10n/app_ru.arb` (+gen)
- Test: `app/test/triage_repository_test.dart`, `app/test/review_queue_test.dart` (or `conjugation_mode_test.dart` — wherever the fresh-tier order is asserted; grep first)

- [ ] **Step 1.1: ARB.** Change both sort labels and run `flutter gen-l10n`:
```json
  "inboxSortFrequency": "по частоте в субтитрах",
```
```json
  "dictionarySortFrequency": "по частоте в субтитрах",
```

- [ ] **Step 1.2: `triage_repository.dart`.** The `rank` coalesce in `inboxIds` becomes:
```dart
    final rank = coalesce([
      _db.lemmas.freqGlobal,
      const Constant(_unranked),
    ]);
```
Update the two doc comments that explain the tiebreak (the `_unranked` const's and `inboxIds`'s "self-orders by textbook frequency" sentence) to say subtitle frequency — this is also what un-breaks the level import's intra-batch order: an imported batch shares one `createdAt` and now self-orders by a rank every catalog word actually has.

- [ ] **Step 1.3: `vocabulary_repository.dart`.** In `_sortTerms`, `final rank = coalesce([l.frequencyRank, const Constant(_unranked)]);` → `l.freqGlobal`. In `_entries`, the `rank` local used for `VocabularySort.frequency`... verify: after Plan «study-all-meanings» the orderBy lives ONLY in `_sortTerms` — confirm no other `frequencyRank` ordering remains in this file (grep). Entity field `VocabularyEntry.frequencyRank` stays (plumbing, not ordering).

- [ ] **Step 1.4: `review_queue.dart` conjugation fresh tier.** `ConjugationSlot.frequencyRank` is filled from `row.readTableOrNull(l)?.frequencyRank` and sorted `(a.frequencyRank ?? 1 << 30)`. Rename the slot field to `rank` with doc «Subtitle-corpus rank of the verb's lemma (`freq_global`); null sorts last.», fill from `?.freqGlobal`, and update the sort + its comment («the most frequent verbs first» stays true — the corpus changes). Grep the file for other `frequencyRank` reads first and treat each the same way.

- [ ] **Step 1.5: Tests.** `triage_repository_test.dart`'s `'hand-captured words sort above a seed batch, which self-orders by rank'` — its fixtures set `frequencyRank`; switch them to `freqGlobal` (and rename the test's "seed batch" wording to "imported batch"). Grep `test/` for `frequencyRank` fixtures asserting ORDER (not mere plumbing) — `review_queue_test.dart`/`conjugation_mode_test.dart` fresh-tier order tests switch the same way. Run the touched suites → PASS. Commit: `"Sorts key on the rank every word has"`.

---

### Task 2: Rank displays

**Files:**
- Modify: `app/lib/src/l10n/app_ru.arb` (+gen), `app/lib/src/features/vocabulary/word_card_screen.dart`, `app/lib/src/features/vocabulary/bundle_browse_screen.dart`, `app/lib/src/features/capture/capture_screen.dart`, `app/lib/src/features/inbox/inbox_row.dart`, `app/lib/src/data/triage_repository.dart`

- [ ] **Step 2.1: ARB.**
```json
  "wordCardRank": "№{rank} по частоте в субтитрах",
```
DELETE `captureRankInTextbooks` (+ `@` block) — capture reuses `wordCardRank` (one sentence, one key). Run `flutter gen-l10n`.

- [ ] **Step 2.2:** `word_card_screen.dart` `_meta`: `if (lemma.frequencyRank case final rank?)` → `if (lemma.freqGlobal case final rank?)` (keep `l10n.wordCardRank(rank)`). Same swap in `bundle_browse_screen.dart` `_meta` (`entry.frequencyRank` → the entry's freq-global field — read how `_BundleRow`'s entry is built; if the browser's entry type lacks the field, add it from the bundle row's `freq_global`). In `capture_screen.dart` `_metaLine`: `result.frequencyRank` → `result.freqGlobal` (the enrichment type already carries it — verify in `enrichment_provider.dart`, add plumbing from `local_dictionary_provider.dart` if absent) and `captureRankInTextbooks(rank)` → `wordCardRank(rank)`.

- [ ] **Step 2.3:** Инбокс row chip: `triage_repository.dart`'s `hydrate` fills `InboxEntry.frequencyRank` from `lemma?.frequencyRank` — rename the field to `rank`, fill from `lemma?.freqGlobal`, doc «Subtitle-corpus rank, for the '#N' chip.»; `inbox_row.dart` `if (entry.frequencyRank case final rank?) '#$rank'` → `entry.rank`.

- [ ] **Step 2.4:** Grep `test/` for the changed keys/fields (`captureRankInTextbooks`, `wordCardRank`, `.frequencyRank` on `InboxEntry`) and update. Run `flutter test test/inbox_screen_test.dart test/vocabulary_screens_test.dart test/capture_screen_test.dart test/bundle_browse_screen_test.dart test/triage_repository_test.dart` → PASS. Commit: `"Rank labels state the subtitle corpus"`.

---

### Task 3: Bundle-side orders and the distractor pool

**Files:**
- Modify: `app/lib/src/data/dictionary/bundled_dictionary.dart`, `app/lib/src/domain/review/distractor_pool.dart`, `app/lib/src/domain/review/distractor_selector.dart`, `app/lib/src/data/review_repository.dart` (candidate plumbing), `app/lib/src/domain/review/review_candidate.dart`
- Test: `app/test/distractor_selector_test.dart`, `app/test/review_candidate_test.dart`, `app/test/bundle_browse_screen_test.dart`, `app/test/bundle_levels_test.dart`

- [ ] **Step 3.1: `bundled_dictionary.dart`.**
- `BundleBrowseOrder.frequency('frequency_rank IS NULL, frequency_rank')` → `('freq_global IS NULL, freq_global')`; its doc «Most frequent in the A1–A2 textbooks first» → «Most frequent in the subtitle corpus first — the useful default, and it covers every lemma.»
- `searchGlosses`'s `ORDER BY l.frequency_rank IS NULL, l.frequency_rank` → `freq_global` (add `l.freq_global AS freq_global` to its SELECT list; keep `frequency_rank` in the SELECT only if a caller still reads it — grep callers first).
- `topByFrequency`: `WHERE frequency_rank IS NOT NULL ORDER BY frequency_rank` → `WHERE freq_global IS NOT NULL ORDER BY freq_global`. Grep its callers and confirm none depends on textbook semantics.

- [ ] **Step 3.2: Distractor pool.** In `distractor_pool.dart`:
- The `fromBundle` lemma query adds `freq_global` to its SELECT and orders `freq_global IS NULL, freq_global, id` (the "entries arrive most-frequent first" invariant keeps its meaning).
- `PoolEntry.frequencyRank` → rename `rank`, filled from `freq_global`; `_byRank` keys on it. Update the field docs («Subtitle-corpus rank — the one every bundle lemma carries, which is what makes [aroundRank] answerable for catalog words at all»).
- Read `frequencyBands` (in `distractor_selector.dart` or the pool — grep) and scale each band ×3, with the comment: «Bands are absolute rank windows. They were sized for the 2920-slot textbook space; the subtitle space is ~9000 slots, so the same RELATIVE window is three times the absolute width.»
- `distractor_selector.dart` `_rung`: `target.frequencyRank` → `target.rank` — rename through `DistractorTarget`, and follow the plumbing back: `review_candidate.dart:118` fills it from the lemma — switch to `freqGlobal` and rename the candidate field (`review_repository.dart` fills candidates; update the read).

- [ ] **Step 3.3: Tests.** `distractor_selector_test.dart` fixtures that set textbook ranks switch to the renamed field/`freq_global` semantics; if a test asserts the rung-0/1 window edges numerically, scale its expectations with the bands. `review_candidate_test.dart` field rename. Add ONE new assertion in the selector suite: a catalog-only target (no textbook rank, real `freq_global`) gets non-empty rung-0 candidates — the bug this task fixes; pin it. Run: `flutter test test/distractor_selector_test.dart test/review_candidate_test.dart test/review_queue_test.dart test/exercise_builder_test.dart test/review_session_test.dart test/bundle_browse_screen_test.dart test/bundle_levels_test.dart` → PASS. Commit: `"Distractors and browser order live in the subtitle corpus"`.

---

### Task 4: Copy guard + sweep + full suite

**Files:**
- Modify: `app/test/copy_truthfulness_test.dart`, `app/lib/src/l10n/app_ru.arb` (`@@x-notes`), `docs/DATA_MODEL.md`
- Verify: whole repo

- [ ] **Step 4.1: `copy_truthfulness_test.dart`.**
- Header doc: rewrite claim #2 — one honest frequency source exists now (`freq_global`, subtitle corpus); `frequency_rank` is retired data nothing renders.
- `final qualified = RegExp(r'учебник|субтитр')` → `RegExp(r'субтитр')`, with the comment: «One source left: the subtitle corpus. Letting «учебник» qualify a claim again would allow a future string to cite a textbook the app no longer contains.»
- Add a sweep test to the frequency group:
```dart
    test('nothing user-facing mentions the textbook at all', () {
      for (final entry in arb.entries) {
        expect(
          entry.value.toLowerCase().contains('учебник'),
          isFalse,
          reason:
              '${entry.key}: «${entry.value}» names a textbook the app no '
              'longer imports from or ranks by.',
        );
      }
    });
```
- [ ] **Step 4.2:** `@@x-notes` — final pass: the frequency rule cites only «в субтитрах». `docs/DATA_MODEL.md`: update the `frequency_rank` row's description (retired textbook rank, kept as data, renders nowhere) and the `freq_global` row (drives every sort, label and distractor window) — edit those table rows/sentences only, no restructuring.
- [ ] **Step 4.3:** Sweep: `grep -rn "учебник" app/lib app/test app/integration_test` → expected ZERO hits outside `copy_truthfulness_test.dart`'s own forbidding regex/docs and ARB `@`-metadata that quotes forbidden phrasings in order to forbid them. `grep -rn "frequencyRank\|frequency_rank" app/lib` → expected hits ONLY in: `tables.dart` (column), `bundle_lemma_copier.dart`/`capture_repository.dart` (copy plumbing), entity fields documented as retired data, `drift_schemas/`. Anything ORDERING or DISPLAYING by it is a miss — fix it.
- [ ] **Step 4.4:** `dart format lib test integration_test`, `flutter analyze`, full `flutter test` → 0 failures. Commit: `"Frequency means the subtitle corpus, everywhere"`.

---

## After all three plans

`git log` should read as one arc: the Инбокс owns every decision, the textbook is gone, and frequency means one thing. Owner QA on device: enable A1 → Инбокс fills with a receipt; «Разобрать всё» paces the actual studying; disable A1 → untriaged words leave; browser is «Каталог» sorted by a rank every word has; review distractors work for catalog words. Then the owner decides about merge and push.
