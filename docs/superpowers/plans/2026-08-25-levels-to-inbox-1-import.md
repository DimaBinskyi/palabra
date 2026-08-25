# Levels Fill the Инбокс (Plan 1 of 3) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Enabling a CEFR level imports the WHOLE level into the Инбокс (status `inbox`, nothing scheduled); disabling it takes back the untriaged words; re-enabling brings them back. The "level import bypasses the Inbox" exception is repealed.

**Architecture:** `LevelImportService` is rewritten around two verbs — `importLevel(level)` (whole level, one transaction, `UnitStatus.inbox`, `dueAt` null, no `IntroductionScheduler`, no cursors) and `removeLevel(level)` (hard-deletes untriaged catalog units of that level). A new `LevelImportRunner` moves the big import onto an isolate (the `SeedImportRunner` pattern — that file survives untouched until Plan 2 deletes it). Boot's `topUpIfNeeded` call disappears; the Levels screen and onboarding call the new verbs with determinate progress. Re-enable works through a revive path: a local lemma with NO unit rows at all gets a fresh inbox unit without re-copying.

**Tech Stack:** Flutter, Drift (sqlite), no state-management package, ARB l10n (`flutter gen-l10n`), tests against the real bundle + `AppDatabase.memory()`.

---

## Spec (owner decisions, 2026-08-25)

1. Toggle ON (Levels screen or onboarding) → **all** of that level's usable words land in the Инбокс as one transaction. No pacing, no scheduling — «nothing enters SRS without a decision» becomes universal again (the study-all-meanings confirmed batch remains the one user-confirmed direct-to-active path).
2. Toggle OFF → hard-delete that level's **untriaged** units: alive, `status == inbox`, provenance `Source(kind: catalogLevel, note: level)`. Promoted/studied/suspended units and units the user dismissed («Убрать» → soft-deleted) are NEVER touched.
3. Re-enable → re-import. Deduping rules: a bundle word whose lemma is local AND has any unit row (alive or dead) is `alreadyPresent` (so «Убрано» stays убрано); a local lemma with NO unit rows (the disable-removal leftovers) gets a fresh inbox unit on its first usable sense — no duplicate copy; a word dismissed with «я это уже знаю» (`dismissed_lemmas`) is skipped.
4. Gloss-less words are skipped (existing `sliceForLemmas` / `GlossText.isEmpty` rules).
5. The Levels screen shows «в инбоксе N» per level and reports what a toggle did; onboarding shows determinate progress and its reassurance goes back to promising that nothing gets scheduled.
6. `level_import_cursors` stays in the schema but is no longer read or written. No migration.
7. The textbook/seed pipeline is UNTOUCHED by this plan (Plan 2 deletes it); `frequency_rank` sorts are untouched (Plan 3).

## Conventions (enforced by tests and review)

- Never `DateTime.now()` — the injected `Clock`. Never write `deleted_at IS NULL` outside `app/lib/src/data/queries.dart` — compose `alive()`/`inInbox()`; a deliberate unfiltered join must say why in a comment.
- Comments state constraints/why; never narrate the change or reference plans/reviews.
- All commands run from `/Users/admin/Documents/dev/palabra/app`; flutter at `/opt/homebrew/Caskroom/flutter/3.47.0/flutter/bin/flutter`. `dart format` + `flutter analyze` on touched files before every commit. Commit messages end with `Co-Authored-By: Claude Fable 5 <noreply@anthropic.com>`.

## File Structure

| File | Change |
|---|---|
| `app/lib/src/data/seed/level_import_service.dart` | Full rewrite: `importLevel`/`removeLevel`, revive path, no cursors/topUp |
| `app/lib/src/data/seed/level_import_runner.dart` | **New** — isolate runner for `importLevel` |
| `app/lib/src/app.dart` | `LevelImportCall` typedef + `importLevel` field/param/default; delete boot top-up |
| `app/lib/src/data/vocabulary_repository.dart` | Add `inboxPerLevel()` |
| `app/lib/src/features/levels/levels_screen.dart` | Toggle → import/remove with progress + snackbars; «в инбоксе N»; copy |
| `app/lib/src/features/onboarding/onboarding_screen.dart` | `_startWithLevels` imports each picked level with progress; doc/copy |
| `app/lib/src/l10n/app_ru.arb` (+generated) | 4 new keys, 3 changed, 1 deleted |
| `app/test/level_import_service_test.dart` | Full rewrite (9 tests) |
| `app/test/levels_screen_test.dart`, `app/test/onboarding_screen_test.dart` | Semantics updates + `importLevel` override in harnesses |
| `app/test/copy_truthfulness_test.dart` | Reassurance test inverted |
| `docs/DECISIONS.md` | New dated entry repealing the bypass |

---

### Task 0: Branch

- [ ] **Step 0.1:**
```bash
cd /Users/admin/Documents/dev/palabra && git checkout -b feature/levels-to-inbox && git add docs/superpowers/plans/ && git commit -m "Plans: levels fill the inbox, textbook removal, subtitle frequency

Co-Authored-By: Claude Fable 5 <noreply@anthropic.com>"
```

---

### Task 1: `LevelImportService` rewrite

**Files:**
- Rewrite: `app/lib/src/data/seed/level_import_service.dart`
- Test: `app/test/level_import_service_test.dart` (full rewrite)

- [ ] **Step 1.1: Rewrite the test file** — replace the ENTIRE contents of `app/test/level_import_service_test.dart` with:

```dart
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/seed/level_import_service.dart';
import 'package:palabra/src/data/settings_repository.dart';
import 'package:palabra/src/data/vocabulary_repository.dart';
import 'package:palabra/src/domain/enrichment/local_dictionary_provider.dart';
import 'package:palabra/src/domain/promotion/introduction_scheduler.dart';
import 'package:palabra/src/domain/promotion/promotion_service.dart';
import 'package:palabra/src/domain/text/gloss_text.dart';
import 'package:palabra/src/domain/time/clock.dart';

/// Enabling a level fills the Инбокс — the WHOLE level, nothing scheduled.
///
/// Driven against the real bundle: the level counts, the gloss-less rows and
/// the dedupe keys are facts about the shipped artifact.
void main() {
  late BundledDictionary dictionary;
  late AppDatabase db;
  late FixedClock clock;
  late SettingsRepository settings;
  late LevelImportService import;
  late LocalDictionaryProvider provider;
  late CaptureRepository capture;
  late PromotionService promotion;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
    provider = LocalDictionaryProvider(dictionary);
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() async {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime(2026, 8, 25, 9));
    settings = SettingsRepository(db, clock: clock);
    await settings.ensureRow();
    import = LevelImportService(db, dictionary, clock: clock);
    capture = CaptureRepository(db, clock: clock);
    promotion = PromotionService(db, clock: clock, settings: settings);
  });

  tearDown(() => db.close());

  Future<List<LearningUnit>> allUnits() =>
      db.select(db.learningUnits).get();

  Future<List<LearningUnit>> catalogInboxUnits(String level) async {
    final u = db.learningUnits;
    final src = db.sources;
    final rows = await (db.select(u).join([
      innerJoin(src, src.learningUnitId.equalsExp(u.id)),
    ])..where(
            src.kind.equalsValue(SourceKind.catalogLevel) &
                src.note.equals(level),
          ))
        .get();
    return [for (final row in rows) row.readTable(u)];
  }

  group('importLevel', () {
    test('puts the whole level in the Инбокс and schedules nothing',
        () async {
      final result = await import.importLevel('A1');

      expect(result.unitsCreated, greaterThan(400),
          reason: 'A1 carries ~522 lemmas, minus gloss-less and unusable');
      final units = await allUnits();
      expect(units, hasLength(result.unitsCreated));
      for (final unit in units) {
        expect(unit.status, UnitStatus.inbox);
        expect(unit.dueAt, isNull,
            reason: 'null dueAt is what keeps the Инбокс out of every queue');
        expect(unit.fsrsState, FsrsState.fresh);
        expect(unit.reps, 0);
      }
      // The one claim this whole plan exists for.
      expect(
        await IntroductionScheduler(db, clock: clock).queuedCount(),
        0,
        reason: 'nothing enters SRS without a decision — no exceptions left',
      );
      // Provenance: one catalogLevel source per unit, note = the level code.
      expect(await catalogInboxUnits('A1'), hasLength(result.unitsCreated));
    });

    test('never creates a unit on a gloss-less sense', () async {
      await import.importLevel('A1');
      final rows = await (db.select(db.learningUnits).join([
        innerJoin(
          db.senses,
          db.senses.id.equalsExp(db.learningUnits.senseId),
        ),
      ])).get();
      for (final row in rows) {
        expect(GlossText.isEmpty(row.readTable(db.senses).gloss), isFalse);
      }
    });

    test('is idempotent: a second import adds nothing', () async {
      final first = await import.importLevel('A1');
      final second = await import.importLevel('A1');

      expect(second.unitsCreated, 0);
      expect(second.lemmasCopied, 0);
      expect(second.alreadyPresent, first.unitsCreated,
          reason: 'every usable word is now local and owned');
      expect(await allUnits(), hasLength(first.unitsCreated));
    });

    test('skips words dismissed with «я это уже знаю»', () async {
      final vocabulary = VocabularyRepository(db, clock: clock);
      // Dismiss the most frequent A1 word before importing.
      final top = dictionary
          .levelLemmas(cursorByLevel: const {'A1': 0}, limit: 1)
          .first;
      await vocabulary.dismiss(
        language: top['language'] as String,
        text: top['text'] as String,
        partOfSpeech: top['part_of_speech'] as String? ?? 'unknown',
      );

      final result = await import.importLevel('A1');

      expect(result.dismissed, 1);
      final words = await (db.select(db.lemmas)
            ..where((l) => l.word.equals(top['text'] as String)))
          .get();
      expect(words, isEmpty, reason: 'a dismissed word is not even copied');
    });

    test('a word the user already has counts as present, once', () async {
      final enrichment =
          (await provider.lookup('casa', lang: 'es', glossLang: 'ru'))!;
      await capture.captureSense(
        enrichment: enrichment,
        sense: enrichment.senses.first,
      );

      final result = await import.importLevel('A1');

      expect(result.alreadyPresent, greaterThanOrEqualTo(1));
      final casa = await (db.select(db.lemmas)
            ..where((l) => l.word.equals('casa')))
          .get();
      expect(casa, hasLength(1), reason: 'no duplicate lemma row');
    });

    test('reports determinate progress ending at the level total', () async {
      final ticks = <(int, int)>[];
      await import.importLevel(
        'A1',
        onProgress: (done, total) => ticks.add((done, total)),
      );
      expect(ticks, isNotEmpty);
      expect(ticks.last.$1, ticks.last.$2,
          reason: 'the last tick closes the bar');
      expect(ticks.last.$2, dictionary.levelCounts['A1']);
    });
  });

  group('removeLevel', () {
    test('takes back exactly the untriaged catalog words', () async {
      final imported = await import.importLevel('A1');

      final removed = await import.removeLevel('A1');

      expect(removed, imported.unitsCreated);
      expect(await allUnits(), isEmpty,
          reason: 'never-seen inbox rows are hard-deleted, not tombstoned');
      final lemmas = await db.select(db.lemmas).get();
      expect(lemmas, isNotEmpty,
          reason: 'reference rows stay — removal is about the decision, '
              'not the dictionary');
    });

    test('never touches promoted, dismissed or hand-captured words',
        () async {
      final imported = await import.importLevel('A1');
      final units = await allUnits();
      // One promoted (a commitment), one dismissed (a refusal) — both are
      // triage decisions removeLevel must respect.
      await promotion.promote([units[0].id]);
      await promotion.dismiss([units[1].id]);
      // And one word of the user's own, sitting in the same Инбокс.
      final enrichment =
          (await provider.lookup('llama', lang: 'es', glossLang: 'ru'))!;
      final own = await capture.captureSense(
        enrichment: enrichment,
        sense: enrichment.senses.first,
      );

      final removed = await import.removeLevel('A1');

      expect(removed, imported.unitsCreated - 2);
      final promoted = await (db.select(db.learningUnits)
            ..where((u) => u.id.equals(units[0].id)))
          .getSingle();
      expect(promoted.status, UnitStatus.active);
      final dismissed = await (db.select(db.learningUnits)
            ..where((u) => u.id.equals(units[1].id)))
          .getSingle();
      expect(dismissed.deletedAt, isNotNull,
          reason: '«Убрано» is a decision; it survives the toggle');
      final captured = await (db.select(db.learningUnits)
            ..where((u) => u.id.equals(own.learningUnitId)))
          .getSingle();
      expect(captured.status, UnitStatus.inbox,
          reason: 'no catalogLevel source — not this toggle\'s to remove');
    });

    test('re-enabling brings the removed words back, without re-copying',
        () async {
      final first = await import.importLevel('A1');
      await import.removeLevel('A1');
      final lemmasBefore = (await db.select(db.lemmas).get()).length;

      final second = await import.importLevel('A1');

      expect(second.unitsCreated, first.unitsCreated,
          reason: 'the revive path recreates the unit, not the lemma');
      expect(second.lemmasCopied, 0);
      expect((await db.select(db.lemmas).get()).length, lemmasBefore);
      for (final unit in await allUnits()) {
        expect(unit.status, UnitStatus.inbox);
        expect(unit.dueAt, isNull);
      }
    });

    test('a dismissed unit stays убрано across remove and re-import',
        () async {
      await import.importLevel('A1');
      final units = await allUnits();
      await promotion.dismiss([units.first.id]);
      await import.removeLevel('A1');

      await import.importLevel('A1');

      final still = await (db.select(db.learningUnits)
            ..where((u) => u.id.equals(units.first.id)))
          .getSingle();
      expect(still.deletedAt, isNotNull);
      // And no SECOND unit appeared on that word's senses.
      final s = db.senses;
      final u = db.learningUnits;
      final sense = await (db.select(s)
            ..where((row) => row.id.equals(still.senseId!)))
          .getSingle();
      final siblings = await (db.select(u).join([
        innerJoin(s, s.id.equalsExp(u.senseId)),
      ])..where(s.lemmaId.equals(sense.lemmaId)))
          .get();
      expect(siblings, hasLength(1));
    });
  });
}
```

- [ ] **Step 1.2: Run to verify it fails**

Run: `flutter test test/level_import_service_test.dart`
Expected: FAIL to compile — `The method 'importLevel' isn't defined for the type 'LevelImportService'`.

- [ ] **Step 1.3: Rewrite the service** — replace the ENTIRE contents of `app/lib/src/data/seed/level_import_service.dart` with:

```dart
import 'package:drift/drift.dart';
import 'package:sqlite3/sqlite3.dart' show Row;
import 'package:uuid/uuid.dart';

import '../../domain/text/gloss_text.dart';
import '../../domain/time/clock.dart';
import '../db/app_database.dart';
import '../db/tables.dart';
import '../dictionary/bundled_dictionary.dart';
import '../queries.dart';
import 'bundle_lemma_copier.dart';

/// Reports import progress: [done] of [total] level words considered.
typedef LevelImportProgress = void Function(int done, int total);

/// Fills the Инбокс from the CEFR level catalog — and empties it back.
///
/// Enabling a level imports the WHOLE level as untriaged Инбокс rows: status
/// `inbox`, `dueAt` null, nothing scheduled. «Nothing enters SRS without a
/// decision» has no exceptions left — the decision happens in the Инбокс,
/// with the same swipes, bulk promote and pace slider every other word gets.
///
/// [importLevel] is the testable core; `LevelImportRunner` is the isolate
/// plumbing the UI calls, because a whole level builds tens of thousands of
/// companions and the calling isolate owes the user a frame.
///
/// `level_import_cursors` is deliberately no longer read or written: a
/// whole-level import has no position to remember, and the dedupe below
/// answers every question the cursor used to. The table stays in the schema
/// because dropping a table is a migration this change does not need.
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

  /// Bundle rows fetched per round while walking the level.
  static const _fetchChunk = 256;

  /// Progress is reported roughly this many times, plus the closing tick.
  static const _progressEvery = 64;

  /// Imports every usable word of [level] into the Инбокс, one transaction.
  ///
  /// Per candidate, in global-frequency order:
  /// - dismissed with «я это уже знаю» → skipped, counted apart;
  /// - lemma already local WITH any unit row, alive or dead → skipped as
  ///   [LevelImportResult.alreadyPresent]. Dead units count on purpose:
  ///   «Убрать» was a decision, and re-enabling a level must not overturn it;
  /// - lemma already local with NO unit rows (what [removeLevel] leaves
  ///   behind) → a fresh inbox unit on its first usable sense, no re-copy;
  /// - unknown → copied via [copyBundleLemma] plus an inbox unit.
  ///
  /// Gloss-less words are dropped by `sliceForLemmas` (fresh copies) and by
  /// the same [GlossText.isEmpty] rule (revives): a card no exercise can ask
  /// about must not sit in a queue of decisions.
  Future<LevelImportResult> importLevel(
    String level, {
    LevelImportProgress? onProgress,
    DateTime? now,
  }) async {
    final at = now ?? clock.nowLocal();
    final importedAt = at.millisecondsSinceEpoch;
    final total = dictionary.levelCounts[level] ?? 0;

    return _db.transaction(() async {
      final knownKeys = await existingLemmaKeys(_db);
      final dismissedKeys = await dismissedLemmaKeys(_db);
      final localIdByKey = await _localLemmaIdsByKey();

      final fresh = <Row>[];
      final knownLemmaIds = <String>{};
      var dismissed = 0;
      var considered = 0;

      // The cursor map is in-memory paging state, nothing more: it starts at
      // zero and walks the whole level.
      final working = <String, int>{level: 0};
      while (true) {
        final page = dictionary
            .levelLemmas(cursorByLevel: working, limit: _fetchChunk)
            .toList();
        if (page.isEmpty) break;
        for (final lemma in page) {
          working[level] = lemma['freq_global'] as int;
          considered++;
          if (considered % _progressEvery == 0) {
            onProgress?.call(considered, total);
          }

          final key = lemmaKeyOf(
            language: lemma['language'] as String,
            text: lemma['text'] as String,
            partOfSpeech: lemma['part_of_speech'] as String? ?? 'unknown',
          );
          if (dismissedKeys.contains(key)) {
            dismissed++;
            continue;
          }
          if (knownKeys.contains(key)) {
            final localId = localIdByKey[key];
            if (localId != null) knownLemmaIds.add(localId);
            continue;
          }
          knownKeys.add(key);
          fresh.add(lemma);
        }
      }

      // Which known lemmas actually need a unit: none of their senses has any
      // unit row, alive or dead. A dead unit is a triage decision.
      final withUnits = await _lemmaIdsWithAnyUnit(knownLemmaIds);
      final reviveIds = knownLemmaIds.difference(withUnits);
      final reviveSense = await _firstUsableSenseFor(reviveIds);
      final alreadyPresent = knownLemmaIds.length - reviveSense.length;

      // Fresh copies, gloss-less dropped exactly as the bundle drops them.
      final slice = dictionary.sliceForLemmas(fresh);
      final examplesBySense = <String, List<Row>>{};
      for (final lemma in slice.lemmas) {
        for (final row in dictionary.examplesForLemma(
          lemma['id'] as String,
        )) {
          (examplesBySense[row['sense_id'] as String] ??= <Row>[]).add(row);
        }
      }

      final copies = BundleCopyBatch();
      final units = <LearningUnitsCompanion>[];
      final sources = <SourcesCompanion>[];

      void addUnit(String senseId) {
        final unitId = _uuid.v4();
        units.add(
          LearningUnitsCompanion.insert(
            id: unitId,
            kind: UnitKind.sense,
            senseId: Value(senseId),
            // Инбокс, and `dueAt` stays null: that is what keeps untriaged
            // words out of every queue. Promotion is the user's move.
            status: UnitStatus.inbox,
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
            // The level code, verbatim: the UI formats, data states — and
            // [removeLevel] selects on exactly this note.
            note: Value(level),
            createdAt: importedAt,
            updatedAt: importedAt,
          ),
        );
      }

      for (final lemma in slice.lemmas) {
        final bundleLemmaId = lemma['id'] as String;
        final unitSense = slice.firstUsableSense(bundleLemmaId);
        if (unitSense == null) continue;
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
        addUnit(copied.unitSenseId);
      }
      for (final senseId in reviveSense.values) {
        addUnit(senseId);
      }

      if (units.isNotEmpty || copies.lemmas.isNotEmpty) {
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

      onProgress?.call(total, total);

      return LevelImportResult(
        lemmasCopied: copies.lemmas.length,
        unitsCreated: units.length,
        alreadyPresent: alreadyPresent,
        dismissed: dismissed,
        importedAtMs: importedAt,
      );
    });
  }

  /// Takes back [level]'s untriaged words: alive Инбокс units carrying this
  /// level's `catalogLevel` source, hard-deleted with their sources.
  ///
  /// Hard, not soft: these rows were never reviewed and never chosen, and a
  /// tombstone for a row the user never saw is noise every query steps over
  /// forever — the same rule undo applies to units it created. Everything
  /// the user DID decide — promoted, suspended, dismissed, hand-captured —
  /// is out of reach by the `inInbox` + provenance guard. Reference rows
  /// (lemma, senses, examples, forms) stay; [importLevel]'s revive path is
  /// what makes re-enabling cheap.
  ///
  /// Returns how many units were removed.
  Future<int> removeLevel(String level) {
    return _db.transaction(() async {
      final u = _db.learningUnits;
      final src = _db.sources;
      final query = _db.selectOnly(u, distinct: true)
        ..join([innerJoin(src, src.learningUnitId.equalsExp(u.id))])
        ..addColumns([u.id])
        ..where(
          inInbox(u) &
              src.kind.equalsValue(SourceKind.catalogLevel) &
              src.note.equals(level),
        );
      final ids = [
        for (final row in await query.get()) row.read(u.id)!,
      ];
      if (ids.isEmpty) return 0;

      await (_db.delete(
        src,
      )..where((s) => s.learningUnitId.isIn(ids))).go();
      await (_db.delete(u)..where((unit) => unit.id.isIn(ids))).go();
      return ids.length;
    });
  }

  /// `language|text|part_of_speech` → local lemma id, for the revive path.
  Future<Map<String, String>> _localLemmaIdsByKey() async {
    final l = _db.lemmas;
    final query = _db.selectOnly(l)
      ..addColumns([l.id, l.language, l.word, l.partOfSpeech]);
    return {
      for (final row in await query.get())
        lemmaKeyOf(
          language: row.read(l.language)!,
          text: row.read(l.word)!,
          partOfSpeech: row.read(l.partOfSpeech)!,
        ): row.read(l.id)!,
    };
  }

  /// Local lemmas that have ANY unit row on any of their senses.
  ///
  /// The join is deliberately not filtered through `alive()`: a soft-deleted
  /// unit is a triage decision («Убрать»), and reviving it here would
  /// overturn the user — see [importLevel].
  Future<Set<String>> _lemmaIdsWithAnyUnit(Set<String> lemmaIds) async {
    if (lemmaIds.isEmpty) return const {};
    final s = _db.senses;
    final u = _db.learningUnits;
    final query = _db.selectOnly(s, distinct: true)
      ..join([innerJoin(u, u.senseId.equalsExp(s.id))])
      ..addColumns([s.lemmaId])
      ..where(s.lemmaId.isIn(lemmaIds));
    return {for (final row in await query.get()) row.read(s.lemmaId)!};
  }

  /// Lemma id → the sense its revived unit should point at: the first live
  /// sense, in `orderIndex` order, whose gloss something can be asked about.
  Future<Map<String, String>> _firstUsableSenseFor(
    Set<String> lemmaIds,
  ) async {
    if (lemmaIds.isEmpty) return const {};
    final s = _db.senses;
    final rows =
        await (_db.select(s)
              ..where((row) => alive(row) & row.lemmaId.isIn(lemmaIds))
              ..orderBy([(row) => OrderingTerm.asc(row.orderIndex)]))
            .get();
    final out = <String, String>{};
    for (final row in rows) {
      if (out.containsKey(row.lemmaId)) continue;
      if (GlossText.isEmpty(row.gloss)) continue;
      out[row.lemmaId] = row.id;
    }
    return out;
  }
}

/// What one [LevelImportService.importLevel] actually wrote.
class LevelImportResult {
  const LevelImportResult({
    required this.lemmasCopied,
    required this.unitsCreated,
    required this.alreadyPresent,
    required this.dismissed,
    required this.importedAtMs,
  });

  /// Lemmas copied out of the bundle this run. Smaller than [unitsCreated]
  /// when the revive path recreated units on lemmas already local.
  final int lemmasCopied;

  /// Инбокс units created — fresh copies plus revives.
  final int unitsCreated;

  /// Considered words the user already owns a decision on. Left untouched.
  final int alreadyPresent;

  /// Considered words put away with «я это уже знаю». Counted apart so the
  /// number can never be read as "you already had these".
  final int dismissed;

  /// The transaction timestamp all rows in this run were stamped with.
  final int importedAtMs;

  @override
  String toString() =>
      'LevelImportResult(copied: $lemmasCopied, units: $unitsCreated, '
      'alreadyPresent: $alreadyPresent, dismissed: $dismissed)';
}
```

- [ ] **Step 1.4: Run to verify it passes**

Run: `flutter test test/level_import_service_test.dart`
Expected: 10/10 PASS. NOTE: `topUpIfNeeded` callers (`app.dart`, `levels_screen.dart`, `onboarding_screen.dart`) will no longer compile — that is expected until Tasks 2–4; run ONLY this test file, not `flutter analyze`, at this step.

- [ ] **Step 1.5: Commit**

```bash
git add lib/src/data/seed/level_import_service.dart test/level_import_service_test.dart
git commit -m "Level import fills the Инбокс: whole level, no scheduling, honest removal"
```
(+ trailer.)

---

### Task 2: `LevelImportRunner` + `PalabraServices` wiring

**Files:**
- Create: `app/lib/src/data/seed/level_import_runner.dart`
- Modify: `app/lib/src/app.dart`

- [ ] **Step 2.1: Create the runner** — `app/lib/src/data/seed/level_import_runner.dart`:

```dart
import 'dart:isolate';

import '../db/app_database.dart';
import '../dictionary/bundled_dictionary.dart';
import 'level_import_service.dart';

/// Runs [LevelImportService.importLevel] on a short-lived background isolate.
///
/// The work that has to move off the UI isolate is not the SQL — drift runs
/// statements off-thread — it is everything around it: `BundledDictionary`
/// reads SYNCHRONOUSLY, and a whole level builds tens of thousands of
/// companion objects. On the isolate that owes the user a frame, that is a
/// visibly frozen screen at the moment the user just made a choice.
///
/// [LevelImportService.importLevel] is the testable half; this is the
/// plumbing.
class LevelImportRunner {
  LevelImportRunner(this._db, {required this.dictionaryPath});

  final AppDatabase _db;

  /// Where the unpacked bundle lives — `BundledDictionary.path`.
  ///
  /// A path rather than a [BundledDictionary]: sqlite3 handles are not
  /// sendable, so the isolate reopens the file itself and a string is the
  /// only thing that can cross.
  final String dictionaryPath;

  /// Imports [level] and reports progress on the calling isolate.
  Future<LevelImportResult> importLevel(
    String level, {
    LevelImportProgress? onProgress,
  }) async {
    final progressPort = ReceivePort();
    final subscription = progressPort.listen((message) {
      final tick = message as List<Object?>;
      onProgress?.call(tick[0]! as int, tick[1]! as int);
    });

    try {
      return await _db.computeWithDatabase(
        connect: (connection) => AppDatabase(executor: connection),
        computation: _isolateBody(
          path: dictionaryPath,
          level: level,
          sendPort: progressPort.sendPort,
        ),
      );
    } finally {
      await subscription.cancel();
      progressPort.close();
    }
  }

  /// Builds the closure that crosses to the isolate, in a body that can see
  /// nothing else.
  ///
  /// This indirection must not be inlined back into [importLevel]: Dart
  /// closures capture a shared CONTEXT, not individual variables, and the
  /// other closure in that body is the progress listener holding the
  /// caller's UI callback. A separate body creates a context holding exactly
  /// the three sendable parameters below — otherwise `Isolate.spawn` refuses
  /// with «object is unsendable».
  static Future<LevelImportResult> Function(AppDatabase) _isolateBody({
    required String path,
    required String level,
    required SendPort sendPort,
  }) {
    return (db) async {
      final dictionary = BundledDictionary.fromFile(path);
      try {
        return await LevelImportService(db, dictionary).importLevel(
          level,
          // Ints over a port, never the caller's callback: a closure that
          // reaches back into UI state cannot cross an isolate boundary.
          onProgress: (done, total) => sendPort.send([done, total]),
        );
      } finally {
        dictionary.dispose();
      }
    };
  }
}
```

- [ ] **Step 2.2: Wire it in `app/lib/src/app.dart`** — four edits:

(a) Add the import (alphabetically with the seed imports): `import 'data/seed/level_import_runner.dart';`

(b) Below the `SeedImportCall` typedef, add:

```dart
/// One level import, however it is executed.
///
/// A typedef for the same reason [SeedImportCall] is one: the isolate hop
/// cannot run against `AppDatabase.memory()`, so tests swap in
/// [LevelImportService.importLevel] directly.
typedef LevelImportCall =
    Future<LevelImportResult> Function(
      String level, {
      LevelImportProgress? onProgress,
    });
```
(add `import 'data/seed/level_import_service.dart';` — it is already imported.)

(c) Add the field + constructor param + `wire` param, mirroring `importSeed` exactly:
- ctor: `required this.importLevel,` next to `required this.importSeed,`
- field, next to `importSeed`'s:
```dart
  /// Imports one CEFR level into the Инбокс. See [LevelImportCall].
  final LevelImportCall importLevel;
```
- `wire` signature gains `LevelImportCall? importLevel,`
- in the `PalabraServices._` construction inside `wire`:
```dart
      importLevel:
          importLevel ??
          LevelImportRunner(
            db,
            dictionaryPath: dictionary.path,
          ).importLevel,
```

(d) DELETE the boot top-up block in `boot` (the `unawaited(() async { ... topUpIfNeeded ... }())` statement at ~lines 176–184, including its comment). There is no queue to feed anymore — a level import happens when the user toggles, and only then.

- [ ] **Step 2.3: Analyze the two files**

Run: `flutter analyze lib/src/data/seed/level_import_runner.dart lib/src/app.dart`
Expected: `app.dart` clean; the two screens still reference `topUpIfNeeded` — fixed in Tasks 3–4. If `app.dart` itself is clean, proceed.

- [ ] **Step 2.4: Commit**

```bash
git add lib/src/data/seed/level_import_runner.dart lib/src/app.dart
git commit -m "Level imports run on an isolate; boot stops feeding a queue that is gone"
```

---

### Task 3: l10n + `inboxPerLevel` + Levels screen

**Files:**
- Modify: `app/lib/src/l10n/app_ru.arb` (+ gen)
- Modify: `app/lib/src/data/vocabulary_repository.dart`
- Modify: `app/lib/src/features/levels/levels_screen.dart`
- Test: `app/test/levels_screen_test.dart`

- [ ] **Step 3.1: ARB changes.** In `app/lib/src/l10n/app_ru.arb`:

(a) Replace the value of `levelsEnableHint` (line ~955) with:
```json
  "levelsEnableHint": "Включите уровень — его слова попадут в инбокс. Что учить, решаете вы; выключение убирает неразобранные обратно.",
```
(b) DELETE the `levelsPacing` key and its `@levelsPacing` block (line ~975).
(c) After the `@levelsLearned` block, add:
```json
  "levelsInbox": "в инбоксе {count}",
  "@levelsInbox": {
    "description": "Second half of a level row's subtitle: words of this level sitting untriaged in the Инбокс. Zero is rendered — right after enabling, this number is the receipt.",
    "placeholders": {
      "count": {"type": "int"}
    }
  },
  "levelsImported": "{level}: {words} в инбоксе",
  "@levelsImported": {
    "description": "Snackbar after enabling a level. `words` arrives pre-pluralised from wordsCount.",
    "placeholders": {
      "level": {"type": "String"},
      "words": {"type": "String"}
    }
  },
  "levelsRemoved": "{level}: {words} убрано из инбокса",
  "@levelsRemoved": {
    "description": "Snackbar after disabling a level: only untriaged words left; everything decided stays.",
    "placeholders": {
      "level": {"type": "String"},
      "words": {"type": "String"}
    }
  },
  "levelsImporting": "{level}: {done} из {total}",
  "@levelsImporting": {
    "description": "Determinate progress under the busy level row and on onboarding — a whole level is seconds, not a flash.",
    "placeholders": {
      "level": {"type": "String"},
      "done": {"type": "int"},
      "total": {"type": "int"}
    }
  },
```
Run `flutter gen-l10n`. Expected: `levelsPacing` disappears from generated files; the analyzer will flag its use in `levels_screen.dart` — fixed below.

- [ ] **Step 3.2: `inboxPerLevel` in `app/lib/src/data/vocabulary_repository.dart`** — add directly after `learnedPerLevel` (same shape, one predicate different):

```dart
  /// Level code -> how many of its lemmas sit untriaged in the Инбокс.
  ///
  /// The levels screen's receipt: right after enabling a level this number
  /// is what proves the toggle did something, because «изучаются» honestly
  /// stays 0 until a word has actually been asked.
  Future<Map<String, int>> inboxPerLevel() async {
    final u = _db.learningUnits;
    final s = _db.senses;
    final l = _db.lemmas;
    final distinct = l.id.count(distinct: true);

    final query = _db.selectOnly(u)
      ..join([
        innerJoin(s, s.id.equalsExp(u.senseId) & alive(s)),
        innerJoin(l, l.id.equalsExp(s.lemmaId) & alive(l)),
      ])
      ..addColumns([l.level, distinct])
      ..where(inInbox(u) & l.level.isNotNull())
      ..groupBy([l.level]);

    return {
      for (final row in await query.get())
        row.read(l.level)!: row.read(distinct) ?? 0,
    };
  }
```

- [ ] **Step 3.3: Rewrite `app/lib/src/features/levels/levels_screen.dart`** — replace the whole file:

```dart
import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/settings_repository.dart';
import '../../diagnostics/error_log.dart';
import '../../domain/level/cefr_level.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_messenger.dart';
import '../../ui/palabra_scaffold.dart';

/// «Уровни» — the catalog channel's control panel.
///
/// Six checkboxes and two honest sentences. Enabling a level fills the
/// Инбокс with its words — nothing is scheduled, the user decides there —
/// and disabling takes the untriaged ones back. Progress here is two
/// numbers per level: «изучаются X из Y» (asked at least once) and
/// «в инбоксе N» (waiting for the decision); the dictionary screen keeps
/// its documented no-mastery-bars rule, so these numbers live on THIS
/// screen only.
class LevelsScreen extends StatefulWidget {
  const LevelsScreen({super.key});

  @override
  State<LevelsScreen> createState() => _LevelsScreenState();
}

class _LevelsScreenState extends State<LevelsScreen> {
  Set<String> _enabled = const {};
  Map<String, int> _learned = const {};
  Map<String, int> _inbox = const {};
  bool _loaded = false;

  /// The level a toggle is currently importing or removing. One at a time:
  /// two whole-level imports racing each other would interleave their
  /// dedupe reads.
  String? _busyLevel;
  int _done = 0;
  int _total = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    _load();
  }

  Future<void> _load() async {
    final services = AppScope.of(context);
    final settings = await services.settings.read();
    final learned = await services.vocabulary.learnedPerLevel();
    final inbox = await services.vocabulary.inboxPerLevel();
    if (!mounted) return;
    setState(() {
      _enabled = SettingsRepository.enabledLevelsOf(settings);
      _learned = learned;
      _inbox = inbox;
    });
  }

  Future<void> _toggle(String level, bool enable) async {
    if (_busyLevel != null) return;
    final services = AppScope.of(context);
    final l10n = AppLocalizations.of(context);
    final previous = _enabled;
    final next = {..._enabled};
    enable ? next.add(level) : next.remove(level);
    setState(() {
      _enabled = next;
      _busyLevel = level;
      _done = 0;
      _total = 0;
    });

    try {
      await services.settings.setEnabledLevels(next);
      if (enable) {
        final result = await services.importLevel(
          level,
          onProgress: (done, total) {
            if (!mounted) return;
            setState(() {
              _done = done;
              _total = total;
            });
          },
        );
        if (mounted) {
          PalabraMessenger.show(
            context,
            l10n.levelsImported(level, l10n.wordsCount(result.unitsCreated)),
          );
        }
      } else {
        final removed = await services.levelImport.removeLevel(level);
        if (mounted) {
          PalabraMessenger.show(
            context,
            l10n.levelsRemoved(level, l10n.wordsCount(removed)),
          );
        }
      }
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'level toggle');
      if (mounted) {
        // The checkbox must not claim a state the database refused.
        setState(() => _enabled = previous);
        try {
          await services.settings.setEnabledLevels(previous);
        } catch (_) {}
        if (mounted) PalabraMessenger.show(context, l10n.errorTitle);
      }
    } finally {
      if (mounted) setState(() => _busyLevel = null);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final services = AppScope.of(context);
    final totals = services.dictionary.levelCounts;

    return PalabraScreen(
      title: l10n.levelsTitle,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: PalabraSpacing.lg),
        children: [
          Text(l10n.levelsEnableHint, style: PalabraTypography.gloss),
          const SizedBox(height: PalabraSpacing.lg),
          for (final level in cefrLevels) ...[
            CheckboxListTile(
              key: ValueKey('level-$level'),
              value: _enabled.contains(level),
              onChanged: _busyLevel != null
                  ? null
                  : (v) => _toggle(level, v ?? false),
              title: Text(l10n.levelsCard(level, totals[level] ?? 0)),
              subtitle: Text(
                '${l10n.levelsLearned(_learned[level] ?? 0, totals[level] ?? 0)}'
                ' · ${l10n.levelsInbox(_inbox[level] ?? 0)}',
                style: PalabraTypography.label,
              ),
            ),
            if (_busyLevel == level) ...[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: PalabraSpacing.gutter,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.levelsImporting(level, _done, _total),
                      style: PalabraTypography.label,
                    ),
                    const SizedBox(height: PalabraSpacing.xs),
                    // Determinate, always: a whole level is seconds, and a
                    // spinner is the same screen for two of them and twenty.
                    LinearProgressIndicator(
                      value: _total > 0 ? _done / _total : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: PalabraSpacing.sm),
            ],
          ],
          const SizedBox(height: PalabraSpacing.xl),
          Text(l10n.levelsProvenance, style: PalabraTypography.gloss),
        ],
      ),
    );
  }
}
```

- [ ] **Step 3.4: Update `app/test/levels_screen_test.dart`.** Read the file first. Required changes:
- The harness's `PalabraServices.wire(...)` call gains `importLevel: (level, {onProgress}) => LevelImportService(db, dictionary).importLevel(level, onProgress: onProgress),` (add the `level_import_service.dart` import). This keeps the screen off the isolate in tests.
- `'toggling a level persists it and starts the feed'`: rename to `'toggling a level fills the Инбокс and reports it'`; after tapping the A1 checkbox and settling frames, assert: `SettingsRepository.enabledLevelsOf(await settings.read())` contains `'A1'`; the DB holds >0 inbox units (`select learning_units where status inbox` non-empty) and **zero** active units; the snackbar text `l10n.levelsImported('A1', l10n.wordsCount(N))` is on screen (read N from the DB count).
- Add one test `'disabling a level empties its untriaged words'`: enable A1 (through the same tap), pump, then tap the checkbox off; assert the DB has zero inbox units again and the `levelsRemoved` snackbar text appears.
- `'shows six level cards with bundle totals'` gains an assertion that each subtitle contains `l10n.levelsInbox(0)` before any toggle.
Follow the file's existing pump/finder idioms; do not use `pumpAndSettle`.

- [ ] **Step 3.5: Run**

Run: `flutter test test/levels_screen_test.dart test/level_import_service_test.dart test/vocabulary_repository_test.dart`
Expected: PASS. (`onboarding_screen.dart` still fails analyze until Task 4 — do not run whole-app analyze yet.)

- [ ] **Step 3.6: Commit**

```bash
git add lib/src/l10n lib/src/data/vocabulary_repository.dart lib/src/features/levels/levels_screen.dart test/levels_screen_test.dart
git commit -m "Levels screen: toggles fill and empty the Инбокс, with receipts"
```

---

### Task 4: Onboarding

**Files:**
- Modify: `app/lib/src/features/onboarding/onboarding_screen.dart`
- Modify: `app/lib/src/l10n/app_ru.arb` (+gen)
- Test: `app/test/onboarding_screen_test.dart`, `app/test/copy_truthfulness_test.dart`

- [ ] **Step 4.1: ARB copy.** Replace the two values:

```json
  "onboardingLevelsBody": "Можно начать с уровней: слова A1–C2, уровни оценены ИИ по частоте в субтитрах. Отметьте один или несколько — их слова попадут в инбокс.",
```
```json
  "onboardingReassurance": "Ничего не расписано заранее: слова уровней ждут в инбоксе, пока вы не решите их учить. Слова, пойманные из жизни, — тоже.",
```
Run `flutter gen-l10n`.

- [ ] **Step 4.2: Update `copy_truthfulness_test.dart`** — replace the `'the reassurance no longer promises that nothing gets scheduled'` test with:

```dart
    test('the reassurance promises the Инбокс, not a paced schedule', () {
      // Level words land untriaged in the Инбокс — nothing is scheduled
      // until the user promotes. The old sentence promised a daily drip,
      // which was true for the retired direct-to-queue feed and is false
      // now; a promise of pacing where there is no pacing is the same class
      // of lie in the other direction.
      expect(arb['onboardingReassurance'], contains('инбокс'));
      expect(arb['onboardingReassurance'], isNot(contains('в день')));
    });
```

- [ ] **Step 4.3: Onboarding screen.** In `app/lib/src/features/onboarding/onboarding_screen.dart`:

(a) Rewrite the class doc's last paragraph (the one beginning "The reassurance line is not decoration either") to:
```dart
/// The reassurance line is not decoration either: it answers what happens
/// right after either button is tapped. Nothing gets scheduled — a picked
/// level's words land in the Инбокс, where promotion stays the user's own
/// deliberate act, exactly as it is for words caught from life.
```

(b) Add state fields after `_picked`:
```dart
  /// The level currently importing, for the determinate progress line. The
  /// levels are imported one at a time, in CEFR order.
  String? _importing;
  int _done = 0;
  int _total = 0;
```

(c) Replace `_startWithLevels` with:
```dart
  /// Enables the picked levels and fills the Инбокс with their words.
  ///
  /// Sequential, with determinate progress: two whole-level imports racing
  /// each other would interleave their dedupe reads, and «A2: 640 из 1937»
  /// is the difference between a working screen and a frozen one.
  /// `onboardingSeen` flips only after every import committed, so a crash
  /// mid-way re-offers the gate rather than half a choice.
  Future<void> _startWithLevels() async {
    if (_busy) return;
    setState(() => _busy = true);
    final services = AppScope.of(context);
    try {
      await services.settings.setEnabledLevels(_picked);
      for (final level in cefrLevels) {
        if (!_picked.contains(level)) continue;
        setState(() {
          _importing = level;
          _done = 0;
          _total = 0;
        });
        await services.importLevel(
          level,
          onProgress: (done, total) {
            if (!mounted) return;
            setState(() {
              _done = done;
              _total = total;
            });
          },
        );
      }
      await services.settings.setOnboardingSeen(value: true);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'onboarding levels');
      if (!mounted) return;
      PalabraMessenger.show(context, AppLocalizations.of(context).errorTitle);
      setState(() {
        _busy = false;
        _importing = null;
      });
    }
  }
```

(d) In `build`, after the `OutlinedButton` with `onboardingLevelsStart`, add the progress block:
```dart
          if (_importing case final level?) ...[
            const SizedBox(height: PalabraSpacing.sm),
            Text(
              l10n.levelsImporting(level, _done, _total),
              style: PalabraTypography.label,
            ),
            const SizedBox(height: PalabraSpacing.xs),
            LinearProgressIndicator(
              value: _total > 0 ? _done / _total : null,
            ),
          ],
```

- [ ] **Step 4.4: Update `app/test/onboarding_screen_test.dart`.** Read it first. Required changes:
- Harness `wire(...)` gains the same `importLevel:` override as Step 3.4.
- `'checking A1 and starting enables exactly A1 and fills the …'` — rewrite the assertion half: after tapping start and pumping, assert `enabledLevelsOf == {'A1'}`, `onboardingSeen == true`, inbox unit count > 400, and `IntroductionScheduler(db).queuedCount() == 0` (import `introduction_scheduler.dart`). Rename to `'checking A1 and starting enables exactly A1 and fills the Инбокс'`.
- `'the reassurance line is on screen'` — the string changed; if the test finds by key text, it keeps passing; fix only if it asserted old wording.

- [ ] **Step 4.5: Full verify for this plan**

Run: `flutter analyze` (whole app — everything must compile now) and `flutter test test/onboarding_screen_test.dart test/copy_truthfulness_test.dart test/levels_screen_test.dart test/level_import_service_test.dart test/navigation_test.dart test/inbox_screen_test.dart`
Expected: analyze clean; all listed suites pass. If `navigation_test.dart` or others fail on the removed boot top-up or changed copy, fix the specific assertion the failure names (report it), never by weakening intent.

- [ ] **Step 4.6: Commit**

```bash
git add lib/src/features/onboarding/onboarding_screen.dart lib/src/l10n test/onboarding_screen_test.dart test/copy_truthfulness_test.dart
git commit -m "Onboarding fills the Инбокс and says so"
```

---

### Task 5: Decision log + full suite

- [ ] **Step 5.1:** In `/Users/admin/Documents/dev/palabra/docs/DECISIONS.md`, insert as the newest dated entry (after the "Two decisions the owner still has to make" block):

```markdown
## 2026-08-25 — Levels fill the Инбокс: the bypass is repealed

**Decision:** Enabling a CEFR level imports the WHOLE level into the Инбокс — status
`inbox`, nothing scheduled — and disabling it hard-removes the still-untriaged words
(everything the user decided — promoted, suspended, «убрано» — survives; re-enabling
brings the removed words back). This reverses 2026-08-19's «enabling a level IS the
triage decision»: real usage showed the queue-feed model and the Инбокс fighting each
other over who owns the decision, and the owner chose the Инбокс. «Nothing enters SRS
without a decision» is universal again; the one deliberate direct-to-active path left
is «Учить все значения», which runs through its own confirm sheet. The paced top-up,
its cursors and the boot feed are gone; `level_import_cursors` stays in the schema,
unread.

---
```

- [ ] **Step 5.2:** `dart format lib test`, `flutter analyze`, full `flutter test`. Expected: 0 failures (count will differ from 815 — this plan rewrote one suite). Investigate any failure; report pre-existing ones as such.

- [ ] **Step 5.3: Commit**

```bash
git add -A && git commit -m "Log the repeal of the level-import Inbox bypass"
```

---

## Out of scope (Plans 2–3)

Textbook/seed removal (importer, runner, settings section, links, «Из учебника» chip, dead l10n) — Plan 2. `frequency_rank` → `freq_global` re-keying and «в субтитрах» copy — Plan 3.
