import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show immutable;

import '../../data/db/app_database.dart';
import '../../data/db/tables.dart';
import '../../data/queries.dart';
import '../../data/settings_repository.dart';
import '../time/clock.dart';
import 'introduction_scheduler.dart';
import 'triage_action.dart';

/// The four triage verbs, as transactions that can be taken back.
///
/// Promotion is the moment a captured word stops being a decision and becomes
/// a commitment, and it is the ONLY place two things happen: an introduction
/// slot is reserved, and a unit's `status` becomes `active`. It used to be
/// three — a verb's six presente forms came into existence here too — and that
/// cascade is gone: see [promote]. It writes NOTHING to `ReviewLogs` —
/// promotion is not a review, and a log with no grade in it would corrupt the
/// only history FSRS parameters could ever be re-optimised from.
///
/// **The pure/runner split is load-bearing, not decorative.** Every mutation is
/// a static `xIn(AppDatabase, ...)` that opens its own transaction, and [_run]
/// is the only thing that decides whether to call it here or inside
/// `computeWithDatabase`. drift states outright that `computeWithDatabase` must
/// not be called from a transaction zone — `serializableConnection()` would
/// block waiting for a transaction that is itself waiting for the isolate. If
/// somebody collapses the two halves, a bulk promotion deadlocks and every test
/// here, which drives the pure half against `AppDatabase.memory()`, stops
/// compiling.
class PromotionService {
  PromotionService(
    AppDatabase db, {
    Clock clock = const SystemClock(),
    SettingsRepository? settings,
    this.isolateThreshold = defaultIsolateThreshold,
  }) : _db = db,
       clock = clock,
       _settings = settings ?? SettingsRepository(db, clock: clock);

  /// Above this many units, the work moves to a short-lived isolate.
  ///
  /// Promoting the 496-lemma seed slice builds 1186 rows; constructing that
  /// many companions on the UI isolate is what a swipe would actually pay for,
  /// since drift already runs the SQL itself off-thread. Below the threshold the
  /// isolate hop costs more than the work it moves.
  static const int defaultIsolateThreshold = 200;

  final AppDatabase _db;

  /// The one source of "now". Never `DateTime.now()` — see `domain/time/`.
  final Clock clock;

  final SettingsRepository _settings;

  /// Raise this to keep everything on the calling isolate.
  ///
  /// `computeWithDatabase` does work against `AppDatabase.memory()` — drift
  /// stands up a proxy server and forwards every statement back to the isolate
  /// that owns the connection — but a widget test pushing hundreds of rows pays
  /// for that forwarding on each one, and a test has no frame budget to protect.
  final int isolateThreshold;

  /// «В словарь» — Inbox or suspended units become schedulable.
  ///
  /// Promoting a verb creates units for its MEANINGS and nothing else. It used
  /// to cascade six presente forms as well, and that stopped making sense the
  /// day the bundle grew to the full paradigm: 122 forms per verb would have put
  /// a hundred cards in the deck for one promoted word. Conjugation units are
  /// now created lazily, the first time a form is actually practised in the
  /// conjugation mode — which is also what retired the flood risk
  /// `DATA_MODEL.md` had been carrying as an open question.
  Future<PromoteAction> promote(List<String> unitIds) async {
    final request = await _promotionRequest(unitIds);
    return _run(unitIds.length, (db) => promoteIn(db, request));
  }

  /// «Вернуть в повторение» — the same transaction, a different sentence.
  ///
  /// A unit that was suspended mid-schedule keeps every byte of its FSRS memory
  /// and comes back due now; one that was never studied takes a fresh
  /// introduction slot like any other promotion. Both are decided per unit
  /// inside [promoteIn], which is why this is a label and not a second code
  /// path.
  Future<ResumeAction> resume(List<String> unitIds) async {
    final request = await _promotionRequest(unitIds);
    return ResumeAction.from(
      await _run(unitIds.length, (db) => promoteIn(db, request)),
    );
  }

  /// «Отложить» — paused: kept, findable, not scheduled, FSRS history intact.
  Future<SuspendAction> suspend(List<String> unitIds) {
    final ids = List.of(unitIds);
    final nowMs = clock.nowMs();
    return _run(ids.length, (db) => suspendIn(db, ids, nowMs: nowMs));
  }

  /// «Убрать» — a soft delete that leaves `status` alone.
  Future<DismissAction> dismiss(List<String> unitIds) {
    final ids = List.of(unitIds);
    final nowMs = clock.nowMs();
    return _run(ids.length, (db) => dismissIn(db, ids, nowMs: nowMs));
  }

  /// «Вернуть» — the inverse of [dismiss].
  Future<RestoreAction> restore(List<String> unitIds) {
    final ids = List.of(unitIds);
    final nowMs = clock.nowMs();
    return _run(ids.length, (db) => restoreIn(db, ids, nowMs: nowMs));
  }

  /// «Отменить» — puts every row back exactly as [action] found it.
  Future<void> undo(TriageAction action) => _run(
    action.before.length + action.createdUnitIds.length,
    (db) => undoIn(db, action),
  );

  // --- The pure half: isolate-agnostic, each opening its own transaction. ---

  /// Promotes [PromotionRequest.unitIds] in one transaction.
  ///
  /// NEVER call this from inside a transaction — it opens one, and the runner
  /// above must be outside any transaction to reach an isolate at all.
  ///
  /// The order of the three phases is load-bearing:
  ///
  /// 1. **Snapshot and guard** before anything is written, so undo has the
  ///    truth and a unit that is already active is left alone.
  /// 2. **Reserve** the introduction slots. The reservation is derived from a
  ///    live COUNT of units still waiting, so it must run before this
  ///    transaction turns any of them into waiting units itself.
  /// 3. **Write.**
  static Future<PromoteAction> promoteIn(
    AppDatabase db,
    PromotionRequest request,
  ) {
    return db.transaction(() async {
      final units = db.learningUnits;
      final rows =
          await (db.select(units)..where(
                (unit) =>
                    unit.id.isIn(request.unitIds) &
                    alive(unit) &
                    (unit.status.equalsValue(UnitStatus.inbox) |
                        unit.status.equalsValue(UnitStatus.suspended)),
              ))
              .get();
      if (rows.isEmpty) return const PromoteAction(before: []);

      // Back into the caller's order. The Inbox hands its ids over in display
      // order, which after a seed import is textbook frequency — so the words
      // the user is most likely to meet get the earliest introduction slots
      // instead of whatever order SQLite returned rows in.
      final position = {
        for (var i = 0; i < request.unitIds.length; i++) request.unitIds[i]: i,
      };
      rows.sort((a, b) => position[a.id]!.compareTo(position[b.id]!));

      final before = [for (final row in rows) UnitSnapshot.of(row)];

      var introductions = 0;
      for (final row in rows) {
        if (_isUnstudied(row)) introductions++;
      }

      final slots = await IntroductionScheduler(db).reserve(
        introductions,
        dailyLimit: request.dailyLimit,
        now: DateTime.fromMillisecondsSinceEpoch(request.nowMs),
        cutoffHour: request.cutoffHour,
      );

      var slot = 0;
      final dueById = <String, int>{};
      for (final row in rows) {
        dueById[row.id] = _isUnstudied(row)
            // A never-studied unit takes the next position in the queue.
            ? slots[slot++]
            // A resumed one keeps its memory and comes back NOW rather than
            // reading as months overdue. FSRS still measures elapsed time from
            // `lastReviewedAt`, so retrievability is correctly low and the next
            // interval correctly short — the user is not punished with a wall
            // of red for having taken a break.
            : math.max(row.dueAt ?? request.nowMs, request.nowMs);
      }

      await db.batch((batch) {
        for (final row in rows) {
          batch.update(
            units,
            // `fsrsStability`, `fsrsDifficulty`, `fsrsState`, `fsrsStep`,
            // `reps` and `lapses` are ABSENT on purpose, for both paths. FSRS
            // initialises stability and difficulty from the FIRST GRADE; a
            // promotion that invented them would make the first real update
            // compute against a memory the user never had.
            LearningUnitsCompanion(
              status: const Value(UnitStatus.active),
              dueAt: Value(dueById[row.id]),
              updatedAt: Value(request.nowMs),
            ),
            where: (unit) => unit.id.equals(row.id),
          );
        }
      });

      final dueAtValues = dueById.values;
      return PromoteAction(
        before: before,
        firstDueAt: dueAtValues.reduce(math.min),
        lastDueAt: dueAtValues.reduce(math.max),
      );
    });
  }

  /// «Отложить». Guarded to units that are actually scheduled.
  ///
  /// Suspending an Inbox unit would move it out of the Инбокс without putting
  /// it in the Словарь — a word that vanishes from both lists and can only be
  /// found by search. `dueAt` is cleared because a paused unit has no schedule
  /// to be late for; resuming re-derives one.
  static Future<SuspendAction> suspendIn(
    AppDatabase db,
    List<String> unitIds, {
    required int nowMs,
  }) async => SuspendAction(
    before: await _mutateIn(
      db,
      unitIds,
      guard: inDictionary,
      changes: LearningUnitsCompanion(
        status: const Value(UnitStatus.suspended),
        dueAt: const Value(null),
        updatedAt: Value(nowMs),
      ),
    ),
  );

  /// «Убрать». `status` is deliberately UNCHANGED — see [DismissAction].
  static Future<DismissAction> dismissIn(
    AppDatabase db,
    List<String> unitIds, {
    required int nowMs,
  }) async => DismissAction(
    before: await _mutateIn(
      db,
      unitIds,
      guard: alive,
      changes: LearningUnitsCompanion(
        deletedAt: Value(nowMs),
        updatedAt: Value(nowMs),
      ),
    ),
  );

  /// «Вернуть». Guarded to rows that are actually removed, so restoring a
  /// selection twice cannot re-stamp `updatedAt` on words that never left.
  static Future<RestoreAction> restoreIn(
    AppDatabase db,
    List<String> unitIds, {
    required int nowMs,
  }) async => RestoreAction(
    before: await _mutateIn(
      db,
      unitIds,
      guard: (unit) => unit.deletedAt.isNotNull(),
      changes: LearningUnitsCompanion(
        deletedAt: const Value(null),
        updatedAt: Value(nowMs),
      ),
    ),
  );

  /// Restores every snapshot and erases everything the action created.
  ///
  /// The cascaded units are HARD-deleted: they are seconds old, carry no review
  /// history and were never shown to anyone, so a tombstone for them is a row
  /// every future query has to step over for nothing. Their children go first
  /// because foreign keys are enforced — and a `Отменить` that threw a
  /// constraint error would be an error the user has no way to act on.
  static Future<void> undoIn(AppDatabase db, TriageAction action) {
    return db.transaction(() async {
      final created = action.createdUnitIds;
      if (created.isNotEmpty) {
        await (db.delete(
          db.reviewLogs,
        )..where((log) => log.learningUnitId.isIn(created))).go();
        await (db.delete(
          db.sources,
        )..where((source) => source.learningUnitId.isIn(created))).go();
        await (db.delete(
          db.learningUnits,
        )..where((unit) => unit.id.isIn(created))).go();
      }

      if (action.before.isEmpty) return;
      await db.batch((batch) {
        for (final snapshot in action.before) {
          batch.update(
            db.learningUnits,
            LearningUnitsCompanion(
              status: Value(snapshot.status),
              dueAt: Value(snapshot.dueAt),
              deletedAt: Value(snapshot.deletedAt),
              // Verbatim, not `now`: an undone action must leave no trace at
              // all — see [UnitSnapshot].
              updatedAt: Value(snapshot.updatedAt),
            ),
            where: (unit) => unit.id.equals(snapshot.id),
          );
        }
      });
    });
  }

  // --- Internals ---

  /// Snapshots the rows [guard] admits, then applies one identical [changes].
  ///
  /// A single UPDATE over the surviving ids rather than a batch: the three
  /// simple verbs write the same companion to every row, and the SELECT that
  /// produced the snapshot has already decided which rows those are.
  static Future<List<UnitSnapshot>> _mutateIn(
    AppDatabase db,
    List<String> unitIds, {
    required Expression<bool> Function($LearningUnitsTable) guard,
    required LearningUnitsCompanion changes,
  }) {
    return db.transaction(() async {
      final units = db.learningUnits;
      final rows = await (db.select(
        units,
      )..where((unit) => unit.id.isIn(unitIds) & guard(unit))).get();
      if (rows.isEmpty) return const <UnitSnapshot>[];

      await (db.update(units)
            ..where((unit) => unit.id.isIn([for (final row in rows) row.id])))
          .write(changes);
      return [for (final row in rows) UnitSnapshot.of(row)];
    });
  }

  /// True for a unit that has never been graded, and therefore has no memory to
  /// preserve and needs an introduction slot.
  ///
  /// Both halves, not just `reps == 0`: `fresh <=> never reviewed <=> reps == 0`
  /// is an invariant `FsrsMemory` asserts, and a row that breaks it has been
  /// written by something other than the single review write path — in which
  /// case treating it as studied is the conservative direction.
  static bool _isUnstudied(LearningUnit row) =>
      row.reps == 0 && row.fsrsState == FsrsState.fresh;

  Future<PromotionRequest> _promotionRequest(List<String> unitIds) async {
    final settings = await _settings.read();
    return PromotionRequest(
      unitIds: List.of(unitIds),
      nowMs: clock.nowMs(),
      dailyLimit: settings.dailyNewUnitLimit,
      cutoffHour: settings.dayCutoffHour,
    );
  }

  /// Runs [work] here, or in a short-lived isolate when the batch is big.
  ///
  /// This method — and nothing inside [work] — is where
  /// `computeWithDatabase` may be called from, because it is the one place
  /// guaranteed not to be inside a transaction. [work] must capture only
  /// sendable values: a closure that reached for `this` would drag the whole
  /// service, its database handle and its clock across an isolate boundary and
  /// fail at run time, not compile time.
  Future<T> _run<T>(int unitCount, Future<T> Function(AppDatabase) work) {
    if (unitCount < isolateThreshold) return work(_db);
    return _db.computeWithDatabase(connect: _connect, computation: work);
  }

  /// Re-opens the same logical database inside the isolate.
  ///
  /// `dictionaryPath` is deliberately null: it exists only for the v1 -> v2
  /// example backfill, and migrations have long since run on the connection
  /// being borrowed here.
  static AppDatabase _connect(DatabaseConnection connection) =>
      AppDatabase(executor: connection);
}

/// Everything [PromotionService.promoteIn] needs, and nothing that cannot cross
/// an isolate boundary.
///
/// The settings reads and the clock call happen on the calling side and land
/// here as plain values. That is what keeps the pure half a function of its
/// arguments: the same request against the same database always produces the
/// same rows, which is why the tests need no fake clock inside the transaction.
@immutable
class PromotionRequest {
  const PromotionRequest({
    required this.unitIds,
    required this.nowMs,
    required this.dailyLimit,
    required this.cutoffHour,
  });

  /// In the order the caller wants them introduced.
  final List<String> unitIds;

  final int nowMs;

  /// `AppSettings.dailyNewUnitLimit`.
  final int dailyLimit;

  /// `AppSettings.dayCutoffHour`.
  final int cutoffHour;
}
