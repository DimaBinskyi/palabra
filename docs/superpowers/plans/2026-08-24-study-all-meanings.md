# Batch «Учить все значения» (Study All Meanings) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let the user select words (some or all) in the Инбокс and «Словарь» — or press one button on a word card — and put **every meaning** of those words into active study in one undoable gesture.

**Architecture:** One new batch write on `PromotionService` (`promoteAllMeanings`) that, in a single transaction, resolves lemma ids → live senses → creates missing units directly `active` (collected into the existing-but-unused `TriageAction.createdUnitIds`), promotes inbox units, resumes suspended units, revives soft-deleted sense units, reserves paced introduction slots once, and returns one `PromoteAction`. Undo works for free via the existing `undoIn`. On top of it: a two-step confirm sheet (clone of `BulkPromoteSheet`'s shape), a third button + select-all on the Инбокс selection bar, brand-new multi-select on «Словарь» (long-press pattern copied from the Инбокс, select-all = *everything matching the current filter+search* via a new id-only query), and a per-word button on the word card.

**Tech Stack:** Flutter, Drift (sqlite), no state-management package (`AppScope` InheritedWidget + Drift streams), ARB l10n (Russian only), `flutter_test` against the real bundled dictionary + in-memory user DB.

---

## Spec (agreed 2026-08-24, grill-me session)

1. **Invariant:** after the action, every *usable* meaning of a selected word is `active`. Never-studied senses get units created **directly active** (level-import precedent — the selection gesture is the decision); inbox units promoted; **suspended units resumed** (user's explicit choice, against the recommendation — undo restores them to suspended via snapshots); soft-deleted sense units revived in place (required by the partial unique index; matches `CaptureRepository._ensureUnit`).
2. **Gloss-less senses skipped** (`GlossText.isEmpty`) — no exercise can ask about them (same filter as seed/level import).
3. Conjugation and phrase units untouched. The es→ru `mcRecognition` ineligibility for multi-meaning words is accepted **silently** (existing documented engine trade-off).
4. **Entry points:** (a) Инбокс selection bar — third button, existing «В словарь» keeps its one-sense semantics; (b) «Словарь» — new multi-select, bar with only this action; (c) word card — «Учить все значения» button when ≥2 usable senses are not active (instant + snackbar undo, no sheet).
5. **Select-all:** Инбокс (all loaded ids — trivially, they're all in memory) and «Словарь» (all lemmas matching current filter + search, via a new id-only repository query, NOT just loaded pages).
6. **Confirm sheet** («Разобрать всё» pattern): «M слов · N значений к изучению», pace slider 5–50 writing `dailyNewUnitLimit` BEFORE promoting, honest result step read off `PromoteAction`, untimed in-sheet undo. Zero-plan → «Все значения уже изучаются», confirm hidden.
7. **Ordering:** introduction slots follow display order of words; senses by `orderIndex` within each word.
8. One `PromoteAction` per gesture; pure/runner isolate split respected (batches of 200+ hop to an isolate). No schema migration.

## Codebase conventions you MUST respect

- **Never `DateTime.now()`** — the injected `Clock` only (`domain/time/clock.dart`).
- **Never write `deleted_at IS NULL` outside `lib/src/data/queries.dart`** — compose `alive()` / `inInbox()` / `inDictionary()` / `isSuspended()`.
- **Never call a `...In(db, ...)` static from inside a transaction** — the pure/runner split in `PromotionService` is load-bearing (drift deadlocks on `computeWithDatabase` inside a transaction).
- Bulk action = ONE `TriageAction` with many snapshots. Undo restores `updatedAt` VERBATIM.
- All UI copy is Russian, in `app/lib/src/l10n/app_ru.arb`, regenerated with `flutter gen-l10n`.
- Action bars are `Wrap`, not `Row` (text-scale overflow).
- Tests drive the REAL bundle (`assets/dictionary/dictionary.sqlite`) + `AppDatabase.memory()`. Widget tests never use `pumpAndSettle` (blinking caret never settles) — use bounded `pumpFrames`.

## File Structure

| File | Change |
|---|---|
| `app/lib/src/domain/promotion/promotion_service.dart` | Add `promoteAllMeanings`, `planAllMeanings`, statics `promoteAllMeaningsIn`, `planAllMeaningsIn`, `_meaningTargets`, class `AllMeaningsRequest`, private `_MeaningTarget` |
| `app/lib/src/data/triage_repository.dart` | Add `lemmaIdsForUnits(List<String>)` |
| `app/lib/src/data/vocabulary_repository.dart` | Add `collectionLemmaIds({filter, sort, search})` |
| `app/lib/src/l10n/app_ru.arb` | 8 new keys |
| `app/lib/src/features/vocabulary/study_all_meanings_sheet.dart` | **New** — `StudyAllMeaningsSheet` + `StudyAllMeaningsResult` |
| `app/lib/src/features/vocabulary/word_card_screen.dart` | «Учить все значения» button + handler |
| `app/lib/src/features/vocabulary/dictionary_screen.dart` | Multi-select on `_CollectionList` + selection bar + select-all; `_CollectionRow` gains selection props |
| `app/lib/src/features/inbox/inbox_screen.dart` | Third bar button, select-all app-bar action, handler |
| `app/test/promote_all_meanings_test.dart` | **New** — engine + both repository queries |
| `app/test/study_all_meanings_ui_test.dart` | **New** — word card, dictionary flow, inbox flow |

All commands below run from `/Users/admin/Documents/dev/palabra/app` unless stated.

---

### Task 0: Feature branch

- [ ] **Step 0.1: Create the branch**

```bash
cd /Users/admin/Documents/dev/palabra && git checkout -b feature/study-all-meanings
```

Expected: `Switched to a new branch 'feature/study-all-meanings'`

---

### Task 1: Engine — `PromotionService.promoteAllMeanings`

**Files:**
- Modify: `app/lib/src/domain/promotion/promotion_service.dart`
- Test: `app/test/promote_all_meanings_test.dart` (new)

- [ ] **Step 1.1: Write the failing tests**

Create `app/test/promote_all_meanings_test.dart`:

```dart
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/queries.dart';
import 'package:palabra/src/data/settings_repository.dart';
import 'package:palabra/src/domain/enrichment/local_dictionary_provider.dart';
import 'package:palabra/src/domain/promotion/promotion_service.dart';
import 'package:palabra/src/domain/text/gloss_text.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:uuid/uuid.dart';

/// «Учить все значения»: one gesture that makes EVERY usable meaning of a word
/// active — creating, promoting, resuming and reviving as needed, undoable as
/// one action.
///
/// Driven against the REAL bundle, like promotion_service_test: the fact that
/// `hablar` carries several senses is a fact about the shipped artifact.
void main() {
  late BundledDictionary dictionary;
  late LocalDictionaryProvider provider;
  late AppDatabase db;
  late FixedClock clock;
  late CaptureRepository capture;
  late SettingsRepository settings;
  late PromotionService promotion;

  /// Local start of the review day the fixed clock sits in — day offset 0.
  final dayStart = DateTime(2026, 8, 14, 4).millisecondsSinceEpoch;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
    provider = LocalDictionaryProvider(dictionary);
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() async {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime(2026, 8, 14, 9));
    capture = CaptureRepository(db, clock: clock);
    settings = SettingsRepository(db, clock: clock);
    await settings.ensureRow();
    promotion = PromotionService(db, clock: clock, settings: settings);
  });

  tearDown(() => db.close());

  Future<CaptureResult> captureWord(String word) async {
    final enrichment = (await provider.lookup(
      word,
      lang: 'es',
      glossLang: 'ru',
    ))!;
    return capture.captureSense(
      enrichment: enrichment,
      sense: enrichment.senses.first,
    );
  }

  Future<LearningUnit> unit(String id) =>
      (db.select(db.learningUnits)..where((u) => u.id.equals(id))).getSingle();

  Future<List<Sense>> sensesOf(String lemmaId) =>
      (db.select(db.senses)
            ..where((s) => s.lemmaId.equals(lemmaId))
            ..orderBy([(s) => OrderingTerm.asc(s.orderIndex)]))
          .get();

  Future<List<LearningUnit>> senseUnitsOf(String lemmaId) async {
    final senses = await sensesOf(lemmaId);
    final ids = [for (final s in senses) s.id];
    return (db.select(db.learningUnits)..where((u) => u.senseId.isIn(ids)))
        .get();
  }

  group('promoteAllMeanings', () {
    test('creates an active unit for every usable sense of an inbox word',
        () async {
      final hablar = await captureWord('hablar');

      final action = await promotion.promoteAllMeanings([hablar.lemmaId]);

      final senses = await sensesOf(hablar.lemmaId);
      final usable = [
        for (final s in senses)
          if (!GlossText.isEmpty(s.gloss)) s,
      ];
      // The whole point of the feature needs a multi-sense word.
      expect(usable.length, greaterThan(1),
          reason: 'hablar must have several usable senses in the bundle');

      final units = await senseUnitsOf(hablar.lemmaId);
      expect(units, hasLength(usable.length));
      for (final u in units) {
        expect(u.status, UnitStatus.active);
        expect(u.deletedAt, isNull);
        expect(u.dueAt, isNotNull);
        // FSRS is initialised from the FIRST GRADE, never fabricated here.
        expect(u.fsrsState, FsrsState.fresh);
        expect(u.reps, 0);
        expect(u.fsrsStability, 0);
      }

      // ONE action: the captured inbox unit as a snapshot, the rest created.
      expect(action.before, hasLength(1));
      expect(action.before.single.id, hablar.learningUnitId);
      expect(action.before.single.status, UnitStatus.inbox);
      expect(action.createdUnitIds, hasLength(usable.length - 1));
      expect(action.firstDueAt, dayStart);
      // Promotion is not a review.
      expect(await db.select(db.reviewLogs).get(), isEmpty);
    });

    test('slot order follows caller order of lemmas, then orderIndex',
        () async {
      await settings.setDailyNewUnitLimit(1);
      final casa = await captureWord('casa');
      final hablar = await captureWord('hablar');

      await promotion.promoteAllMeanings([hablar.lemmaId, casa.lemmaId]);

      final senseById = {
        for (final s in await sensesOf(hablar.lemmaId)) s.id: s,
      };
      final hablarUnits = await senseUnitsOf(hablar.lemmaId)
        ..sort(
          (a, b) => senseById[a.senseId]!.orderIndex
              .compareTo(senseById[b.senseId]!.orderIndex),
        );
      // hablar was named first, so its sense 0 takes day offset 0 and each
      // following sense the next day (limit 1/day makes the order readable).
      expect(hablarUnits.first.dueAt, dayStart);
      expect(hablarUnits[1].dueAt, dayStart + kMsPerDay);

      final lastHablar = hablarUnits
          .map((u) => u.dueAt!)
          .reduce((a, b) => a > b ? a : b);
      for (final u in await senseUnitsOf(casa.lemmaId)) {
        expect(u.dueAt! > lastHablar, isTrue,
            reason: 'casa was named second, so all its slots come after');
      }
    });

    test('resumes suspended units and leaves active ones untouched', () async {
      final hablar = await captureWord('hablar');
      await promotion.promote([hablar.learningUnitId]);
      await promotion.suspend([hablar.learningUnitId]);

      final action = await promotion.promoteAllMeanings([hablar.lemmaId]);

      expect((await unit(hablar.learningUnitId)).status, UnitStatus.active);
      final suspended =
          action.before.where((s) => s.id == hablar.learningUnitId);
      expect(suspended.single.status, UnitStatus.suspended,
          reason: 'undo needs to put it back to suspended, not inbox');

      // Everything is active now: a second run is a guarded no-op.
      final again = await promotion.promoteAllMeanings([hablar.lemmaId]);
      expect(again.isEmpty, isTrue);
    });

    test('revives a dismissed sense unit in place; undo re-dismisses it',
        () async {
      final casa = await captureWord('casa');
      await promotion.dismiss([casa.learningUnitId]);

      final action = await promotion.promoteAllMeanings([casa.lemmaId]);

      final revived = await unit(casa.learningUnitId);
      expect(revived.deletedAt, isNull);
      expect(revived.status, UnitStatus.active);

      await promotion.undo(action);

      final back = await unit(casa.learningUnitId);
      expect(back.deletedAt, isNotNull);
      expect(back.status, UnitStatus.inbox,
          reason: 'dismiss leaves status alone; undo must restore verbatim');
      // Units the action created are hard-deleted, not tombstoned.
      final units = await senseUnitsOf(casa.lemmaId);
      expect(units.map((u) => u.id), [casa.learningUnitId]);
    });

    test('skips senses with no usable gloss', () async {
      final casa = await captureWord('casa');
      final now = clock.nowMs();
      final glosslessId = const Uuid().v4();
      await db.into(db.senses).insert(
            SensesCompanion.insert(
              id: glosslessId,
              lemmaId: casa.lemmaId,
              gloss: '',
              orderIndex: const Value(99),
              dataSource: DataSource.user,
              createdAt: now,
              updatedAt: now,
            ),
          );

      await promotion.promoteAllMeanings([casa.lemmaId]);

      final units = await senseUnitsOf(casa.lemmaId);
      expect(units.map((u) => u.senseId), isNot(contains(glosslessId)));
    });

    test('planAllMeanings reports exactly what the write then does', () async {
      final hablar = await captureWord('hablar');

      final planned = await promotion.planAllMeanings([hablar.lemmaId]);
      final action = await promotion.promoteAllMeanings([hablar.lemmaId]);

      expect(planned, greaterThan(1));
      expect(action.before.length + action.createdUnitIds.length, planned);
      expect(await promotion.planAllMeanings([hablar.lemmaId]), 0,
          reason: 'everything is active now — the plan must say so');
    });

    test('an empty selection is a no-op, not a crash', () async {
      expect((await promotion.promoteAllMeanings([])).isEmpty, isTrue);
      expect(await promotion.planAllMeanings([]), 0);
    });

    test('undo is a full round trip', () async {
      final hablar = await captureWord('hablar');
      final unitsBefore = (await db.select(db.learningUnits).get()).length;
      final inboxBefore = await unit(hablar.learningUnitId);

      final action = await promotion.promoteAllMeanings([hablar.lemmaId]);
      await promotion.undo(action);

      expect((await db.select(db.learningUnits).get()).length, unitsBefore);
      final restored = await unit(hablar.learningUnitId);
      expect(restored.status, UnitStatus.inbox);
      expect(restored.dueAt, isNull);
      // Verbatim, not re-stamped — an undone action leaves no trace.
      expect(restored.updatedAt, inboxBefore.updatedAt);
    });
  });
}
```

- [ ] **Step 1.2: Run the tests to verify they fail**

Run: `flutter test test/promote_all_meanings_test.dart`
Expected: FAIL to compile — `The method 'promoteAllMeanings' isn't defined for the type 'PromotionService'`.

- [ ] **Step 1.3: Implement the engine**

In `app/lib/src/domain/promotion/promotion_service.dart`:

**(a)** Add two imports below the existing ones (`import 'dart:math' as math;` and the drift/foundation imports already exist):

```dart
import 'package:uuid/uuid.dart';
```
(place it with the package imports, after `package:flutter/foundation.dart`), and with the relative imports:
```dart
import '../text/gloss_text.dart';
```

**(b)** Add the public API to the `PromotionService` class, directly after the `undo` method (after line ~119):

```dart
  /// «Учить все значения» — every usable meaning of [lemmaIds] becomes active.
  ///
  /// Per sense, in the caller's lemma order then `orderIndex`: a sense with no
  /// unit gets one created DIRECTLY active — the level-import exception,
  /// deliberately extended, because selecting the word and confirming the
  /// sheet IS the decision the inbox exists to collect. An inbox unit is
  /// promoted, a suspended one resumed, and a soft-deleted one revived in
  /// place (the partial unique index on `sense_id` does not exempt dead rows,
  /// and this is also what the word card's own per-sense promote does).
  /// Senses whose gloss is empty are skipped: no exercise can render them, so
  /// a unit would burn an introduction slot on a question the app cannot ask.
  ///
  /// Returns ONE action. [TriageAction.createdUnitIds] carries the units this
  /// call brought into existence, which is exactly what [undoIn] hard-deletes
  /// — so the whole gesture reverses through the ordinary [undo].
  Future<PromoteAction> promoteAllMeanings(List<String> lemmaIds) async {
    final ids = List.of(lemmaIds);
    // The unit count is unknowable from lemma ids alone, and the isolate
    // decision needs it — one cheap read before the write.
    final planned = await planAllMeanings(ids);
    final settings = await _settings.read();
    final request = AllMeaningsRequest(
      lemmaIds: ids,
      nowMs: clock.nowMs(),
      dailyLimit: settings.dailyNewUnitLimit,
      cutoffHour: settings.dayCutoffHour,
    );
    return _run(planned, (db) => promoteAllMeaningsIn(db, request));
  }

  /// How many meanings [promoteAllMeanings] would act on.
  ///
  /// The confirm sheet's honest count, computed by the SAME resolution the
  /// write uses — the sheet can never promise a number the transaction then
  /// contradicts.
  Future<int> planAllMeanings(List<String> lemmaIds) =>
      planAllMeaningsIn(_db, List.of(lemmaIds));
```

**(c)** Add the pure half, directly after `promoteIn` (after line ~216):

```dart
  /// The read half of «Учить все значения», shared by plan and write.
  static Future<int> planAllMeaningsIn(
    AppDatabase db,
    List<String> lemmaIds,
  ) async => (await _meaningTargets(db, lemmaIds)).length;

  /// Activates every usable meaning of the request's lemmas in one transaction.
  ///
  /// NEVER call this from inside a transaction — see [promoteIn]. Same three
  /// load-bearing phases: resolve + snapshot before anything is written,
  /// reserve slots from the live queue count before this transaction adds to
  /// it, then one batch of writes.
  static Future<PromoteAction> promoteAllMeaningsIn(
    AppDatabase db,
    AllMeaningsRequest request,
  ) {
    return db.transaction(() async {
      final targets = await _meaningTargets(db, request.lemmaIds);
      if (targets.isEmpty) return const PromoteAction(before: []);

      final before = <UnitSnapshot>[];
      var introductions = 0;
      for (final target in targets) {
        final unit = target.unit;
        if (unit == null) {
          introductions++;
        } else {
          before.add(UnitSnapshot.of(unit));
          if (_isUnstudied(unit)) introductions++;
        }
      }

      final slots = await IntroductionScheduler(db).reserve(
        introductions,
        dailyLimit: request.dailyLimit,
        now: DateTime.fromMillisecondsSinceEpoch(request.nowMs),
        cutoffHour: request.cutoffHour,
      );

      const uuid = Uuid();
      var slot = 0;
      final createdIds = <String>[];
      final dueAts = <int>[];

      await db.batch((batch) {
        for (final target in targets) {
          final unit = target.unit;
          if (unit == null) {
            final id = uuid.v4();
            createdIds.add(id);
            final dueAt = slots[slot++];
            dueAts.add(dueAt);
            batch.insert(
              db.learningUnits,
              LearningUnitsCompanion.insert(
                id: id,
                kind: UnitKind.sense,
                senseId: Value(target.sense.id),
                // Directly active — see [promoteAllMeanings]. No Source row:
                // the word itself was captured long ago and carries one; a
                // sibling meaning taken up from the word card gets none
                // either.
                status: UnitStatus.active,
                dueAt: Value(dueAt),
                createdAt: request.nowMs,
                updatedAt: request.nowMs,
              ),
            );
            continue;
          }

          final dueAt = _isUnstudied(unit)
              ? slots[slot++]
              // A resumed unit keeps its memory and comes back NOW — same
              // sentence as [promoteIn].
              : math.max(unit.dueAt ?? request.nowMs, request.nowMs);
          dueAts.add(dueAt);
          batch.update(
            db.learningUnits,
            LearningUnitsCompanion(
              status: const Value(UnitStatus.active),
              dueAt: Value(dueAt),
              // Revives a dismissed sense unit in place. For a live unit this
              // writes null over null; for a dead one, its snapshot carries
              // the old `deletedAt`, so undo re-dismisses it exactly.
              deletedAt: const Value(null),
              // FSRS columns ABSENT on purpose — see [promoteIn].
              updatedAt: Value(request.nowMs),
            ),
            where: (u) => u.id.equals(unit.id),
          );
        }
      });

      return PromoteAction(
        before: before,
        createdUnitIds: createdIds,
        firstDueAt: dueAts.reduce(math.min),
        lastDueAt: dueAts.reduce(math.max),
      );
    });
  }

  /// Resolves [lemmaIds] to the senses the batch will act on, in slot order.
  ///
  /// Skipped and therefore absent: gloss-less senses (unaskable), and senses
  /// whose unit is alive and already active (nothing to do — and keeping them
  /// out is what makes the plan count and `before.length` honest).
  ///
  /// The unit join is deliberately NOT filtered to alive rows: a dismissed
  /// sense unit must be found and revived, because inserting past it violates
  /// the partial unique index on `sense_id`.
  static Future<List<_MeaningTarget>> _meaningTargets(
    AppDatabase db,
    List<String> lemmaIds,
  ) async {
    if (lemmaIds.isEmpty) return const [];
    final s = db.senses;
    final u = db.learningUnits;

    final rows = await (db.select(s).join([
      leftOuterJoin(u, u.senseId.equalsExp(s.id)),
    ])..where(alive(s) & s.lemmaId.isIn(lemmaIds))).get();

    final position = {
      for (var i = 0; i < lemmaIds.length; i++) lemmaIds[i]: i,
    };
    final targets = <_MeaningTarget>[];
    for (final row in rows) {
      final sense = row.readTable(s);
      final unit = row.readTableOrNull(u);
      if (GlossText.isEmpty(sense.gloss)) continue;
      if (unit != null &&
          unit.deletedAt == null &&
          unit.status == UnitStatus.active) {
        continue;
      }
      targets.add(_MeaningTarget(sense: sense, unit: unit));
    }
    // Caller's lemma order becomes the introduction order — same contract as
    // [PromotionRequest.unitIds] — and `orderIndex` orders meanings inside a
    // word, because sense 0 is the meaning the user most likely wants first.
    targets.sort((a, b) {
      final byLemma = position[a.sense.lemmaId]!
          .compareTo(position[b.sense.lemmaId]!);
      if (byLemma != 0) return byLemma;
      return a.sense.orderIndex.compareTo(b.sense.orderIndex);
    });
    return targets;
  }
```

**(d)** Add at the very bottom of the file (after the `PromotionRequest` class):

```dart
/// Everything [PromotionService.promoteAllMeaningsIn] needs, and nothing that
/// cannot cross an isolate boundary — same contract as [PromotionRequest].
@immutable
class AllMeaningsRequest {
  const AllMeaningsRequest({
    required this.lemmaIds,
    required this.nowMs,
    required this.dailyLimit,
    required this.cutoffHour,
  });

  /// In the order the caller wants the words introduced.
  final List<String> lemmaIds;

  final int nowMs;

  /// `AppSettings.dailyNewUnitLimit`.
  final int dailyLimit;

  /// `AppSettings.dayCutoffHour`.
  final int cutoffHour;
}

/// One sense the batch will act on, with its unit if any — including a
/// soft-deleted one, which is revived rather than duplicated.
class _MeaningTarget {
  const _MeaningTarget({required this.sense, this.unit});

  final Sense sense;
  final LearningUnit? unit;
}
```

- [ ] **Step 1.4: Run the tests to verify they pass**

Run: `flutter test test/promote_all_meanings_test.dart`
Expected: all tests in group `promoteAllMeanings` PASS.

- [ ] **Step 1.5: Make sure nothing existing broke**

Run: `flutter test test/promotion_service_test.dart test/introduction_scheduler_test.dart test/soft_delete_test.dart`
Expected: PASS.

- [ ] **Step 1.6: Commit**

```bash
git add lib/src/domain/promotion/promotion_service.dart test/promote_all_meanings_test.dart
git commit -m "Engine for study-all-meanings: one transaction, one undoable action"
```

---

### Task 2: `TriageRepository.lemmaIdsForUnits`

**Files:**
- Modify: `app/lib/src/data/triage_repository.dart`
- Test: `app/test/promote_all_meanings_test.dart` (append)

- [ ] **Step 2.1: Write the failing test**

Append a new top-level `group` inside `main()` of `app/test/promote_all_meanings_test.dart` (after the `promoteAllMeanings` group), and add the import `import 'package:palabra/src/data/triage_repository.dart';` to the file's import block:

```dart
  group('lemmaIdsForUnits', () {
    test('maps unit ids to distinct lemma ids in the given order', () async {
      final casa = await captureWord('casa');
      final hablar = await captureWord('hablar');
      final triage = TriageRepository(db);

      final ids = await triage.lemmaIdsForUnits([
        hablar.learningUnitId,
        casa.learningUnitId,
        hablar.learningUnitId, // duplicate must collapse
        'no-such-unit', // and garbage must be skipped
      ]);

      expect(ids, [hablar.lemmaId, casa.lemmaId]);
      expect(await triage.lemmaIdsForUnits([]), isEmpty);
    });
  });
```

- [ ] **Step 2.2: Run to verify it fails**

Run: `flutter test test/promote_all_meanings_test.dart`
Expected: FAIL to compile — `The method 'lemmaIdsForUnits' isn't defined for the type 'TriageRepository'`.

- [ ] **Step 2.3: Implement**

In `app/lib/src/data/triage_repository.dart`, add after the `watchCounts` method (after line ~164):

```dart
  /// The distinct lemmas behind [unitIds], in the order the ids were given.
  ///
  /// The selection bar's «Учить все значения» hands unit ids over in DISPLAY
  /// order, and that order has to survive into the introduction slots the
  /// same way it does for a plain promotion. Units that resolve to no lemma —
  /// a phrase, a removed target — are skipped: a phrase has no senses to
  /// take up.
  Future<List<String>> lemmaIdsForUnits(List<String> unitIds) async {
    if (unitIds.isEmpty) return const [];
    final u = _db.learningUnits;
    final query = _db.select(u).join([
      innerJoin(
        _db.senses,
        _db.senses.id.equalsExp(u.senseId) & alive(_db.senses),
      ),
      innerJoin(
        _db.lemmas,
        _db.lemmas.id.equalsExp(_db.senses.lemmaId) & alive(_db.lemmas),
      ),
    ])..where(alive(u) & u.id.isIn(unitIds));

    final byUnit = <String, String>{};
    for (final row in await query.get()) {
      byUnit[row.readTable(u).id] = row.readTable(_db.lemmas).id;
    }

    final seen = <String>{};
    return [
      for (final id in unitIds)
        if (byUnit[id] case final lemmaId? when seen.add(lemmaId)) lemmaId,
    ];
  }
```

- [ ] **Step 2.4: Run to verify it passes**

Run: `flutter test test/promote_all_meanings_test.dart`
Expected: PASS.

- [ ] **Step 2.5: Commit**

```bash
git add lib/src/data/triage_repository.dart test/promote_all_meanings_test.dart
git commit -m "TriageRepository: resolve selected unit ids to lemma ids in display order"
```

---

### Task 3: `VocabularyRepository.collectionLemmaIds` (select-all query)

**Files:**
- Modify: `app/lib/src/data/vocabulary_repository.dart`
- Test: `app/test/promote_all_meanings_test.dart` (append)

- [ ] **Step 3.1: Write the failing test**

Append another group to `app/test/promote_all_meanings_test.dart`, adding the import `import 'package:palabra/src/data/vocabulary_repository.dart';`:

```dart
  group('collectionLemmaIds', () {
    test('returns collection lemmas in display order; inbox words excluded',
        () async {
      final vocabulary = VocabularyRepository(db, clock: clock);
      final casa = await captureWord('casa'); // stays inbox — must NOT appear
      final hablar = await captureWord('hablar');
      await promotion.promote([hablar.learningUnitId]);
      final mesa = await captureWord('mesa');
      await promotion.promote([mesa.learningUnitId]);
      await promotion.suspend([mesa.learningUnitId]); // suspended IS collection

      final ids = await vocabulary.collectionLemmaIds();

      expect(ids.toSet(), {hablar.lemmaId, mesa.lemmaId});
      expect(ids, isNot(contains(casa.lemmaId)));
      // «Выбрать всё» must select what the list SHOWS, in the order it shows.
      // Alphabetical, not `recent`: the FixedClock stamps both captures with
      // one instant, so the recent sort ties and its order is not a fact this
      // test may rely on.
      final sorted = await vocabulary.collectionLemmaIds(
        sort: VocabularySort.alphabetical,
      );
      final entries = await vocabulary.browse(
        sort: VocabularySort.alphabetical,
      );
      expect(sorted, [for (final e in entries) e.lemmaId]);
    });

    test('respects filter and search the way the visible list does', () async {
      final vocabulary = VocabularyRepository(db, clock: clock);
      final hablar = await captureWord('hablar'); // a verb
      await promotion.promote([hablar.learningUnitId]);
      final mesa = await captureWord('mesa'); // not a verb
      await promotion.promote([mesa.learningUnitId]);

      final verbs =
          await vocabulary.collectionLemmaIds(filter: VocabularyFilter.verbs);
      expect(verbs, [hablar.lemmaId]);

      final byWord = await vocabulary.collectionLemmaIds(search: 'habl');
      expect(byWord, [hablar.lemmaId]);
    });
  });
```

- [ ] **Step 3.2: Run to verify it fails**

Run: `flutter test test/promote_all_meanings_test.dart`
Expected: FAIL to compile — `The method 'collectionLemmaIds' isn't defined`.

- [ ] **Step 3.3: Implement**

In `app/lib/src/data/vocabulary_repository.dart`, add after the `search` method (after line ~85):

```dart
  /// Every lemma «Выбрать всё» should select: the whole collection under the
  /// CURRENT filter and search, as ids, in display order.
  ///
  /// Ids only and unpaged, deliberately: [browse] pages because rows are
  /// expensive to hydrate, but "all matching words" is the one question
  /// select-all asks, and answering it with the loaded page would make «всё»
  /// silently mean «первые 50». Headless phrases are excluded — they have no
  /// senses to take up.
  ///
  /// Order mirrors the visible list: [sort] when browsing, frequency when
  /// searching (the same rule [search] applies), because these ids become the
  /// introduction-slot order.
  Future<List<String>> collectionLemmaIds({
    VocabularyFilter filter = VocabularyFilter.all,
    VocabularySort sort = VocabularySort.recent,
    String? search,
  }) async {
    final u = _db.learningUnits;
    final l = _db.lemmas;

    final rawNeedle = search == null ? '' : _likeNeedle(search);
    final needle = rawNeedle.isEmpty ? null : rawNeedle;
    final effectiveSort = needle == null ? sort : VocabularySort.frequency;

    final key = _groupKey();
    final maxLapses = u.lapses.max();
    final lastTouchedAt = u.createdAt.max();
    final rank = coalesce([l.frequencyRank, const Constant(_unranked)]);

    final query = _db.selectOnly(u)
      ..join(_targetJoins())
      ..addColumns([key, l.id, maxLapses, lastTouchedAt])
      ..where(_inCollection(u) & _whereFor(filter, needle) & l.id.isNotNull())
      ..groupBy([key], having: _havingFor(filter))
      ..orderBy(switch (effectiveSort) {
        VocabularySort.alphabetical => [OrderingTerm.asc(l.wordFolded)],
        VocabularySort.recent => [OrderingTerm.desc(lastTouchedAt)],
        VocabularySort.frequency => [OrderingTerm.asc(rank)],
        VocabularySort.difficulty => [
          OrderingTerm.desc(maxLapses),
          OrderingTerm.desc(lastTouchedAt),
        ],
      });

    return [for (final row in await query.get()) row.read(l.id)!];
  }
```

- [ ] **Step 3.4: Run to verify it passes**

Run: `flutter test test/promote_all_meanings_test.dart`
Expected: PASS (all three groups).

- [ ] **Step 3.5: Run the neighbouring suites**

Run: `flutter test test/vocabulary_repository_test.dart test/triage_repository_test.dart`
Expected: PASS.

- [ ] **Step 3.6: Commit**

```bash
git add lib/src/data/vocabulary_repository.dart test/promote_all_meanings_test.dart
git commit -m "VocabularyRepository: id-only select-all query over the filtered collection"
```

---

### Task 4: L10n keys

**Files:**
- Modify: `app/lib/src/l10n/app_ru.arb`
- Generated: `app/lib/src/l10n/generated/*` (via `flutter gen-l10n`)

- [ ] **Step 4.1: Add the action key**

In `app/lib/src/l10n/app_ru.arb`, after the line `"actionDone": "Готово",` (line ~15), add:

```json
  "actionSelectAll": "Выбрать всё",
```

- [ ] **Step 4.2: Add the feature keys**

In the same file, after the closing `},` of the `"@bulkPromotePlan"` block (line ~296, just before `"dictionaryTitle"`), add:

```json
  "studyAllTitle": "Учить все значения",
  "@studyAllTitle": {
    "description": "The sheet's section label and the word-card button. ONE key so the word card and the sheet cannot drift into two sentences for the same action."
  },
  "studyAllSelected": "Учить все значения ({count})",
  "@studyAllSelected": {
    "description": "Selection-bar action on the Инбокс and «Словарь», and the sheet's confirm. `count` is selected WORDS, not meanings — the honest meanings number is the sheet's job to state.",
    "placeholders": {
      "count": {"type": "int"}
    }
  },
  "studyAllPlanLine": "{words} · {senses} к изучению",
  "@studyAllPlanLine": {
    "description": "The sheet's first step: how many words were selected and how many meanings will actually move, computed by the same resolution the write uses. Both arguments arrive pre-pluralised from wordsCount and sensesCount.",
    "placeholders": {
      "words": {"type": "String"},
      "senses": {"type": "String"}
    }
  },
  "studyAllNothingNew": "Все значения уже изучаются",
  "@studyAllNothingNew": {
    "description": "The sheet's first step when the plan resolves to zero — every usable meaning of the selection is already active. Shown instead of a confirm the user could tap for nothing."
  },
  "studyAllDone": "{senses} отправлено в словарь",
  "@studyAllDone": {
    "description": "The sheet's second step and the follow-up undo snackbar. `senses` is already a pluralised phrase from sensesCount.",
    "placeholders": {
      "senses": {"type": "String"}
    }
  },
  "dictionarySelectedCount": "выбрано {count}",
  "@dictionarySelectedCount": {
    "description": "«Словарь» selection bar counter, same sentence as inboxSelectedCount — a separate key because the two screens' copy must be free to diverge.",
    "placeholders": {
      "count": {"type": "int"}
    }
  },
  "wordCardAllSensesActive": "{senses} — в словаре",
  "@wordCardAllSensesActive": {
    "description": "Undo snackbar after the word card's «Учить все значения». `senses` is a pluralised phrase from sensesCount.",
    "placeholders": {
      "senses": {"type": "String"}
    }
  },
```

- [ ] **Step 4.3: Regenerate and verify**

Run: `flutter gen-l10n && flutter analyze lib/src/l10n`
Expected: generation succeeds, no analyzer errors, `git status` shows changes under `lib/src/l10n/generated/`.

- [ ] **Step 4.4: Commit**

```bash
git add lib/src/l10n/
git commit -m "Copy for study-all-meanings: selection bars, sheet, word card"
```

---

### Task 5: `StudyAllMeaningsSheet`

**Files:**
- Create: `app/lib/src/features/vocabulary/study_all_meanings_sheet.dart`

The sheet is exercised end-to-end by the widget tests in Tasks 6–8, so this task is implementation + analyze only.

- [ ] **Step 5.1: Create the sheet**

Create `app/lib/src/features/vocabulary/study_all_meanings_sheet.dart` with exactly:

```dart
import 'dart:async';

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../diagnostics/error_log.dart';
import '../../domain/promotion/triage_action.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_scaffold.dart';

/// «Учить все значения» — every meaning of the selected words, in one gesture,
/// with the real arithmetic said out loud.
///
/// Same two-step shape as `BulkPromoteSheet`, for the same reason: before the
/// write the only honest numbers are how many meanings will move and at what
/// pace. Selecting 30 words can mean 70 meanings, and the user is committing
/// to meeting every one of them — so the plan count comes from the SAME
/// resolution the write uses (`PromotionService.planAllMeanings`), and the
/// second step reads its numbers off the returned [PromoteAction], with an
/// untimed «Отменить» before the user has to decide whether they meant it.
///
/// Lives in `vocabulary/` rather than `inbox/` because meanings are the
/// vocabulary feature's subject; the Инбокс imports it as a caller.
class StudyAllMeaningsSheet extends StatefulWidget {
  const StudyAllMeaningsSheet({required this.lemmaIds, super.key});

  /// Same bounds as `BulkPromoteSheet`, for the same reasons: below five the
  /// queue becomes years long, above fifty the introduction budget stops
  /// bounding the session at all.
  static const minPerDay = 5;
  static const maxPerDay = 50;

  /// In DISPLAY order — that order becomes the introduction-slot order.
  final List<String> lemmaIds;

  /// Opens the sheet. Returns null when the user backed out or undid.
  static Future<StudyAllMeaningsResult?> show(
    BuildContext context, {
    required List<String> lemmaIds,
  }) {
    // A sheet is a ROUTE, a sibling of `MaterialApp.home`, so the caller's
    // AppScope does not reach the builder below — re-provide the graph.
    final services = AppScope.of(context);
    return showModalBottomSheet<StudyAllMeaningsResult>(
      context: context,
      isScrollControlled: true,
      builder: (context) => AppScope(
        services: services,
        child: StudyAllMeaningsSheet(lemmaIds: lemmaIds),
      ),
    );
  }

  @override
  State<StudyAllMeaningsSheet> createState() => _StudyAllMeaningsSheetState();
}

/// How the sheet ended.
///
/// A cancelled sheet and a failed write are both "no action to undo", but only
/// one of them owes the user a sentence — same type shape as
/// `BulkPromoteResult`.
@immutable
class StudyAllMeaningsResult {
  const StudyAllMeaningsResult.promoted(PromoteAction this.action)
    : failed = false;
  const StudyAllMeaningsResult.failed() : action = null, failed = true;

  /// The one undo entry for the whole gesture. Null only when [failed].
  final PromoteAction? action;

  final bool failed;
}

class _StudyAllMeaningsSheetState extends State<StudyAllMeaningsSheet> {
  /// `AppSettings.dailyNewUnitLimit` as it was when the sheet opened. Null
  /// until the live read lands.
  int? _initialPerDay;

  /// Seeded from the boot-time snapshot so the very first frame has content.
  int _perDay = 10;

  /// How many meanings the batch will actually act on. Null until the plan
  /// query lands; the confirm is gated on it, because a button that promises
  /// an unknown number is exactly what this sheet exists to prevent.
  int? _planned;

  /// Null until the promotion has actually run — the sheet's two steps.
  PromoteAction? _action;

  bool _busy = false;

  bool get _ready => _initialPerDay != null && _planned != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialPerDay != null) return;
    final services = AppScope.of(context);
    _perDay = _clamp(services.initialSettings.dailyNewUnitLimit);
    unawaited(_prepare(services));
  }

  /// Reads the LIVE pace and the honest plan count, once.
  Future<void> _prepare(PalabraServices services) async {
    try {
      final settings = await services.settings.read();
      final planned = await services.promotion.planAllMeanings(
        widget.lemmaIds,
      );
      if (!mounted) return;
      setState(() {
        _initialPerDay = settings.dailyNewUnitLimit;
        _perDay = _clamp(settings.dailyNewUnitLimit);
        _planned = planned;
      });
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'study all plan');
      if (!mounted) return;
      Navigator.of(context).pop(const StudyAllMeaningsResult.failed());
    }
  }

  static int _clamp(int perDay) => perDay.clamp(
    StudyAllMeaningsSheet.minPerDay,
    StudyAllMeaningsSheet.maxPerDay,
  );

  /// Writes the pace, promotes, and stays open to report what that did.
  Future<void> _confirm() async {
    if (_busy) return;
    setState(() => _busy = true);

    final services = AppScope.of(context);
    try {
      // BEFORE the promotion, always: `PromotionService` reads the limit out
      // of settings itself — a slider that wrote afterwards did nothing to
      // this batch.
      if (_perDay != _initialPerDay) {
        await services.settings.setDailyNewUnitLimit(_perDay);
      }

      final action = await services.promotion.promoteAllMeanings(
        widget.lemmaIds,
      );
      if (!mounted) return;
      if (action.isEmpty) {
        // Everything was activated from somewhere else while the sheet was
        // open. Nothing happened, nothing to undo.
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _action = action;
        _busy = false;
      });
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'study all meanings');
      if (!mounted) return;
      Navigator.of(context).pop(const StudyAllMeaningsResult.failed());
    }
  }

  /// «Отменить», in full, before the sheet closes — no six-second timer.
  Future<void> _undo() async {
    final action = _action;
    if (_busy || action == null) return;
    setState(() => _busy = true);

    final services = AppScope.of(context);
    try {
      await services.promotion.undo(action);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'study all undo');
      if (!mounted) return;
      // The promotion still stands — hand it back so the caller's snackbar is
      // a second chance at the same undo.
      Navigator.of(context).pop(StudyAllMeaningsResult.promoted(action));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            PalabraSpacing.gutter,
            0,
            PalabraSpacing.gutter,
            PalabraSpacing.gutter,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                PalabraSectionLabel(l10n.studyAllTitle),
                if (_action case final action?)
                  ..._result(l10n, action)
                else
                  ..._plan(l10n),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Step one: what is about to move, and how fast.
  List<Widget> _plan(AppLocalizations l10n) {
    final planned = _planned;
    final nothingNew = planned == 0;

    return [
      Text(
        planned == null
            // The plan query is in flight; the words line keeps the sheet
            // from opening at zero height.
            ? l10n.wordsCount(widget.lemmaIds.length)
            : nothingNew
            ? l10n.studyAllNothingNew
            : l10n.studyAllPlanLine(
                l10n.wordsCount(widget.lemmaIds.length),
                l10n.sensesCount(planned),
              ),
        style: PalabraTypography.gloss,
      ),
      const SizedBox(height: PalabraSpacing.lg),
      if (!nothingNew) ...[
        Text(l10n.bulkPromotePerDay, style: PalabraTypography.label),
        Row(
          children: [
            Expanded(
              child: Slider(
                value: _perDay.toDouble(),
                min: StudyAllMeaningsSheet.minPerDay.toDouble(),
                max: StudyAllMeaningsSheet.maxPerDay.toDouble(),
                divisions:
                    StudyAllMeaningsSheet.maxPerDay -
                    StudyAllMeaningsSheet.minPerDay,
                label: '$_perDay',
                onChanged: _busy || !_ready
                    ? null
                    : (value) => setState(() => _perDay = value.round()),
              ),
            ),
            // Tabular figures, so the number does not shift the slider.
            Text('$_perDay', style: PalabraTypography.numeric),
          ],
        ),
        const SizedBox(height: PalabraSpacing.lg),
      ],
      Wrap(
        spacing: PalabraSpacing.sm,
        runSpacing: PalabraSpacing.sm,
        children: [
          if (!nothingNew)
            FilledButton(
              onPressed: _busy || !_ready ? null : _confirm,
              child: Text(l10n.studyAllSelected(widget.lemmaIds.length)),
            ),
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: Text(nothingNew ? l10n.actionClose : l10n.actionCancel),
          ),
        ],
      ),
    ];
  }

  /// Step two: what actually happened, in the transaction's own numbers.
  List<Widget> _result(AppLocalizations l10n, PromoteAction action) {
    // Snapshots are the units that existed; createdUnitIds the ones this
    // gesture brought into existence. Their sum is the honest total.
    final units = action.before.length + action.createdUnitIds.length;
    final lastDueOn = action.lastDueOn;

    return [
      Text(
        l10n.studyAllDone(l10n.sensesCount(units)),
        style: PalabraTypography.gloss,
      ),
      const SizedBox(height: PalabraSpacing.sm),
      if (lastDueOn != null)
        Text(
          l10n.bulkPromotePlan(l10n.unitsCount(units), _perDay, lastDueOn),
          style: PalabraTypography.label,
        ),
      const SizedBox(height: PalabraSpacing.lg),
      Wrap(
        spacing: PalabraSpacing.sm,
        runSpacing: PalabraSpacing.sm,
        children: [
          FilledButton(
            onPressed: _busy
                ? null
                : () => Navigator.of(
                    context,
                  ).pop(StudyAllMeaningsResult.promoted(action)),
            child: Text(l10n.actionDone),
          ),
          TextButton(
            onPressed: _busy ? null : _undo,
            child: Text(l10n.actionUndo),
          ),
        ],
      ),
    ];
  }
}
```

- [ ] **Step 5.2: Analyze**

Run: `flutter analyze lib/src/features/vocabulary/study_all_meanings_sheet.dart`
Expected: No issues found.

- [ ] **Step 5.3: Commit**

```bash
git add lib/src/features/vocabulary/study_all_meanings_sheet.dart
git commit -m "Two-step confirm sheet for study-all-meanings with honest arithmetic"
```

---

### Task 6: Word card button

**Files:**
- Modify: `app/lib/src/features/vocabulary/word_card_screen.dart`
- Test: `app/test/study_all_meanings_ui_test.dart` (new)

- [ ] **Step 6.1: Write the failing widget test**

Create `app/test/study_all_meanings_ui_test.dart`. The harness is a trimmed copy of `vocabulary_screens_test.dart`'s (same wire/pump/pumpFrames/shutdown machinery). It needs a fake TTS engine for the same reason that file has one: the word card probes `TtsService.isAvailable` the moment it opens, and an unmocked platform channel decides that with a timeout on the test's fake clock. Imports for `DictionaryScreen`, `StudyAllMeaningsSheet` and `InboxScreen` are added in Tasks 7–8 when their tests arrive — adding them now would be unused imports the analyzer flags.

```dart
import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/speech/tts_service.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/vocabulary/word_card_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:path/path.dart' as p;

/// «Учить все значения» end to end: the word card button, the «Словарь»
/// multi-select, and the Инбокс selection bar — all through the same sheet
/// and the same one-transaction engine.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final l10n = AppLocalizationsRu();

  late BundledDictionary dictionary;
  late AppDatabase db;
  late FixedClock clock;
  late Directory scratch;
  late PalabraServices services;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() async {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime.utc(2026, 8, 14, 9));
    scratch = await Directory.systemTemp.createTemp('palabra-study-all');

    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: clock,
      // `androidProbe: true` picks the `isLanguageInstalled` branch — same
      // seam vocabulary_screens_test uses.
      tts: TtsService(engine: _FakeTtsEngine(), androidProbe: true),
    );
  });

  tearDown(() {
    // The database is deliberately not closed — see shutdown().
    scratch.deleteSync(recursive: true);
  });

  Future<CaptureResult> capture(String word) async {
    final enrichment = await services.enrichment.lookup(
      word,
      lang: dictionary.lang,
      glossLang: dictionary.glossLang,
    );
    expect(enrichment, isNotNull, reason: '$word must be in the bundle');
    return services.capture.captureSense(
      enrichment: enrichment!,
      sense: enrichment.senses.first,
    );
  }

  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: PalabraTheme.light,
        home: AppScope(services: services, child: child),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// Bounded frames instead of settling — see vocabulary_screens_test.
  Future<void> pumpFrames(WidgetTester tester, {int frames = 12}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shutdown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  /// All live sense units of [lemmaId], via the senses' ids.
  Future<List<LearningUnit>> senseUnitsOf(String lemmaId) async {
    final senses =
        await (db.select(db.senses)
              ..where((s) => s.lemmaId.equals(lemmaId))
              ..orderBy([(s) => OrderingTerm.asc(s.orderIndex)]))
            .get();
    final ids = [for (final s in senses) s.id];
    return (db.select(db.learningUnits)..where((u) => u.senseId.isIn(ids)))
        .get();
  }

  group('word card', () {
    testWidgets('«Учить все значения» activates every usable sense',
        (tester) async {
      final hablar = await capture('hablar');

      await pump(tester, WordCardScreen(lemmaId: hablar.lemmaId));
      await pumpFrames(tester);

      await tester.ensureVisible(find.text(l10n.studyAllTitle));
      await tester.tap(find.text(l10n.studyAllTitle));
      await pumpFrames(tester);

      final units = await senseUnitsOf(hablar.lemmaId);
      expect(units.length, greaterThan(1));
      for (final unit in units) {
        expect(unit.status, UnitStatus.active);
      }
      // The button asks for ≥2 non-active usable senses; they are all active
      // now, so it must be gone.
      expect(find.text(l10n.studyAllTitle), findsNothing);

      await shutdown(tester);
    });
  });
}

/// An engine with Spanish "installed" and nothing else: the word card must
/// resolve `isAvailable` without touching a platform channel.
class _FakeTtsEngine implements TtsEngine {
  @override
  Future<Object?> isLanguageAvailable(String language) async => true;

  @override
  Future<Object?> isLanguageInstalled(String language) async => true;

  @override
  Future<Object?> languages() async => <Object?>['es-ES'];

  @override
  Future<Object?> voices() async => <Object?>[];

  @override
  Future<void> setLanguage(String language) async {}

  @override
  Future<void> setVoice(Map<String, String> voice) async {}

  @override
  Future<void> setSpeechRate(double rate) async {}

  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stop() async {}
}
```

- [ ] **Step 6.2: Run to verify it fails**

Run: `flutter test test/study_all_meanings_ui_test.dart`
Expected: FAIL — `find.text("Учить все значения")` matches nothing (the button does not exist yet).

- [ ] **Step 6.3: Implement the word card button**

In `app/lib/src/features/vocabulary/word_card_screen.dart`:

**(a)** Add import (with the other `../../` imports):

```dart
import '../../domain/text/gloss_text.dart';
```

**(b)** Add the handler after `_resumeSense` (after line ~157):

```dart
  /// «Учить все значения» — every usable meaning of this word, one gesture.
  ///
  /// No sheet: on a single word the pacing arithmetic is a handful of slots,
  /// and the snackbar undo is the same one every other card action offers.
  Future<void> _studyAllSenses(WordCard card) => _write((services) async {
    final action = await services.promotion.promoteAllMeanings([
      card.lemma.id,
    ]);
    if (!mounted || action.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final units = action.before.length + action.createdUnitIds.length;
    PalabraMessenger.undo(
      context,
      l10n.wordCardAllSensesActive(l10n.sensesCount(units)),
      onUndo: () => unawaited(services.promotion.undo(action)),
    );
  });

  /// How many usable senses «Учить все значения» would act on.
  ///
  /// Gloss-less senses are invisible to the engine, so they must be invisible
  /// to the button's threshold too — a word whose only extra "meanings" are
  /// unaskable should not offer a batch that would touch one sense.
  static int _studyAllCount(WordCard card) => card.senses
      .where(
        (s) =>
            !GlossText.isEmpty(s.sense.gloss) &&
            s.unit?.status != UnitStatus.active,
      )
      .length;
```

**(c)** Replace the existing «Добавить значение» block in `_body` (the `Padding` widget wrapping the `Align`/`TextButton` right after the `for (final sense in card.senses) SenseRow(...)` loop):

```dart
        Padding(
          padding: const EdgeInsets.only(left: PalabraSpacing.md),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _busy ? null : () => unawaited(_addSense(card)),
              child: Text(l10n.wordCardAddSense),
            ),
          ),
        ),
```

with:

```dart
        Padding(
          padding: const EdgeInsets.only(left: PalabraSpacing.md),
          child: Align(
            alignment: Alignment.centerLeft,
            // A Wrap, not a Row: two Russian labels at large text scale are
            // wider than a phone.
            child: Wrap(
              spacing: PalabraSpacing.sm,
              children: [
                // Only when there are at least two meanings to take up —
                // with one, the sense row's own «Учить это значение» is the
                // same action with a clearer subject.
                if (_studyAllCount(card) >= 2)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => unawaited(_studyAllSenses(card)),
                    child: Text(l10n.studyAllTitle),
                  ),
                TextButton(
                  onPressed: _busy ? null : () => unawaited(_addSense(card)),
                  child: Text(l10n.wordCardAddSense),
                ),
              ],
            ),
          ),
        ),
```

- [ ] **Step 6.4: Run to verify it passes**

Run: `flutter test test/study_all_meanings_ui_test.dart`
Expected: PASS.

- [ ] **Step 6.5: Run the neighbouring suite**

Run: `flutter test test/vocabulary_screens_test.dart`
Expected: PASS.

- [ ] **Step 6.6: Commit**

```bash
git add lib/src/features/vocabulary/word_card_screen.dart test/study_all_meanings_ui_test.dart
git commit -m "Word card: study all meanings in one tap"
```

---

### Task 7: «Словарь» multi-select + selection bar

**Files:**
- Modify: `app/lib/src/features/vocabulary/dictionary_screen.dart`
- Test: `app/test/study_all_meanings_ui_test.dart` (append)

- [ ] **Step 7.1: Write the failing widget tests**

In `app/test/study_all_meanings_ui_test.dart`, add two imports to the import block (they were deliberately left out in Task 6 to keep the analyzer clean):

```dart
import 'package:palabra/src/features/vocabulary/dictionary_screen.dart';
import 'package:palabra/src/features/vocabulary/study_all_meanings_sheet.dart';
```

Then append inside `main()`:

```dart
  group('dictionary multi-select', () {
    testWidgets(
        'long-press selects, the sheet confirms, every meaning goes active',
        (tester) async {
      final hablar = await capture('hablar');
      await services.promotion.promote([hablar.learningUnitId]);

      await pump(tester, const DictionaryScreen());
      await pumpFrames(tester);

      await tester.longPress(find.text('hablar'));
      await pumpFrames(tester, frames: 3);

      // The selection bar appears with the word counted.
      expect(find.text(l10n.studyAllSelected(1)), findsOneWidget);

      await tester.tap(find.text(l10n.studyAllSelected(1)));
      await pumpFrames(tester);

      // The sheet is open and states the honest plan (N > 0 meanings).
      expect(find.byType(StudyAllMeaningsSheet), findsOneWidget);

      // Confirm INSIDE the sheet (the bar button has the same label, so the
      // finder is scoped to the sheet).
      await tester.tap(
        find.descendant(
          of: find.byType(StudyAllMeaningsSheet),
          matching: find.byType(FilledButton),
        ),
      );
      await pumpFrames(tester);

      // Result step reports, «Готово» closes.
      await tester.tap(find.text(l10n.actionDone));
      await pumpFrames(tester);

      final units = await senseUnitsOf(hablar.lemmaId);
      expect(units.length, greaterThan(1));
      for (final unit in units) {
        expect(unit.status, UnitStatus.active);
      }

      await shutdown(tester);
    });

    testWidgets('«Выбрать всё» selects the whole filtered collection',
        (tester) async {
      final hablar = await capture('hablar');
      final mesa = await capture('mesa');
      await services.promotion.promote([
        hablar.learningUnitId,
        mesa.learningUnitId,
      ]);

      await pump(tester, const DictionaryScreen());
      await pumpFrames(tester);

      await tester.longPress(find.text('mesa'));
      await pumpFrames(tester, frames: 3);
      expect(find.text(l10n.studyAllSelected(1)), findsOneWidget);

      await tester.tap(find.text(l10n.actionSelectAll));
      await pumpFrames(tester, frames: 3);

      expect(find.text(l10n.studyAllSelected(2)), findsOneWidget);
      expect(find.text(l10n.dictionarySelectedCount(2)), findsOneWidget);

      await shutdown(tester);
    });
  });
```

- [ ] **Step 7.2: Run to verify they fail**

Run: `flutter test test/study_all_meanings_ui_test.dart`
Expected: the two new tests FAIL (long-press does nothing; no selection bar). The word-card test still passes.

- [ ] **Step 7.3: Implement selection on `_CollectionList`**

All edits in `app/lib/src/features/vocabulary/dictionary_screen.dart`.

**(a)** Add imports (with the existing `../../` block):

```dart
import 'dart:math' as math;

import '../../diagnostics/error_log.dart';
import '../../domain/promotion/triage_action.dart';
import '../../ui/palabra_messenger.dart';
import 'study_all_meanings_sheet.dart';
```

(`dart:math` goes with `dart:async` at the top.)

**(b)** Add state fields to `_CollectionListState` (after `int _limit = _pageSize;`):

```dart
  // --- multi-select: the Инбокс pattern, keyed on LEMMA ids -----------------

  final Set<String> _selected = {};
  bool _selecting = false;

  /// Where «выбрать до сюда» measures from. A lemma id, not an index — a
  /// write on another tab can re-order the list underneath a selection.
  String? _anchorId;

  /// The page as last rendered, captured in the builder so selection gestures
  /// know the on-screen order. A plain field, no setState: it is assigned
  /// from the very build that paints it.
  List<VocabularyEntry> _entries = const [];

  /// A batch write or select-all query in flight; the bar buttons disable.
  bool _busy = false;
```

**(c)** Add the selection methods to `_CollectionListState` (after `_setSort`):

```dart
  void _exitSelectionState() {
    _selecting = false;
    _selected.clear();
    _anchorId = null;
  }

  void _onRowTap(VocabularyEntry entry) {
    final lemmaId = entry.lemmaId;
    if (_selecting) {
      // A headless phrase has no meanings to take up — not selectable.
      if (lemmaId == null) return;
      setState(() {
        if (!_selected.remove(lemmaId)) {
          _selected.add(lemmaId);
          _anchorId = lemmaId;
        }
        if (_selected.isEmpty) _exitSelectionState();
      });
      return;
    }
    if (lemmaId == null) return;
    unawaited(PalabraRoutes.wordCard(context, lemmaId: lemmaId));
  }

  Future<void> _onRowLongPress(
    BuildContext rowContext,
    VocabularyEntry entry,
  ) async {
    final lemmaId = entry.lemmaId;
    if (lemmaId == null) return;
    if (!_selecting) {
      setState(() {
        _selecting = true;
        _selected.add(lemmaId);
        _anchorId = lemmaId;
      });
      return;
    }
    await _offerRangeExtension(rowContext, lemmaId);
  }

  /// «выбрать до сюда» — same offered-not-silent menu as the Инбокс, for the
  /// same reason: a long press that jumped from one selected row to forty is
  /// indistinguishable from a misfire.
  Future<void> _offerRangeExtension(
    BuildContext rowContext,
    String lemmaId,
  ) async {
    final anchorId = _anchorId;
    if (anchorId == null || anchorId == lemmaId) return;
    final ids = [for (final e in _entries) ?e.lemmaId];
    final anchor = ids.indexOf(anchorId);
    final here = ids.indexOf(lemmaId);
    if (anchor < 0 || here < 0) return;

    final position = _menuPosition(rowContext);
    if (position == null) return;

    final extend = await showMenu<bool>(
      context: context,
      position: position,
      items: [
        PopupMenuItem<bool>(
          value: true,
          child: Text(AppLocalizations.of(context).inboxSelectToHere),
        ),
      ],
    );
    if (extend != true || !mounted) return;

    setState(() {
      for (var i = math.min(anchor, here); i <= math.max(anchor, here); i++) {
        _selected.add(ids[i]);
      }
      _anchorId = lemmaId;
    });
  }

  /// The row's own rectangle, in the overlay's coordinates.
  RelativeRect? _menuPosition(BuildContext rowContext) {
    final row = rowContext.findRenderObject() as RenderBox?;
    final overlay =
        Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
    if (row == null || overlay == null || !row.hasSize) return null;

    final topLeft = row.localToGlobal(Offset.zero, ancestor: overlay);
    final bottomRight = row.localToGlobal(
      row.size.bottomRight(Offset.zero),
      ancestor: overlay,
    );
    return RelativeRect.fromLTRB(
      topLeft.dx,
      topLeft.dy,
      overlay.size.width - bottomRight.dx,
      overlay.size.height - bottomRight.dy,
    );
  }

  /// «Выбрать всё» — every lemma matching the CURRENT filter and search, from
  /// the id-only query, not just the loaded pages: «всё» that silently meant
  /// «первые 50» would be a lie that bites at 400 words.
  Future<void> _selectAll() async {
    final services = _services;
    if (services == null || _busy) return;
    try {
      final all = await services.vocabulary.collectionLemmaIds(
        filter: _filter,
        sort: _sort,
        search: widget.query,
      );
      if (!mounted) return;
      setState(() {
        _selecting = true;
        _selected
          ..clear()
          ..addAll(all);
      });
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'dictionary select all');
    }
  }

  /// Fires the sheet over the selection, in DISPLAY order.
  ///
  /// The order (and the membership) is re-derived from the same query
  /// select-all uses, at fire time: it is what makes slot order match the
  /// list, and it quietly intersects the selection with the CURRENT filter
  /// and search — a query typed after selecting cannot smuggle hidden words
  /// into the batch.
  Future<void> _studySelected() async {
    final services = _services;
    if (services == null || _busy || _selected.isEmpty) return;
    final l10n = AppLocalizations.of(context);

    setState(() => _busy = true);
    List<String> ordered;
    try {
      final all = await services.vocabulary.collectionLemmaIds(
        filter: _filter,
        sort: _sort,
        search: widget.query,
      );
      ordered = [
        for (final id in all)
          if (_selected.contains(id)) id,
      ];
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'dictionary study all');
      if (mounted) {
        setState(() => _busy = false);
        PalabraMessenger.show(context, l10n.inboxWriteFailed);
      }
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (ordered.isEmpty) return;

    final result = await StudyAllMeaningsSheet.show(
      context,
      lemmaIds: ordered,
    );
    if (!mounted) return;
    setState(_exitSelectionState);
    if (result == null) return;
    if (result.failed) {
      PalabraMessenger.show(context, l10n.inboxWriteFailed);
      return;
    }
    final action = result.action!;
    final units = action.before.length + action.createdUnitIds.length;
    PalabraMessenger.undo(
      context,
      l10n.studyAllDone(l10n.sensesCount(units)),
      onUndo: () => unawaited(_undo(action)),
    );
  }

  Future<void> _undo(TriageAction action) async {
    final services = _services;
    if (services == null) return;
    try {
      // The list refreshes itself: the feed watches `learning_units`.
      await services.promotion.undo(action);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'dictionary undo');
      if (mounted) {
        PalabraMessenger.show(
          context,
          AppLocalizations.of(context).inboxWriteFailed,
        );
      }
    }
  }
```

**(d)** Rework `build` of `_CollectionListState`. Replace the current `return PalabraAsync<_Collection>(...)` so the list sits above a conditional bar, and rows get selection props. The full new `build`:

```dart
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Column(
      children: [
        Expanded(
          child: PalabraAsync<_Collection>(
            stream: _feed!.stream,
            // ONLY a genuinely empty archive replaces the whole screen —
            // see the original comment on this predicate.
            isEmpty: (page) =>
                page.entries.isEmpty &&
                page.wordCount == 0 &&
                widget.query.isEmpty,
            empty: ListView(
              keyboardDismissBehavior: dismissKeyboardOnDrag,
              physics: alwaysDraggable,
              children: [
                PalabraEmptyState(
                  title: l10n.dictionaryEmptyTitle,
                  body: l10n.dictionaryEmptyBody,
                  actionLabel: l10n.bundleBrowseTitle,
                  onAction: () =>
                      unawaited(PalabraRoutes.bundleBrowse(context)),
                ),
              ],
            ),
            builder: (context, page) {
              // Captured for the selection gestures: they need the on-screen
              // order, and this build IS what puts it on screen.
              _entries = page.entries;
              return ListView.builder(
                controller: _scroll,
                keyboardDismissBehavior: dismissKeyboardOnDrag,
                physics: alwaysDraggable,
                padding: const EdgeInsets.only(bottom: PalabraSpacing.xxl),
                itemCount:
                    (page.entries.isEmpty ? 1 : page.entries.length) + 1,
                itemBuilder: (context, index) {
                  if (index == 0) return _header(context, page);
                  if (page.entries.isEmpty) return _nothingHere(context);
                  final entry = page.entries[index - 1];
                  // A Builder so long-press gets the ROW's own context: the
                  // range menu anchors on the row's rectangle.
                  return Builder(
                    builder: (rowContext) => _CollectionRow(
                      entry: entry,
                      selecting: _selecting,
                      selected:
                          entry.lemmaId != null &&
                          _selected.contains(entry.lemmaId),
                      onTap: entry.lemmaId == null && !_selecting
                          ? null
                          : () => _onRowTap(entry),
                      onLongPress: entry.lemmaId == null
                          ? null
                          : () => unawaited(
                              _onRowLongPress(rowContext, entry),
                            ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        if (_selecting) _selectionBar(l10n),
      ],
    );
  }
```

**(e)** Add the bar (after `build`):

```dart
  /// The selection actions, over the list — thumb-reachable, and the
  /// accessible path (long-press plus buttons, no gesture-only action).
  Widget _selectionBar(AppLocalizations l10n) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: PalabraColors.cream,
        border: Border(
          top: BorderSide(
            color: PalabraColors.hairline,
            width: PalabraSpacing.hairlineWidth,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: PalabraSpacing.gutter,
            vertical: PalabraSpacing.sm,
          ),
          // A Wrap, not a Row: the labels overflow a 360pt phone at 2x type.
          child: Wrap(
            spacing: PalabraSpacing.sm,
            runSpacing: PalabraSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                tooltip: l10n.actionClose,
                icon: const Icon(Icons.close),
                onPressed: () => setState(_exitSelectionState),
              ),
              Text(
                l10n.dictionarySelectedCount(_selected.length),
                style: PalabraTypography.label,
              ),
              FilledButton(
                onPressed: _busy || _selected.isEmpty
                    ? null
                    : () => unawaited(_studySelected()),
                child: Text(l10n.studyAllSelected(_selected.length)),
              ),
              TextButton(
                onPressed: _busy ? null : () => unawaited(_selectAll()),
                child: Text(l10n.actionSelectAll),
              ),
            ],
          ),
        ),
      ),
    );
  }
```

**(f)** Hide the filter chips while selecting (changing a filter under a selection silently drops rows out of it — the Инбокс hides its chips for the same reason). In `_header`, wrap the chips `SingleChildScrollView` in a conditional:

```dart
          if (!_selecting)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final filter in VocabularyFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: PalabraSpacing.sm),
                      child: FilterChip(
                        label: Text(_filterLabel(l10n, filter)),
                        selected: _filter == filter,
                        onSelected: (_) => _setFilter(filter),
                      ),
                    ),
                ],
              ),
            ),
```

**(g)** Give `_CollectionRow` selection props. Replace the class header and `build`'s leading marker:

```dart
/// One word: headword, its meanings, and a quiet line about its units.
class _CollectionRow extends StatelessWidget {
  const _CollectionRow({
    required this.entry,
    required this.onTap,
    this.selecting = false,
    this.selected = false,
    this.onLongPress,
  });

  final VocabularyEntry entry;
  final VoidCallback? onTap;

  /// The list is in multi-select mode; the status marker yields to a check.
  final bool selecting;

  final bool selected;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          PalabraSpacing.gutter,
          PalabraSpacing.md,
          PalabraSpacing.gutter,
          PalabraSpacing.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: PalabraSpacing.xs),
              child: selecting
                  ? Icon(
                      selected
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      size: 20,
                      color: selected
                          ? PalabraColors.sageDark
                          : PalabraColors.hairline,
                    )
                  : _StatusMarker(entry: entry),
            ),
            const SizedBox(width: PalabraSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SpanishText(entry.headword, size: SpanishTextSize.inline),
                  if (entry.glosses.isNotEmpty)
                    Text(
                      GlossText.display(entry.glosses.join('; ')),
                      style: PalabraTypography.gloss,
                    ),
                  Text(_meta(l10n), style: PalabraTypography.label),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
```

(the `_meta` method is unchanged).

- [ ] **Step 7.4: Run to verify the tests pass**

Run: `flutter test test/study_all_meanings_ui_test.dart`
Expected: PASS (all three tests).

- [ ] **Step 7.5: Run the neighbouring suites**

Run: `flutter test test/vocabulary_screens_test.dart test/navigation_test.dart`
Expected: PASS.

- [ ] **Step 7.6: Commit**

```bash
git add lib/src/features/vocabulary/dictionary_screen.dart test/study_all_meanings_ui_test.dart
git commit -m "Словарь: multi-select with select-all and study-all-meanings"
```

---

### Task 8: Инбокс — third button and select-all

**Files:**
- Modify: `app/lib/src/features/inbox/inbox_screen.dart`
- Test: `app/test/study_all_meanings_ui_test.dart` (append)

- [ ] **Step 8.1: Write the failing widget test**

In `app/test/study_all_meanings_ui_test.dart`, add the import:

```dart
import 'package:palabra/src/features/inbox/inbox_screen.dart';
```

Then append inside `main()`:

```dart
  group('inbox', () {
    testWidgets('third bar button studies selected words with all meanings',
        (tester) async {
      final hablar = await capture('hablar'); // sits in the Инбокс

      await pump(tester, const InboxScreen());
      await pumpFrames(tester);

      await tester.longPress(find.text('hablar'));
      await pumpFrames(tester, frames: 3);

      // Select-all appears in the app bar during selection.
      expect(find.text(l10n.actionSelectAll), findsOneWidget);
      // The third button, next to «В словарь (1)» and «Убрать (1)».
      expect(find.text(l10n.inboxPromoteSelected(1)), findsOneWidget);
      expect(find.text(l10n.studyAllSelected(1)), findsOneWidget);

      await tester.tap(find.text(l10n.studyAllSelected(1)));
      await pumpFrames(tester);

      expect(find.byType(StudyAllMeaningsSheet), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(StudyAllMeaningsSheet),
          matching: find.byType(FilledButton),
        ),
      );
      await pumpFrames(tester);
      await tester.tap(find.text(l10n.actionDone));
      await pumpFrames(tester);

      final units = await senseUnitsOf(hablar.lemmaId);
      expect(units.length, greaterThan(1));
      for (final unit in units) {
        expect(unit.status, UnitStatus.active);
      }
      // The word left the Инбокс: its row is gone after the reload.
      expect(find.text('hablar'), findsNothing);

      await shutdown(tester);
    });
  });
```

- [ ] **Step 8.2: Run to verify it fails**

Run: `flutter test test/study_all_meanings_ui_test.dart`
Expected: the new test FAILS (no select-all action, no third button); earlier tests still pass.

- [ ] **Step 8.3: Implement**

All edits in `app/lib/src/features/inbox/inbox_screen.dart`.

**(a)** Add the import (with the feature imports at the top):

```dart
import '../vocabulary/study_all_meanings_sheet.dart';
```

**(b)** In `build`, change the `actions:` line from:

```dart
      actions: _selecting ? null : _actions(l10n),
```

to:

```dart
      actions: _selecting ? _selectionActions(l10n) : _actions(l10n),
```

**(c)** Add next to `_actions` (after line ~599):

```dart
  /// «Выбрать всё» — the whole visible list is already in memory as [_ids],
  /// so select-all is a set union, not a query.
  List<Widget> _selectionActions(AppLocalizations l10n) => [
    TextButton(
      onPressed: _selected.length == _ids.length
          ? null
          : () => setState(() => _selected.addAll(_ids)),
      child: Text(l10n.actionSelectAll),
    ),
    const SizedBox(width: PalabraSpacing.sm),
  ];
```

**(d)** Add the handler after `_triageAll` (after line ~417):

```dart
  /// «Учить все значения» over the selection — the selected words AND every
  /// other meaning they carry, through the confirm sheet.
  ///
  /// Same shape as [_triageAll]: no optimistic removal, because the sheet can
  /// be cancelled, partly rejected by the guard, or undone from inside — and
  /// re-reading the ids afterwards removes every question about what moved.
  Future<void> _studyAllMeanings(List<String> unitIds) async {
    final services = _services;
    if (services == null || _busy || unitIds.isEmpty) return;

    final lemmaIds = await services.triage.lemmaIdsForUnits(unitIds);
    if (!mounted || lemmaIds.isEmpty) return;

    final result = await StudyAllMeaningsSheet.show(
      context,
      lemmaIds: lemmaIds,
    );
    if (!mounted) return;

    await _load();
    if (!mounted) return;

    if (result == null) return;
    if (result.failed) {
      PalabraMessenger.show(context, _l10n.inboxWriteFailed);
      return;
    }
    final action = result.action!;
    final units = action.before.length + action.createdUnitIds.length;
    PalabraMessenger.undo(
      context,
      _l10n.studyAllDone(_l10n.sensesCount(units)),
      onUndo: () => unawaited(_undo(action)),
    );
  }
```

**(e)** Add the third button in `_selectionBar`, after the existing `TextButton` («Убрать»), inside the `Wrap`'s children:

```dart
              TextButton(
                // The superset action: the selected units AND their sibling
                // meanings. «В словарь» above keeps its one-sense semantics —
                // promoting exactly what was captured is the deliberate
                // default this button is the exception to.
                onPressed: _busy
                    ? null
                    : () => unawaited(_studyAllMeanings(ids)),
                child: Text(l10n.studyAllSelected(ids.length)),
              ),
```

- [ ] **Step 8.4: Run to verify it passes**

Run: `flutter test test/study_all_meanings_ui_test.dart`
Expected: PASS (all four tests).

- [ ] **Step 8.5: Run the neighbouring suite**

Run: `flutter test test/inbox_screen_test.dart`
Expected: PASS.

- [ ] **Step 8.6: Commit**

```bash
git add lib/src/features/inbox/inbox_screen.dart test/study_all_meanings_ui_test.dart
git commit -m "Инбокс: select-all and study-with-all-meanings on the selection bar"
```

---

### Task 9: Full verification

- [ ] **Step 9.1: Format and analyze**

Run: `dart format lib test && flutter analyze`
Expected: no analyzer issues. If `dart format` touched files, re-run the two suites below before committing.

- [ ] **Step 9.2: Full test suite**

Run: `flutter test`
Expected: everything PASSES. Watch specifically for `copy_truthfulness_test.dart`, `a11y_test.dart` and `restraint_and_data_consistency_test.dart` — they sweep copy and screens globally; if one fails on a new string or button, fix the copy/semantics it names (these tests state their expectations in their failure messages), not the test.

- [ ] **Step 9.3: Commit any fixups**

```bash
git add -A && git commit -m "Format and fixups for study-all-meanings" || echo "nothing to fix"
```

---

## Out of scope (explicitly, per the grill-me session)

- Bulk suspend/remove on the «Словарь» selection bar (follow-up; the selection infrastructure is generic).
- Any change to «Разобрать всё» (keeps one-sense-per-word semantics).
- Surfacing the es→ru recognition-eligibility consequence in UI.
- The bundle browser («Все слова») — batch capture of uncaptured words is a different feature.
