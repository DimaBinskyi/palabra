import 'dart:math' show Random;

import 'package:flutter/foundation.dart' show immutable;

import '../../data/db/tables.dart';
import '../time/clock.dart';
import 'fsrs/fsrs_algorithm.dart' as fsrs;
import 'fsrs_memory.dart';

/// The app's only scheduler. Pure, synchronous, and the only caller of the
/// vendored FSRS algorithm.
///
/// Nothing here touches the database, the clock or the file system: `apply` is
/// a function of its arguments, so a schedule can be replayed exactly from a
/// `FixedClock` and a seeded [Random]. Only `ReviewRepository.recordAnswer` may
/// call it — see the write-path rule in the global decisions.
class PalabraScheduler {
  PalabraScheduler({
    required this.clock,
    double desiredRetention = 0.9,
    this.dayCutoffHour = 4,
    bool enableFuzzing = true,
    Random? random,
    List<double> parameters = fsrs.defaultParameters,
  }) : _scheduler = fsrs.Scheduler(
         parameters: parameters,
         desiredRetention: desiredRetention,
         learningSteps: learningSteps,
         relearningSteps: relearningSteps,
         enableFuzzing: enableFuzzing,
         random: random,
       ),
       // Preview must never consume the fuzz generator: a debug panel that
       // shifted the next real interval every time it rendered would make the
       // seeded-Random reproducibility guarantee a lie.
       _unfuzzed = fsrs.Scheduler(
         parameters: parameters,
         desiredRetention: desiredRetention,
         learningSteps: learningSteps,
         relearningSteps: relearningSteps,
         enableFuzzing: false,
       );

  /// FSRS's own tuned ladder, kept as shipped.
  ///
  /// These are minutes, and they only mean minutes because learning cards use
  /// the exact-instant due predicate — see [isDue].
  static const learningSteps = [Duration(minutes: 1), Duration(minutes: 10)];
  static const relearningSteps = [Duration(minutes: 10)];

  /// How far ahead a step-ladder card may be pulled into the current session.
  ///
  /// A 10-minute step inside a 3–8 minute session would otherwise never come
  /// back round, and the card would sit unfinished until tomorrow — which is
  /// the opposite of what a short step is for.
  static const learnAhead = Duration(minutes: 20);

  /// The one source of "now". Never `DateTime.now()` — see `domain/time/`.
  final Clock clock;

  /// Local hour at which one review day becomes the next, from
  /// `AppSettings.dayCutoffHour`.
  final int dayCutoffHour;

  final fsrs.Scheduler _scheduler;
  final fsrs.Scheduler _unfuzzed;

  /// Applies [grade] to [memory] and returns the new state plus everything the
  /// review log needs.
  ///
  /// [at] defaults to the injected clock's now. Nothing is written here; the
  /// caller persists [ScheduleOutcome.memory] and the log in one transaction.
  ScheduleOutcome apply(FsrsMemory memory, ReviewGrade grade, {DateTime? at}) =>
      _apply(_scheduler, memory, grade, at ?? clock.nowUtc());

  /// What each of the four grades would do, without scheduling anything.
  ///
  /// Fuzz is off, so two previews of the same card agree with each other — and
  /// with the interval the user is about to be shown.
  Map<ReviewGrade, ScheduleOutcome> preview(FsrsMemory memory, {DateTime? at}) {
    final now = at ?? clock.nowUtc();
    return {
      for (final grade in ReviewGrade.values)
        grade: _apply(_unfuzzed, memory, grade, now),
    };
  }

  /// Predicted probability of recall right now, in [0, 1].
  ///
  /// Zero for a unit that has never been reviewed: there is no memory to decay
  /// yet. (Upstream dart-fsrs throws on a null stability here; py-fsrs returns
  /// 0, and 0 is the answer that makes sense to a caller.)
  double retrievability(FsrsMemory memory, {DateTime? at}) {
    if (memory.stability == null || memory.lastReviewedAt == null) return 0;
    final now = (at ?? clock.nowUtc()).toUtc();
    return _scheduler.getCardRetrievability(
      _toCard(memory, now),
      currentDateTime: now,
    );
  }

  /// The two due predicates, on one `due_at` column.
  ///
  /// * `learning` / `relearning` are due by EXACT INSTANT, with [learnAhead] of
  ///   look-ahead, because their steps are measured in minutes.
  /// * `fresh` / `review` are due by DAY: anything landing before the end of
  ///   the current review day counts, so a card scheduled "+2 days" from a
  ///   09:00 review is available to an 08:00 session two days later instead of
  ///   a day late, forever.
  ///
  /// This must agree with the queue SQL exactly — the queue is what the user
  /// sees, this is what the session logic believes, and a card that is due by
  /// one and not the other either never appears or never leaves. The SQL builds
  /// its bound from [instantDueBoundMs] / [dayDueBoundMs] rather than
  /// reimplementing the comparison.
  bool isDue(FsrsMemory memory, {DateTime? at}) {
    final dueAt = memory.dueAt;
    if (dueAt == null) return false;

    final now = at ?? clock.nowUtc();
    final bound = memory.isOnStepLadder
        ? instantDueBoundMs(at: now)
        : dayDueBoundMs(at: now);
    return dueAt.millisecondsSinceEpoch <= bound;
  }

  /// The `due_at <= ?` bound for `learning` / `relearning` units.
  int instantDueBoundMs({DateTime? at}) =>
      (at ?? clock.nowUtc()).millisecondsSinceEpoch + learnAhead.inMilliseconds;

  /// The `due_at <= ?` bound for `fresh` / `review` units.
  ///
  /// One millisecond BEFORE the end of the review day, not the end itself: the
  /// window is half-open, and its end is the *start* of tomorrow. A review card
  /// snapped to that boundary is due tomorrow, and comparing inclusively
  /// against it would surface every one of them a full day early.
  int dayDueBoundMs({DateTime? at}) =>
      ReviewDay.of(at ?? clock.nowUtc(), cutoffHour: dayCutoffHour).endMs - 1;

  ScheduleOutcome _apply(
    fsrs.Scheduler scheduler,
    FsrsMemory memory,
    ReviewGrade grade,
    DateTime at,
  ) {
    final now = at.toUtc();
    final reviewed = scheduler.reviewCard(
      _toCard(memory, now),
      _ratingOf(grade),
      reviewDateTime: now,
    );

    final card = reviewed.card;
    final state = _stateOf(card.state);

    // A lapse is forgetting something that was learned. Failing a card still on
    // the step ladder means it was never learned in the first place, and
    // counting that would flag half the deck as a leech in week one.
    final isLapse =
        memory.state == FsrsState.review && grade == ReviewGrade.again;

    final dueAt = state == FsrsState.review
        ? _snapToDayStart(card.due)
        : card.due.toUtc();

    return ScheduleOutcome(
      memory: FsrsMemory(
        state: state,
        step: card.step,
        stability: card.stability,
        difficulty: card.difficulty,
        dueAt: dueAt,
        lastReviewedAt: now,
        reps: memory.reps + 1,
        lapses: memory.lapses + (isLapse ? 1 : 0),
        // Leech flagging is a product decision made against the new lapse
        // count, not a scheduling one. It belongs to whoever offers the
        // suggestion, so the refractory marker is carried through untouched.
        leechFlaggedAtLapses: memory.leechFlaggedAtLapses,
      ),
      prevStability: memory.stability,
      prevDifficulty: memory.difficulty,
      newStability: card.stability!,
      newDifficulty: card.difficulty!,
      elapsedDays: memory.lastReviewedAt == null
          ? null
          : _inDays(now.difference(memory.lastReviewedAt!)),
      scheduledDays: _inDays(dueAt.difference(now)),
      isLapse: isLapse,
    );
  }

  /// Pulls a review-state due date back to the day boundary at or before it.
  ///
  /// FSRS returns "+2 days" as an exact instant, so a card answered at 09:00
  /// comes back at 09:00. A user who studies at 08:00 would then see it a day
  /// late — and because the next interval is measured from that later review,
  /// the drift compounds for the life of the card.
  DateTime _snapToDayStart(DateTime due) =>
      ReviewDay.of(due, cutoffHour: dayCutoffHour).start.toUtc();

  /// Builds the vendored algorithm's mutable [fsrs.Card] from our memory.
  ///
  /// `fresh` becomes FSRS's `learning` at step 0 with null S/D, which is
  /// exactly what "never reviewed" means to the algorithm. `cardId` is always
  /// 0: we key on the learning unit's UUID and FSRS never reads the id.
  fsrs.Card _toCard(FsrsMemory memory, DateTime now) => fsrs.Card(
    cardId: 0,
    state: switch (memory.state) {
      FsrsState.fresh || FsrsState.learning => fsrs.State.learning,
      FsrsState.review => fsrs.State.review,
      FsrsState.relearning => fsrs.State.relearning,
    },
    step: memory.state == FsrsState.review ? null : (memory.step ?? 0),
    stability: memory.stability,
    difficulty: memory.difficulty,
    due: memory.dueAt?.toUtc() ?? now,
    lastReview: memory.lastReviewedAt?.toUtc(),
  );

  static FsrsState _stateOf(fsrs.State state) => switch (state) {
    fsrs.State.learning => FsrsState.learning,
    fsrs.State.review => FsrsState.review,
    fsrs.State.relearning => FsrsState.relearning,
  };

  static fsrs.Rating _ratingOf(ReviewGrade grade) => switch (grade) {
    ReviewGrade.again => fsrs.Rating.again,
    ReviewGrade.hard => fsrs.Rating.hard,
    ReviewGrade.good => fsrs.Rating.good,
    ReviewGrade.easy => fsrs.Rating.easy,
  };

  /// Fractional days, for the two REAL columns on `review_logs`.
  static double _inDays(Duration d) =>
      d.inMicroseconds / Duration.microsecondsPerDay;
}

/// Everything one graded answer changes, ready for the single write.
///
/// Carries the before values as well as the after ones because `ReviewLogs` is
/// the only record from which FSRS parameters could ever be re-optimised for
/// this user, and a log that says only where a card ended up cannot be replayed.
@immutable
class ScheduleOutcome {
  const ScheduleOutcome({
    required this.memory,
    required this.prevStability,
    required this.prevDifficulty,
    required this.newStability,
    required this.newDifficulty,
    required this.elapsedDays,
    required this.scheduledDays,
    required this.isLapse,
  });

  /// The unit's state after the answer. Persist this, nothing else.
  final FsrsMemory memory;

  /// Null on a first review — there was no memory to have.
  final double? prevStability;
  final double? prevDifficulty;

  final double newStability;
  final double newDifficulty;

  /// Days since the previous review, fractional. Null on a first review.
  final double? elapsedDays;

  /// Days until the unit is next due, fractional and AFTER day-snapping — the
  /// gap the user will actually experience, not FSRS's raw interval.
  final double scheduledDays;

  /// True only for `review` -> Again. See the lapse rule in `apply`.
  final bool isLapse;

  /// When the unit is next due. Convenience for the UI's «через 3 дня».
  DateTime? get dueAt => memory.dueAt;

  @override
  String toString() =>
      'ScheduleOutcome(${memory.state}, step: ${memory.step}, '
      'S: $prevStability -> $newStability, '
      'D: $prevDifficulty -> $newDifficulty, '
      'due in ${scheduledDays.toStringAsFixed(3)}d, isLapse: $isLapse)';
}
