/// What one triage gesture did, in exactly the form an undo needs.
///
/// Every triage action returns one of these and the screen keeps it for the six
/// seconds the «Отменить» snackbar is up. Undo, not a confirmation dialog: a
/// modal per decision is friction repeated hundreds of times, while an undo is
/// paid for only by the people who actually made a mistake.
///
/// A bulk action is ONE action carrying many snapshots, not many actions — the
/// user made one gesture, so «Отменить» must reverse one gesture.
library;

import 'package:flutter/foundation.dart' show immutable;

import '../../data/db/app_database.dart';
import '../../data/db/tables.dart';

/// The columns a triage action can change, read before it changed them.
///
/// Deliberately only these five. Promotion never writes FSRS state (it is
/// initialised from the first grade, not fabricated at promotion), and the
/// three other verbs only ever touch `status` / `due_at` / `deleted_at`, so a
/// snapshot of anything more would be recording fields that cannot differ.
///
/// [updatedAt] is restored VERBATIM rather than re-stamped: an undo must leave
/// the row indistinguishable from one the action never touched, which is what
/// keeps a future sync layer — whose whole conflict story is `updated_at` —
/// from replicating a change the user took back.
@immutable
class UnitSnapshot {
  const UnitSnapshot({
    required this.id,
    required this.status,
    required this.dueAt,
    required this.deletedAt,
    required this.updatedAt,
  });

  /// Reads the snapshot out of a row, inside the same transaction that is about
  /// to overwrite it.
  factory UnitSnapshot.of(LearningUnit row) => UnitSnapshot(
    id: row.id,
    status: row.status,
    dueAt: row.dueAt,
    deletedAt: row.deletedAt,
    updatedAt: row.updatedAt,
  );

  final String id;
  final UnitStatus status;

  /// Null for an Inbox unit and for a suspended one — that is what keeps
  /// untriaged words out of every queue.
  final int? dueAt;

  final int? deletedAt;
  final int updatedAt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UnitSnapshot &&
          other.id == id &&
          other.status == status &&
          other.dueAt == dueAt &&
          other.deletedAt == deletedAt &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, status, dueAt, deletedAt, updatedAt);

  @override
  String toString() =>
      'UnitSnapshot($id, $status, due: $dueAt, deleted: $deletedAt)';
}

/// One undoable triage gesture.
///
/// Sealed so that a screen showing a snackbar has to say which of the five
/// verbs it is describing — «В словарь», «Отложить», «Убрать» and «Вернуть»
/// are four different sentences, and a single generic «Готово» is how a user
/// ends up undoing the wrong thing.
sealed class TriageAction {
  const TriageAction({
    required this.before,
    this.createdUnitIds = const <String>[],
  });

  /// The rows as they were, one per unit the action actually changed.
  ///
  /// Units the guard rejected — already active, already removed, not there at
  /// all — are ABSENT rather than recorded unchanged, so `before.length` is the
  /// honest count for «В словарь (37)» and an empty list means the gesture did
  /// nothing and needs no snackbar.
  final List<UnitSnapshot> before;

  /// Units this action brought into existence, which undo HARD-deletes.
  ///
  /// `promoteAllMeanings` fills this — a sense with no unit yet is created
  /// directly active. A tombstone for a row that is seconds old, has no
  /// review history and was never seen by the user is noise in every query
  /// that has to step over it forever.
  final List<String> createdUnitIds;

  /// True when the guard rejected everything and there is nothing to undo.
  bool get isEmpty => before.isEmpty && createdUnitIds.isEmpty;

  /// The honest size of the gesture: rows changed plus rows brought into
  /// existence. `before` alone undercounts the one verb that creates units.
  int get unitCount => before.length + createdUnitIds.length;
}

/// An action that puts units (back) into the review rotation, and therefore
/// knows when the user will actually see them.
///
/// The dates are the whole point of the type. Promoting 496 lemmas creates 1186
/// units once the conjugation cascade is counted, and at ten introductions a day
/// the last of them is 119 days out — a fact the confirm sheet must state
/// («по 10 в день — последнее 3 октября») instead of a bare «500 слов», which
/// reads like they all arrive tomorrow.
sealed class SchedulingAction extends TriageAction {
  const SchedulingAction({
    required super.before,
    super.createdUnitIds,
    this.firstDueAt,
    this.lastDueAt,
    this.introducedCount = 0,
  });

  /// Earliest introduction slot handed out, ms epoch. Null when nothing moved.
  ///
  /// Normally already in the PAST: day offset 0 resolves to the start of the
  /// current review day, so the first promoted word is reviewable immediately.
  final int? firstDueAt;

  /// Latest introduction slot handed out, ms epoch, INCLUDING the conjugation
  /// cascade. Null when nothing moved.
  final int? lastDueAt;

  /// How many units actually consumed a reserved introduction slot.
  ///
  /// The pace line divides THIS, never [unitCount]: a resumed or revived
  /// studied unit comes back due now and takes no slot, so quoting the total
  /// against «по N в день» would state arithmetic the user can see is wrong.
  ///
  /// Paired with [lastDueAt] this is the introduction range only for
  /// `promoteAllMeaningsIn`; `promoteIn`'s [lastDueAt] still maxes over every
  /// written due date, including a resumed card's own schedule.
  final int introducedCount;

  /// [firstDueAt] as a local date, for display.
  ///
  /// Always format from this rather than from arithmetic on the millisecond
  /// value: the introduction queue is built by repeatedly adding 24 hours, so
  /// across a DST change the stored instant drifts by an hour and only the
  /// local calendar knows which day that is.
  DateTime? get firstDueOn => firstDueAt == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(firstDueAt!);

  /// [lastDueAt] as a local date — the date the confirm sheet quotes.
  DateTime? get lastDueOn => lastDueAt == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(lastDueAt!);
}

/// «В словарь» — an Inbox unit becomes schedulable.
final class PromoteAction extends SchedulingAction {
  const PromoteAction({
    required super.before,
    super.createdUnitIds,
    super.firstDueAt,
    super.lastDueAt,
    super.introducedCount,
  });

  @override
  String toString() =>
      'PromoteAction(${before.length} units, '
      '${createdUnitIds.length} created, last due $lastDueOn)';
}

/// «Вернуть в повторение» — a suspended unit resumes.
///
/// Mechanically identical to [PromoteAction] and deliberately a separate type:
/// the sentence the snackbar shows is different, and a unit that was paused
/// mid-schedule keeps its FSRS memory while a never-studied one takes a fresh
/// introduction slot.
final class ResumeAction extends SchedulingAction {
  const ResumeAction({
    required super.before,
    super.createdUnitIds,
    super.firstDueAt,
    super.lastDueAt,
    super.introducedCount,
  });

  /// Re-labels the outcome of the shared promotion transaction.
  ResumeAction.from(SchedulingAction action)
    : super(
        before: action.before,
        createdUnitIds: action.createdUnitIds,
        firstDueAt: action.firstDueAt,
        lastDueAt: action.lastDueAt,
        introducedCount: action.introducedCount,
      );

  @override
  String toString() => 'ResumeAction(${before.length} units)';
}

/// «Отложить» — paused by the user: kept, findable, not scheduled.
///
/// FSRS history survives untouched, which is what separates this from «Убрать».
final class SuspendAction extends TriageAction {
  const SuspendAction({required super.before});

  @override
  String toString() => 'SuspendAction(${before.length} units)';
}

/// «Убрать» — a soft delete that leaves `status` alone.
///
/// Leaving the status is what makes [RestoreAction] exact with no extra column:
/// a removed active word comes back to the Словарь and a removed inbox word
/// comes back to the Инбокс, because the zone it belonged to is still written
/// down on the row.
final class DismissAction extends TriageAction {
  const DismissAction({required super.before});

  @override
  String toString() => 'DismissAction(${before.length} units)';
}

/// «Вернуть» — the inverse of [DismissAction], from the removed-words list.
final class RestoreAction extends TriageAction {
  const RestoreAction({required super.before});

  @override
  String toString() => 'RestoreAction(${before.length} units)';
}
