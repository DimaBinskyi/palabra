import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show immutable;

import '../../data/db/app_database.dart';
import '../../data/db/tables.dart';

/// A unit's FSRS memory state, and the boundary of the vendored algorithm.
///
/// `fsrs/fsrs_algorithm.dart`'s `Card` NEVER leaves `domain/srs/`: this is the
/// type the rest of the app passes around. That matters for one concrete
/// reason — `Card` is mutable and carries a `cardId` we do not have (ours is
/// always 0), so letting it escape would invite code that mutates scheduling
/// state outside the single write path in `ReviewRepository.recordAnswer`.
@immutable
class FsrsMemory {
  const FsrsMemory({
    required this.state,
    this.step,
    this.stability,
    this.difficulty,
    this.dueAt,
    this.lastReviewedAt,
    this.reps = 0,
    this.lapses = 0,
    this.leechFlaggedAtLapses,
  }) : assert(
         (state == FsrsState.fresh) == (lastReviewedAt == null) &&
             (state == FsrsState.fresh) == (reps == 0),
         'fresh <=> never reviewed <=> reps == 0. A unit that is any of those '
         'three without being all of them has had its state written by '
         'something other than ReviewRepository.recordAnswer, and its schedule '
         'is no longer derivable from its history.',
       );

  /// A unit that has been promoted but never reviewed.
  ///
  /// [dueAt] is a queue POSITION, not a schedule — `IntroductionScheduler`
  /// spreads promoted units over future days with it and may rewrite it freely.
  factory FsrsMemory.fresh({DateTime? dueAt}) =>
      FsrsMemory(state: FsrsState.fresh, dueAt: dueAt);

  /// Reads the memory out of a stored unit.
  ///
  /// Null stability/difficulty are stored as `0.0`, which is a SAFE SENTINEL
  /// rather than a lossy encoding: FSRS clamps stability to >= 0.001 and
  /// difficulty to [1, 10], so neither can ever legitimately be zero. That is
  /// what lets the column stay `NOT NULL DEFAULT 0` — as it already shipped —
  /// while the domain keeps the "not yet computed" state the algorithm needs.
  factory FsrsMemory.fromRow(LearningUnit row) => FsrsMemory(
    state: row.fsrsState,
    step: row.fsrsStep,
    stability: row.fsrsStability == 0 ? null : row.fsrsStability,
    difficulty: row.fsrsDifficulty == 0 ? null : row.fsrsDifficulty,
    dueAt: _fromMs(row.dueAt),
    lastReviewedAt: _fromMs(row.lastReviewedAt),
    reps: row.reps,
    lapses: row.lapses,
    leechFlaggedAtLapses: row.leechFlaggedAtLapses,
  );

  /// `fresh` is FSRS's "new". Renamed because `new` is a Dart keyword.
  final FsrsState state;

  /// Index into the learning / relearning step ladder; null in `review`.
  final int? step;

  /// FSRS stability, in days. Null until the first review.
  final double? stability;

  /// FSRS difficulty, in [1, 10]. Null until the first review.
  final double? difficulty;

  /// When this next surfaces. Read two ways — see `PalabraScheduler.isDue`.
  final DateTime? dueAt;

  final DateTime? lastReviewedAt;

  /// Scheduled reviews only. A same-session re-exposure does not bump it.
  final int reps;

  /// Times a unit already in `review` was graded Again.
  final int lapses;

  /// Non-null ⇒ flagged as a leech, at this lapse count.
  final int? leechFlaggedAtLapses;

  bool get isFresh => state == FsrsState.fresh;

  /// True while the unit is on a minute-scale step ladder.
  ///
  /// These are the two states whose `dueAt` is an exact instant rather than a
  /// day bucket, which is the whole reason the due predicate has two halves.
  bool get isOnStepLadder =>
      state == FsrsState.learning || state == FsrsState.relearning;

  /// The FSRS columns of `learning_units`, and only those.
  ///
  /// Deliberately no `updatedAt`: the caller owns the clock and the
  /// transaction. Composed into the single UPDATE that
  /// `ReviewRepository.recordAnswer` issues alongside the ReviewLog insert.
  LearningUnitsCompanion toCompanion() => LearningUnitsCompanion(
    fsrsState: Value(state),
    fsrsStep: Value(step),
    fsrsStability: Value(stability ?? 0),
    fsrsDifficulty: Value(difficulty ?? 0),
    dueAt: Value(_toMs(dueAt)),
    lastReviewedAt: Value(_toMs(lastReviewedAt)),
    reps: Value(reps),
    lapses: Value(lapses),
    leechFlaggedAtLapses: Value(leechFlaggedAtLapses),
  );

  @override
  String toString() =>
      'FsrsMemory(state: $state, step: $step, stability: $stability, '
      'difficulty: $difficulty, dueAt: $dueAt, '
      'lastReviewedAt: $lastReviewedAt, reps: $reps, lapses: $lapses, '
      'leechFlaggedAtLapses: $leechFlaggedAtLapses)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FsrsMemory &&
          other.state == state &&
          other.step == step &&
          other.stability == stability &&
          other.difficulty == difficulty &&
          other.dueAt == dueAt &&
          other.lastReviewedAt == lastReviewedAt &&
          other.reps == reps &&
          other.lapses == lapses &&
          other.leechFlaggedAtLapses == leechFlaggedAtLapses;

  @override
  int get hashCode => Object.hash(
    state,
    step,
    stability,
    difficulty,
    dueAt,
    lastReviewedAt,
    reps,
    lapses,
    leechFlaggedAtLapses,
  );

  // Timestamps are stored as UTC epoch milliseconds and read back as UTC, so
  // that a device moving between time zones never shifts a schedule. Only the
  // day boundary is local, and that lives in `ReviewDay`.
  static DateTime? _fromMs(int? ms) =>
      ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);

  static int? _toMs(DateTime? at) => at?.millisecondsSinceEpoch;
}
