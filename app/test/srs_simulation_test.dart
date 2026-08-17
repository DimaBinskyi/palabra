import 'dart:math' show Random;

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/review_repository.dart';
import 'package:palabra/src/domain/review/review_candidate.dart';
import 'package:palabra/src/domain/srs/fsrs_memory.dart';
import 'package:palabra/src/domain/srs/palabra_scheduler.dart';
import 'package:palabra/src/domain/time/clock.dart';

/// A year of reviews, run for real, asserted on INVARIANTS rather than numbers.
///
/// Pinning "on day 180 there are 37 cards" would pin FSRS's tuned parameters
/// and make every future retune a red test for no reason. What must never
/// happen is different: a stability of zero or NaN reaching the database, a
/// difficulty outside [1, 10], a `reps` that stops matching the log history, or
/// a session that quietly grows past the two pacing limits. Any of those is
/// unrecoverable — with no server and no sync, a corrupted schedule is the only
/// copy there is.
///
/// It is also a performance regression test. The whole point of a pure
/// scheduler and a pure queue is that a year of history costs milliseconds, so
/// the runtime bound below is part of the design, not decoration.
void main() {
  test('200 units over 365 days keep every schedule invariant', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);

    final clock = FixedClock(DateTime(2026, 1, 1, 9));
    final repo = ReviewRepository(
      db,
      scheduler: PalabraScheduler(
        clock: clock,
        // Seeded, not disabled: fuzzing is on in production, and a run without
        // it would not exercise the code path that actually ships.
        random: Random(4242),
      ),
    );

    const unitCount = 200;
    const days = 365;
    const dailyNewUnitLimit = 10;
    const dailyReviewLimit = 40;

    await _seed(db, clock: clock, count: unitCount, perDay: dailyNewUnitLimit);

    // The stochastic user. Deliberately fallible and deliberately slow
    // sometimes, so Hard, Again and the re-exposure path all get exercised.
    final user = Random(2026);
    final sessionSizes = <int>[];
    final introducedPerDay = <int>[];
    final reviewedPerDay = <int>[];

    final elapsed = Stopwatch()..start();

    for (var day = 0; day < days; day++) {
      clock.now = DateTime(2026, 1, 1 + day, 9);

      final session = await repo.queue.build(
        dailyReviewLimit: dailyReviewLimit,
        dailyNewUnitLimit: dailyNewUnitLimit,
      );
      sessionSizes.add(session.length);
      introducedPerDay.add(session.where((entry) => entry.isFresh).length);
      reviewedPerDay.add(session.where((entry) => entry.isReview).length);

      for (final entry in session) {
        clock.advance(const Duration(seconds: 20));
        final result = await repo.recordAnswer(
          unitId: entry.unitId,
          outcome: _answer(user),
        );

        switch (result.write) {
          // A mis-tap wrote nothing; the session shows the card again.
          case ReviewWrite.misTap:
            clock.advance(const Duration(seconds: 20));
            await repo.recordAnswer(
              unitId: entry.unitId,
              outcome: _answer(user, deliberate: true),
            );
          // Again requeues once, with an easier exercise, and that second
          // exposure is evidence — no FSRS call, no rep.
          case ReviewWrite.scheduled when result.grade == ReviewGrade.again:
            clock.advance(const Duration(seconds: 20));
            await repo.recordAnswer(
              unitId: entry.unitId,
              outcome: _answer(user, deliberate: true),
              schedules: false,
            );
          case _:
            break;
        }
      }
    }

    elapsed.stop();

    // --- pacing held for a year, not just on day one ------------------------

    expect(
      introducedPerDay.every((count) => count <= dailyNewUnitLimit),
      isTrue,
      reason: 'the closed-loop budget is what survives a skipped day',
    );
    expect(
      reviewedPerDay.every((count) => count <= dailyReviewLimit),
      isTrue,
      reason: 'three weeks away must still produce one normal session',
    );
    expect(
      introducedPerDay.reduce((a, b) => a + b),
      unitCount,
      reason: 'every unit was introduced exactly once',
    );

    // The two limits cap review-state and fresh units; learning and relearning
    // are additive ON PURPOSE, because they are cards mid-acquisition whose
    // steps are measured in minutes — deferring yesterday's failures by a day
    // is exactly what a step ladder exists to prevent. So the promise a session
    // can actually keep is that the TYPICAL day is ~50 cards and that failures
    // never compound into a debt: a bad week is followed by a normal one.
    final sorted = [...sessionSizes]..sort();
    expect(
      sorted[sessionSizes.length ~/ 2],
      lessThanOrEqualTo(dailyReviewLimit + dailyNewUnitLimit),
      reason: 'the median day is a normal session',
    );
    expect(
      sessionSizes.every(
        (size) => size <= 2 * (dailyReviewLimit + dailyNewUnitLimit),
      ),
      isTrue,
      reason: 'no debt spiral: the ladder tier drains, it does not accumulate',
    );

    // --- nothing impossible reached the database ----------------------------

    final units = await db.select(db.learningUnits).get();
    expect(units, hasLength(unitCount));

    final logs = await db.select(db.reviewLogs).get();
    final repsByUnit = <String, int>{};
    for (final log in logs) {
      for (final value in [
        log.prevStability,
        log.newStability,
        log.prevDifficulty,
        log.newDifficulty,
        log.elapsedDays,
        log.scheduledDays,
      ]) {
        expect(value == null || value.isFinite, isTrue, reason: '$log');
      }
      if (log.newStability != null) {
        expect(log.newStability, greaterThan(0));
        repsByUnit[log.learningUnitId] =
            (repsByUnit[log.learningUnitId] ?? 0) + 1;
      }
    }

    for (final unit in units) {
      expect(unit.fsrsStability.isFinite, isTrue, reason: unit.id);
      expect(unit.fsrsDifficulty.isFinite, isTrue, reason: unit.id);
      expect(unit.fsrsStability, greaterThan(0), reason: unit.id);
      expect(unit.fsrsDifficulty, inInclusiveRange(1, 10), reason: unit.id);
      expect(unit.fsrsState, isNot(FsrsState.fresh), reason: unit.id);
      expect(unit.dueAt, isNotNull, reason: unit.id);
      expect(unit.lastReviewedAt, isNotNull, reason: unit.id);

      // A6, the invariant this whole design turns on: `reps` counts scheduled
      // reviews, so it equals the number of logs that carry a new stability —
      // never the number of logs.
      expect(unit.reps, repsByUnit[unit.id] ?? 0, reason: unit.id);
      expect(unit.reps, greaterThan(0), reason: unit.id);

      // Reconstructing the memory re-runs `FsrsMemory`'s own assertion that
      // fresh <=> never reviewed <=> reps == 0.
      expect(FsrsMemory.fromRow(unit).stability, unit.fsrsStability);
    }

    expect(
      logs.length,
      greaterThan(repsByUnit.values.fold<int>(0, (a, b) => a + b)),
      reason: 're-exposures were written as evidence, without a rep',
    );

    // A SMOKE TEST for pathological slowness — an accidental O(n²) in the
    // scheduler or a query that scans the log table per answer — and not a
    // benchmark. It is deliberately loose, because it is a WALL-CLOCK assertion
    // inside a suite that runs its files in parallel: the same run that takes
    // ~24s alone takes half again as long with a dozen other files competing for
    // the same cores, and a budget tight enough to be a benchmark just fails on
    // a busy machine.
    //
    // 90s over 10197 answers is ~9ms each, which no correct implementation of
    // this write path can exceed. If this ever fires, profile — do not raise it.
    expect(
      elapsed.elapsed,
      lessThan(const Duration(seconds: 90)),
      reason: '${logs.length} answers took ${elapsed.elapsedMilliseconds}ms',
    );
  }, timeout: const Timeout(Duration(minutes: 2)));
}

/// One answer from a fallible, sometimes-slow user.
///
/// [deliberate] is the second look after a wrong answer or a mis-tap: never
/// under the mis-tap floor, and mostly right.
AnswerOutcome _answer(Random user, {bool deliberate = false}) {
  const types = [
    ExerciseType.mcRecognition,
    ExerciseType.mcProduction,
    ExerciseType.typedProduction,
    ExerciseType.cloze,
    ExerciseType.conjugationDrill,
  ];

  final roll = user.nextDouble();
  final correct = deliberate ? roll < 0.9 : roll < 0.82;

  return AnswerOutcome.choice(
    exerciseType: types[user.nextInt(types.length)],
    isCorrect: correct,
    // 1.5% of taps land under the 350ms floor, which is roughly what a sticky
    // digitizer produces and enough to keep that branch honest.
    durationMs: deliberate
        ? 900 + user.nextInt(6000)
        : (user.nextDouble() < 0.015
              ? user.nextInt(349)
              : 400 + user.nextInt(9000)),
    userSaidEasy: !deliberate && correct && user.nextDouble() < 0.05,
  );
}

/// 200 promoted-but-unseen units, paced the way `IntroductionScheduler` paces
/// them: [perDay] per review day, from tomorrow onward.
Future<void> _seed(
  AppDatabase db, {
  required FixedClock clock,
  required int count,
  required int perDay,
}) async {
  final start = DateTime(2026, 1, 1);

  await db.transaction(() async {
    for (var i = 0; i < count; i++) {
      final id = i.toString().padLeft(3, '0');
      await db
          .into(db.lemmas)
          .insert(
            LemmasCompanion.insert(
              id: 'lemma-$id',
              word: 'palabra$id',
              language: 'es',
              partOfSpeech: i % 5 == 0 ? 'verb' : 'noun',
              frequencyRank: Value(i + 1),
              dataSource: DataSource.openData,
              createdAt: clock.nowMs(),
              updatedAt: clock.nowMs(),
            ),
          );
      await db
          .into(db.senses)
          .insert(
            SensesCompanion.insert(
              id: 'sense-$id',
              lemmaId: 'lemma-$id',
              gloss: 'значение $id',
              dataSource: DataSource.openData,
              createdAt: clock.nowMs(),
              updatedAt: clock.nowMs(),
            ),
          );
      await db
          .into(db.learningUnits)
          .insert(
            LearningUnitsCompanion.insert(
              id: 'unit-$id',
              kind: UnitKind.sense,
              senseId: Value('sense-$id'),
              status: UnitStatus.active,
              // A queue POSITION, not a schedule: nothing has been learned yet.
              dueAt: Value(
                DateTime(
                  start.year,
                  start.month,
                  start.day + i ~/ perDay,
                  4,
                ).millisecondsSinceEpoch,
              ),
              createdAt: clock.nowMs(),
              updatedAt: clock.nowMs(),
            ),
          );
    }
  });
}
