import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/queries.dart';
import 'package:palabra/src/domain/promotion/introduction_scheduler.dart';
import 'package:palabra/src/domain/time/clock.dart';

/// The introduction queue, which exists so that promoting 500 words does not
/// put 500 cards on one morning.
///
/// Every expectation is written against `DateTime(2026, 8, 14, 4)` — the local
/// 04:00 cutoff of the fixed clock's day — rather than against
/// `startOfReviewDayMs`, so these tests measure the OFFSET arithmetic and not
/// their own copy of the day boundary. The boundary itself is `clock_test.dart`'s.
void main() {
  late AppDatabase db;
  late FixedClock clock;
  late IntroductionScheduler scheduler;

  /// Local start of the review day the fixed clock sits in.
  final dayStart = DateTime(2026, 8, 14, 4).millisecondsSinceEpoch;

  setUp(() {
    db = AppDatabase.memory();
    // 09:00 local, comfortably inside one review day so no test result depends
    // on which side of 04:00 the machine's zone puts it.
    clock = FixedClock(DateTime(2026, 8, 14, 9));
    scheduler = IntroductionScheduler(db, clock: clock);
  });

  tearDown(() => db.close());

  /// Inserts [count] promoted-but-never-reviewed units, all on one lemma.
  ///
  /// One lemma with [count] senses rather than [count] lemmas: the partial
  /// unique index allows exactly one unit per sense, which is the only
  /// constraint that matters here, and 2920 rows of reference data would make
  /// the arithmetic tests slow for nothing.
  Future<List<String>> seedQueued(
    int count, {
    required int dueAt,
    int createdAt = 1000,
    int? freqGlobal,
    UnitStatus status = UnitStatus.active,
    String prefix = 'q',
    int reps = 0,
  }) async {
    final lemmaId = 'lemma-$prefix';
    await db
        .into(db.lemmas)
        .insert(
          LemmasCompanion.insert(
            id: lemmaId,
            word: 'palabra-$prefix',
            language: 'es',
            partOfSpeech: 'noun',
            freqGlobal: Value(freqGlobal),
            dataSource: DataSource.openData,
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
        );

    final ids = [for (var i = 0; i < count; i++) '$prefix-unit-$i'];
    await db.batch((batch) {
      batch.insertAll(db.senses, [
        for (var i = 0; i < count; i++)
          SensesCompanion.insert(
            id: '$prefix-sense-$i',
            lemmaId: lemmaId,
            gloss: 'значение $i',
            dataSource: DataSource.openData,
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
      ]);
      batch.insertAll(db.learningUnits, [
        for (var i = 0; i < count; i++)
          LearningUnitsCompanion.insert(
            id: ids[i],
            kind: UnitKind.sense,
            senseId: Value('$prefix-sense-$i'),
            status: status,
            dueAt: Value(dueAt),
            reps: Value(reps),
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
      ]);
    });
    return ids;
  }

  Future<LearningUnit> unit(String id) =>
      (db.select(db.learningUnits)..where((u) => u.id.equals(id))).getSingle();

  group('reserve', () {
    test('spreads 25 over three days at 10 a day', () async {
      final slots = await scheduler.reserve(25, dailyLimit: 10);

      expect(slots, hasLength(25));
      expect(slots.sublist(0, 10), everyElement(dayStart));
      expect(slots.sublist(10, 20), everyElement(dayStart + kMsPerDay));
      expect(slots.sublist(20, 25), everyElement(dayStart + 2 * kMsPerDay));
    });

    test('hands out a first slot that is already in the past', () async {
      final slots = await scheduler.reserve(1, dailyLimit: 10);

      // Day offset 0 is the START of the current review day, not "tomorrow" —
      // so the first promoted word is reviewable the moment it is promoted.
      expect(slots.single, dayStart);
      expect(slots.single, lessThan(clock.nowMs()));
    });

    test('continues the queue instead of restarting it', () async {
      await seedQueued(2920, dueAt: dayStart);

      final slots = await scheduler.reserve(1, dailyLimit: 10);

      expect(await scheduler.queuedCount(), 2920);
      expect(slots.single, dayStart + 292 * kMsPerDay);
    });

    test('counts positions already handed out for months ahead', () async {
      // The queue predicate asks "how far have we got by T"; reserving needs
      // the whole queue, so a slot 300 days out still has to occupy its day.
      await seedQueued(10, dueAt: dayStart + 300 * kMsPerDay);

      final slots = await scheduler.reserve(1, dailyLimit: 10);

      expect(slots.single, dayStart + kMsPerDay);
    });

    test('2920 at 10 a day reaches 291 days out', () async {
      // The number the bulk-promote sheet has to state out loud. The shipped
      // seed is bigger still: 2798 lemmas plus 2850 conjugation forms is 5648
      // units, which at the same pace is 564 days.
      final slots = await scheduler.reserve(2920, dailyLimit: 10);

      expect(slots.last, dayStart + 291 * kMsPerDay);
      expect(
        DateTime.fromMillisecondsSinceEpoch(slots.last),
        DateTime(2027, 6, 1, 4),
      );
    });

    test('frees a day again when a reservation is taken back', () async {
      final ids = await seedQueued(10, dueAt: dayStart);
      expect(
        (await scheduler.reserve(1, dailyLimit: 10)).single,
        dayStart + kMsPerDay,
      );

      // Undo hard-deletes cascaded units and restores snapshots; either way the
      // unit stops being queued, and the position is derived from a live COUNT
      // rather than a stored cursor, so the day it held comes back by itself.
      await (db.delete(db.learningUnits)..where((u) => u.id.isIn(ids))).go();

      expect((await scheduler.reserve(1, dailyLimit: 10)).single, dayStart);
    });

    test('ignores units that are not waiting to be introduced', () async {
      await seedQueued(
        5,
        dueAt: dayStart,
        prefix: 'inbox',
        status: UnitStatus.inbox,
      );
      await seedQueued(
        5,
        dueAt: dayStart,
        prefix: 'suspended',
        status: UnitStatus.suspended,
      );
      final removed = await seedQueued(5, dueAt: dayStart, prefix: 'removed');
      await (db.update(db.learningUnits)..where((u) => u.id.isIn(removed)))
          .write(LearningUnitsCompanion(deletedAt: Value(clock.nowMs())));
      final studied = await seedQueued(5, dueAt: dayStart, prefix: 'studied');
      await (db.update(
        db.learningUnits,
      )..where((u) => u.id.isIn(studied))).write(
        const LearningUnitsCompanion(
          fsrsState: Value(FsrsState.review),
          reps: Value(3),
        ),
      );

      expect(await scheduler.queuedCount(), 0);
      expect((await scheduler.reserve(1, dailyLimit: 10)).single, dayStart);
    });

    test('reserves nothing for a count of zero and survives limit 0', () async {
      expect(await scheduler.reserve(0, dailyLimit: 10), isEmpty);
      expect(await scheduler.reserve(3, dailyLimit: 0), [
        dayStart,
        dayStart + kMsPerDay,
        dayStart + 2 * kMsPerDay,
      ]);
    });
  });

  group('rebalance', () {
    test('re-paces the whole queue at the new limit', () async {
      await seedQueued(9, dueAt: dayStart + 40 * kMsPerDay);

      final moved = await scheduler.rebalance(dailyLimit: 3);

      expect(moved, 9);
      final dueAt = [
        for (var i = 0; i < 9; i++) (await unit('q-unit-$i')).dueAt,
      ];
      expect(dueAt.sublist(0, 3), everyElement(dayStart));
      expect(dueAt.sublist(3, 6), everyElement(dayStart + kMsPerDay));
      expect(dueAt.sublist(6, 9), everyElement(dayStart + 2 * kMsPerDay));
    });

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

    test('never touches a unit that has been studied', () async {
      await seedQueued(
        1,
        dueAt: dayStart + 40 * kMsPerDay,
        prefix: 'studied',
        reps: 4,
      );
      await seedQueued(1, dueAt: dayStart + 40 * kMsPerDay, prefix: 'new');

      final moved = await scheduler.rebalance(dailyLimit: 10);

      // `reps > 0` means something has been learned, and from that moment
      // `due_at` is a schedule rather than a queue position.
      expect(moved, 1);
      expect((await unit('studied-unit-0')).dueAt, dayStart + 40 * kMsPerDay);
      expect((await unit('new-unit-0')).dueAt, dayStart);
    });

    test('rescues a fresh unit that has no position at all', () async {
      await seedQueued(1, dueAt: dayStart, prefix: 'lost');
      await (db.update(db.learningUnits)
            ..where((u) => u.id.equals('lost-unit-0')))
          .write(const LearningUnitsCompanion(dueAt: Value(null)));

      // Invisible to every queue until something gives it a day, and nothing
      // else ever would.
      expect(await scheduler.queuedCount(), 0);
      expect(await scheduler.rebalance(dailyLimit: 10), 1);
      expect((await unit('lost-unit-0')).dueAt, dayStart);
    });

    test('stamps updatedAt and reports zero on an empty queue', () async {
      await seedQueued(1, dueAt: dayStart);

      await scheduler.rebalance(dailyLimit: 10);
      expect((await unit('q-unit-0')).updatedAt, clock.nowMs());

      await (db.delete(db.learningUnits)).go();
      expect(await scheduler.rebalance(dailyLimit: 10), 0);
    });
  });

  group('queuePreview', () {
    test('buckets the queue by review day', () async {
      await seedQueued(3, dueAt: dayStart, prefix: 'today');
      await seedQueued(2, dueAt: dayStart + kMsPerDay, prefix: 'tomorrow');
      await seedQueued(1, dueAt: dayStart + 29 * kMsPerDay, prefix: 'edge');

      final preview = await scheduler.queuePreview();

      expect(preview, {0: 3, 1: 2, 29: 1});
    });

    test('folds overdue positions into today and drops the far tail', () async {
      await seedQueued(2, dueAt: dayStart - 5 * kMsPerDay, prefix: 'overdue');
      await seedQueued(4, dueAt: dayStart + 30 * kMsPerDay, prefix: 'far');

      final preview = await scheduler.queuePreview();

      // A position in the past is where the user will actually meet the word:
      // today. Anything past the window is omitted rather than piled onto the
      // last bar, because the histogram is a shape and not a total.
      expect(preview, {0: 2});
      expect(await scheduler.queuePreview(days: 31), {0: 2, 30: 4});
    });
  });
}
