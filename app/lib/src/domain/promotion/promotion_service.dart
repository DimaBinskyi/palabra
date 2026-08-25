import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:uuid/uuid.dart';

import '../../data/db/app_database.dart';
import '../../data/db/tables.dart';
import '../../data/queries.dart';
import '../../data/settings_repository.dart';
import '../text/gloss_text.dart';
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
  /// Bulk-promoting a whole level's worth of inbox rows means thousands of
  /// status and schedule updates at once; doing that many on the UI isolate is
  /// what a bulk promotion would actually pay for, since drift already runs
  /// the SQL itself off-thread. Below the threshold the isolate hop costs more
  /// than the work it moves.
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
    // Zero is the one count taken as authoritative outside the transaction:
    // a target appearing in the microtask between this read and a write the
    // user hasn't confirmed yet is not a gesture this call owes anything to.
    if (planned == 0) return const PromoteAction(before: []);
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
      // order, which after a level import is textbook frequency — so the words
      // the user is most likely to meet get the earliest introduction slots
      // instead of whatever order SQLite returned rows in.
      //
      // First-wins: a repeated id must keep its FIRST position — a duplicate
      // must not bump a word later in the introduction order.
      final position = <String, int>{};
      for (var i = 0; i < request.unitIds.length; i++) {
        position.putIfAbsent(request.unitIds[i], () => i);
      }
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
        introducedCount: introductions,
      );
    });
  }

  /// The read half of «Учить все значения», shared by plan and write.
  ///
  /// Unlike the other `...In` statics it opens NO transaction — it is a read,
  /// safe to call from anywhere.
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
        if (unit != null) before.add(UnitSnapshot.of(unit));
        if (_needsSlot(target)) introductions++;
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

      await db.batch((batch) {
        for (final target in targets) {
          final unit = target.unit;
          if (unit == null) {
            final id = uuid.v4();
            createdIds.add(id);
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
                dueAt: Value(slots[slot++]),
                createdAt: request.nowMs,
                updatedAt: request.nowMs,
              ),
            );
            continue;
          }

          final dueAt = _needsSlot(target)
              ? slots[slot++]
              // A resumed unit keeps its memory and comes back NOW — same
              // sentence as [promoteIn].
              : math.max(unit.dueAt ?? request.nowMs, request.nowMs);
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
        // The introduction range, never a resumed card's own review date: a
        // revived mature unit keeps a dueAt that can sit months out, and the
        // confirm sheet quotes these two values as the PACE of this gesture.
        firstDueAt: slots.isEmpty ? request.nowMs : slots.first,
        lastDueAt: slots.isEmpty ? request.nowMs : slots.last,
        introducedCount: slots.length,
      );
    });
  }

  /// True when this target consumes one of the reserved introduction slots.
  ///
  /// The slot-counting loop and the write loop MUST agree on this predicate —
  /// they index into the same `slots` list, and a disagreement is either a
  /// RangeError mid-batch or a slot handed to the wrong unit.
  static bool _needsSlot(_MeaningTarget target) =>
      target.unit == null || _isUnstudied(target.unit!);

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

    // First-wins: a caller that lists the same lemma twice must not let the
    // second occurrence bump it later in the introduction order.
    final position = <String, int>{};
    for (var i = 0; i < lemmaIds.length; i++) {
      position.putIfAbsent(lemmaIds[i], () => i);
    }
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
      final byLemma = position[a.sense.lemmaId]!.compareTo(
        position[b.sense.lemmaId]!,
      );
      if (byLemma != 0) return byLemma;
      return a.sense.orderIndex.compareTo(b.sense.orderIndex);
    });
    return targets;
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
