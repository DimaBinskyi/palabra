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
import 'package:palabra/src/domain/promotion/triage_action.dart';
import 'package:palabra/src/domain/time/clock.dart';

/// Promotion: the moment a captured word stops being a decision.
///
/// Driven against the REAL bundle, because the two facts that matter most here
/// — that `hablar` has six copied presente forms and six senses — are facts
/// about the shipped artifact, and a fixture that invented them would keep
/// passing after the artifact changed.
void main() {
  late BundledDictionary dictionary;
  late LocalDictionaryProvider provider;
  late AppDatabase db;
  late FixedClock clock;
  late CaptureRepository capture;
  late SettingsRepository settings;
  late PromotionService promotion;

  /// Local start of the review day the fixed clock sits in — day offset 0, and
  /// therefore the `dueAt` of the very first promoted word.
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

  Future<CaptureResult> captureWord(String word, {int senseIndex = 0}) async {
    final enrichment = (await provider.lookup(
      word,
      lang: 'es',
      glossLang: 'ru',
    ))!;
    return capture.captureSense(
      enrichment: enrichment,
      sense: enrichment.senses[senseIndex],
    );
  }

  Future<LearningUnit> unit(String id) =>
      (db.select(db.learningUnits)..where((u) => u.id.equals(id))).getSingle();

  Future<List<LearningUnit>> unitsIn(List<String> ids) =>
      (db.select(db.learningUnits)..where((u) => u.id.isIn(ids))).get();

  group('promote', () {
    test('activates a fresh unit and leaves FSRS to the first grade', () async {
      final casa = await captureWord('casa');

      final action = await promotion.promote([casa.learningUnitId]);
      final promoted = await unit(casa.learningUnitId);

      expect(promoted.status, UnitStatus.active);
      expect(promoted.dueAt, dayStart);
      // Asserted explicitly, and it is not pedantry: FSRS derives stability and
      // difficulty from the FIRST GRADE, so a promotion that fabricated them
      // would make the first real review update a memory the user never had.
      expect(promoted.fsrsStability, 0);
      expect(promoted.fsrsDifficulty, 0);
      expect(promoted.fsrsState, FsrsState.fresh);
      expect(promoted.reps, 0);
      expect(promoted.lapses, 0);
      expect(promoted.lastReviewedAt, isNull);

      expect(action.before.single.status, UnitStatus.inbox);
      expect(action.before.single.dueAt, isNull);
      expect(action.firstDueAt, dayStart);
      expect(action.lastDueAt, dayStart);
    });

    test('writes nothing to ReviewLogs', () async {
      final casa = await captureWord('casa');
      await promotion.promote([casa.learningUnitId]);

      // Promotion is not a review. A log with no grade in it would corrupt the
      // only history FSRS parameters could ever be re-optimised from.
      expect(await db.select(db.reviewLogs).get(), isEmpty);
    });

    test('hands out slots in the order the caller asked for', () async {
      await settings.setDailyNewUnitLimit(1);
      final casa = await captureWord('casa');
      final libro = await captureWord('libro');
      final mesa = await captureWord('mesa');

      final action = await promotion.promote([
        mesa.learningUnitId,
        casa.learningUnitId,
        libro.learningUnitId,
      ]);

      // The Inbox hands its ids over in display order, which after a seed
      // import is textbook frequency — so that order has to survive into the
      // queue instead of being replaced by whatever SQLite returned.
      expect((await unit(mesa.learningUnitId)).dueAt, dayStart);
      expect((await unit(casa.learningUnitId)).dueAt, dayStart + kMsPerDay);
      expect(
        (await unit(libro.learningUnitId)).dueAt,
        dayStart + 2 * kMsPerDay,
      );
      expect(action.lastDueAt, dayStart + 2 * kMsPerDay);
    });

    test('refuses units that are already active or removed', () async {
      final casa = await captureWord('casa');
      final libro = await captureWord('libro');
      await promotion.promote([casa.learningUnitId]);
      await promotion.dismiss([libro.learningUnitId]);

      final action = await promotion.promote([
        casa.learningUnitId,
        libro.learningUnitId,
        'no-such-unit',
      ]);

      expect(action.before, isEmpty);
      expect(action.isEmpty, isTrue);
      expect(action.firstDueAt, isNull);
      // The removed word stays removed: «Убрать» then «В словарь» from a stale
      // list must not quietly resurrect it.
      expect((await unit(libro.learningUnitId)).deletedAt, isNotNull);
      expect((await unit(libro.learningUnitId)).status, UnitStatus.inbox);
    });

    test('an empty selection is a no-op, not a crash', () async {
      final casa = await captureWord('casa');

      // The multi-select bottom bar can be tapped with nothing selected, and a
      // bulk sheet can be confirmed after the last row was triaged elsewhere.
      expect((await promotion.promote([])).isEmpty, isTrue);
      expect((await promotion.dismiss([])).isEmpty, isTrue);
      expect((await promotion.restore([])).isEmpty, isTrue);
      expect((await promotion.suspend([])).isEmpty, isTrue);
      await promotion.undo(const PromoteAction(before: []));

      expect((await unit(casa.learningUnitId)).status, UnitStatus.inbox);
    });
  });

  group('the conjugation cascade', () {
    test('creates six active forms, never before their meaning', () async {
      final hablar = await captureWord('hablar');

      final action = await promotion.promote([hablar.learningUnitId]);
      final created = await unitsIn(action.createdUnitIds);
      final parent = await unit(hablar.learningUnitId);

      expect(created, hasLength(6));
      expect(created.every((u) => u.kind == UnitKind.conjugationForm), isTrue);
      expect(created.every((u) => u.status == UnitStatus.active), isTrue);
      expect(created.every((u) => u.fsrsState == FsrsState.fresh), isTrue);
      // `hablo` gives the meaning of `hablar` away, so a form may never arrive
      // before the sense it was derived from.
      expect(
        created.map((u) => u.dueAt),
        everyElement(parent.dueAt! + kMsPerDay),
      );
      expect(action.lastDueAt, parent.dueAt! + kMsPerDay);
    });

    test('creates none for a second sense of the same verb', () async {
      final first = await captureWord('hablar');
      final second = await captureWord('hablar', senseIndex: 1);
      await promotion.promote([first.learningUnitId]);

      final action = await promotion.promote([second.learningUnitId]);

      expect(action.createdUnitIds, isEmpty);
      expect(action.before, hasLength(1));
    });

    test('cascades once when two senses go through together', () async {
      final first = await captureWord('hablar');
      final second = await captureWord('hablar', senseIndex: 1);
      await settings.setDailyNewUnitLimit(1);

      final action = await promotion.promote([
        first.learningUnitId,
        second.learningUnitId,
      ]);
      final created = await unitsIn(action.createdUnitIds);

      expect(created, hasLength(6));
      // Behind the LAST promoted meaning, not the first: both senses are given
      // away by the same six forms.
      final laterParent = await unit(second.learningUnitId);
      expect(laterParent.dueAt, dayStart + kMsPerDay);
      expect(
        created.map((u) => u.dueAt),
        everyElement(greaterThanOrEqualTo(laterParent.dueAt! + kMsPerDay)),
      );
    });

    test('is suppressed by the setting and by the per-verb override', () async {
      await settings.setAutoConjugationOnPromote(value: false);
      final hablar = await captureWord('hablar');
      final comer = await captureWord('comer');

      final off = await promotion.promote([hablar.learningUnitId]);
      expect(off.createdUnitIds, isEmpty);

      // The word card's per-verb switch overrides the default in both
      // directions, for this call only.
      final on = await promotion.promote([
        comer.learningUnitId,
      ], withConjugations: true);
      expect(on.createdUnitIds, hasLength(6));

      await settings.setAutoConjugationOnPromote(value: true);
      final vivir = await captureWord('vivir');
      final suppressed = await promotion.promote([
        vivir.learningUnitId,
      ], withConjugations: false);
      expect(suppressed.createdUnitIds, isEmpty);
    });

    test('the forms consume introduction slots of their own', () async {
      await settings.setDailyNewUnitLimit(1);
      final casa = await captureWord('casa');
      final hablar = await captureWord('hablar');

      final action = await promotion.promote([
        casa.learningUnitId,
        hablar.learningUnitId,
      ]);
      final created = await unitsIn(action.createdUnitIds);

      // Two senses plus six forms is EIGHT introductions, not two. Reserving
      // only the two would put six cards on days the budget had already spent,
      // and «по 10 в день» would be a number the app quotes and does not keep.
      expect((await unit(casa.learningUnitId)).dueAt, dayStart);
      expect((await unit(hablar.learningUnitId)).dueAt, dayStart + kMsPerDay);
      expect(
        created.map((u) => u.dueAt),
        everyElement(dayStart + 7 * kMsPerDay),
      );
      expect(action.lastDueAt, dayStart + 7 * kMsPerDay);
    });
  });

  group('resume', () {
    /// A unit with real FSRS memory, paused by the user.
    Future<String> studiedThenSuspended() async {
      final casa = await captureWord('casa');
      await promotion.promote([casa.learningUnitId]);
      await (db.update(
        db.learningUnits,
      )..where((u) => u.id.equals(casa.learningUnitId))).write(
        LearningUnitsCompanion(
          fsrsStability: const Value(12.5),
          fsrsDifficulty: const Value(6.25),
          fsrsState: const Value(FsrsState.review),
          reps: const Value(3),
          lapses: const Value(1),
          lastReviewedAt: Value(clock.nowMs() - 30 * kMsPerDay),
          dueAt: Value(clock.nowMs() - 20 * kMsPerDay),
        ),
      );
      await promotion.suspend([casa.learningUnitId]);
      return casa.learningUnitId;
    }

    test('keeps the memory and comes back due now', () async {
      final id = await studiedThenSuspended();

      final action = await promotion.resume([id]);
      final resumed = await unit(id);

      expect(action, isA<ResumeAction>());
      expect(resumed.status, UnitStatus.active);
      expect(resumed.fsrsStability, 12.5);
      expect(resumed.fsrsDifficulty, 6.25);
      expect(resumed.fsrsState, FsrsState.review);
      expect(resumed.reps, 3);
      expect(resumed.lapses, 1);
      // Not months overdue. FSRS still measures elapsed time from
      // `lastReviewedAt`, so retrievability is correctly low and the next
      // interval correctly short — without a wall of red for taking a break.
      expect(resumed.dueAt, clock.nowMs());
    });

    test('takes no introduction slot away from a new word', () async {
      final resumed = await studiedThenSuspended();
      final libro = await captureWord('libro');

      await promotion.promote([resumed, libro.learningUnitId]);

      expect((await unit(resumed)).dueAt, clock.nowMs());
      expect((await unit(libro.learningUnitId)).dueAt, dayStart);
    });

    test('a never-studied suspended unit is a plain introduction', () async {
      final casa = await captureWord('casa');
      await promotion.promote([casa.learningUnitId]);
      await promotion.suspend([casa.learningUnitId]);

      await promotion.resume([casa.learningUnitId]);

      expect((await unit(casa.learningUnitId)).dueAt, dayStart);
      expect((await unit(casa.learningUnitId)).fsrsState, FsrsState.fresh);
    });
  });

  group('undo', () {
    test('restores the exact snapshot and erases the cascade', () async {
      final hablar = await captureWord('hablar');
      final before = await unit(hablar.learningUnitId);
      clock.advance(const Duration(minutes: 5));

      final action = await promotion.promote([hablar.learningUnitId]);
      await promotion.undo(action);
      final after = await unit(hablar.learningUnitId);

      expect(after.status, before.status);
      expect(after.dueAt, before.dueAt);
      expect(after.deletedAt, before.deletedAt);
      // Verbatim, not re-stamped: an undone action must leave no trace at all,
      // because `updated_at` is the whole conflict story of a future sync.
      expect(after.updatedAt, before.updatedAt);

      final forms = await (db.select(
        db.learningUnits,
      )..where((u) => u.kind.equalsValue(UnitKind.conjugationForm))).get();
      expect(forms, isEmpty);
      expect(await unitsIn(action.createdUnitIds), isEmpty);
    });

    test('frees the introduction slots the promotion took', () async {
      await settings.setDailyNewUnitLimit(1);
      final casa = await captureWord('casa');
      final libro = await captureWord('libro');

      final action = await promotion.promote([casa.learningUnitId]);
      await promotion.undo(action);
      await promotion.promote([libro.learningUnitId]);

      // The position is derived from a live COUNT, so nothing has to decrement
      // a cursor for the day to come back.
      expect((await unit(libro.learningUnitId)).dueAt, dayStart);
    });

    test('puts a suspended unit back where it was', () async {
      final casa = await captureWord('casa');
      await promotion.promote([casa.learningUnitId]);
      final before = await unit(casa.learningUnitId);

      final action = await promotion.suspend([casa.learningUnitId]);
      expect((await unit(casa.learningUnitId)).dueAt, isNull);

      await promotion.undo(action);
      final after = await unit(casa.learningUnitId);
      expect(after.status, before.status);
      expect(after.dueAt, before.dueAt);
      expect(after.updatedAt, before.updatedAt);
    });
  });

  group('dismiss, restore and suspend', () {
    test('dismiss leaves status alone so restore is exact', () async {
      final inboxWord = await captureWord('casa');
      final activeWord = await captureWord('libro');
      await promotion.promote([activeWord.learningUnitId]);

      final action = await promotion.dismiss([
        inboxWord.learningUnitId,
        activeWord.learningUnitId,
      ]);

      expect(action.before, hasLength(2));
      for (final id in [inboxWord.learningUnitId, activeWord.learningUnitId]) {
        expect((await unit(id)).deletedAt, clock.nowMs());
      }
      // The zone each word belongs to is still written on the row, which is
      // what makes «Вернуть» exact with no extra column.
      expect((await unit(inboxWord.learningUnitId)).status, UnitStatus.inbox);
      expect((await unit(activeWord.learningUnitId)).status, UnitStatus.active);

      await promotion.restore([
        inboxWord.learningUnitId,
        activeWord.learningUnitId,
      ]);
      expect((await unit(inboxWord.learningUnitId)).deletedAt, isNull);
      expect((await unit(activeWord.learningUnitId)).deletedAt, isNull);
      expect((await unit(activeWord.learningUnitId)).status, UnitStatus.active);
    });

    test('restore only touches rows that are actually removed', () async {
      final casa = await captureWord('casa');
      final before = await unit(casa.learningUnitId);

      final action = await promotion.restore([casa.learningUnitId]);

      expect(action.before, isEmpty);
      expect((await unit(casa.learningUnitId)).updatedAt, before.updatedAt);
    });

    test('suspend refuses a unit that is not scheduled', () async {
      final casa = await captureWord('casa');

      final action = await promotion.suspend([casa.learningUnitId]);

      // Suspending an Inbox unit would move it out of the Инбокс without
      // putting it in the Словарь — a word that vanishes from both lists.
      expect(action.before, isEmpty);
      expect((await unit(casa.learningUnitId)).status, UnitStatus.inbox);
    });

    test('suspend keeps FSRS history and clears the schedule', () async {
      final casa = await captureWord('casa');
      await promotion.promote([casa.learningUnitId]);
      await (db.update(
        db.learningUnits,
      )..where((u) => u.id.equals(casa.learningUnitId))).write(
        const LearningUnitsCompanion(fsrsStability: Value(9.5), reps: Value(2)),
      );

      await promotion.suspend([casa.learningUnitId]);
      final suspended = await unit(casa.learningUnitId);

      expect(suspended.status, UnitStatus.suspended);
      expect(suspended.dueAt, isNull);
      expect(suspended.fsrsStability, 9.5);
      expect(suspended.reps, 2);
    });
  });

  group('the isolate runner', () {
    test('produces the same result as the direct path', () async {
      // The threshold is the ONLY difference: `promoteIn` opens its own
      // transaction either way, and `computeWithDatabase` is called from
      // outside one — drift blocks on `serializableConnection()` inside a
      // transaction zone, so collapsing the two halves would deadlock here.
      final viaIsolate = PromotionService(
        db,
        clock: clock,
        settings: settings,
        isolateThreshold: 1,
      );
      final hablar = await captureWord('hablar');

      final action = await viaIsolate.promote([hablar.learningUnitId]);

      expect(action.before.single.status, UnitStatus.inbox);
      expect(action.createdUnitIds, hasLength(6));
      expect((await unit(hablar.learningUnitId)).status, UnitStatus.active);
      expect(await unitsIn(action.createdUnitIds), hasLength(6));

      await viaIsolate.undo(action);
      expect((await unit(hablar.learningUnitId)).status, UnitStatus.inbox);
      expect(await unitsIn(action.createdUnitIds), isEmpty);
    });
  });
}
