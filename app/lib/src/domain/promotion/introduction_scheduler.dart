import 'package:drift/drift.dart';

import '../../data/db/app_database.dart';
import '../../data/db/tables.dart';
import '../../data/queries.dart';
import '../time/clock.dart';

/// The answer to "what stops 500 promoted words from all being due tomorrow",
/// using no new state at all.
///
/// A fresh unit's `due_at` is a QUEUE POSITION, not a schedule — nothing has
/// been learned yet, so there is no memory to corrupt by moving it (see
/// [LearningUnits.dueAt]). That single fact is what makes this class possible
/// without a table: the position of the next word to introduce is derived from
/// a live `COUNT(*)` of units still waiting, so undoing a promotion frees its
/// day automatically, and two promotions minutes apart never collide.
///
/// It is one of TWO independent pacing knobs and it only governs
/// INTRODUCTIONS. `dailyReviewLimit` caps review-state units inside a session
/// and lives in the queue builder; merging them into one "session size" number
/// would make the honest confirm-sheet arithmetic impossible.
///
/// **DST.** Day offsets are laid out by repeatedly adding [kMsPerDay], so
/// across a Spanish DST change a far-out position drifts by an hour relative to
/// the local 04:00 cutoff. That is harmless where it is consumed — the queue
/// predicate is `due_at <= end of the current review day`, which an hour cannot
/// change at day granularity — but anything that RENDERS a date must format
/// from the local `DateTime`, never from `offset * kMsPerDay` arithmetic. See
/// [dayOffsetOf], which is why [queuePreview] buckets by calendar day rather
/// than by division.
class IntroductionScheduler {
  IntroductionScheduler(this._db, {this.clock = const SystemClock()});

  final AppDatabase _db;

  /// The one source of "now". Never `DateTime.now()` — see `domain/time/`.
  final Clock clock;

  /// Sorts after every real rank, so unranked words fall to the BOTTOM of a
  /// frequency tie in [rebalance] instead of to the top, which is what a raw
  /// NULL would do in SQLite's ordering.
  static const _unranked = 1000000;

  /// The far bound that turns [freshQueued] into "queued at all".
  ///
  /// That predicate asks "how far down the introduction queue have we reached
  /// by T"; reserving needs the WHOLE queue, including the slots already handed
  /// out for next spring — counting only today's would hand the same day out
  /// twice. This is `DateTime`'s maximum representable instant, so no `due_at`
  /// this app can ever write can sit past it.
  static const int _queueTail = 8640000000000000;

  /// Hands out [count] introduction slots, in order, as `due_at` values.
  ///
  /// Unit *i* lands on day `(queued + i) ~/ dailyLimit`, where `queued` is how
  /// many fresh units are already waiting. Day offset 0 resolves to the START
  /// of the current review day, which is a timestamp already in the past — so
  /// the first promoted word is immediately reviewable rather than arriving
  /// tomorrow, which is what makes «в словарь» feel like it did something.
  ///
  /// [now] defaults to the injected clock. [cutoffHour] is
  /// `AppSettings.dayCutoffHour`; the caller owns settings, the same way it
  /// owns [dailyLimit].
  Future<List<int>> reserve(
    int count, {
    required int dailyLimit,
    DateTime? now,
    int cutoffHour = 4,
  }) async {
    if (count <= 0) return const [];

    // A zero or negative limit would divide by zero and a limit of one is the
    // slowest pace the Settings slider offers; clamping is cheaper than
    // trusting every caller.
    final perDay = dailyLimit < 1 ? 1 : dailyLimit;
    final dayStart = startOfReviewDayMs(
      now ?? clock.nowLocal(),
      cutoffHour: cutoffHour,
    );
    final queued = await queuedCount();

    return [
      for (var i = 0; i < count; i++)
        dayStart + ((queued + i) ~/ perDay) * kMsPerDay,
    ];
  }

  /// How many units are waiting to be introduced, anywhere in the queue.
  ///
  /// The number [reserve] counts from, and the one Settings shows next to the
  /// histogram. Units already introduced have left `fresh` — FSRS moves them on
  /// the first grade — so this shrinks as the user works through them without
  /// anything having to decrement a counter.
  Future<int> queuedCount() async {
    final units = _db.learningUnits;
    final total = countAll();
    final query = _db.selectOnly(units)
      ..addColumns([total])
      ..where(freshQueued(units, _queueTail));
    return (await query.getSingle()).read(total) ?? 0;
  }

  /// Re-lays the whole introduction queue at [dailyLimit] per day.
  ///
  /// Legal precisely because a fresh unit's `due_at` is a queue position and
  /// not a schedule: no memory state is being rewritten, only the order and
  /// pace of words the user has not seen yet. Offered — never forced — when the
  /// limit changes in Settings, because someone who drops 20/day to 5 has just
  /// asked for a queue that is four times as long, and leaving the old
  /// positions in place would ignore the request they just made.
  ///
  /// Order is `(createdAt, frequencyRank, id)`: everything promoted in one
  /// gesture shares a `createdAt`, so the seed slice self-orders by textbook
  /// frequency inside its own batch while hand-captured words keep the order
  /// they were caught in. Returns the number of units moved.
  Future<int> rebalance({
    required int dailyLimit,
    DateTime? now,
    int cutoffHour = 4,
  }) {
    final perDay = dailyLimit < 1 ? 1 : dailyLimit;
    final at = now ?? clock.nowLocal();
    final dayStart = startOfReviewDayMs(at, cutoffHour: cutoffHour);
    final atMs = at.millisecondsSinceEpoch;

    return _db.transaction(() async {
      final ids = await _queueOrder();
      if (ids.isEmpty) return 0;

      await _db.batch((batch) {
        for (var i = 0; i < ids.length; i++) {
          batch.update(
            _db.learningUnits,
            LearningUnitsCompanion(
              dueAt: Value(dayStart + (i ~/ perDay) * kMsPerDay),
              updatedAt: Value(atMs),
            ),
            where: (unit) => unit.id.equals(ids[i]),
          );
        }
      });
      return ids.length;
    });
  }

  /// How many units are queued for each of the next [days] review days.
  ///
  /// Sparse: a day with nothing queued is absent, and anything further out than
  /// [days] is omitted rather than piled onto the last bar — the histogram in
  /// Settings is a SHAPE, showing what changing the limit does, and a spike
  /// holding 2000 words at the right-hand edge would say nothing about pace.
  /// Positions already in the past count as today, because that is when the
  /// user will actually meet them.
  Future<Map<int, int>> queuePreview({
    int days = 30,
    DateTime? now,
    int cutoffHour = 4,
  }) async {
    final units = _db.learningUnits;
    final today = ReviewDay.of(now ?? clock.nowLocal(), cutoffHour: cutoffHour);

    final query = _db.selectOnly(units)
      ..addColumns([units.dueAt])
      ..where(freshQueued(units, _queueTail));

    final histogram = <int, int>{};
    for (final row in await query.get()) {
      final dueAt = row.read(units.dueAt);
      if (dueAt == null) continue;

      final offset = dayOffsetOf(dueAt, today, cutoffHour: cutoffHour);
      if (offset >= days) continue;
      histogram.update(offset, (count) => count + 1, ifAbsent: () => 1);
    }
    return histogram;
  }

  /// Whole review days between [today] and the day containing [dueAtMs], never
  /// negative.
  ///
  /// Rounded, not truncated, and computed from LOCAL day boundaries: the queue
  /// is laid out in exact 24-hour steps, so one gap per DST change is 23 or 25
  /// hours, and truncating the 23-hour one would report tomorrow as today —
  /// forever, for every position past the transition.
  static int dayOffsetOf(int dueAtMs, ReviewDay today, {int cutoffHour = 4}) {
    final due = ReviewDay.of(
      DateTime.fromMillisecondsSinceEpoch(dueAtMs),
      cutoffHour: cutoffHour,
    );
    final offset = (due.start.difference(today.start).inHours / 24).round();
    return offset < 0 ? 0 : offset;
  }

  /// Every unit waiting to be introduced, in the order they should arrive.
  ///
  /// Deliberately NOT [freshQueued]: this is `active AND fresh AND reps == 0`
  /// with no bound on `due_at`, so a fresh unit that somehow ended up with no
  /// queue position at all — which would make it invisible to every queue,
  /// permanently and silently — is given one here.
  ///
  /// The `reps == 0` half is the guard that makes "a rebalance never touches a
  /// unit that has been studied" a fact about the SQL rather than a claim about
  /// FSRS's state machine: `due_at` is only a free-to-move queue position while
  /// nothing has been learned.
  Future<List<String>> _queueOrder() async {
    final units = _db.learningUnits;
    final senses = _db.senses;
    final forms = _db.conjugationForms;
    final lemmas = _db.lemmas;
    final rank = coalesce([lemmas.frequencyRank, const Constant(_unranked)]);

    // The lemma arrives through `senses` for a sense unit and through
    // `conjugation_forms` for a conjugation one; a phrase unit has none and
    // sorts as unranked.
    final query = _db.select(units).join([
      leftOuterJoin(senses, senses.id.equalsExp(units.senseId) & alive(senses)),
      leftOuterJoin(
        forms,
        forms.id.equalsExp(units.conjugationFormId) & alive(forms),
      ),
      leftOuterJoin(
        lemmas,
        lemmas.id.equalsExp(coalesce([senses.lemmaId, forms.lemmaId])) &
            alive(lemmas),
      ),
    ]);

    query
      ..where(
        inDictionary(units) &
            units.fsrsState.equalsValue(FsrsState.fresh) &
            units.reps.equals(0),
      )
      ..orderBy([
        OrderingTerm.asc(units.createdAt),
        OrderingTerm.asc(rank),
        OrderingTerm.asc(units.id),
      ]);

    return [for (final row in await query.get()) row.readTable(units).id];
  }
}
