import 'dart:math' show Random;

import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/domain/srs/fsrs_memory.dart';
import 'package:palabra/src/domain/srs/palabra_scheduler.dart';
import 'package:palabra/src/domain/time/clock.dart';

/// The Palabra half of scheduling: state mapping, day-snapping, the two due
/// predicates, lapse accounting and reproducibility.
///
/// The FSRS arithmetic itself is proved elsewhere, against 872 generated
/// py-fsrs vectors (`fsrs_conformance_test.dart`). The stability and difficulty
/// values pinned below come from that same reference implementation, not from
/// running our own code and writing down what it said.
///
/// Dates are mid-June deliberately: no time zone changes its offset then, so
/// these assertions hold wherever the test runs.
void main() {
  // 09:00 local, comfortably inside a review day.
  final morning = DateTime(2026, 6, 15, 9);

  PalabraScheduler schedulerAt(
    DateTime now, {
    bool enableFuzzing = false,
    int dayCutoffHour = 4,
    Random? random,
  }) => PalabraScheduler(
    clock: FixedClock(now),
    enableFuzzing: enableFuzzing,
    dayCutoffHour: dayCutoffHour,
    random: random,
  );

  FsrsMemory reviewing({
    required double stability,
    required double difficulty,
    required DateTime lastReviewedAt,
    int reps = 3,
    int lapses = 0,
    DateTime? dueAt,
  }) => FsrsMemory(
    state: FsrsState.review,
    stability: stability,
    difficulty: difficulty,
    lastReviewedAt: lastReviewedAt,
    dueAt: dueAt ?? lastReviewedAt,
    reps: reps,
    lapses: lapses,
  );

  group('FsrsMemory', () {
    test('fresh <=> never reviewed <=> reps == 0', () {
      // The invariant every other assumption rests on: `reps` is the count of
      // scheduling events, so a unit with reps > 0 has been through FSRS and
      // cannot still be new.
      final fresh = FsrsMemory.fresh();
      expect(fresh.state, FsrsState.fresh);
      expect(fresh.lastReviewedAt, isNull);
      expect(fresh.reps, 0);
      expect(fresh.isFresh, isTrue);

      expect(
        () => FsrsMemory(state: FsrsState.learning, reps: 0),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => FsrsMemory(state: FsrsState.fresh, reps: 4),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => FsrsMemory(state: FsrsState.fresh, lastReviewedAt: morning),
        throwsA(isA<AssertionError>()),
      );
    });

    test('0.0 in the S/D columns reads back as null, not as zero', () {
      // The columns are NOT NULL DEFAULT 0 and cannot change without a
      // migration. FSRS clamps S to >= 0.001 and D to [1, 10], so zero is
      // unreachable as a real value and is a safe "not computed yet" sentinel.
      final row = _unit(fsrsState: FsrsState.fresh);
      final memory = FsrsMemory.fromRow(row);

      expect(memory.stability, isNull);
      expect(memory.difficulty, isNull);
      expect(memory.toCompanion().fsrsStability.value, 0.0);
      expect(memory.toCompanion().fsrsDifficulty.value, 0.0);
    });

    test('a reviewed row round-trips through the companion', () {
      final row = _unit(
        fsrsState: FsrsState.review,
        fsrsStability: 12.5,
        fsrsDifficulty: 6.25,
        reps: 4,
        lapses: 1,
        leechFlaggedAtLapses: 6,
        lastReviewedAt: morning.millisecondsSinceEpoch,
        dueAt: morning.millisecondsSinceEpoch + 86400000,
      );

      final companion = FsrsMemory.fromRow(row).toCompanion();

      expect(companion.fsrsState.value, FsrsState.review);
      expect(companion.fsrsStability.value, 12.5);
      expect(companion.fsrsDifficulty.value, 6.25);
      expect(companion.reps.value, 4);
      expect(companion.lapses.value, 1);
      expect(companion.leechFlaggedAtLapses.value, 6);
      expect(companion.lastReviewedAt.value, row.lastReviewedAt);
      expect(companion.dueAt.value, row.dueAt);
    });
  });

  group('golden schedules', () {
    test('fresh -> learning -> review, with py-fsrs numbers', () {
      final scheduler = schedulerAt(morning);

      final first = scheduler.apply(FsrsMemory.fresh(), ReviewGrade.good);
      expect(first.memory.state, FsrsState.learning);
      expect(first.memory.step, 1);
      expect(first.memory.stability, closeTo(2.3065, 1e-9));
      expect(first.memory.difficulty, closeTo(2.118103970459016, 1e-9));
      expect(first.memory.reps, 1);
      expect(first.memory.lastReviewedAt, morning.toUtc());
      // A learning step is an EXACT instant: ten minutes must mean ten minutes,
      // or the second half of the ladder never happens inside one session.
      expect(
        first.memory.dueAt,
        morning.toUtc().add(const Duration(minutes: 10)),
      );
      expect(first.prevStability, isNull);
      expect(first.elapsedDays, isNull);

      final tenLater = morning.add(const Duration(minutes: 10));
      final second = scheduler.apply(
        first.memory,
        ReviewGrade.good,
        at: tenLater,
      );

      expect(second.memory.state, FsrsState.review);
      expect(second.memory.step, isNull);
      expect(second.memory.stability, closeTo(2.3065, 1e-9));
      expect(second.memory.difficulty, closeTo(2.111214235785395, 1e-9));
      expect(second.memory.reps, 2);
      expect(second.prevStability, closeTo(2.3065, 1e-9));
      expect(second.elapsedDays, closeTo(10 / 1440, 1e-9));
      // FSRS said "+2 days" from 09:10; the stored due is snapped back.
      expect(second.memory.dueAt!.toLocal(), DateTime(2026, 6, 17, 4));
    });

    test('a same-day Hard never shrinks stability', () {
      // The wrapper-level guard for PATCH P1. Palabra requeues a failed card at
      // index + 4 inside the same session, so "answered again a few minutes
      // later" is the normal path for exactly the words being struggled with.
      final scheduler = schedulerAt(morning);
      final learned = scheduler.apply(FsrsMemory.fresh(), ReviewGrade.good);

      final again = scheduler.apply(
        learned.memory,
        ReviewGrade.hard,
        at: morning.add(const Duration(minutes: 1)),
      );

      expect(
        again.memory.stability,
        greaterThanOrEqualTo(learned.memory.stability!),
      );
      expect(again.memory.stability, closeTo(2.3065, 1e-9));
      expect(again.memory.difficulty, closeTo(4.752858488532557, 1e-9));
      expect(again.memory.state, FsrsState.learning);
      expect(again.memory.step, 1);
    });

    test('review -> Again -> relearning, and back out', () {
      final scheduler = schedulerAt(morning);
      final memory = reviewing(
        stability: 10,
        difficulty: 5,
        lastReviewedAt: morning.subtract(const Duration(days: 10)),
      );

      final lapsed = scheduler.apply(memory, ReviewGrade.again);

      expect(lapsed.memory.state, FsrsState.relearning);
      expect(lapsed.memory.step, 0);
      expect(lapsed.memory.stability, closeTo(1.3919869729546932, 1e-9));
      expect(lapsed.memory.difficulty, closeTo(8.341762369296838, 1e-9));
      expect(lapsed.isLapse, isTrue);
      expect(lapsed.memory.lapses, 1);
      expect(lapsed.memory.reps, 4);
      expect(lapsed.elapsedDays, closeTo(10, 1e-9));
      // Relearning is a step-ladder state, so its due date is exact, not
      // snapped.
      expect(
        lapsed.memory.dueAt,
        morning.toUtc().add(const Duration(minutes: 10)),
      );

      final recovered = scheduler.apply(
        lapsed.memory,
        ReviewGrade.good,
        at: morning.add(const Duration(minutes: 10)),
      );
      expect(recovered.memory.state, FsrsState.review);
      expect(recovered.memory.step, isNull);
      expect(recovered.isLapse, isFalse);
      expect(recovered.memory.lapses, 1, reason: 'one forgetting, one lapse');
    });

    test('the leech refractory marker is carried through untouched', () {
      // Flagging is a product decision made against the new lapse count; the
      // scheduler must not quietly clear or set it.
      final scheduler = schedulerAt(morning);
      final memory = FsrsMemory(
        state: FsrsState.review,
        stability: 4,
        difficulty: 7,
        lastReviewedAt: morning.subtract(const Duration(days: 3)),
        reps: 9,
        lapses: 6,
        leechFlaggedAtLapses: 6,
      );

      expect(
        scheduler.apply(memory, ReviewGrade.again).memory.leechFlaggedAtLapses,
        6,
      );
    });
  });

  group('day snapping', () {
    test('every review-state due date lands exactly on the cutoff', () {
      for (final hour in [0, 3, 4, 9, 17, 23]) {
        final at = DateTime(2026, 6, 15, hour, 37, 12, 345);
        final scheduler = schedulerAt(at);
        final outcome = scheduler.apply(
          reviewing(
            stability: 6,
            difficulty: 5,
            lastReviewedAt: at.subtract(const Duration(days: 6)),
          ),
          ReviewGrade.good,
        );

        final due = outcome.memory.dueAt!.toLocal();
        expect(outcome.memory.state, FsrsState.review);
        expect(
          [due.hour, due.minute, due.second, due.millisecond],
          [4, 0, 0, 0],
          reason: 'reviewed at $hour:37 -> $due',
        );
        expect(due.isAfter(at), isTrue);
      }
    });

    test('a 09:00 review scheduled +8 days is available to an 08:00 session', () {
      // The failure this exists to prevent: without snapping the card is due at
      // 09:00 and a user who studies at 08:00 sees it a day late — every time,
      // compounding for the life of the card.
      final scheduler = schedulerAt(morning);

      final outcome = scheduler.apply(
        reviewing(
          stability: 2.4,
          difficulty: 5,
          lastReviewedAt: morning.subtract(const Duration(days: 2)),
        ),
        ReviewGrade.good,
      );

      expect(outcome.memory.stability, closeTo(8.270126647157836, 1e-9));
      expect(outcome.memory.dueAt!.toLocal(), DateTime(2026, 6, 23, 4));
      expect(outcome.scheduledDays, closeTo(7 + 19 / 24, 1e-9));

      final eightAm = DateTime(2026, 6, 23, 8);
      expect(scheduler.isDue(outcome.memory, at: eightAm), isTrue);
      expect(
        scheduler.isDue(outcome.memory, at: DateTime(2026, 6, 22, 23, 59)),
        isFalse,
      );
    });

    test('a 03:00 review belongs to the previous review day', () {
      // 01:30 and 03:00 sessions are the evening before, not a new day. A card
      // answered then and scheduled "+1 day" is due when TODAY starts, at 04:00
      // — an hour later by the clock, but a whole review day later.
      final at = DateTime(2026, 6, 15, 3);
      final scheduler = schedulerAt(at);

      final outcome = scheduler.apply(
        reviewing(
          stability: 0.5,
          difficulty: 10,
          lastReviewedAt: at.subtract(const Duration(days: 1)),
        ),
        ReviewGrade.hard,
      );

      expect(outcome.memory.stability, closeTo(0.7864449315844878, 1e-9));
      expect(outcome.memory.dueAt!.toLocal(), DateTime(2026, 6, 15, 4));
      expect(scheduler.isDue(outcome.memory, at: at), isFalse);
      expect(
        scheduler.isDue(outcome.memory, at: DateTime(2026, 6, 15, 4, 30)),
        isTrue,
      );
    });

    test('the cutoff hour comes from settings, not from a constant', () {
      final scheduler = schedulerAt(morning, dayCutoffHour: 2);

      final outcome = scheduler.apply(
        reviewing(
          stability: 6,
          difficulty: 5,
          lastReviewedAt: morning.subtract(const Duration(days: 6)),
        ),
        ReviewGrade.good,
      );

      expect(outcome.memory.dueAt!.toLocal().hour, 2);
    });
  });

  group('due predicates', () {
    test('learning and relearning are due by exact instant, +20min ahead', () {
      final scheduler = schedulerAt(morning);

      for (final state in [FsrsState.learning, FsrsState.relearning]) {
        FsrsMemory at(Duration ahead) => FsrsMemory(
          state: state,
          step: 0,
          stability: 1,
          difficulty: 5,
          dueAt: morning.toUtc().add(ahead),
          lastReviewedAt: morning.toUtc(),
          reps: 1,
        );

        expect(scheduler.isDue(at(const Duration(minutes: -1))), isTrue);
        expect(scheduler.isDue(at(const Duration(minutes: 19))), isTrue);
        expect(scheduler.isDue(at(const Duration(minutes: 21))), isFalse);
      }
    });

    test('fresh and review are due by day, to the 04:00 boundary', () {
      final today = DateTime(2026, 6, 15, 4);
      final tomorrow = DateTime(2026, 6, 16, 4);

      FsrsMemory dueOn(DateTime day) => FsrsMemory(
        state: FsrsState.review,
        stability: 5,
        difficulty: 5,
        dueAt: day.toUtc(),
        lastReviewedAt: today.subtract(const Duration(days: 5)),
        reps: 2,
      );

      final lateTonight = schedulerAt(DateTime(2026, 6, 15, 23, 59));
      expect(lateTonight.isDue(dueOn(today)), isTrue);
      expect(
        lateTonight.isDue(dueOn(tomorrow)),
        isFalse,
        reason:
            'the end of a review day is the START of the next one; comparing '
            'inclusively against it would surface every card a day early',
      );

      // 03:59 is still the previous review day...
      expect(
        schedulerAt(DateTime(2026, 6, 16, 3, 59)).isDue(dueOn(tomorrow)),
        isFalse,
      );
      // ...and 04:01 is not.
      expect(
        schedulerAt(DateTime(2026, 6, 16, 4, 1)).isDue(dueOn(tomorrow)),
        isTrue,
      );
    });

    test('a fresh unit with no queue position is never due', () {
      // Null `due_at` is what keeps the whole Inbox out of every queue, and SQL
      // agrees: a comparison against NULL is NULL, not true.
      expect(schedulerAt(morning).isDue(FsrsMemory.fresh()), isFalse);
    });

    test('the SQL bounds match isDue exactly', () {
      // These two getters are what the queue query passes to `dueBy()`. If they
      // and `isDue` ever disagree, a card either never appears in the session
      // or never leaves it.
      final scheduler = schedulerAt(morning);

      final ladder = FsrsMemory(
        state: FsrsState.learning,
        step: 0,
        stability: 1,
        difficulty: 5,
        dueAt: morning.toUtc().add(const Duration(minutes: 19)),
        lastReviewedAt: morning.toUtc(),
        reps: 1,
      );
      expect(
        ladder.dueAt!.millisecondsSinceEpoch <= scheduler.instantDueBoundMs(),
        scheduler.isDue(ladder),
      );

      final byDay = FsrsMemory(
        state: FsrsState.review,
        stability: 5,
        difficulty: 5,
        dueAt: DateTime(2026, 6, 15, 4).toUtc(),
        lastReviewedAt: morning.subtract(const Duration(days: 5)),
        reps: 2,
      );
      expect(
        byDay.dueAt!.millisecondsSinceEpoch <= scheduler.dayDueBoundMs(),
        scheduler.isDue(byDay),
      );

      expect(
        scheduler.dayDueBoundMs(),
        DateTime(2026, 6, 16, 4).millisecondsSinceEpoch - 1,
      );
      expect(
        scheduler.instantDueBoundMs(),
        morning.millisecondsSinceEpoch + 20 * 60 * 1000,
      );
    });
  });

  group('lapses', () {
    test('only a review-state Again counts', () {
      final scheduler = schedulerAt(morning);

      final fromReview = scheduler.apply(
        reviewing(
          stability: 8,
          difficulty: 5,
          lastReviewedAt: morning.subtract(const Duration(days: 8)),
          lapses: 2,
        ),
        ReviewGrade.again,
      );
      expect(fromReview.isLapse, isTrue);
      expect(fromReview.memory.lapses, 3);

      // Failing a card still on the ladder means it was never learned, not that
      // it was forgotten. Counting it would flag half the deck in week one.
      final fromLearning = scheduler.apply(
        FsrsMemory(
          state: FsrsState.learning,
          step: 1,
          stability: 2,
          difficulty: 5,
          lastReviewedAt: morning.subtract(const Duration(minutes: 10)),
          reps: 1,
        ),
        ReviewGrade.again,
      );
      expect(fromLearning.isLapse, isFalse);
      expect(fromLearning.memory.lapses, 0);

      final fromRelearning = scheduler.apply(
        FsrsMemory(
          state: FsrsState.relearning,
          step: 0,
          stability: 2,
          difficulty: 5,
          lastReviewedAt: morning.subtract(const Duration(minutes: 10)),
          reps: 5,
          lapses: 1,
        ),
        ReviewGrade.again,
      );
      expect(fromRelearning.isLapse, isFalse);
      expect(fromRelearning.memory.lapses, 1);

      final hard = scheduler.apply(
        reviewing(
          stability: 8,
          difficulty: 5,
          lastReviewedAt: morning.subtract(const Duration(days: 8)),
        ),
        ReviewGrade.hard,
      );
      expect(hard.isLapse, isFalse);
      expect(hard.memory.lapses, 0);
    });
  });

  group('determinism', () {
    test('a seeded Random reproduces a whole session exactly', () {
      List<int?> run(int seed) {
        final scheduler = schedulerAt(
          morning,
          enableFuzzing: true,
          random: Random(seed),
        );
        var memory = reviewing(
          stability: 40,
          difficulty: 5,
          lastReviewedAt: morning.subtract(const Duration(days: 40)),
        );
        final due = <int?>[];
        for (var i = 0; i < 10; i++) {
          final outcome = scheduler.apply(
            memory,
            ReviewGrade.good,
            at: morning.add(Duration(days: i * 40)),
          );
          due.add(outcome.memory.dueAt?.millisecondsSinceEpoch);
          memory = outcome.memory;
        }
        return due;
      }

      expect(run(4242), run(4242));
      expect(run(4242), isNot(run(1)));
    });

    test('with fuzzing off two schedulers agree exactly', () {
      final a = schedulerAt(morning);
      final b = schedulerAt(morning);
      final memory = reviewing(
        stability: 40,
        difficulty: 5,
        lastReviewedAt: morning.subtract(const Duration(days: 40)),
      );

      expect(
        a.apply(memory, ReviewGrade.good).memory.dueAt,
        b.apply(memory, ReviewGrade.good).memory.dueAt,
      );
    });
  });

  group('preview and retrievability', () {
    test('preview covers all four grades and never fuzzes', () {
      final scheduler = schedulerAt(
        morning,
        enableFuzzing: true,
        random: Random(7),
      );
      final memory = reviewing(
        stability: 40,
        difficulty: 5,
        lastReviewedAt: morning.subtract(const Duration(days: 40)),
      );

      final first = scheduler.preview(memory);
      expect(first.keys, containsAll(ReviewGrade.values));
      expect(
        first[ReviewGrade.easy]!.newStability,
        greaterThan(first[ReviewGrade.hard]!.newStability),
      );

      // Rendering a debug panel must not shift the interval the user then gets:
      // if preview consumed the fuzz stream, the second call would differ.
      expect(
        scheduler.preview(memory)[ReviewGrade.good]!.memory.dueAt,
        first[ReviewGrade.good]!.memory.dueAt,
      );
    });

    test('retrievability is 0 when there is nothing to recall', () {
      final scheduler = schedulerAt(morning);
      expect(scheduler.retrievability(FsrsMemory.fresh()), 0);

      final memory = reviewing(
        stability: 10,
        difficulty: 5,
        lastReviewedAt: morning,
      );
      expect(scheduler.retrievability(memory), closeTo(1, 1e-9));
      expect(
        scheduler.retrievability(
          memory,
          at: morning.add(const Duration(days: 10)),
        ),
        lessThan(0.95),
      );
    });
  });
}

/// A `learning_units` row with only the FSRS columns that matter set.
LearningUnit _unit({
  required FsrsState fsrsState,
  double fsrsStability = 0,
  double fsrsDifficulty = 0,
  int? fsrsStep,
  int reps = 0,
  int lapses = 0,
  int? leechFlaggedAtLapses,
  int? lastReviewedAt,
  int? dueAt,
}) => LearningUnit(
  id: 'unit-1',
  createdAt: 0,
  updatedAt: 0,
  kind: UnitKind.sense,
  senseId: 'sense-1',
  status: UnitStatus.active,
  fsrsStability: fsrsStability,
  fsrsDifficulty: fsrsDifficulty,
  fsrsState: fsrsState,
  fsrsStep: fsrsStep,
  reps: reps,
  lapses: lapses,
  leechFlaggedAtLapses: leechFlaggedAtLapses,
  lastReviewedAt: lastReviewedAt,
  dueAt: dueAt,
);
