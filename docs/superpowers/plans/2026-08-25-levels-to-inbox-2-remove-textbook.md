# Remove the Textbook (Plan 2 of 3) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The textbook/seed pipeline and every user-visible mention of the textbook disappear from the app. The catalog (levels + browser) is the only bulk source of words.

**Architecture:** Pure removal plus renames. Delete `seed_importer.dart`/`seed_import_runner.dart` and the `importSeed` wiring; delete the Settings "legacy seed" section; retarget the Инбокс/capture empty-state links at the catalog; re-key the Инбокс provenance chips from `SourceKind.lesson` to `SourceKind.catalogLevel` («Из каталога»); rename the browser to «Каталог». Schema untouched: `seed_imported_rank` column, `lesson` enum value and `level_import_cursors` all stay (dead data, no migration — the house precedent). Textbook-RANK sorts and «№N в учебниках» labels survive until Plan 3 — they are still factually true statements about `frequency_rank`.

**Depends on:** Plan 1 (`feature/levels-to-inbox` branch; `LevelImportService.importLevel` exists and is the replacement bulk path for tests).

**Tech Stack:** Flutter, Drift, ARB l10n, tests against the real bundle.

---

## Conventions

Same as Plan 1: injected `Clock`; `deleted_at IS NULL` only in `queries.dart`; comments = constraints/why, never change-narration; commands from `app/`; flutter at `/opt/homebrew/Caskroom/flutter/3.47.0/flutter/bin/flutter`; format+analyze before every commit; commit trailer `Co-Authored-By: Claude Fable 5 <noreply@anthropic.com>`.

## What deliberately SURVIVES (do not "clean up")

- `app_settings.seed_imported_rank` column and its `drift_schemas` snapshots (dropping a column = migration + table rewrite; precedent: `auto_conjugation_on_promote`). Only its SETTER and readers go.
- `SourceKind.lesson` enum value and `source_timeline.dart`'s `Icons.school_outlined` case (rows with `kind='lesson'` may exist on installs that predate this change). Its DISPLAY copy changes from «учебник» to «импорт» (Step 4.2) so no textbook mention can render.
- `lemmas.frequency_rank` column, its sorts and its «№N в учебниках A1–A2» labels (Plan 3 retires them; until then they are true).
- `level_import_cursors` (already unused since Plan 1).
- `bundle_lemma_copier.dart` — now single-caller, kept as-is (folding it into the service is churn with no gain).

---

### Task 1: Delete the seed pipeline and its wiring

**Files:**
- Delete: `app/lib/src/data/seed/seed_importer.dart`, `app/lib/src/data/seed/seed_import_runner.dart`, `app/test/seed_importer_test.dart`, `app/test/seed_import_runner_test.dart`
- Modify: `app/lib/src/app.dart`, `app/lib/src/data/settings_repository.dart`, `app/lib/src/data/backup/archive_service.dart`
- Modify (wire call sites): `app/test/end_to_end_test.dart`, `app/test/navigation_test.dart`, `app/test/restraint_and_data_consistency_test.dart`, `app/test/settings_test.dart`

- [ ] **Step 1.1:** `git rm` the four files listed above.

- [ ] **Step 1.2:** In `app/lib/src/app.dart`: delete the imports of `seed_import_runner.dart` and `seed_importer.dart`; delete the `SeedImportCall` typedef and its doc block; delete the `importSeed` ctor param, field (with doc), `wire` param, and the `importSeed: importSeed ?? SeedImportRunner(...)` default. In `FirstRunGate`'s doc comment, replace the sentence claiming "the seed import sets `onboardingSeen` inside its own transaction" with one stating the truth: the onboarding screen flips it after its own writes commit.

- [ ] **Step 1.3:** In `app/lib/src/data/settings_repository.dart`: delete `setSeedImportedRank` (the column stays; nothing writes it anymore).

- [ ] **Step 1.4:** In `app/lib/src/data/backup/archive_service.dart` (~line 209): the doc comment referencing `SeedImportRunner._isolateBody`'s closure lesson — repoint it at `LevelImportRunner._isolateBody`, which now carries the same lesson.

- [ ] **Step 1.5:** In the four test files, delete the `importSeed:` argument from their `PalabraServices.wire(...)` calls and the now-unused seed imports. Do NOT fix their seed-dependent test bodies yet — that is Tasks 5–6; at this step only the `wire` signature change must compile. Run `flutter analyze lib` — `lib/` must be clean; `test/` failures are expected until Tasks 5–6.

- [ ] **Step 1.6: Commit** — `git add -A && git commit -m "Delete the textbook seed pipeline"` (+ trailer).

---

### Task 2: Settings — the legacy seed section dies

**Files:**
- Modify: `app/lib/src/features/settings/settings_screen.dart`
- Test: `app/test/settings_test.dart`

- [ ] **Step 2.1:** In `settings_screen.dart` delete: the `// --- the textbook seed ---` section with `_importSeed(...)` (~lines 226–269); the `_seedDone`/`_seedTotal` fields; `static const seedStep`; and inside `_data(...)` everything from the `seed_lemmas` read down through the `LinearProgressIndicator` block (the `_group(l10n.settingsSeedLegacy)` heading, progress text, the two `OutlinedButton`s, the `onboardingImporting` progress) — leaving `_data` to open directly with `_group(l10n.settingsGroupData)` and the general rows. Update `_levels`'s doc comment (it references "the legacy textbook seed" it sits above — now it is simply the catalog entry point). Remove now-unused locals (`total`, `imported`, `remaining`, `step`).

- [ ] **Step 2.2:** In `app/test/settings_test.dart`: delete `'the Levels row exists above the legacy seed, and pushes …'`'s legacy-seed half — keep a test that the Levels row exists and pushes `LevelsScreen` (rename to `'the Levels row pushes the levels screen'`); delete `'«добавить ещё 500» imports 501–1000 and moves the mark'` entirely.

- [ ] **Step 2.3:** Run `flutter test test/settings_test.dart` → PASS. Commit: `"Settings: the legacy seed section is gone"`.

---

### Task 3: Инбокс + capture — catalog links, catalog chip

**Files:**
- Modify: `app/lib/src/data/triage_repository.dart`, `app/lib/src/features/inbox/inbox_screen.dart`, `app/lib/src/features/capture/capture_screen.dart`, `app/lib/src/l10n/app_ru.arb` (+gen)
- Test: `app/test/triage_repository_test.dart`, `app/test/inbox_screen_test.dart`, `app/test/soft_delete_test.dart`

- [ ] **Step 3.1: ARB.** Delete keys (values AND `@` blocks): `inboxSeedRemaining`, `inboxFilterFromTextbook`, `captureBundleLink`, `captureStarterTitle`, `bundleFromTextbook`, `onboardingBody`, `onboardingSeed500`, `onboardingSeedAll`, `onboardingImporting`, `settingsSeedProgress`, `settingsSeedAddMore`, `settingsSeedAddAll`, `settingsSeedAllImported`, `settingsSeedLegacy`. Add:

```json
  "inboxFilterFromCatalog": "Из каталога",
  "inboxOpenCatalog": "Открыть каталог",
  "captureCatalogLink": "Каталог: {count} слов →",
  "@captureCatalogLink": {
    "description": "The one link out of an empty capture screen. `count` is the whole catalog from the bundle manifest (meta lemmas), never a remaining-arithmetic — the catalog is browsed, not consumed.",
    "placeholders": {
      "count": {"type": "int"}
    }
  },
```
Update `@@x-notes` (line 3): remove the «в учебниках A1–A2» copy-rule sentence's textbook half, keeping the substance: frequency claims must name their source; the subtitle corpus is the one that exists. Run `flutter gen-l10n`.

- [ ] **Step 3.2: `triage_repository.dart`.** Rename `InboxSource.textbook` → `InboxSource.catalog`; replace `_hasLessonSource()` with:

```dart
  /// «Из каталога»: the level import stamps every unit it creates with a
  /// `catalogLevel` Source, so provenance is a fact about the data rather
  /// than a flag somebody has to remember to set.
  Expression<bool> _hasCatalogSource() => existsQuery(
    _db.selectOnly(_db.sources)
      ..addColumns([_db.sources.id])
      ..where(
        alive(_db.sources) &
            _db.sources.learningUnitId.equalsExp(_db.learningUnits.id) &
            _db.sources.kind.equalsValue(SourceKind.catalogLevel),
      ),
  );
```
Update `_sourcePredicate` (`mine => _hasCatalogSource().not()`, `catalog => _hasCatalogSource()`), `watchCounts` (`fromCatalog = u.id.count(filter: _hasCatalogSource())`), and rename `InboxCounts.fromTextbook` → `fromCatalog` (update its doc and `mine` getter).

- [ ] **Step 3.3: `inbox_screen.dart`.** In `_chips`, the third chip becomes `InboxSource.catalog: l10n.inboxFilterFromCatalog`. In `_empty`: delete the `seed_lemmas`/`_seedImportedRank` arithmetic and the comment above it; the action becomes unconditional:
```dart
    return PalabraEmptyState(
      title: l10n.inboxEmptyTitle,
      body: l10n.inboxEmptyBody,
      // The one link out of an empty triage queue: the catalog, which is
      // where levels and single captures both draw from.
      actionLabel: l10n.inboxOpenCatalog,
      onAction: () => unawaited(PalabraRoutes.bundleBrowse(context)),
    );
```
Delete the `_seedImportedRank` field and its assignment in `_load` (and the now-unneeded `settings.read()` there if nothing else uses it — check before deleting).

- [ ] **Step 3.4: `capture_screen.dart`.** Delete `_bundleRemaining` and its doc; in `_buildEmpty`/`_buildTriaged` replace the link with:
```dart
      actionLabel: l10n.captureCatalogLink(
        int.tryParse(_services?.dictionary.meta['lemmas'] ?? '') ?? 0,
      ),
      onAction: () => unawaited(PalabraRoutes.bundleBrowse(context)),
```
(unconditional — the catalog always exists). Delete `_Recent.seedImportedRank` (field, ctor param, the `_watchRecent` settings read that fed it — check for other uses of that read first).

- [ ] **Step 3.5: Tests.**
- `copy_truthfulness_test.dart`: DELETE the test `'the first-run button carries the qualifier itself'` (its subject, `onboardingSeed500`, no longer exists — the coupling is hard: the test does `arb['onboardingSeed500']` and fails the moment the key leaves the ARB). Keep the `qualified = RegExp(r'учебник|субтитр')` regex as-is — the sort labels still say «в учебнике» until Plan 3.
- `triage_repository_test.dart`: the `seedFixture()`/`captureWord(fromTextbook:)` helpers switch from writing `SourceKind.lesson` to `SourceKind.catalogLevel` (rename the param to `fromCatalog:`); `'Мои and Из учебника are complements'` → `'Мои and Из каталога are complements'`; `InboxSource.textbook` → `.catalog`; `InboxCounts(total: 4, fromTextbook: 3)` → `fromCatalog: 3`.
- `inbox_screen_test.dart`: `'an empty Инбокс offers the bundle…'` — drop the `seed_lemmas == 2920` assertion and the remaining-count expectation; assert `l10n.inboxOpenCatalog` is the action label instead.
- `soft_delete_test.dart:250` uses `InboxSource.mine` — compiles unchanged; verify.
- `capture_repository_test.dart:458`, `review_repository_test.dart:486`, `review_session_test.dart:820/:831` write `SourceKind.lesson` in fixtures — switch to `SourceKind.manual` (the provenance is irrelevant to those tests; manual is the neutral kind).

- [ ] **Step 3.6:** `flutter test test/triage_repository_test.dart test/inbox_screen_test.dart test/soft_delete_test.dart test/capture_screen_test.dart test/capture_repository_test.dart test/review_repository_test.dart test/review_session_test.dart` → PASS. Commit: `"Инбокс and capture point at the catalog, not a textbook"`.

---

### Task 4: The browser becomes «Каталог»; source copy

**Files:**
- Modify: `app/lib/src/l10n/app_ru.arb` (+gen), `app/lib/src/features/vocabulary/bundle_browse_screen.dart` (doc comments only)
- Test: `app/test/bundle_browse_screen_test.dart`, `app/test/vocabulary_screens_test.dart` (grep for old strings)

- [ ] **Step 4.1: ARB values** (keys keep their names — renaming keys is churn across generated code and tests):
```json
  "bundleBrowseTitle": "Каталог",
```
`bundleBrowseAllSeen`: reword to «Все слова каталога уже у вас или отмечены как знакомые.» (read the current value first and preserve its sentence shape). `dictionaryEmptyBody`: replace «…или из словаря учебника.» with «…или из каталога.» Update the `@bundleBrowseSubtitle` description prose if it names the textbook.

- [ ] **Step 4.2:** `wordCardSourceKind` select case `lesson{учебник}` → `lesson{импорт}` — the value renders only for pre-existing rows on old installs, and «импорт» is what that row was. Run `flutter gen-l10n`.

- [ ] **Step 4.3:** In `bundle_browse_screen.dart`, update the four textbook-flavoured DOC comments (:28, :50, :67, :224 per inventory) to say catalog. No behavior change.

- [ ] **Step 4.4:** Grep the whole `test/` tree for the old strings («Словарь учебника», «из словаря учебника», deleted key names) and update finders. Run `flutter test test/bundle_browse_screen_test.dart test/vocabulary_screens_test.dart test/navigation_test.dart` → PASS. Commit: `"The browser is the catalog now"`.

---

### Task 5: `end_to_end_test.dart` re-based on the level import

**Files:**
- Modify: `app/test/end_to_end_test.dart`

- [ ] **Step 5.1:** Read the file. The main flow (`import 500 → promote → review → back up → restore`, ~:113–190, with `_seedSliceLemmas = 500`/`_seedSliceForms = 14168` and archive assertions at :443–469) is rebuilt on the catalog: `await services.levelImport.importLevel('A1')` (add the import; the wire override from Plan 1's harness pattern if the file wires services — read how it constructs them). Derive the magic numbers at runtime instead of constants: `lemmas = result.lemmasCopied`, units = `result.unitsCreated`, and assert the archive manifest counts against THOSE values. The promote step uses the existing bulk promote over `triage.inboxIds()` (the seed's rows used to be inbox rows too — the flow shape survives, only the source of the rows changes). Keep every downstream assertion (review, backup, restore) intact.
- The release-gate test (`'every mechanical guard is still in the suite'`, :628–651) lists guard FILES — `seed_importer_test.dart` was never in the list; verify and leave.

- [ ] **Step 5.2:** `flutter test test/end_to_end_test.dart` → PASS. Commit: `"End-to-end flow draws its words from the catalog"`.

---

### Task 6: `restraint_and_data_consistency_test.dart` re-pointed

**Files:**
- Modify: `app/test/restraint_and_data_consistency_test.dart`

- [ ] **Step 6.1:** Read the file. Changes:
- `'and caps a seeded one at 99+'` (:276–308): build the >99-row Инбокс with `importLevel('A2')` (1937 rows) instead of `importSeed(0,150)`.
- `group('the seed import')` (:315–430) → `group('the level import')`, with all three tests re-pointed at `LevelImportService.importLevel('A1')`:
  - `'never re-adds a word put away with «я это уже знаю»'` — dismiss a known A1 word first (use the `levelLemmas` top-row pattern from `level_import_service_test.dart`), import, assert absent.
  - `'and imports it again once the dismissal is undone'` — undismiss, re-import, assert present.
  - `'skips exactly what the bundle browser hides'` — THE INVARIANT TEST (`dismissedLemmaKeys(db)` ≡ dismissed half of `VocabularyRepository.excludedLemmaKeys()`): keep its assertion body verbatim, only the import call changes. `bundle_lemma_copier.dart:177-188` cites this test by name — it must survive with the same meaning.

- [ ] **Step 6.2:** `flutter test test/restraint_and_data_consistency_test.dart test/navigation_test.dart` → PASS (navigation: delete its `expect(settings.seedImportedRank, 0)` assertion at ~:348–357 — the empty start writes nothing anymore, and the column is dead). Commit: `"Restraint guards watch the level import now"`.

---

### Task 7: Integration tests compile again

**Files:**
- Modify: `app/integration_test/walkthrough_test.dart`, `capture_flow_test.dart`, `triage_flow_test.dart`, `review_flow_test.dart`, `settings_flow_test.dart`, `vocabulary_flow_test.dart`

These are on-device tests, NOT run by `flutter test`, and were ALREADY stale against the levels-only onboarding (their three-choice-gate assertions fail on device today). This task makes them honest and analyzable, not device-verified:

- [ ] **Step 7.1:** In `walkthrough_test.dart`: delete `setSeedImportedRank(0)` (:122) and the three-choice gate assertions (:314–335); rewrite `bootSeeded()` (:173–210) to check the A1 checkbox (`ValueKey('onboarding-level-A1')`) and tap `l10n.onboardingLevelsStart`, waiting for the gate to close. Downstream steps that expected inbox rows still find them — the level import fills the Инбокс now.
- [ ] **Step 7.2:** In the other five files: replace every `services.importSeed(...)` boot helper with `await services.levelImport.importLevel('A1')` (or the walkthrough's UI path where the test drives UI); update deleted-key finders (`onboardingSeed500` etc.) to the levels flow; delete assertions about `seedImportedRank` and the Settings seed section (settings_flow_test :200–260 etc. — replace the section's walk with the Levels row push).
- [ ] **Step 7.3:** `flutter analyze integration_test` → clean (this is the bar for this task; device verification is the owner's separate pass). Full `flutter test` → 0 failures. Commit: `"Integration flows boot from a level, not the seed"`.

---

### Task 8: Sweep + verify

- [ ] **Step 8.1:** `grep -rn "учебник" app/lib app/test` — expected survivors ONLY: `inboxSortFrequency`/`dictionarySortFrequency` values, `wordCardRank`/`captureRankInTextbooks` values (+ their `@` descriptions), `copy_truthfulness_test.dart`'s qualifier regex/docs, and ARB `@`-metadata that quotes forbidden phrasings in order to forbid them. All are Plan 3's to retire. Anything else found → remove it now.
- [ ] **Step 8.2:** `grep -rn "importSeed\|SeedImport\|seedImportedRank\|InboxSource.textbook\|fromTextbook\|_hasLessonSource" app/lib app/test app/integration_test` — expected: zero hits in `lib/`; `seed_imported_rank` may appear only in `drift_schemas/` and `migration_test.dart` fixtures (schema truth, stays).
- [ ] **Step 8.3:** `dart format lib test integration_test`, `flutter analyze`, full `flutter test` → clean/0 failures. Commit any fixups: `"Sweep: the textbook is gone"`.
