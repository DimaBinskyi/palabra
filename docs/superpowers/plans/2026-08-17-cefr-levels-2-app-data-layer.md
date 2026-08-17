# CEFR Word Levels — Subsystem 2: App Data Layer — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to execute this plan task-by-task. Work strictly top to bottom. Every task is a checkbox (`- [ ]`) — tick it only after its final commit step has run. Per step: write the failing test → run it (expect the stated failure) → implement → run again (expect pass) → commit. No task may be reordered: later tasks compile against earlier ones.

**Spec:** `docs/superpowers/specs/2026-08-17-cefr-word-levels-design.md`
**Scope:** ONLY the Flutter app data layer — bundle v3 readers, drift schema v3→v4, `LevelImportService`, `ReviewQueue`/`IntroductionScheduler` re-key, `PalabraServices` wiring. NO UI screens (subsystem 3), NO pipeline work (subsystem 1).

## Goal

Words from user-enabled CEFR levels flow **directly into the FSRS introduction queue** (no Inbox), paced by `dailyNewUnitLimit`, ordered by `freq_global` across all enabled levels; existing user data migrates losslessly to user-DB schema v4 with levels backfilled from the bundle.

## Architecture

- **Hard dependency / atomic commit rule.** Subsystem 1's bundle v3 artifact (`app/assets/dictionary/dictionary.sqlite`, meta `schema_version=3`) must be swapped in **in the same commit** that bumps `BundledDictionary.supportedSchemaVersion` to 3 (currently 2, `bundled_dictionary.dart:57`). The test suite runs against the real shipped bundle; a mismatch fails every test. Task 1 does this. If the artifact is not on the branch, **STOP at Task 1 step 1**.
- **Bundle v3 (pinned, produced by subsystem 1):** `lemma.level TEXT NOT NULL` ∈ {A1..C2}; `lemma.freq_global INTEGER` nullable (rank 1 = most frequent, computed for all lemmas); tables `topic(id, label_ru)`, `lemma_topic(lemma_id, topic_id)`; meta `schema_version=3`, `bundle_version=3`, per-level counts `count_level_a1`..`count_level_c2`. Original 2 920 lemmas keep ids, `in_seed=1`, and `frequency_rank` 1..2920 untouched.
- **User DB v4 (drift `schemaVersion => 4`,** `app_database.dart:57`**):** `Lemmas` += nullable `level` TEXT + `freqGlobal` INTEGER (copied from bundle on every import/capture path, backfilled by migration for existing rows by the `language|text|part_of_speech` key); `AppSettings` += `enabledLevels` TEXT CSV default `''`; new table `LevelImportCursors(level TEXT PK, importedFreqGlobal INTEGER NOT NULL DEFAULT 0)`. Ships `drift_schemas/drift_schema_v4.json` **and back-fills the missing `drift_schema_v3.json`** (only v1/v2 exist today — dump v3 BEFORE touching `tables.dart`, exactly the trap `docs/superpowers/plans/2026-08-13-plan-corrections.md` A2 warns about).
- **Cursor semantics:** `importedFreqGlobal` is a high-water mark over rows **considered**, not imported — the level-scoped analogue of `seedImportedRank` ("asked for", not "counted"). Skipped rows (already present / dismissed / no usable gloss) advance it; rows beyond the batch size do not.
- **`LevelImportService`** (new, `app/lib/src/data/seed/level_import_service.dart`): one transaction; pulls next lemmas where `level IN enabled AND freq_global > cursor(level)` ordered `freq_global ASC` (NULLs can never satisfy the cursor comparison ⇒ unranked lemmas are not importable via the feed, which is the pinned "NULLS LAST" made structural); skips existing lemma keys and `DismissedLemmas`; copies reference rows via a **shared copier extracted from `SeedImporter`** (`seed_importer.dart:127-287`); creates `LearningUnit(status: active, fsrsState: fresh, dueAt: slot)` with slots from the existing `IntroductionScheduler.reserve()` (same in-transaction pattern as `PromotionService.promoteIn`, `promotion_service.dart:169-175`) so `dailyNewUnitLimit` and the lazy conjugation path work unchanged. **No Inbox involvement.**
- **Trigger points.** Today's seed top-up is UI-invoked from Settings (`settings_screen.dart:234-257` calls `services.importSeed`) — there is no automatic queue-time pattern to mirror. So: (a) level toggled in Settings → UI (subsystem 3) calls `levelImport.topUpIfNeeded()`; (b) queue-ran-dry → `PalabraServices.boot()` fires the same `topUpIfNeeded()` once per launch, fire-and-forget, mirroring the `BackupExclusion` pattern already in `boot()` (`app.dart:149-155`). Deliberately NOT in `wire()` — widget tests drive `wire()` against memory DBs and must not get surprise imports. `topUpIfNeeded` is a no-op unless `queuedCount() < dailyNewUnitLimit × 2` (low water); it refills to `dailyNewUnitLimit × 3` days — small enough (~30 units ≈ 1k companions) to run on the calling isolate without the jank that forced `SeedImportRunner`'s isolate for 16k companions.
- **Source kind:** the existing `SourceKind` enum (`tables.dart:40`) has no catalog kind (`lesson` is the textbook seed, note `'Nuevo español en marcha A1–A2'`). `textEnum` stores the **name** as plain TEXT with no CHECK constraint (verified in v1 DDL, `migration_test.dart:846`), so adding `catalogLevel` is migration-safe. Each level unit's Source: `kind: catalogLevel`, `note: '<level code>'` (e.g. `'A1'`). One exhaustive switch needs a new arm (`source_timeline.dart:168`); the l10n `wordCardSourceKind` select has an `other{встреча}` fallback (`app_ru.arb:541`) — proper copy is subsystem 3's.
- **Re-keying:** `orderTiers` tier-2 fresh key `frequencyRank` → `freqGlobal` on `QueueEntry` (rename; `review_queue.dart:806-836` + the three entry-building queries); `IntroductionScheduler._queueOrder` rank coalesce → `lemmas.freqGlobal` (`introduction_scheduler.dart:210`). `ConjugationSlot.frequencyRank`, `VocabularyRepository` sorting, `findLemma`/`searchLemmas` ordering, and `BundleBrowseOrder.frequency` are **deliberately unchanged** (outside the pinned contract).
- **Disabling a level** stops future imports only (the query filters on `enabledLevels` per call); existing units and cursors untouched. `VocabularyRepository.excludedLemmaKeys` unchanged.
- **`queries.dart`: no additions needed.** The service composes existing helpers (`lemmaKeyOf`, dedupe via UNIQUE key set, `freshQueued` via `queuedCount()`); nothing new is a reusable predicate.
- **One definition of the level codes:** new `lib/src/domain/level/cefr_level.dart` const list, consumed by the dictionary, settings and tests.

## Tech Stack

Flutter/Dart, drift 2.34 (`drift_dev` ^2.34.5 + `build_runner` ^2.16.0 codegen), `sqlite3` ^3.5.1, `uuid`, `flutter_test`. All commands run from `app/` unless stated. Schema snapshot command (verified against `docs/superpowers/plans/2026-08-13-plan-corrections.md:27`):
`dart run drift_dev schema dump lib/src/data/db/app_database.dart drift_schemas/`
Codegen: `dart run build_runner build --delete-conflicting-outputs`.

---

- [ ] ## Task 1: Ship bundle v3 and bump the dictionary gates (atomic)

**Files:**
- `app/assets/dictionary/dictionary.sqlite` (artifact from subsystem 1)
- `app/lib/src/data/dictionary/bundled_dictionary.dart`
- measured-constant test files (see step 5)

**Steps:**

1. Verify the artifact is the v3 bundle. If any check fails, STOP — subsystem 1 has not landed:
   ```bash
   sqlite3 app/assets/dictionary/dictionary.sqlite "SELECT value FROM meta WHERE key='schema_version'"   # expected: 3
   sqlite3 app/assets/dictionary/dictionary.sqlite "SELECT COUNT(*) FROM lemma WHERE level IS NULL"      # expected: 0
   sqlite3 app/assets/dictionary/dictionary.sqlite "SELECT COUNT(*) FROM lemma WHERE in_seed = 1"        # expected: 2920
   sqlite3 app/assets/dictionary/dictionary.sqlite "SELECT name FROM sqlite_master WHERE name IN ('topic','lemma_topic')"  # expected: both rows
   ```
2. Run `cd app && flutter test test/seed_importer_test.dart` — expected: **FAIL** with `StateError: dictionary.sqlite is schema v3, this build needs v2` (proves the gate works and the artifact is really v3).
3. In `bundled_dictionary.dart` change line 57 `static const supportedSchemaVersion = 2;` → `= 3;` and line 50 `static const bundleVersion = 3;` → `= 4;`, appending to the `bundleVersion` doc comment:
   ```dart
   ///
   /// **4: the CEFR catalog bundle.** ~3× the lemmas, `level`/`freq_global`
   /// columns, topic tables. The shape moved too, so [supportedSchemaVersion]
   /// bumps alongside — this counter still matters because it replaces the
   /// on-disk copy proactively instead of through the open-fail-retry path.
   ```
   Update the class doc comment's counts sentence to read counts from the artifact (e.g. «N es->ru lemmas — read the real numbers from `meta`»).
4. Run `cd app && flutter test` — expected: **mostly PASS**, with failures ONLY in tests that pin measured bundle numbers (`seed_importer_test.dart` `kFirstSliceLemmas`/`kFirstSliceSenses`/`kFirstSliceExamples`/`kFirstSliceVerbs`/`kFirstSliceForms` and the whole-bundle group's `2798/5150/512/58471`; possibly `examples_bundle_test.dart`, `local_dictionary_provider_test.dart`, `migration_test.dart:54`'s 123-form count if the paradigm shape changed). These constants are documented as *measurements of the artifact* (`seed_importer_test.dart:21-23`).
5. For each failing constant: take the actual number from the test output, sanity-check it against the artifact with a direct `sqlite3` query (e.g. `SELECT COUNT(*) FROM lemma JOIN sense ... WHERE in_seed=1 AND frequency_rank<=500`), and update the constant AND its explanatory comment (e.g. if 496 became 500, the comment must now say the four once-empty glosses were filled by `ai_fill.tsv`). Never change a *rule* assertion to make a number fit — only measured constants move.
6. Run `cd app && flutter test` — expected: **PASS** (full suite).
7. Commit (artifact + gates + constants together — this is the atomic commit):
   ```bash
   git add app/assets/dictionary/dictionary.sqlite app/lib/src/data/dictionary/bundled_dictionary.dart app/test
   git commit -m "Ship bundle v3 and bump the dictionary gates to read it"
   ```

---

- [ ] ## Task 2: Bundle v3 readers — levels, topics, filters

**Files:**
- `app/lib/src/domain/level/cefr_level.dart` (new)
- `app/lib/src/data/dictionary/bundled_dictionary.dart`
- `app/test/bundle_levels_test.dart` (new)

**Steps:**

1. Create `app/lib/src/domain/level/cefr_level.dart`:
   ```dart
   /// The six CEFR level codes, in curriculum order.
   ///
   /// The ONE definition: `Lemmas.level`, `AppSettings.enabledLevels`, the
   /// bundle's `meta` count keys and the levels screen all speak in these
   /// codes, and a second list is how a typo becomes an invisible level.
   const cefrLevels = <String>['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];
   ```
2. Write the failing test `app/test/bundle_levels_test.dart`:
   ```dart
   import 'package:flutter_test/flutter_test.dart';
   import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
   import 'package:palabra/src/domain/level/cefr_level.dart';

   /// The v3 level/topic read surface, measured against the REAL shipped
   /// bundle — same convention as `seed_importer_test.dart`: a rebuilt bundle
   /// that breaks these facts is supposed to fail here.
   void main() {
     late BundledDictionary dictionary;

     setUpAll(() {
       dictionary = BundledDictionary.fromFile(
         'assets/dictionary/dictionary.sqlite',
       );
     });
     tearDownAll(() => dictionary.dispose());

     test('every lemma carries a known CEFR level', () {
       final distinct = dictionary.db.select('SELECT DISTINCT level FROM lemma');
       final seen = {for (final row in distinct) row['level']};
       expect(seen, isNot(contains(null)));
       expect(seen, everyElement(isIn(cefrLevels)));
     });

     test('meta level counts match the table', () {
       final counts = dictionary.levelCounts;
       expect(counts.keys, containsAll(cefrLevels));
       for (final level in cefrLevels) {
         final n = dictionary.db
             .select('SELECT COUNT(*) AS n FROM lemma WHERE level = ?', [level])
             .first['n'] as int;
         expect(counts[level], n, reason: 'meta count for $level');
       }
     });

     test('levelLemmas pages by freq_global per level cursor', () {
       final first = dictionary.levelLemmas(cursorByLevel: {'A1': 0}, limit: 10);
       expect(first, hasLength(10));
       final freqs = [for (final row in first) row['freq_global'] as int];
       for (var i = 1; i < freqs.length; i++) {
         expect(freqs[i], greaterThan(freqs[i - 1]));
       }

       final next = dictionary.levelLemmas(
         cursorByLevel: {'A1': freqs.last},
         limit: 10,
       );
       expect(
         [for (final row in next) row['freq_global'] as int],
         everyElement(greaterThan(freqs.last)),
       );
       final firstIds = {for (final row in first) row['id']};
       expect(
         firstIds.intersection({for (final row in next) row['id']}),
         isEmpty,
       );
     });

     test('levelLemmas interleaves enabled levels by global frequency', () {
       final rows = dictionary.levelLemmas(
         cursorByLevel: {'A1': 0, 'B1': 0},
         limit: 40,
       );
       final expected = dictionary.db.select(
         "SELECT id FROM lemma WHERE level IN ('A1', 'B1') "
         'AND freq_global > 0 ORDER BY freq_global, id LIMIT 40',
       );
       expect(
         [for (final row in rows) row['id']],
         [for (final row in expected) row['id']],
       );
     });

     test('sliceForLemmas drops only the lemmas nothing can ask about', () {
       final lemmas = dictionary
           .levelLemmas(cursorByLevel: {'A1': 0}, limit: 20)
           .toList();
       final slice = dictionary.sliceForLemmas(lemmas);
       expect(slice.lemmas, isNotEmpty);
       for (final lemma in slice.lemmas) {
         expect(
           slice.firstUsableSense(lemma['id'] as String),
           isNotNull,
           reason: '${lemma['text']} has no usable sense yet was kept',
         );
       }
       // Every kept lemma keeps ALL its senses, unusable ones included.
       for (final lemma in slice.lemmas) {
         final own = dictionary.db.select(
           'SELECT COUNT(*) AS n FROM sense WHERE lemma_id = ?',
           [lemma['id']],
         ).first['n'] as int;
         expect(slice.sensesByLemma[lemma['id']], hasLength(own));
       }
     });

     test('topics exist and every tag joins a real lemma', () {
       final topics = dictionary.topics();
       expect(topics, isNotEmpty);
       final orphans = dictionary.db
           .select(
             'SELECT COUNT(*) AS n FROM lemma_topic lt '
             'LEFT JOIN lemma l ON l.id = lt.lemma_id WHERE l.id IS NULL',
           )
           .first['n'] as int;
       expect(orphans, 0);
     });

     test('browse filters by level and by topic', () {
       final page = dictionary.browse(limit: 20, level: 'A1');
       expect(page, isNotEmpty);
       expect({for (final row in page) row['level']}, {'A1'});

       final topicId = dictionary.topics().first['id'] as int;
       final byTopic = dictionary.browse(limit: 20, topicId: topicId);
       expect(byTopic, isNotEmpty);
       for (final row in byTopic) {
         expect(
           dictionary.db.select(
             'SELECT 1 FROM lemma_topic WHERE lemma_id = ? AND topic_id = ?',
             [row['id'], topicId],
           ),
           isNotEmpty,
         );
       }
     });
   }
   ```
3. Run `cd app && flutter test test/bundle_levels_test.dart` — expected: **FAIL** (compile errors: `levelCounts`, `levelLemmas`, `sliceForLemmas`, `topics` undefined; `browse` has no `level` parameter).
4. Implement in `bundled_dictionary.dart`. Add `import '../../domain/level/cefr_level.dart';`. Replace `browse` (currently `:368-375`) and add the new members after `seedSlice`:
   ```dart
   /// A page of headwords for the bundle browser.
   ///
   /// The caller over-fetches and filters out already-captured lemmas in
   /// memory: the bundle and the user database are two separate SQLite handles
   /// with no ATTACH between them, so the exclusion cannot be a join. See
   /// `VocabularyRepository.excludedLemmaKeys`. [level] and [topicId] are the
   /// v3 catalog filters; null means "no filter", which is bundle-v2
   /// behaviour exactly.
   ResultSet browse({
     int offset = 0,
     int limit = 50,
     BundleBrowseOrder orderBy = BundleBrowseOrder.frequency,
     String? level,
     int? topicId,
   }) {
     final where = <String>[];
     final args = <Object>[];
     if (level != null) {
       where.add('level = ?');
       args.add(level);
     }
     if (topicId != null) {
       where.add('id IN (SELECT lemma_id FROM lemma_topic WHERE topic_id = ?)');
       args.add(topicId);
     }
     final clause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} ';
     return db.select(
       'SELECT * FROM lemma ${clause}ORDER BY ${orderBy._sql} LIMIT ? OFFSET ?',
       [...args, limit, offset],
     );
   }

   /// Topic filter rows for the browser: `id`, `label_ru`.
   ResultSet topics() => db.select('SELECT * FROM topic ORDER BY label_ru');

   /// Lemmas per CEFR level, read from the manifest rather than counted, so
   /// the levels screen shows the number the pipeline actually recorded.
   Map<String, int> get levelCounts => {
     for (final level in cefrLevels)
       if (meta['count_level_${level.toLowerCase()}'] != null)
         level: int.parse(meta['count_level_${level.toLowerCase()}']!),
   };

   /// The next headwords the level import should consider, most frequent
   /// first across every level in [cursorByLevel].
   ///
   /// One query: `(level = ? AND freq_global > ?)` OR-ed per level, ordered
   /// by `freq_global` ascending — which is exactly what makes «most frequent
   /// first across all enabled levels» true. A NULL `freq_global` can never
   /// satisfy its cursor comparison, so unranked lemmas are not importable
   /// through the level feed at all (they stay browsable); with the v3
   /// pipeline computing a rank for every lemma this is a guard, not policy.
   /// `id` breaks would-be ties so paging can never skip or repeat a row.
   ResultSet levelLemmas({
     required Map<String, int> cursorByLevel,
     required int limit,
   }) {
     if (cursorByLevel.isEmpty || limit <= 0) {
       return db.select('SELECT * FROM lemma WHERE 0');
     }
     final clauses = <String>[];
     final args = <Object>[];
     for (final entry in cursorByLevel.entries) {
       clauses.add('(level = ? AND freq_global > ?)');
       args
         ..add(entry.key)
         ..add(entry.value);
     }
     return db.select(
       'SELECT * FROM lemma WHERE ${clauses.join(' OR ')} '
       'ORDER BY freq_global, id LIMIT ?',
       [...args, limit],
     );
   }

   /// Reference rows for exactly [lemmas], shaped like [seedSlice].
   ///
   /// The level import picks its own lemma page first (see [levelLemmas]) and
   /// then needs the same bulk reads the seed import gets; returning a
   /// [SeedSlice] keeps `firstUsableSense` — the rule for WHICH sense becomes
   /// the learning unit — defined once. A lemma whose every gloss is unusable
   /// is dropped from `lemmas` exactly as [seedSlice] drops it; it has
   /// already advanced the caller's cursor, which is correct — it is
   /// unimportable forever, not postponed.
   SeedSlice sliceForLemmas(List<Row> lemmas) {
     if (lemmas.isEmpty) {
       return const SeedSlice(
         lemmas: [],
         sensesByLemma: {},
         conjugationsByLemma: {},
       );
     }
     final ids = [for (final lemma in lemmas) lemma['id'] as String];
     final marks = List.filled(ids.length, '?').join(', ');

     final senses = <String, List<Row>>{};
     for (final row in db.select(
       'SELECT * FROM sense WHERE lemma_id IN ($marks) '
       'ORDER BY lemma_id, order_index',
       ids,
     )) {
       (senses[row['lemma_id'] as String] ??= []).add(row);
     }

     final conjugations = <String, List<Row>>{};
     for (final row in db.select(
       'SELECT * FROM conjugation WHERE lemma_id IN ($marks) '
       "ORDER BY lemma_id, mood, tense, CASE number WHEN 'sg' THEN 0 ELSE 1 "
       'END, person',
       ids,
     )) {
       (conjugations[row['lemma_id'] as String] ??= []).add(row);
     }

     final importable = [
       for (final lemma in lemmas)
         if ((senses[lemma['id'] as String] ?? const <Row>[]).any(
           (s) => !GlossText.isEmpty(s['gloss'] as String),
         ))
           lemma,
     ];

     return SeedSlice(
       lemmas: importable,
       sensesByLemma: senses,
       conjugationsByLemma: conjugations,
     );
   }
   ```
   Also add `import 'package:sqlite3/sqlite3.dart';` already present — `Row` is in scope.
5. Run `cd app && flutter test test/bundle_levels_test.dart` — expected: **PASS**.
6. Run `cd app && flutter analyze` — expected: no issues.
7. Commit:
   ```bash
   git add app/lib/src/domain/level/cefr_level.dart app/lib/src/data/dictionary/bundled_dictionary.dart app/test/bundle_levels_test.dart
   git commit -m "Read levels, topics and level filters from the v3 bundle"
   ```

---

- [ ] ## Task 3: Dump the missing drift v3 schema snapshot (BEFORE any table edit)

**Files:**
- `app/drift_schemas/drift_schema_v3.json` (new)

**Steps:**

1. Confirm the gap: `ls app/drift_schemas/` — expected: only `drift_schema_v1.json`, `drift_schema_v2.json`. (The v3 release never dumped its snapshot; once `tables.dart` is edited to v4 the v3 shape is unrecoverable from source — this is the exact trap plan-corrections A2 documents.)
2. Run:
   ```bash
   cd app && dart run drift_dev schema dump lib/src/data/db/app_database.dart drift_schemas/
   ```
   — expected: writes `drift_schemas/drift_schema_v3.json` (source still declares `schemaVersion => 3`).
3. Verify: `ls app/drift_schemas/` shows v1, v2, v3.
4. Commit:
   ```bash
   git add app/drift_schemas/drift_schema_v3.json
   git commit -m "Dump the missing drift v3 schema snapshot before v4 lands"
   ```

---

- [ ] ## Task 4: User DB v4 — columns, cursor table, migration, backfill, snapshot

**Files:**
- `app/test/migration_test.dart`
- `app/lib/src/data/db/tables.dart`
- `app/lib/src/data/db/app_database.dart`
- `app/lib/src/data/db/app_database.g.dart` (generated)
- `app/drift_schemas/drift_schema_v4.json` (generated)

**Steps:**

1. Write the failing tests. In `app/test/migration_test.dart`, add a new top-level group after the `'v1 -> latest'` group, plus the fixture helpers and consts at file bottom (next to `_v1Ddl`):
   ```dart
   group('v3 -> v4', () {
     test('preserves every row and adds the level columns', () async {
       final file = _createV3Database(tempDir, 'v3.sqlite');
       _seedV3(file);

       final db = await _migrate(file);
       addTearDown(db.close);

       // Every row survives.
       expect(await _count(db, 'lemmas'), 2);
       expect(await _count(db, 'senses'), 2);
       expect(await _count(db, 'learning_units'), 1);
       expect(await _count(db, 'review_logs'), 1);
       expect(await _count(db, 'dismissed_lemmas'), 1);

       // FSRS state is untouched byte for byte — this migration must not be
       // the thing that costs a user their history.
       final unit = await db
           .customSelect("SELECT * FROM learning_units WHERE id = 'unit-casa'")
           .getSingle();
       expect(unit.read<double>('fsrs_stability'), 2.5);
       expect(unit.read<int>('reps'), 3);
       expect(unit.read<String>('fsrs_state'), 'review');
       expect(unit.read<int>('due_at'), 1755000000000);

       // The backfill matched `casa` in the bundle by the dedupe key...
       final casa = await db
           .customSelect(
             "SELECT level, freq_global FROM lemmas WHERE text = 'casa'",
           )
           .getSingle();
       expect(
         const ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'],
         contains(casa.read<String>('level')),
       );
       expect(casa.read<int>('freq_global'), greaterThan(0));

       // ...and left the word the bundle has never heard of alone.
       final propio = await db
           .customSelect(
             "SELECT level, freq_global FROM lemmas WHERE text = 'zzzpropio'",
           )
           .getSingle();
       expect(propio.read<String?>('level'), isNull);
       expect(propio.read<int?>('freq_global'), isNull);

       // New defaults: no levels enabled, no cursors yet.
       final settings = await db
           .customSelect('SELECT enabled_levels FROM app_settings')
           .getSingle();
       expect(settings.read<String>('enabled_levels'), '');
       expect(await _count(db, 'level_import_cursors'), 0);
     });

     test('a migrated v3 database matches one created from scratch', () async {
       final file = _createV3Database(tempDir, 'v3-schema.sqlite');
       _seedV3(file);

       final migrated = await _migrate(file);
       addTearDown(migrated.close);
       final created = AppDatabase.memory();
       addTearDown(created.close);
       await created.customSelect('SELECT 1').get();

       expect(await _tableColumns(migrated), await _tableColumns(created));
       expect(await _indexes(migrated), await _indexes(created));
     });
   });
   ```
   Fixture helpers (bottom of file):
   ```dart
   /// Creates an empty database with the exact schema v3 shipped with: the v1
   /// DDL, then the literal v2 and v3 ALTERs, then the eight v2 indexes —
   /// frozen history, same philosophy as [_v1Ddl].
   File _createV3Database(Directory dir, String name) {
     final file = File('${dir.path}/$name');
     final raw = sql.sqlite3.open(file.path);
     for (final statement in [..._v1Ddl, ..._v2Alters, ..._v3Alters, ..._v2IndexDdl]) {
       raw.execute(statement);
     }
     raw.execute('PRAGMA user_version = 3');
     raw.close();
     return file;
   }

   /// Writes v3-shaped rows covering what the v4 migration must not damage:
   /// a studied unit with live FSRS state, a lemma the bundle knows (`casa`)
   /// and one it cannot know, settings past onboarding, and a dismissal.
   void _seedV3(File file) {
     final raw = sql.sqlite3.open(file.path);
     raw.execute(
       'INSERT INTO lemmas (id, created_at, updated_at, text, word_folded, '
       "language, part_of_speech, frequency_rank, data_source) VALUES "
       "('lemma-casa', 1, 1, 'casa', 'casa', 'es', 'noun', 27, 'openData')",
     );
     raw.execute(
       'INSERT INTO lemmas (id, created_at, updated_at, text, word_folded, '
       "language, part_of_speech, data_source) VALUES "
       "('lemma-propio', 1, 1, 'zzzpropio', 'zzzpropio', 'es', 'noun', 'user')",
     );
     raw.execute(
       'INSERT INTO senses (id, created_at, updated_at, lemma_id, gloss, '
       "gloss_folded, order_index, data_source) VALUES "
       "('sense-casa', 1, 1, 'lemma-casa', 'дом', 'дом', 0, 'openData')",
     );
     raw.execute(
       'INSERT INTO senses (id, created_at, updated_at, lemma_id, gloss, '
       "gloss_folded, order_index, data_source) VALUES "
       "('sense-propio', 1, 1, 'lemma-propio', 'своё', 'свое', 0, 'user')",
     );
     raw.execute(
       'INSERT INTO learning_units (id, created_at, updated_at, kind, '
       'sense_id, status, fsrs_stability, fsrs_difficulty, fsrs_state, reps, '
       "lapses, last_reviewed_at, due_at) VALUES ('unit-casa', 1, 1, 'sense', "
       "'sense-casa', 'active', 2.5, 5.0, 'review', 3, 1, 2, 1755000000000)",
     );
     raw.execute(
       'INSERT INTO review_logs (id, created_at, updated_at, '
       'learning_unit_id, reviewed_at, grade, new_stability, exercise_type, '
       "is_correct) VALUES ('log-casa', 1, 1, 'unit-casa', 2, 'good', 2.5, "
       "'mcRecognition', 1)",
     );
     raw.execute(
       'INSERT INTO app_settings (id, created_at, updated_at, '
       "onboarding_seen, seed_imported_rank) VALUES ('app-settings', 1, 1, 1, 500)",
     );
     raw.execute(
       'INSERT INTO dismissed_lemmas (lemma_key, dismissed_at) '
       "VALUES ('es|coche|noun', 1)",
     );
     raw.close();
   }

   /// Schema v2's ALTERs, verbatim from what shipped. Frozen history —
   /// duplicated here deliberately, like [_v1Ddl]: the fixture must describe
   /// v3 forever, not whatever the live code says.
   const _v2Alters = <String>[
     "ALTER TABLE lemmas ADD COLUMN word_folded TEXT NOT NULL DEFAULT ''",
     "ALTER TABLE senses ADD COLUMN gloss_folded TEXT NOT NULL DEFAULT ''",
     'ALTER TABLE senses ADD COLUMN original_gloss TEXT NULL',
     'ALTER TABLE example_sentences ADD COLUMN blank_start INTEGER NULL',
     'ALTER TABLE example_sentences ADD COLUMN blank_end INTEGER NULL',
     'ALTER TABLE example_sentences ADD COLUMN attribution TEXT NULL',
     'ALTER TABLE example_sentences ADD COLUMN order_index INTEGER NOT NULL '
         'DEFAULT 0',
     'ALTER TABLE learning_units ADD COLUMN fsrs_step INTEGER NULL',
     'ALTER TABLE learning_units ADD COLUMN leech_flagged_at_lapses INTEGER NULL',
     'ALTER TABLE app_settings RENAME COLUMN seed_imported TO onboarding_seen',
     'ALTER TABLE app_settings ADD COLUMN seed_imported_rank INTEGER NOT NULL '
         'DEFAULT 0',
     'ALTER TABLE app_settings ADD COLUMN daily_new_unit_limit INTEGER NOT NULL '
         'DEFAULT 10',
     'ALTER TABLE app_settings ADD COLUMN daily_review_limit INTEGER NOT NULL '
         'DEFAULT 40',
     'ALTER TABLE app_settings ADD COLUMN day_cutoff_hour INTEGER NOT NULL '
         'DEFAULT 4',
     'ALTER TABLE app_settings ADD COLUMN leech_threshold INTEGER NOT NULL '
         'DEFAULT 6',
     'ALTER TABLE app_settings ADD COLUMN desired_retention REAL NOT NULL '
         'DEFAULT 0.9',
     'ALTER TABLE app_settings ADD COLUMN auto_conjugation_on_promote INTEGER '
         'NOT NULL DEFAULT 1 CHECK ("auto_conjugation_on_promote" IN (0, 1))',
     'ALTER TABLE app_settings ADD COLUMN last_export_at INTEGER NULL',
     'CREATE TABLE IF NOT EXISTS "dismissed_lemmas" ('
         '"lemma_key" TEXT NOT NULL, "dismissed_at" INTEGER NOT NULL, '
         'PRIMARY KEY ("lemma_key"))',
   ];

   const _v3Alters = <String>[
     "ALTER TABLE app_settings ADD COLUMN conjugation_tenses TEXT NOT NULL "
         "DEFAULT ''",
     'ALTER TABLE app_settings ADD COLUMN conjugation_irregular_only INTEGER '
         'NOT NULL DEFAULT 0 CHECK ("conjugation_irregular_only" IN (0, 1))',
   ];

   /// The eight v2 indexes, verbatim from the `@TableIndex.sql` annotations.
   const _v2IndexDdl = <String>[
     'CREATE INDEX idx_lemmas_folded ON lemmas (word_folded)',
     'CREATE INDEX idx_senses_folded ON senses (gloss_folded)',
     'CREATE UNIQUE INDEX idx_units_sense ON learning_units (sense_id) '
         'WHERE sense_id IS NOT NULL',
     'CREATE UNIQUE INDEX idx_units_phrase ON learning_units (phrase_id) '
         'WHERE phrase_id IS NOT NULL',
     'CREATE UNIQUE INDEX idx_units_conjugation_form ON learning_units '
         '(conjugation_form_id) WHERE conjugation_form_id IS NOT NULL',
     'CREATE INDEX idx_units_status_due ON learning_units (status, due_at) '
         'WHERE deleted_at IS NULL',
     'CREATE INDEX idx_units_fresh ON learning_units (status, fsrs_state, due_at) '
         'WHERE deleted_at IS NULL',
     'CREATE INDEX idx_sources_unit ON sources (learning_unit_id)',
   ];
   ```
2. Run `cd app && flutter test test/migration_test.dart` — expected: **FAIL**: the v3→v4 tests fail (`_migrate` asserts `user_version == db.schemaVersion` — a v3 file opened by a v3 app stays 3, so the group's first failure is either that assert being trivially green while `no such column: level` kills the level assertions — the stated failure is `SqliteException ... no such column: level`).
3. Implement `tables.dart`:
   - In `Lemmas`, after `frequencyRank` (line 91):
     ```dart
     /// CEFR level (`A1`..`C2`) copied from the bundle; null for a word the
     /// bundle has never heard of (a user's own capture the dictionary
     /// missed). **v4.**
     TextColumn get level => text().nullable()();

     /// Global corpus frequency, 1 = most frequent in the subtitle corpus.
     ///
     /// Lives NEXT TO [frequencyRank] rather than replacing it: the textbook
     /// rank keeps the legacy seed top-up and its tests honest, while this is
     /// the key the fresh tier and the introduction queue order by from v4
     /// on. **v4.**
     IntColumn get freqGlobal => integer().nullable()();
     ```
   - In `AppSettings`, after `conjugationIrregularOnly`:
     ```dart
     /// Catalog levels feeding the introduction queue, as comma-separated
     /// CEFR codes (`'A1,B1'`). Empty means none — the default, and the state
     /// every pre-v4 user migrates into: nothing flows until the user enables
     /// a level, which is the decision that replaces Inbox triage for catalog
     /// words. **v4.**
     TextColumn get enabledLevels => text().withDefault(const Constant(''))();
     ```
   - New table after `DismissedLemmas`:
     ```dart
     /// Per-level import high-water mark: the highest `freq_global` already
     /// CONSIDERED from that level — the level-scoped analogue of
     /// `AppSettings.seedImportedRank`, and like it a mark of "asked for",
     /// not "imported": words skipped as duplicates, dismissed or gloss-less
     /// advance it too, so they are never re-offered.
     ///
     /// Keyed by the level code, not a UUID, for the same reason
     /// [DismissedLemmas] is keyed by the lemma key: the row IS the fact.
     class LevelImportCursors extends Table {
       TextColumn get level => text()();
       IntColumn get importedFreqGlobal =>
           integer().withDefault(const Constant(0))();

       @override
       Set<Column> get primaryKey => {level};
     }
     ```
4. Implement `app_database.dart`:
   - Add `LevelImportCursors` to the `@DriftDatabase(tables: [...])` list.
   - `schemaVersion => 4` (line 57).
   - In `onUpgrade`, after `if (from <= 2) await _upgradeV2ToV3(m);` (line 77): `if (from <= 3) await _upgradeV3ToV4(m);`
   - New members after `_v3Schema`:
     ```dart
     /// v3 -> v4. The CEFR catalog arrives.
     ///
     /// Two lemma columns, one settings column, one new table — and a
     /// backfill, because the level of a word the user captured last year is
     /// knowable NOW from the v3 bundle, and nothing else would ever fill it:
     /// the level import skips lemmas already present, so without this their
     /// `level` stays null forever and the levels screen undercounts.
     Future<void> _upgradeV3ToV4(Migrator m) async {
       for (final statement in _v4Schema) {
         await m.database.customStatement(statement);
       }
       await _backfillLevels(m);
     }

     static const _v4Schema = <String>[
       'ALTER TABLE lemmas ADD COLUMN level TEXT NULL',
       'ALTER TABLE lemmas ADD COLUMN freq_global INTEGER NULL',
       "ALTER TABLE app_settings ADD COLUMN enabled_levels TEXT NOT NULL "
           "DEFAULT ''",
       'CREATE TABLE IF NOT EXISTS "level_import_cursors" ('
           '"level" TEXT NOT NULL, '
           '"imported_freq_global" INTEGER NOT NULL DEFAULT 0, '
           'PRIMARY KEY ("level"))',
     ];

     /// Copies `level` and `freq_global` from the v3 bundle onto every lemma
     /// captured or imported before they existed.
     ///
     /// Matched on the bundle's own dedupe key, like [_backfillExamples] and
     /// [_backfillConjugationParadigm]: the copies here carry fresh UUIDs, so
     /// ids cannot join. A lemma the bundle does not know keeps NULLs, which
     /// is the honest answer. An unreadable or pre-v3 bundle yields nothing
     /// rather than throwing — levels are regenerable reference data, and the
     /// rows this migration runs alongside are the only copy of the archive.
     Future<void> _backfillLevels(Migrator m) async {
       final byKey = _bundleLevelsByLemma();
       if (byKey.isEmpty) return;

       final db = m.database;
       final lemmas = await db
           .customSelect('SELECT id, language, text, part_of_speech FROM lemmas')
           .get();
       for (final lemma in lemmas) {
         final match = byKey[_lemmaKey(
           language: lemma.read<String>('language'),
           text: lemma.read<String>('text'),
           partOfSpeech: lemma.read<String>('part_of_speech'),
         )];
         if (match == null) continue;
         await db.customStatement(
           'UPDATE lemmas SET level = ?, freq_global = ? WHERE id = ?',
           [match.$1, match.$2, lemma.read<String>('id')],
         );
       }
     }

     /// `(level, freq_global)` for every bundle lemma, keyed like the other
     /// backfills. Empty when the bundle is absent, old, or unreadable.
     Map<String, (String?, int?)> _bundleLevelsByLemma() {
       final path = dictionaryPath;
       if (path == null || !File(path).existsSync()) return const {};

       sql.Database? bundle;
       try {
         bundle = sql.sqlite3.open(path, mode: sql.OpenMode.readOnly);
         final hasLevel = bundle
             .select(
               "SELECT 1 FROM pragma_table_info('lemma') WHERE name = 'level'",
             )
             .isNotEmpty;
         if (!hasLevel) return const {};

         return {
           for (final row in bundle.select(
             'SELECT language, text, part_of_speech, level, freq_global '
             'FROM lemma',
           ))
             _lemmaKey(
               language: row['language'] as String,
               text: row['text'] as String,
               partOfSpeech: row['part_of_speech'] as String? ?? 'unknown',
             ): (row['level'] as String?, row['freq_global'] as int?),
         };
       } on sql.SqliteException {
         return const {};
       } finally {
         bundle?.close();
       }
     }
     ```
5. Regenerate: `cd app && dart run build_runner build --delete-conflicting-outputs` — expected: succeeds, `app_database.g.dart` gains `LevelImportCursor(s)` classes and the new columns.
6. Run `cd app && flutter test test/migration_test.dart` — expected: **PASS** (all groups: the v1→latest chain now walks four steps and `_migrate` asserts `user_version == 4`; the schema-equality tests prove `_v4Schema` matches `createAll`).
7. Dump the v4 snapshot:
   ```bash
   cd app && dart run drift_dev schema dump lib/src/data/db/app_database.dart drift_schemas/
   ls drift_schemas/   # expected: v1..v4
   ```
8. Run `cd app && flutter test` — expected: **PASS** (nothing else reads the new columns yet).
9. Commit:
   ```bash
   git add app/lib/src/data/db app/drift_schemas/drift_schema_v4.json app/test/migration_test.dart
   git commit -m "User DB v4: lemma levels, enabled-levels setting, level cursors"
   ```

---

- [ ] ## Task 5: Settings API for enabled levels

**Files:**
- `app/test/settings_test.dart`
- `app/lib/src/data/settings_repository.dart`

**Steps:**

1. Write failing tests. In `app/test/settings_test.dart` add (inside the file's main group, using its existing `db`/repository fixture — mirror how `setDailyNewUnitLimit` is tested there; add `import 'package:palabra/src/domain/level/cefr_level.dart';` if the file needs the const):
   ```dart
   test('enabled levels round-trip as a canonical CSV', () async {
     final settings = SettingsRepository(db, clock: clock);
     await settings.setEnabledLevels({'B1', 'A1'});

     final row = await settings.read();
     // Stored in curriculum order regardless of insertion order.
     expect(row.enabledLevels, 'A1,B1');
     expect(SettingsRepository.enabledLevelsOf(row), {'A1', 'B1'});
   });

   test('no levels enabled is the default and reads as an empty set', () async {
     final settings = SettingsRepository(db, clock: clock);
     final row = await settings.read();
     expect(row.enabledLevels, '');
     expect(SettingsRepository.enabledLevelsOf(row), isEmpty);
   });

   test('unknown level codes are dropped, not thrown on', () async {
     final settings = SettingsRepository(db, clock: clock);
     await settings.setEnabledLevels({'A1'});
     // Simulate a newer build having written a code this one does not know.
     await db.customStatement(
       "UPDATE app_settings SET enabled_levels = 'A1,Z9'",
     );
     final row = await settings.read();
     expect(SettingsRepository.enabledLevelsOf(row), {'A1'});
   });
   ```
2. Run `cd app && flutter test test/settings_test.dart` — expected: **FAIL** (compile error: `setEnabledLevels` / `enabledLevelsOf` undefined).
3. Implement in `settings_repository.dart` (add `import '../domain/level/cefr_level.dart';`), after `setConjugationFilter`/`conjugationFilterOf`:
   ```dart
   /// Which catalog levels feed the introduction queue.
   ///
   /// Stored as a comma-separated list of CEFR codes in curriculum order —
   /// canonical, so two saves of the same set are byte-identical and the
   /// settings stream does not emit for a no-op toggle-and-back.
   Future<void> setEnabledLevels(Set<String> levels) => _write(
     AppSettingsCompanion(
       enabledLevels: Value(
         [
           for (final level in cefrLevels)
             if (levels.contains(level)) level,
         ].join(','),
       ),
     ),
   );

   /// The stored level set. Unknown codes are dropped rather than thrown on —
   /// the same rule as [conjugationFilterOf]: a code written by a newer build
   /// is a level this build has no entry for, and losing one toggle is better
   /// than refusing to boot.
   static Set<String> enabledLevelsOf(AppSetting settings) {
     final stored = settings.enabledLevels.trim();
     if (stored.isEmpty) return const {};
     return {
       for (final code in stored.split(','))
         if (cefrLevels.contains(code.trim())) code.trim(),
     };
   }
   ```
4. Run `cd app && flutter test test/settings_test.dart` — expected: **PASS**.
5. Commit:
   ```bash
   git add app/lib/src/data/settings_repository.dart app/test/settings_test.dart
   git commit -m "Settings API for enabled CEFR levels"
   ```

---

- [ ] ## Task 6: The catalogLevel source kind

**Files:**
- `app/test/source_kind_test.dart` (new)
- `app/lib/src/data/db/tables.dart`
- `app/lib/src/features/vocabulary/widgets/source_timeline.dart`

**Steps:**

1. Write the failing test `app/test/source_kind_test.dart`:
   ```dart
   import 'package:drift/drift.dart' show Value;
   import 'package:flutter_test/flutter_test.dart';
   import 'package:palabra/src/data/db/app_database.dart';
   import 'package:palabra/src/data/db/tables.dart';

   /// `SourceKind.catalogLevel` — the provenance of a level-import unit.
   ///
   /// `textEnum` stores the NAME as plain TEXT with no CHECK constraint, so
   /// adding an enum value is migration-safe; this test is the proof that the
   /// stored string is what a future build will read back.
   void main() {
     test('catalogLevel is stored by name and read back', () async {
       final db = AppDatabase.memory();
       addTearDown(db.close);

       await db.into(db.lemmas).insert(
         LemmasCompanion.insert(
           id: 'lemma',
           word: 'casa',
           language: 'es',
           partOfSpeech: 'noun',
           dataSource: DataSource.openData,
           createdAt: 1,
           updatedAt: 1,
         ),
       );
       await db.into(db.senses).insert(
         SensesCompanion.insert(
           id: 'sense',
           lemmaId: 'lemma',
           gloss: 'дом',
           dataSource: DataSource.openData,
           createdAt: 1,
           updatedAt: 1,
         ),
       );
       await db.into(db.learningUnits).insert(
         LearningUnitsCompanion.insert(
           id: 'unit',
           kind: UnitKind.sense,
           senseId: const Value('sense'),
           status: UnitStatus.active,
           createdAt: 1,
           updatedAt: 1,
         ),
       );
       await db.into(db.sources).insert(
         SourcesCompanion.insert(
           id: 'src',
           learningUnitId: 'unit',
           kind: SourceKind.catalogLevel,
           capturedAt: 1,
           note: const Value('A1'),
           createdAt: 1,
           updatedAt: 1,
         ),
       );

       final row = await db.select(db.sources).getSingle();
       expect(row.kind, SourceKind.catalogLevel);
       final raw = await db.customSelect('SELECT kind FROM sources').getSingle();
       expect(raw.read<String>('kind'), 'catalogLevel');
     });
   }
   ```
2. Run `cd app && flutter test test/source_kind_test.dart` — expected: **FAIL** (compile error: `catalogLevel` is not a member of `SourceKind`).
3. In `tables.dart:40` extend the enum and its doc:
   ```dart
   /// How a word entered the app — the provenance that powers "emotional
   /// return". `catalogLevel` (v4) marks words the CEFR level feed introduced;
   /// the level code itself travels in `Sources.note`.
   enum SourceKind {
     manual,
     lesson,
     photo,
     conversation,
     chat,
     topic,
     pdfImport,
     catalogLevel,
   }
   ```
4. Run `cd app && flutter analyze` — expected: exactly one error: non-exhaustive switch in `source_timeline.dart:168`. Fix by adding the arm:
   ```dart
   SourceKind.catalogLevel => Icons.stairs_outlined,
   ```
   (The `wordCardSourceKind` l10n select falls back to `other{встреча}` — the proper Russian label is subsystem 3's copy task. `review_home_screen.dart`'s `_caughtByHand` allowlist correctly excludes bulk kinds by construction — no change.)
5. From `app/`: run `flutter test test/source_kind_test.dart` and `flutter analyze` — expected: **PASS**, no analyzer issues.
6. Commit:
   ```bash
   git add app/lib/src/data/db/tables.dart app/lib/src/features/vocabulary/widgets/source_timeline.dart app/test/source_kind_test.dart
   git commit -m "Add the catalogLevel source kind"
   ```
7. Regenerate drift code (the enum converter lists names): `cd app && dart run build_runner build --delete-conflicting-outputs`; if `app_database.g.dart` changed, amend the commit: `git add app/lib/src/data/db/app_database.g.dart && git commit --amend --no-edit`.

---

- [ ] ## Task 7: Shared bundle-row copier; seed import copies level + freq_global

**Files:**
- `app/test/seed_importer_test.dart`
- `app/lib/src/data/seed/bundle_lemma_copier.dart` (new)
- `app/lib/src/data/seed/seed_importer.dart`

**Steps:**

1. Write the failing test. In `seed_importer_test.dart`, add to the `'the first 500 ranks'` group (add `import 'package:palabra/src/domain/level/cefr_level.dart';` at top):
   ```dart
   test('copy the CEFR level and global frequency onto every lemma', () async {
     await import(0, 500);

     final lemmas = await db.select(db.lemmas).get();
     for (final lemma in lemmas) {
       expect(cefrLevels, contains(lemma.level),
           reason: '${lemma.word} arrived without its level');
       expect(lemma.freqGlobal, isNotNull,
           reason: '${lemma.word} arrived without its global rank');
     }
   });
   ```
2. Run `cd app && flutter test test/seed_importer_test.dart` — expected: **FAIL** (`casa arrived without its level`: columns exist since Task 4 but the importer never writes them).
3. Create `app/lib/src/data/seed/bundle_lemma_copier.dart`:
   ```dart
   import 'package:drift/drift.dart';
   import 'package:sqlite3/sqlite3.dart' show Row;
   import 'package:uuid/uuid.dart';

   import '../../domain/text/text_fold.dart';
   import '../db/app_database.dart';
   import '../db/tables.dart';
   import '../queries.dart';

   /// The ONE shape in which bundle reference rows become user-database rows.
   ///
   /// Extracted from `SeedImporter` so the level import cannot drift from the
   /// seed import: both copy a lemma, ALL of its senses (unusable ones
   /// included — they belong on the reference card), their examples, and the
   /// verb's full paradigm as reference rows, and both choose the same sense
   /// for the learning unit. What they differ on — Inbox versus introduction
   /// queue — stays in the callers.
   class BundleCopyBatch {
     final lemmas = <LemmasCompanion>[];
     final senses = <SensesCompanion>[];
     final examples = <ExampleSentencesCompanion>[];
     final forms = <ConjugationFormsCompanion>[];
   }

   /// What [copyBundleLemma] created for one lemma.
   class CopiedLemma {
     const CopiedLemma({required this.lemmaId, required this.unitSenseId});

     /// The fresh user-database id of the copied lemma row.
     final String lemmaId;

     /// The user-database id of the sense the learning unit should point at.
     final String unitSenseId;
   }

   const _uuid = Uuid();

   /// Builds the companions that copy one bundle lemma into [batch].
   ///
   /// [unitSense] must be one of [senses] — callers get it from
   /// `SeedSlice.firstUsableSense`, which is the single definition of "which
   /// sense becomes the card".
   CopiedLemma copyBundleLemma({
     required BundleCopyBatch batch,
     required Row lemma,
     required List<Row> senses,
     required List<Row> conjugations,
     required Map<String, List<Row>> examplesBySense,
     required Row unitSense,
     required int nowMs,
   }) {
     final word = lemma['text'] as String;
     final lemmaId = _uuid.v4();

     batch.lemmas.add(
       LemmasCompanion.insert(
         id: lemmaId,
         word: word,
         // Written on EVERY insert path. A row without it is invisible to
         // search, silently and forever, because SQLite's `lower()` is
         // ASCII-only and cannot derive it in a query.
         wordFolded: Value(foldEs(word)),
         language: lemma['language'] as String,
         partOfSpeech: lemma['part_of_speech'] as String? ?? 'unknown',
         gender: Value(nullIfBlank(lemma['gender'] as String?)),
         ipa: Value(nullIfBlank(lemma['ipa'] as String?)),
         frequencyRank: Value(lemma['frequency_rank'] as int?),
         // v4: both level facts travel with every copy — the fresh tier
         // orders by freq_global and the levels screen groups by level.
         level: Value(lemma['level'] as String?),
         freqGlobal: Value(lemma['freq_global'] as int?),
         dataSource: bundleDataSource(lemma['data_source'] as String?),
         createdAt: nowMs,
         updatedAt: nowMs,
       ),
     );

     String? unitSenseId;
     for (final sense in senses) {
       final senseId = _uuid.v4();
       final gloss = sense['gloss'] as String;
       batch.senses.add(
         SensesCompanion.insert(
           id: senseId,
           lemmaId: lemmaId,
           gloss: gloss,
           glossFolded: Value(foldRu(gloss)),
           orderIndex: Value(sense['order_index'] as int? ?? 0),
           dataSource: bundleDataSource(sense['data_source'] as String?),
           createdAt: nowMs,
           updatedAt: nowMs,
         ),
       );
       if (sense['id'] == unitSense['id']) unitSenseId = senseId;

       for (final example in examplesBySense[sense['id']] ?? const <Row>[]) {
         batch.examples.add(
           ExampleSentencesCompanion.insert(
             id: _uuid.v4(),
             senseId: senseId,
             sentence: example['text'] as String,
             translation: Value(nullIfBlank(example['translation'] as String?)),
             // Copied verbatim: the offsets were computed at build time
             // against this exact string.
             blankStart: Value(example['blank_start'] as int?),
             blankEnd: Value(example['blank_end'] as int?),
             attribution: Value(nullIfBlank(example['ref'] as String?)),
             orderIndex: Value(example['order_index'] as int? ?? 0),
             dataSource: bundleDataSource(example['data_source'] as String?),
             createdAt: nowMs,
             updatedAt: nowMs,
           ),
         );
       }
     }

     for (final form in conjugations) {
       batch.forms.add(
         ConjugationFormsCompanion.insert(
           id: _uuid.v4(),
           lemmaId: lemmaId,
           form: form['form'] as String,
           tense: form['tense'] as String,
           mood: form['mood'] as String,
           person: form['person'] as int,
           number: form['number'] as String,
           isIrregular: Value((form['is_irregular'] as int? ?? 0) != 0),
           createdAt: nowMs,
           updatedAt: nowMs,
         ),
       );
     }

     return CopiedLemma(lemmaId: lemmaId, unitSenseId: unitSenseId!);
   }

   /// The bundle spells provenance `open-data`; the user database stores the
   /// Dart enum name, because that is what `textEnum` reads back.
   DataSource bundleDataSource(String? raw) => switch (raw) {
     'ai-filled' => DataSource.aiFilled,
     'user' => DataSource.user,
     _ => DataSource.openData,
   };

   /// The pipeline writes `''` rather than NULL where it found nothing.
   String? nullIfBlank(String? s) =>
       (s == null || s.trim().isEmpty) ? null : s;

   /// `language|text|part_of_speech` for every lemma already in [db].
   ///
   /// Deliberately NOT filtered through `alive()`: the UNIQUE constraint on
   /// `(language, text, part_of_speech)` does not exempt soft-deleted rows,
   /// so a "removed" lemma is still a collision.
   Future<Set<String>> existingLemmaKeys(AppDatabase db) async {
     final table = db.lemmas;
     final query = db.selectOnly(table)
       ..addColumns([table.language, table.word, table.partOfSpeech]);
     return {
       for (final row in await query.get())
         lemmaKeyOf(
           language: row.read(table.language)!,
           text: row.read(table.word)!,
           partOfSpeech: row.read(table.partOfSpeech)!,
         ),
     };
   }

   /// The keys behind «Слова, которые я знаю».
   ///
   /// Read straight from [DismissedLemmas] rather than through
   /// `VocabularyRepository.dismissedLemmaKeys()` on purpose: the importers
   /// run holding nothing but the `AppDatabase` they were handed. The two
   /// must agree: `restraint_and_data_consistency_test.dart` asserts this set
   /// is exactly the dismissed half of
   /// `VocabularyRepository.excludedLemmaKeys()`.
   Future<Set<String>> dismissedLemmaKeys(AppDatabase db) async {
     final table = db.dismissedLemmas;
     final query = db.selectOnly(table)..addColumns([table.lemmaKey]);
     return {for (final row in await query.get()) row.read(table.lemmaKey)!};
   }
   ```
4. Refactor `seed_importer.dart` to use it — behaviour identical, plus the two new columns:
   - Add `import 'bundle_lemma_copier.dart';`; remove `import '../../domain/text/text_fold.dart';` if now unused.
   - Replace `final knownKeys = await _existingLemmaKeys(db);` with `final knownKeys = await existingLemmaKeys(db);` and `_dismissedLemmaKeys(db)` with `dismissedLemmaKeys(db)`; delete the two private methods and `_dataSource`/`_nullIfBlank` (keep their doc-comment content where the shared versions carry it).
   - Replace the four companion lists `lemmas`/`senses`/`examples`/`forms` with `final copies = BundleCopyBatch();` (keep `units`/`sources` lists).
   - Replace the per-lemma body (the block from `final lemmaId = _uuid.v4();` through the conjugation-forms loop, lines 165–254) with:
     ```dart
     final copied = copyBundleLemma(
       batch: copies,
       lemma: lemma,
       senses: slice.sensesByLemma[bundleLemmaId] ?? const <Row>[],
       conjugations: slice.conjugationsByLemma[bundleLemmaId] ?? const <Row>[],
       examplesBySense: examplesBySense,
       unitSense: unitSense,
       nowMs: importedAt,
     );
     ```
     and point the unit at `senseId: Value(copied.unitSenseId)`.
   - Batch insert becomes `insertAll(db.lemmas, copies.lemmas)` etc.; guard `if (copies.lemmas.isNotEmpty)`; result counts read `copies.lemmas.length`, `copies.senses.length`, `copies.examples.length`, `copies.forms.length`.
5. Run `cd app && flutter test test/seed_importer_test.dart` — expected: **PASS** (every pre-existing count test proves the refactor changed nothing; the new test proves the columns are copied).
6. Run `cd app && flutter test test/restraint_and_data_consistency_test.dart test/seed_import_runner_test.dart` — expected: **PASS**.
7. Commit:
   ```bash
   git add app/lib/src/data/seed app/test/seed_importer_test.dart
   git commit -m "Copy level and freq_global on seed import via a shared copier"
   ```

---

- [ ] ## Task 8: Capture path copies level + freq_global

**Files:**
- `app/test/capture_repository_test.dart`
- `app/lib/src/domain/enrichment/enrichment_provider.dart`
- `app/lib/src/domain/enrichment/local_dictionary_provider.dart`
- `app/lib/src/data/capture_repository.dart`

**Steps:**

1. Write the failing test in `capture_repository_test.dart` (use the file's existing fixture — a real-bundle `LocalDictionaryProvider` and memory DB, same shape as `seed_importer_test.dart:314-350`):
   ```dart
   test('a captured word carries its CEFR level and global rank', () async {
     final casa = await provider.lookup('casa', lang: 'es', glossLang: 'ru');
     await capture.captureSense(enrichment: casa!, sense: casa.senses.first);

     final lemma = await (db.select(
       db.lemmas,
     )..where((l) => l.word.equals('casa'))).getSingle();
     expect(lemma.level, isNotNull);
     expect(lemma.freqGlobal, isNotNull);
   });

   test('re-capturing fills level onto a lemma that predates v4', () async {
     final casa = await provider.lookup('casa', lang: 'es', glossLang: 'ru');
     await capture.captureSense(enrichment: casa!, sense: casa.senses.first);
     // Simulate a pre-v4 row the migration could not match (or a restored
     // backup): the columns exist but are empty.
     await db.customStatement(
       "UPDATE lemmas SET level = NULL, freq_global = NULL WHERE text = 'casa'",
     );

     await capture.captureSense(enrichment: casa, sense: casa.senses.first);

     final lemma = await (db.select(
       db.lemmas,
     )..where((l) => l.word.equals('casa'))).getSingle();
     expect(lemma.level, isNotNull);
     expect(lemma.freqGlobal, isNotNull);
   });
   ```
2. Run `cd app && flutter test test/capture_repository_test.dart` — expected: **FAIL** (`lemma.level` is null: nothing maps it).
3. Implement:
   - `enrichment_provider.dart` — `LemmaEnrichment` gains two fields (constructor params after `frequencyRank`):
     ```dart
     this.level,
     this.freqGlobal,
     ```
     and after the `frequencyRank` field declaration (line 54):
     ```dart
     /// CEFR level code (`A1`..`C2`), null when the source has none.
     final String? level;

     /// 1 = most frequent in the global subtitle corpus.
     final int? freqGlobal;
     ```
   - `local_dictionary_provider.dart` `_enrichmentFor` (line 130): after `frequencyRank: lemma['frequency_rank'] as int?,` add:
     ```dart
     level: lemma['level'] as String?,
     freqGlobal: lemma['freq_global'] as int?,
     ```
   - `capture_repository.dart` `_ensureLemma` insert (line 166): after `frequencyRank: Value(enrichment.frequencyRank),` add:
     ```dart
     level: Value(enrichment.level),
     freqGlobal: Value(enrichment.freqGlobal),
     ```
   - `capture_repository.dart` `_fillMissingReference` (lines 207-220) — replace the body so it fills any of the three nullable reference facts, never overwriting:
     ```dart
     Future<void> _fillMissingReference(
       Lemma existing,
       LemmaEnrichment enrichment,
     ) async {
       if (existing.dataSource == DataSource.user) return;

       final fillGender = existing.gender == null && enrichment.gender != null;
       final fillLevel = existing.level == null && enrichment.level != null;
       final fillFreq =
           existing.freqGlobal == null && enrichment.freqGlobal != null;
       if (!fillGender && !fillLevel && !fillFreq) return;

       await (_db.update(
         _db.lemmas,
       )..where((l) => l.id.equals(existing.id))).write(
         LemmasCompanion(
           gender: fillGender ? Value(enrichment.gender) : const Value.absent(),
           level: fillLevel ? Value(enrichment.level) : const Value.absent(),
           freqGlobal:
               fillFreq ? Value(enrichment.freqGlobal) : const Value.absent(),
           updatedAt: Value(_now()),
         ),
       );
     }
     ```
     Update its doc comment: gender arrived with bundle v2, level/freq_global with v4 — same rule, only ever fills a NULL.
4. Run `cd app && flutter test test/capture_repository_test.dart test/local_dictionary_provider_test.dart` — expected: **PASS**.
5. Commit:
   ```bash
   git add app/lib/src/domain/enrichment app/lib/src/data/capture_repository.dart app/test/capture_repository_test.dart
   git commit -m "Copy level and freq_global on capture"
   ```

---

- [ ] ## Task 9: LevelImportService

**Files:**
- `app/test/level_import_service_test.dart` (new)
- `app/lib/src/data/seed/level_import_service.dart` (new)

**Steps:**

1. Write the failing test file `app/test/level_import_service_test.dart`:
   ```dart
   import 'package:drift/drift.dart' show Value;
   import 'package:flutter_test/flutter_test.dart';
   import 'package:palabra/src/data/db/app_database.dart';
   import 'package:palabra/src/data/db/tables.dart';
   import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
   import 'package:palabra/src/data/queries.dart';
   import 'package:palabra/src/data/seed/level_import_service.dart';
   import 'package:palabra/src/data/settings_repository.dart';
   import 'package:palabra/src/domain/text/gloss_text.dart';
   import 'package:palabra/src/domain/time/clock.dart';
   import 'package:sqlite3/sqlite3.dart' as sql;

   /// The catalog channel: words from enabled CEFR levels flow straight into
   /// the FSRS introduction queue — no Inbox — paced by dailyNewUnitLimit and
   /// ordered by freq_global across every enabled level.
   ///
   /// Driven against the REAL shipped bundle, per project convention.
   /// Expectations about WHICH words arrive are read from the bundle itself
   /// rather than pasted in, like `migration_test._bundleExamplesForCasa`.
   void main() {
     late BundledDictionary dictionary;
     late AppDatabase db;
     late FixedClock clock;
     late LevelImportService service;
     late SettingsRepository settings;

     /// Local start of the review day the fixed clock sits in.
     final dayStart = DateTime(2026, 8, 14, 4).millisecondsSinceEpoch;

     setUpAll(() {
       dictionary = BundledDictionary.fromFile(
         'assets/dictionary/dictionary.sqlite',
       );
     });
     tearDownAll(() => dictionary.dispose());

     setUp(() {
       db = AppDatabase.memory();
       clock = FixedClock(DateTime(2026, 8, 14, 9));
       service = LevelImportService(db, dictionary, clock: clock);
       settings = SettingsRepository(db, clock: clock);
     });
     tearDown(() => db.close());

     /// The next [n] importable lemmas the feed should hand out, read from
     /// the bundle: level ∈ [levels], freq_global past each level's cursor,
     /// ascending, minus the gloss-less.
     List<sql.Row> nextImportable(
       Map<String, int> cursors,
       int n,
     ) {
       final out = <sql.Row>[];
       var working = Map<String, int>.of(cursors);
       while (out.length < n) {
         final page = dictionary
             .levelLemmas(cursorByLevel: working, limit: 64)
             .toList();
         if (page.isEmpty) break;
         for (final lemma in page) {
           if (out.length >= n) break;
           working = {...working, lemma['level'] as String: lemma['freq_global'] as int};
           final usable = dictionary
               .sensesFor(lemma['id'] as String)
               .any((s) => !GlossText.isEmpty(s['gloss'] as String));
           if (usable) out.add(lemma);
         }
       }
       return out;
     }

     Future<List<LearningUnit>> units() =>
         db.select(db.learningUnits).get();

     test('imports nothing while no level is enabled', () async {
       final result = await service.topUpIfNeeded();
       expect(result.unitsCreated, 0);
       expect(await units(), isEmpty);
       expect(await db.select(db.lemmas).get(), isEmpty);
     });

     test('pulls the most frequent enabled-level words straight into the '
         'introduction queue', () async {
       await settings.setEnabledLevels({'A1'});
       final expected = nextImportable({'A1': 0}, 10);

       final result = await service.importBatch(10);

       expect(result.unitsCreated, 10);
       final created = await units();
       expect(created, hasLength(10));
       for (final unit in created) {
         // Active and fresh with a queue position: no Inbox stop. Enabling
         // the level IS the decision.
         expect(unit.status, UnitStatus.active);
         expect(unit.fsrsState, FsrsState.fresh);
         expect(unit.reps, 0);
         expect(unit.dueAt, isNotNull);
       }

       final words = {
         for (final lemma in await db.select(db.lemmas).get()) lemma.word,
       };
       expect(words, {for (final row in expected) row['text'] as String});

       // Provenance: the catalog kind, the level code as the note.
       final sources = await db.select(db.sources).get();
       expect(sources, hasLength(10));
       expect(
         {for (final s in sources) s.kind},
         {SourceKind.catalogLevel},
       );
       expect({for (final s in sources) s.note}, {'A1'});

       // Reference rows came along: every lemma has its senses.
       for (final lemma in await db.select(db.lemmas).get()) {
         expect(lemma.level, 'A1');
         expect(lemma.freqGlobal, isNotNull);
         final senses = await (db.select(
           db.senses,
         )..where((s) => s.lemmaId.equals(lemma.id))).get();
         expect(senses, isNotEmpty, reason: '${lemma.word} lost its senses');
       }
     });

     test('paces introductions through the daily-new-unit limit', () async {
       await settings.setEnabledLevels({'A1'});
       await settings.setDailyNewUnitLimit(5);

       await service.importBatch(12);

       final dueAts = [for (final unit in await units()) unit.dueAt!]..sort();
       expect(dueAts.sublist(0, 5), everyElement(dayStart));
       expect(dueAts.sublist(5, 10), everyElement(dayStart + kMsPerDay));
       expect(dueAts.sublist(10, 12), everyElement(dayStart + 2 * kMsPerDay));
     });

     test('interleaves enabled levels by global frequency', () async {
       await settings.setEnabledLevels({'A1', 'B1'});
       final expected = nextImportable({'A1': 0, 'B1': 0}, 15);

       await service.importBatch(15);

       final words = {
         for (final lemma in await db.select(db.lemmas).get()) lemma.word,
       };
       expect(words, {for (final row in expected) row['text'] as String});
     });

     test('skips words the user already has, without duplicating and without '
         're-offering them later', () async {
       await settings.setEnabledLevels({'A1'});
       final head = nextImportable({'A1': 0}, 1).single;

       // The user captured the feed's very first word yesterday.
       await db.into(db.lemmas).insert(
         LemmasCompanion.insert(
           id: 'mine',
           word: head['text'] as String,
           language: head['language'] as String,
           partOfSpeech: head['part_of_speech'] as String? ?? 'unknown',
           dataSource: DataSource.openData,
           createdAt: 1,
           updatedAt: 1,
         ),
       );

       final result = await service.importBatch(5);

       expect(result.alreadyPresent, 1);
       expect(result.unitsCreated, 5);
       final copies = await (db.select(
         db.lemmas,
       )..where((l) => l.word.equals(head['text'] as String))).get();
       expect(copies, hasLength(1), reason: 'the user’s row was not forked');

       // The cursor advanced PAST the skipped word: a second batch may not
       // offer it again.
       final again = await service.importBatch(5);
       expect(again.alreadyPresent, 0);
     });

     test('skips dismissed words and counts them apart', () async {
       await settings.setEnabledLevels({'A1'});
       final head = nextImportable({'A1': 0}, 1).single;
       await db.into(db.dismissedLemmas).insert(
         DismissedLemmasCompanion.insert(
           lemmaKey: lemmaKeyOf(
             language: head['language'] as String,
             text: head['text'] as String,
             partOfSpeech: head['part_of_speech'] as String? ?? 'unknown',
           ),
           dismissedAt: 1,
         ),
       );

       final result = await service.importBatch(5);

       expect(result.dismissed, 1);
       expect(result.unitsCreated, 5);
       expect(
         await (db.select(
           db.lemmas,
         )..where((l) => l.word.equals(head['text'] as String))).get(),
         isEmpty,
       );
     });

     test('consecutive batches continue where the last one stopped', () async {
       await settings.setEnabledLevels({'A1'});
       final expected = nextImportable({'A1': 0}, 10);

       await service.importBatch(5);
       await service.importBatch(5);

       final words = {
         for (final lemma in await db.select(db.lemmas).get()) lemma.word,
       };
       expect(words, hasLength(10));
       expect(words, {for (final row in expected) row['text'] as String});

       final cursor = await (db.select(
         db.levelImportCursors,
       )..where((c) => c.level.equals('A1'))).getSingle();
       expect(
         cursor.importedFreqGlobal,
         expected.last['freq_global'] as int,
         reason: 'the cursor is the high-water mark over considered rows',
       );
     });

     test('disabling a level stops future imports and touches nothing',
         () async {
       await settings.setEnabledLevels({'A1'});
       await service.importBatch(5);

       await settings.setEnabledLevels({});
       final result = await service.topUpIfNeeded();

       expect(result.unitsCreated, 0);
       final kept = await units();
       expect(kept, hasLength(5));
       expect({for (final unit in kept) unit.status}, {UnitStatus.active});
     });

     test('topUpIfNeeded refills a dry queue and leaves a fed one alone',
         () async {
       await settings.setEnabledLevels({'A1'});
       // Default dailyNewUnitLimit is 10: low water 20, refill target 30.
       final first = await service.topUpIfNeeded();
       expect(first.unitsCreated, 30);

       final second = await service.topUpIfNeeded();
       expect(second.unitsCreated, 0,
           reason: '30 queued ≥ the 20-unit low-water mark');
     });
   }
   ```
2. Run `cd app && flutter test test/level_import_service_test.dart` — expected: **FAIL** (compile error: `level_import_service.dart` does not exist).
3. Create `app/lib/src/data/seed/level_import_service.dart`:
   ```dart
   import 'package:drift/drift.dart';
   import 'package:sqlite3/sqlite3.dart' show Row;
   import 'package:uuid/uuid.dart';

   import '../../domain/promotion/introduction_scheduler.dart';
   import '../../domain/time/clock.dart';
   import '../db/app_database.dart';
   import '../db/tables.dart';
   import '../dictionary/bundled_dictionary.dart';
   import '../queries.dart';
   import '../settings_repository.dart';
   import 'bundle_lemma_copier.dart';

   /// Feeds the introduction queue from the CEFR level catalog.
   ///
   /// This is the deliberate exception to «nothing enters SRS without a
   /// decision»: the decision is enabling the level, so units are created
   /// `active` with a reserved queue position and the Inbox is never
   /// involved. Captured words keep the Inbox flow untouched.
   ///
   /// Pacing is not re-implemented: positions come from the existing
   /// [IntroductionScheduler.reserve], so `dailyNewUnitLimit`, rebalancing
   /// and the lazy conjugation path all keep working unchanged. Pulling one
   /// batch inside one transaction makes the import idempotent for free —
   /// a crash leaves nothing, exactly like `SeedImporter`.
   ///
   /// Two entry points. [topUpIfNeeded] is the trigger both the Settings
   /// toggle and app boot call: it does nothing while the queue still holds
   /// [lowWaterDays] of introductions, so calling it often is safe and cheap.
   /// [importBatch] is the testable core.
   class LevelImportService {
     LevelImportService(
       this._db,
       this.dictionary, {
       this.clock = const SystemClock(),
     });

     final AppDatabase _db;

     /// The read-only bundle to copy out of.
     final BundledDictionary dictionary;

     /// The one source of "now". Never `DateTime.now()` — see `domain/time/`.
     final Clock clock;

     static const _uuid = Uuid();

     /// The queue counts as dry below this many review days of fresh units.
     static const lowWaterDays = 2;

     /// A top-up refills the queue to this many review days of fresh units.
     ///
     /// Small on purpose: ~3 × 10 lemmas builds around a thousand companions,
     /// which the calling isolate absorbs without the jank that forced the
     /// seed import onto `SeedImportRunner`'s isolate at 16,000.
     static const refillDays = 3;

     /// Bundle rows fetched per round while looking for importable lemmas.
     static const _fetchChunk = 64;

     /// Refills the queue if levels are enabled and it has run dry.
     Future<LevelImportResult> topUpIfNeeded({DateTime? now}) async {
       final settings = await SettingsRepository(_db, clock: clock).read();
       if (SettingsRepository.enabledLevelsOf(settings).isEmpty) {
         return LevelImportResult.none;
       }

       final limit =
           settings.dailyNewUnitLimit < 1 ? 1 : settings.dailyNewUnitLimit;
       final queued =
           await IntroductionScheduler(_db, clock: clock).queuedCount();
       if (queued >= limit * lowWaterDays) return LevelImportResult.none;

       return importBatch(limit * refillDays - queued, now: now);
     }

     /// Imports up to [count] catalog words in one transaction.
     ///
     /// «Up to»: lemmas already present, dismissed, or without a usable gloss
     /// are skipped — and still advance the per-level cursor, which is a
     /// high-water mark over CONSIDERED rows exactly as `seedImportedRank`
     /// records "asked for", never "counted". Rows beyond the batch are not
     /// considered and do not move it.
     Future<LevelImportResult> importBatch(int count, {DateTime? now}) async {
       if (count <= 0) return LevelImportResult.none;
       final at = now ?? clock.nowLocal();
       final importedAt = at.millisecondsSinceEpoch;

       return _db.transaction(() async {
         final settings = await SettingsRepository(_db, clock: clock).read();
         final levels = SettingsRepository.enabledLevelsOf(settings);
         if (levels.isEmpty) return LevelImportResult.none;

         final before = await _cursors(levels);
         final working = Map<String, int>.of(before);
         final knownKeys = await existingLemmaKeys(_db);
         final dismissedKeys = await dismissedLemmaKeys(_db);

         final picked = <Row>[];
         var alreadyPresent = 0;
         var dismissed = 0;

         collect:
         while (true) {
           final page = dictionary
               .levelLemmas(cursorByLevel: working, limit: _fetchChunk)
               .toList();
           if (page.isEmpty) break;

           for (final lemma in page) {
             if (picked.length >= count) break collect;
             // Considered: the cursor moves whether or not the word lands.
             working[lemma['level'] as String] = lemma['freq_global'] as int;

             final key = lemmaKeyOf(
               language: lemma['language'] as String,
               text: lemma['text'] as String,
               partOfSpeech: lemma['part_of_speech'] as String? ?? 'unknown',
             );
             if (dismissedKeys.contains(key)) {
               dismissed++;
               continue;
             }
             if (!knownKeys.add(key)) {
               alreadyPresent++;
               continue;
             }
             picked.add(lemma);
           }
         }

         // Gloss-less lemmas fall out here and stay behind the cursor —
         // unimportable forever, not postponed. Same rule as `seedSlice`.
         final slice = dictionary.sliceForLemmas(picked);

         final examplesBySense = <String, List<Row>>{};
         for (final lemma in slice.lemmas) {
           for (final row in dictionary.examplesForLemma(
             lemma['id'] as String,
           )) {
             (examplesBySense[row['sense_id'] as String] ??= <Row>[]).add(row);
           }
         }

         // Reserved INSIDE the transaction, before any unit lands — the same
         // order `PromotionService.promoteIn` uses, and for the same reason:
         // the reservation is derived from a live COUNT of waiting units.
         final slots = await IntroductionScheduler(_db, clock: clock).reserve(
           slice.lemmas.length,
           dailyLimit: settings.dailyNewUnitLimit,
           now: at,
           cutoffHour: settings.dayCutoffHour,
         );

         final copies = BundleCopyBatch();
         final units = <LearningUnitsCompanion>[];
         final sources = <SourcesCompanion>[];

         for (var i = 0; i < slice.lemmas.length; i++) {
           final lemma = slice.lemmas[i];
           final bundleLemmaId = lemma['id'] as String;
           final unitSense = slice.firstUsableSense(bundleLemmaId);
           if (unitSense == null) continue; // belt and braces, as SeedImporter

           final copied = copyBundleLemma(
             batch: copies,
             lemma: lemma,
             senses: slice.sensesByLemma[bundleLemmaId] ?? const <Row>[],
             conjugations:
                 slice.conjugationsByLemma[bundleLemmaId] ?? const <Row>[],
             examplesBySense: examplesBySense,
             unitSense: unitSense,
             nowMs: importedAt,
           );

           final unitId = _uuid.v4();
           units.add(
             LearningUnitsCompanion.insert(
               id: unitId,
               kind: UnitKind.sense,
               senseId: Value(copied.unitSenseId),
               // Straight into the introduction queue: `active` and `fresh`
               // with a reserved position. FSRS memory stays untouched until
               // the first real grade, exactly as promotion leaves it.
               status: UnitStatus.active,
               dueAt: Value(slots[i]),
               createdAt: importedAt,
               updatedAt: importedAt,
             ),
           );
           sources.add(
             SourcesCompanion.insert(
               id: _uuid.v4(),
               learningUnitId: unitId,
               kind: SourceKind.catalogLevel,
               capturedAt: importedAt,
               // The level code, verbatim: the UI formats, data states.
               note: Value(lemma['level'] as String),
               createdAt: importedAt,
               updatedAt: importedAt,
             ),
           );
         }

         if (copies.lemmas.isNotEmpty) {
           await _db.batch((batch) {
             batch
               ..insertAll(_db.lemmas, copies.lemmas)
               ..insertAll(_db.senses, copies.senses)
               ..insertAll(_db.exampleSentences, copies.examples)
               ..insertAll(_db.conjugationForms, copies.forms)
               ..insertAll(_db.learningUnits, units)
               ..insertAll(_db.sources, sources);
           });
         }

         await _writeCursors(working, before);

         return LevelImportResult(
           lemmasImported: copies.lemmas.length,
           unitsCreated: units.length,
           alreadyPresent: alreadyPresent,
           dismissed: dismissed,
           importedAtMs: importedAt,
         );
       });
     }

     /// The stored cursor per enabled level, 0 where none exists yet.
     Future<Map<String, int>> _cursors(Set<String> levels) async {
       final rows = await _db.select(_db.levelImportCursors).get();
       final stored = {
         for (final row in rows) row.level: row.importedFreqGlobal,
       };
       return {for (final level in levels) level: stored[level] ?? 0};
     }

     Future<void> _writeCursors(
       Map<String, int> working,
       Map<String, int> before,
     ) async {
       for (final entry in working.entries) {
         if (entry.value == before[entry.key]) continue;
         await _db.into(_db.levelImportCursors).insertOnConflictUpdate(
           LevelImportCursorsCompanion.insert(
             level: entry.key,
             importedFreqGlobal: Value(entry.value),
           ),
         );
       }
     }
   }

   /// What one [LevelImportService.importBatch] actually wrote.
   class LevelImportResult {
     const LevelImportResult({
       required this.lemmasImported,
       required this.unitsCreated,
       required this.alreadyPresent,
       required this.dismissed,
       required this.importedAtMs,
     });

     static const none = LevelImportResult(
       lemmasImported: 0,
       unitsCreated: 0,
       alreadyPresent: 0,
       dismissed: 0,
       importedAtMs: 0,
     );

     final int lemmasImported;

     /// Active units created: exactly one per imported lemma.
     final int unitsCreated;

     /// Considered words the user already had. Left untouched.
     final int alreadyPresent;

     /// Considered words the user had put away with «я это уже знаю».
     /// Skipped for a different reason than [alreadyPresent] — they are not
     /// in the database at all — and counted apart so the number can never be
     /// read as "you already had these".
     final int dismissed;

     final int importedAtMs;

     @override
     String toString() =>
         'LevelImportResult(lemmas: $lemmasImported, units: $unitsCreated, '
         'alreadyPresent: $alreadyPresent, dismissed: $dismissed)';
   }
   ```
4. Run `cd app && flutter test test/level_import_service_test.dart` — expected: **PASS** (all nine tests).
5. Run `cd app && flutter test test/seed_importer_test.dart test/introduction_scheduler_test.dart` — expected: **PASS** (no regression in the shared machinery).
6. Commit:
   ```bash
   git add app/lib/src/data/seed/level_import_service.dart app/test/level_import_service_test.dart
   git commit -m "Add LevelImportService: catalog words flow straight into the queue"
   ```

---

- [ ] ## Task 10: Fresh tier orders by global frequency

**Files:**
- `app/test/review_queue_test.dart`
- `app/lib/src/data/review_queue.dart`

**Steps:**

1. Write the failing tests. In `review_queue_test.dart`:
   - Replace the tier-2 test (lines 52-63) with:
     ```dart
     test('fresh units are ordered by global frequency, unranked LAST', () {
       final ordered = orderTiers([
         _entry('mine', state: FsrsState.fresh),
         _entry('rare', state: FsrsState.fresh, freqGlobal: 900),
         _entry('common', state: FsrsState.fresh, freqGlobal: 3),
       ]);

       expect(
         [for (final entry in ordered) entry.unitId],
         ['common', 'rare', 'mine'],
       );
     });
     ```
   - In the `_entry` helper (bottom of file), rename the `int? rank` parameter to `int? freqGlobal` and pass `freqGlobal: freqGlobal` to `QueueEntry`; update every other `_entry(..., rank: ...)` call site in the file mechanically (same meaning, new key).
   - In `_Deck.lemma` / `_Deck.unit`, change `frequencyRank: Value(rank)` to `freqGlobal: Value(rank)` (the SQL-half fixtures now rank by the column the queue actually reads).
2. Run `cd app && flutter test test/review_queue_test.dart` — expected: **FAIL** (compile error: `QueueEntry` has no `freqGlobal`).
3. Implement in `review_queue.dart`:
   - `QueueEntry` (line 659): rename field `frequencyRank` → `freqGlobal`; constructor param likewise; doc:
     ```dart
     /// Ordering key for fresh units: most frequent in the global subtitle
     /// corpus first, across every enabled level. Null for a word the bundle
     /// has never ranked — the user's own coinages — which sorts LAST.
     final int? freqGlobal;
     ```
   - `orderTiers` (lines 806-834): tier-3 doc line becomes «3. `fresh`, by `freq_global` with unranked words LAST — …»; comparator becomes:
     ```dart
     } else if (tierOf(a) == 2) {
       final byRank = (a.freqGlobal ?? unranked).compareTo(
         b.freqGlobal ?? unranked,
       );
       if (byRank != 0) return byRank;
     }
     ```
   - `dueEntries` (line 197), `freshAhead` (line 283), `practiceEntries` (line 372): `frequencyRank: row.readTableOrNull(l)?.frequencyRank` → `freqGlobal: row.readTableOrNull(l)?.freqGlobal`.
   - `freshAhead` secondary ORDER BY (line 266): `OrderingTerm.asc(coalesce([l.frequencyRank, _unrankedLast]))` → `OrderingTerm.asc(coalesce([l.freqGlobal, _unrankedLast]))`; adjust the comment: queue position first, then global frequency.
   - `_unrankedLast` doc (line 566): drop the textbook wording; it mirrors the sentinel for `freq_global` now. `ConjugationSlot.frequencyRank` and `conjugationSlots` are **left untouched** (teaching order for the drill is outside this change's contract).
4. Run `cd app && flutter test test/review_queue_test.dart` — expected: **PASS**.
5. Run `cd app && flutter analyze` — expected: clean (any remaining `QueueEntry.frequencyRank` reference elsewhere surfaces here; rename it to `freqGlobal` — `ConjugationSlot`'s own `frequencyRank` is a different type and stays).
6. Run `cd app && flutter test` — expected: **PASS**.
7. Commit:
   ```bash
   git add app/lib/src/data/review_queue.dart app/test/review_queue_test.dart
   git commit -m "Order the fresh tier by global frequency"
   ```

---

- [ ] ## Task 11: Rebalance orders by global frequency

**Files:**
- `app/test/introduction_scheduler_test.dart`
- `app/lib/src/domain/promotion/introduction_scheduler.dart`

**Steps:**

1. Write the failing test. In `introduction_scheduler_test.dart`:
   - In `seedQueued`, rename the `int? frequencyRank` parameter to `int? freqGlobal` and change the companion write to `freqGlobal: Value(freqGlobal)`.
   - Replace the ordering test (lines 219-252) with one whose id order OPPOSES frequency order, so the old key visibly fails:
     ```dart
     test('orders by createdAt, then GLOBAL frequency, then id', () async {
       await seedQueued(
         1,
         dueAt: dayStart,
         prefix: 'late',
         createdAt: 3000,
         freqGlobal: 1,
       );
       // Ids deliberately sort against frequency: under the old
       // frequency_rank key these two are both "unranked" and `arare` would
       // win on id.
       await seedQueued(
         1,
         dueAt: dayStart,
         prefix: 'zcommon',
         createdAt: 1000,
         freqGlobal: 2,
       );
       await seedQueued(
         1,
         dueAt: dayStart,
         prefix: 'arare',
         createdAt: 1000,
         freqGlobal: 900,
       );
       await seedQueued(1, dueAt: dayStart, prefix: 'unranked', createdAt: 1000);

       await scheduler.rebalance(dailyLimit: 1);

       // Hand-captured words still sort above an imported batch because the
       // importer stamps one shared `createdAt`; inside the batch, global
       // frequency decides; an unranked word falls to the BOTTOM of the tie.
       expect((await unit('zcommon-unit-0')).dueAt, dayStart);
       expect((await unit('arare-unit-0')).dueAt, dayStart + kMsPerDay);
       expect((await unit('unranked-unit-0')).dueAt, dayStart + 2 * kMsPerDay);
       expect((await unit('late-unit-0')).dueAt, dayStart + 3 * kMsPerDay);
     });
     ```
2. Run `cd app && flutter test test/introduction_scheduler_test.dart` — expected: **FAIL** (`zcommon-unit-0` got `dayStart + kMsPerDay`: the old key ties them as unranked and `arare` wins on id).
3. Implement in `introduction_scheduler.dart` `_queueOrder` (line 210):
   ```dart
   final rank = coalesce([lemmas.freqGlobal, const Constant(_unranked)]);
   ```
   Update `rebalance`'s doc (line 112): «Order is `(createdAt, freqGlobal, id)`: … the level import self-orders by global frequency inside its own batch while hand-captured words keep the order they were caught in.»
4. Run `cd app && flutter test test/introduction_scheduler_test.dart` — expected: **PASS**.
5. Commit:
   ```bash
   git add app/lib/src/domain/promotion/introduction_scheduler.dart app/test/introduction_scheduler_test.dart
   git commit -m "Rebalance the introduction queue by global frequency"
   ```

---

- [ ] ## Task 12: Wire LevelImportService into PalabraServices; top up at boot

**Files:**
- `app/lib/src/app.dart`

**Steps:**

1. In `app.dart`: add `import 'data/seed/level_import_service.dart';`. In `PalabraServices`:
   - Private constructor: add `required this.levelImport,` (after `importSeed`).
   - Field (after `importSeed`, line 125):
     ```dart
     /// Feeds the introduction queue from the enabled CEFR levels.
     ///
     /// Two callers by design: the Settings levels screen calls
     /// [LevelImportService.topUpIfNeeded] when a level is toggled, and
     /// [boot] fires the same check once per launch for the queue-ran-dry
     /// case. Both are cheap no-ops while the queue is fed.
     final LevelImportService levelImport;
     ```
   - In `wire(...)` (line 197): add to the `PalabraServices._` call:
     ```dart
     levelImport: LevelImportService(db, dictionary, clock: clock),
     ```
     (Deliberately constructed in `wire`, but never *invoked* there: widget tests drive `wire` against memory databases and must not get surprise imports.)
   - In `boot(...)`: replace the final `return wire(...)` with:
     ```dart
     final services = await wire(
       db: db,
       dictionary: dictionary,
       databasePath: await ArchiveService.liveDatabasePath(),
       clock: clock,
     );

     // The endless-feed half of the level catalog: if levels are enabled and
     // the introduction queue has run dry, quietly refill it. Fire-and-forget
     // for the same reason as the backup exclusion above — nothing on screen
     // may wait for it, and a failed top-up costs one launch's worth of new
     // words, never the boot.
     unawaited(() async {
       try {
         await services.levelImport.topUpIfNeeded();
       } catch (error, stack) {
         ErrorLog.installed?.record(error, stack, context: 'level top-up');
       }
     }());

     return services;
     ```
2. Run `cd app && flutter analyze` — expected: clean (every `wire` call site uses named optionals, so no test harness breaks; the private constructor's new required param is satisfied only by `wire`).
3. Run `cd app && flutter test test/navigation_test.dart test/onboarding_screen_test.dart` — expected: **PASS** (the wire-based widget harnesses still build; no import ran against their memory databases — `boot` is not on their path).
4. Run `cd app && flutter test` — expected: **PASS**.
   (No new unit test for `boot`'s hook: `boot` needs a real asset bundle and platform directories, the same reason `BackupExclusion`'s call there is untested. The behaviour behind the hook is fully covered by `level_import_service_test.dart`.)
5. Commit:
   ```bash
   git add app/lib/src/app.dart
   git commit -m "Wire LevelImportService and top up the queue at boot"
   ```

---

- [ ] ## Task 13: Final gate

**Steps:**

1. `cd app && flutter analyze` — expected: no issues.
2. `cd app && flutter test` — expected: full suite **PASS**.
3. Verify the deliverables exist:
   ```bash
   ls app/drift_schemas/           # v1, v2, v3, v4 json files
   sqlite3 app/assets/dictionary/dictionary.sqlite "SELECT value FROM meta WHERE key='schema_version'"  # 3
   grep -n "schemaVersion => 4" app/lib/src/data/db/app_database.dart
   grep -n "supportedSchemaVersion = 3" app/lib/src/data/dictionary/bundled_dictionary.dart
   ```
4. If anything was fixed in steps 1–3, commit it:
   ```bash
   git add -A && git commit -m "CEFR levels data layer: final gate fixes"
   ```

---

## Out of scope (for the record)

- Levels/first-launch/browser-filter **screens**, ARB copy + `copy_truthfulness_test.dart` updates, the `wordCardSourceKind` label for `catalogLevel`, and `DECISIONS.md` entry — subsystem 3.
- Bundle pipeline, AI TSVs, gates — subsystem 1.
- Conjugation-drill teaching order (`ConjugationSlot.frequencyRank`) and «Мои слова» sorting stay on the textbook rank — deliberate, outside the pinned contract; revisit only if the owner asks.

### Critical Files for Implementation
- app/lib/src/data/seed/level_import_service.dart (new — the core service)
- app/lib/src/data/db/app_database.dart (+ tables.dart — v4 migration)
- app/lib/src/data/dictionary/bundled_dictionary.dart (v3 gate + readers)
- app/lib/src/data/review_queue.dart (fresh-tier re-key)
- app/lib/src/data/seed/seed_importer.dart (+ new bundle_lemma_copier.dart)
