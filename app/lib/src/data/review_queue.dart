/// What to ask, in what order, today.
///
/// One indexed SELECT and then pure functions. The split is deliberate: every
/// ordering rule below is a product decision that has to be arguable and
/// testable on its own, and none of them belongs in SQL where it could only be
/// checked by running a database.
///
/// **The overdue count is never computed here and never returned.** The only
/// size this file exposes is the size of the session it would actually serve,
/// which is bounded by `dailyReviewLimit` + `dailyNewUnitLimit`. Three weeks
/// away must produce a normal session, not «412 просрочено».
library;

import 'dart:collection';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show immutable;

import '../domain/srs/fsrs_memory.dart';
import '../domain/srs/palabra_scheduler.dart';
import '../domain/time/clock.dart';
import 'db/app_database.dart';
import 'db/tables.dart';
import 'queries.dart';
import 'settings_repository.dart';

/// Builds the ordered queue for one review session.
///
/// SIBLING SPACING, stated once. After the promotion cascade a verb owns seven
/// units on one lemma — the sense plus six presente forms — and they come due
/// on the same day. Back to back they are answerable by pattern rather than by
/// memory, and the sense unit gives every conjugation away. So units are keyed
/// on THE LEMMA behind them (`sense.lemma_id`, `conjugation_form.lemma_id`, or
/// a phrase's head lemma) and the guarantee is: **two units of the same lemma
/// are separated by at least [siblingMinGap] other cards for as long as any
/// non-sibling card remains**. When the tail of the session is nothing but
/// siblings they do become adjacent, which is correct — burying them to
/// tomorrow instead would strand five of six forms every single day.
class ReviewQueue {
  ReviewQueue(this._db, {required this.scheduler});

  final AppDatabase _db;

  /// The one scheduler. Also the one clock and the one day cutoff: taking them
  /// from it rather than as separate fields is what stops the queue and
  /// `PalabraScheduler.isDue` from ever disagreeing about what "due" means.
  final PalabraScheduler scheduler;

  /// Mirrors `AppSettings.dailyReviewLimit`, used when there is no settings row
  /// yet (a first run, or a test that never called `SettingsRepository`).
  static const defaultDailyReviewLimit = 40;

  /// Mirrors `AppSettings.dailyNewUnitLimit`.
  static const defaultDailyNewUnitLimit = 10;

  /// One fresh unit after every this many non-fresh cards.
  static const freshEveryN = 4;

  /// Cards that must sit between two units of the same lemma.
  static const siblingMinGap = 3;

  /// The session, in the order it will be asked.
  ///
  /// Composition order is load-bearing. Tiers first, so every later step sees
  /// units in their own tier's priority; then the two budgets, so the
  /// interleave positions only cards that will actually be shown; then the
  /// interleave; then spacing, which is a constraint over the final sequence
  /// and therefore has to run last.
  Future<List<QueueEntry>> build({
    int? dailyReviewLimit,
    int? dailyNewUnitLimit,
  }) async {
    final settings = await _settings();
    final reviewLimit =
        dailyReviewLimit ??
        settings?.dailyReviewLimit ??
        defaultDailyReviewLimit;
    final newLimit =
        dailyNewUnitLimit ??
        settings?.dailyNewUnitLimit ??
        defaultDailyNewUnitLimit;

    final entries = [...await dueEntries()];
    final freshBudget = math.max(0, newLimit - await introducedToday());

    // THE DAY'S BUDGET IS THE PACE; A QUEUE POSITION IS ONLY AN ORDER.
    //
    // Anything the day-layout failed to place on today is pulled forward, up to
    // the budget and never past it — see [freshAhead] for why the layout is
    // routinely short.
    final shortfall = freshBudget - entries.where((e) => e.isFresh).length;
    if (shortfall > 0) entries.addAll(await freshAhead(shortfall));

    return spaceSiblings(
      interleaveFresh(
        applyFreshLimit(
          applyReviewLimit(orderTiers(entries), reviewLimit),
          freshBudget,
        ),
        everyN: freshEveryN,
      ),
      minGap: siblingMinGap,
    );
  }

  /// How many cards today's session holds — the badge, and nothing else.
  ///
  /// Computed by building the queue rather than by counting rows, so the number
  /// on the tab and the number of cards the user is handed cannot drift apart.
  /// It is bounded by the two limits, which is exactly why it is safe to
  /// display: it can say «12 к повторению», never «412 просрочено».
  Future<int> sessionSize({
    int? dailyReviewLimit,
    int? dailyNewUnitLimit,
  }) async {
    final entries = await build(
      dailyReviewLimit: dailyReviewLimit,
      dailyNewUnitLimit: dailyNewUnitLimit,
    );
    return entries.length;
  }

  /// Every schedulable unit whose `due_at` has arrived, unordered.
  ///
  /// The two due predicates, on one column, exactly as
  /// `PalabraScheduler.isDue` reads them — and built from the SAME two bounds,
  /// so there is no second definition of the day boundary anywhere in this
  /// file:
  ///
  /// * `learning` / `relearning` by exact instant, with 20 minutes of
  ///   look-ahead, because their steps are measured in minutes;
  /// * `fresh` / `review` by day, so a card scheduled "+2 days" from a 09:00
  ///   review reaches an 08:00 session two days later instead of a day late.
  ///
  /// Orphans are excluded: a unit whose sense, form, phrase or lemma has been
  /// removed has nothing to render and nothing to grade.
  Future<List<QueueEntry>> dueEntries() async {
    final u = _db.learningUnits;
    final s = _db.senses;
    final f = _db.conjugationForms;
    final p = _db.phrases;
    final l = _db.lemmas;

    final now = scheduler.clock.nowUtc();

    // The sibling key AND the route to `frequency_rank`: the lemma behind the
    // unit, resolved by kind. Never the form id — six forms of one verb have
    // six of those and would space against nothing.
    final lemmaKey = coalesce([s.lemmaId, f.lemmaId, p.headLemmaId]);

    final query =
        _db.select(u).join([
            leftOuterJoin(s, s.id.equalsExp(u.senseId) & alive(s)),
            leftOuterJoin(f, f.id.equalsExp(u.conjugationFormId) & alive(f)),
            leftOuterJoin(p, p.id.equalsExp(u.phraseId) & alive(p)),
            leftOuterJoin(l, l.id.equalsExp(lemmaKey) & alive(l)),
          ])
          ..addColumns([lemmaKey])
          ..where(
            _targetIsLive() &
                ((dueBy(u, scheduler.instantDueBoundMs(at: now)) &
                        u.fsrsState.isInValues(const [
                          FsrsState.learning,
                          FsrsState.relearning,
                        ])) |
                    (dueBy(u, scheduler.dayDueBoundMs(at: now)) &
                        u.fsrsState.isInValues(const [
                          FsrsState.fresh,
                          FsrsState.review,
                        ]))),
          );

    final entries = <QueueEntry>[];
    for (final row in await query.get()) {
      final unit = row.readTable(u);
      final dueAt = unit.dueAt;
      // Unreachable through the predicate above — `due_at <= ?` is NULL, never
      // true, for a null `due_at`. Skipped rather than asserted so that a
      // future change to the predicate costs a missing card instead of an
      // exception in the middle of a session.
      if (dueAt == null) continue;

      entries.add(
        QueueEntry(
          unitId: unit.id,
          state: unit.fsrsState,
          dueAt: dueAt,
          siblingKey: row.read(lemmaKey),
          frequencyRank: row.readTableOrNull(l)?.frequencyRank,
          retrievability: scheduler.retrievability(
            FsrsMemory.fromRow(unit),
            at: now,
          ),
        ),
      );
    }
    return entries;
  }

  /// The next [limit] units from the INTRODUCTION QUEUE, pulled forward.
  ///
  /// A fresh unit's `due_at` is a QUEUE POSITION, not a schedule — that is the
  /// whole premise of `IntroductionScheduler`, and it means a position that
  /// lands on a later day may ORDER a unit but must never GATE it. Reading it
  /// as a gate is what emptied the first morning of the product: promoting one
  /// verb reserves SEVEN introduction slots — the sense plus its six presente
  /// forms — and the cascade then spends six of them and vacates them again by
  /// pushing the forms to «the day after their sense». Promote five words one
  /// at a time and today is laid out with two units on it while eleven hundred
  /// wait; promote three more after a session and «Сегодня» answers «На сегодня
  /// всё» about words the user added a minute ago.
  ///
  /// The pace does not move. This only fills what the layout left unspent of
  /// `dailyNewUnitLimit`, in queue-position order, and [applyFreshLimit] still
  /// caps the total: the day serves at most the number the app quotes, and now
  /// also at least as many as it can honestly find.
  ///
  /// ONE rule survives the pull-forward, because it is the whole reason the
  /// cascade defers at all: **a verb's presente forms wait until the meaning
  /// they are forms of has had a night to settle.** `hablo` on the same screen
  /// as «hablar — говорить» is a spelling exercise, not a memory one. So a form
  /// whose lemma still has a sense unit the user has not met — or met earlier
  /// today — is skipped here and arrives in its own position tomorrow, which is
  /// exactly where `PromotionService` put it.
  Future<List<QueueEntry>> freshAhead(int limit) async {
    if (limit <= 0) return const [];

    final u = _db.learningUnits;
    final s = _db.senses;
    final f = _db.conjugationForms;
    final p = _db.phrases;
    final l = _db.lemmas;

    final now = scheduler.clock.nowUtc();
    final today = ReviewDay.of(now, cutoffHour: scheduler.dayCutoffHour);
    final lemmaKey = coalesce([s.lemmaId, f.lemmaId, p.headLemmaId]);

    // Lemmas whose MEANING the user has not met, or met today. Deliberately NOT
    // correlated: it is one small set — the words promoted and not yet settled
    // — read once, rather than a subquery re-run for every candidate row.
    final pendingUnit = u.createAlias('pending_unit');
    final pendingSense = s.createAlias('pending_sense');
    final lemmasAwaitingTheirSense = _db.selectOnly(pendingUnit)
      ..addColumns([pendingSense.lemmaId])
      ..join([
        innerJoin(
          pendingSense,
          pendingSense.id.equalsExp(pendingUnit.senseId) & alive(pendingSense),
        ),
      ])
      ..where(
        inDictionary(pendingUnit) &
            (pendingUnit.fsrsState.equalsValue(FsrsState.fresh) |
                pendingUnit.lastReviewedAt.isBiggerOrEqualValue(
                  today.startMs,
                )),
      );

    final query =
        _db.select(u).join([
            leftOuterJoin(s, s.id.equalsExp(u.senseId) & alive(s)),
            leftOuterJoin(f, f.id.equalsExp(u.conjugationFormId) & alive(f)),
            leftOuterJoin(p, p.id.equalsExp(u.phraseId) & alive(p)),
            leftOuterJoin(l, l.id.equalsExp(lemmaKey) & alive(l)),
          ])
          ..addColumns([lemmaKey])
          ..where(
            _targetIsLive() &
                inDictionary(u) &
                u.fsrsState.equalsValue(FsrsState.fresh) &
                // Strictly AFTER today's bound, so this can never return a unit
                // `dueEntries` already handed over — no de-duplication needed,
                // and none that could rot.
                u.dueAt.isBiggerThanValue(scheduler.dayDueBoundMs(at: now)) &
                (u.conjugationFormId.isNull() |
                    f.lemmaId.isNotInQuery(lemmasAwaitingTheirSense)),
          )
          ..orderBy([
            // Queue position first: the introduction order the user's own
            // promotions and the textbook's frequency already agreed on.
            OrderingTerm.asc(u.dueAt),
            OrderingTerm.asc(coalesce([l.frequencyRank, _unrankedLast])),
            OrderingTerm.asc(u.id),
          ])
          ..limit(limit);

    final entries = <QueueEntry>[];
    for (final row in await query.get()) {
      final unit = row.readTable(u);
      final dueAt = unit.dueAt;
      if (dueAt == null) continue;

      entries.add(
        QueueEntry(
          unitId: unit.id,
          state: unit.fsrsState,
          dueAt: dueAt,
          siblingKey: row.read(lemmaKey),
          frequencyRank: row.readTableOrNull(l)?.frequencyRank,
          // Fresh by definition: nothing has been learned, so there is no
          // memory to decay and `retrievability` is 0.
        ),
      );
    }
    return entries;
  }

  /// The words this review day has ALREADY asked about, for a second run.
  ///
  /// «Сегодня» serves each word once a day, which is what spaced repetition
  /// means and is exactly right for the schedule — and wrong as the whole of
  /// what a user may do in a day. Someone with fifteen minutes and a finished
  /// session had nothing to open; «На сегодня всё» was a dead end rather than a
  /// statement about the schedule.
  ///
  /// So this is the OTHER queue, and it is deliberately not «everything active»:
  /// the ask is the same words again, so the set is the ones today already
  /// asked, whatever grade they got. It follows that the button offering it
  /// cannot exist before the day's first answer, which is correct — «ещё раз»
  /// needs a first time.
  ///
  /// **Nothing here schedules.** The caller runs the session with
  /// `practice: true`, every answer lands as `ReviewWrite.logged`, and FSRS is
  /// not called — see [ReviewRepository.recordAnswer]. That is what makes a
  /// second run free: `due_at`, `reps`, `stability` and the introduction budget
  /// are all untouched, so practising cannot bring a word forward, push it away
  /// or spend tomorrow's pace.
  ///
  /// Ordered by ascending retrievability — most at-risk first — rather than by
  /// tier: every unit here has already been answered today, so the tiers say
  /// nothing, while «which of these is closest to being forgotten» is the only
  /// ranking a practice run can be judged by.
  Future<List<QueueEntry>> practiceEntries({int? limit}) async {
    final cap =
        limit ??
        (await _settings())?.dailyReviewLimit ??
        defaultDailyReviewLimit;
    if (cap <= 0) return const [];

    final u = _db.learningUnits;
    final s = _db.senses;
    final f = _db.conjugationForms;
    final p = _db.phrases;
    final l = _db.lemmas;
    final r = _db.reviewLogs;

    final now = scheduler.clock.nowUtc();
    final day = ReviewDay.of(now, cutoffHour: scheduler.dayCutoffHour);
    final lemmaKey = coalesce([s.lemmaId, f.lemmaId, p.headLemmaId]);

    // A SET of unit ids, not a join: a word asked three times today — once off
    // the queue and twice more as requeues — is one card to practise, and
    // joining the log table would return it three times.
    final askedToday = _db.selectOnly(r)
      ..addColumns([r.learningUnitId])
      ..where(
        alive(r) &
            r.reviewedAt.isBiggerOrEqualValue(day.startMs) &
            r.reviewedAt.isSmallerThanValue(day.endMs),
      );

    final query =
        _db.select(u).join([
            leftOuterJoin(s, s.id.equalsExp(u.senseId) & alive(s)),
            leftOuterJoin(f, f.id.equalsExp(u.conjugationFormId) & alive(f)),
            leftOuterJoin(p, p.id.equalsExp(u.phraseId) & alive(p)),
            leftOuterJoin(l, l.id.equalsExp(lemmaKey) & alive(l)),
          ])
          ..addColumns([lemmaKey])
          ..where(
            _targetIsLive() &
                inDictionary(u) &
                u.id.isInQuery(askedToday),
          );

    final entries = <QueueEntry>[];
    for (final row in await query.get()) {
      final unit = row.readTable(u);
      entries.add(
        QueueEntry(
          unitId: unit.id,
          state: unit.fsrsState,
          // A practice card's position is never read as a schedule, and a unit
          // answered today always has a `due_at`. Zero is only a tiebreak.
          dueAt: unit.dueAt ?? 0,
          siblingKey: row.read(lemmaKey),
          frequencyRank: row.readTableOrNull(l)?.frequencyRank,
          retrievability: scheduler.retrievability(
            FsrsMemory.fromRow(unit),
            at: now,
          ),
        ),
      );
    }

    entries.sort((a, b) {
      final byRisk = a.retrievability.compareTo(b.retrievability);
      return byRisk != 0 ? byRisk : a.unitId.compareTo(b.unitId);
    });

    // Spacing still applies, and for the original reason: back to back, a
    // verb's sense unit gives every one of its conjugation forms away.
    return spaceSiblings(
      entries.take(cap).toList(),
      minGap: siblingMinGap,
    );
  }

  /// Sorts after every real rank, so an unranked word falls to the BOTTOM of a
  /// frequency tie instead of to the top, which is what a raw NULL would do in
  /// SQLite's ordering. Mirrors the `unranked` sentinel in [orderTiers].
  static const _unrankedLast = Constant(1 << 30);

  /// How many units were introduced today — CLOSED-LOOP INTRODUCTION PACING.
  ///
  /// Reserving a `due_at` at promotion time is not enough on its own. Fresh
  /// units are due BY DAY, so a single skipped day piles yesterday's ten on top
  /// of today's ten, the day after that piles thirty, and the "~50 card
  /// session" promise is broken permanently by one missed morning. The queue
  /// therefore re-checks the budget against what actually happened: a first
  /// exposure is a unit whose earliest scheduled review log falls inside the
  /// current [ReviewDay].
  ///
  /// `new_stability IS NOT NULL` is what makes it "scheduled" — the same
  /// predicate `LearningUnits.reps` counts. An in-session re-exposure is
  /// evidence, not an introduction.
  Future<int> introducedToday() async {
    final day = ReviewDay.today(
      scheduler.clock,
      cutoffHour: scheduler.dayCutoffHour,
    );

    final r = _db.reviewLogs;
    final firstAt = r.reviewedAt.min();
    final query = _db.selectOnly(r)
      ..addColumns([r.learningUnitId, firstAt])
      ..where(alive(r) & r.newStability.isNotNull())
      ..groupBy(
        [r.learningUnitId],
        having:
            firstAt.isBiggerOrEqualValue(day.startMs) &
            firstAt.isSmallerThanValue(day.endMs),
      );

    // HAVING filters groups inside SQLite, so this returns one row per unit
    // introduced today — about ten — not one per unit ever reviewed.
    return (await query.get()).length;
  }

  /// Fresh units this review day may still admit.
  Future<int> freshBudgetToday({int? dailyNewUnitLimit}) async {
    final limit =
        dailyNewUnitLimit ??
        (await _settings())?.dailyNewUnitLimit ??
        defaultDailyNewUnitLimit;
    return math.max(0, limit - await introducedToday());
  }

  /// Whatever this unit points at is still there.
  ///
  /// `alive` sits in the joins' ON clauses, so a removed target simply fails to
  /// join and reads NULL; this is the test of that. Putting `alive` in the
  /// WHERE instead would drop every unit whose other two target columns are
  /// null — which is all of them.
  Expression<bool> _targetIsLive() {
    final u = _db.learningUnits;
    return (u.senseId.isNull() |
            (_db.senses.id.isNotNull() & _db.lemmas.id.isNotNull())) &
        (u.conjugationFormId.isNull() |
            (_db.conjugationForms.id.isNotNull() & _db.lemmas.id.isNotNull())) &
        (u.phraseId.isNull() | _db.phrases.id.isNotNull());
  }

  Future<AppSetting?> _settings() =>
      (_db.select(_db.appSettings)
            ..where((s) => s.id.equals(SettingsRepository.rowId))
            ..limit(1))
          .getSingleOrNull();
}

/// One due unit, reduced to exactly what ordering needs.
///
/// A value type rather than a row so every function below is pure and can be
/// tested without a database — which matters because these are the rules a user
/// experiences as "the app asks sensible questions in a sensible order", and
/// they deserve tests that read as a specification.
@immutable
class QueueEntry {
  const QueueEntry({
    required this.unitId,
    required this.state,
    required this.dueAt,
    this.siblingKey,
    this.frequencyRank,
    this.retrievability = 0,
  });

  final String unitId;
  final FsrsState state;

  /// Epoch milliseconds. An exact instant on the step ladder, a day boundary
  /// in `review`, a queue position when `fresh`.
  final int dueAt;

  /// The lemma behind the unit. Null for a headless phrase, which has no
  /// siblings by construction.
  final String? siblingKey;

  /// Ordering key for fresh units: most frequent in the A1–A2 textbooks first.
  final int? frequencyRank;

  /// Predicted probability of recall right now, in [0, 1]. Zero for a unit that
  /// has never been reviewed.
  final double retrievability;

  bool get isFresh => state == FsrsState.fresh;

  bool get isReview => state == FsrsState.review;

  bool get isOnStepLadder =>
      state == FsrsState.learning || state == FsrsState.relearning;

  @override
  String toString() =>
      'QueueEntry($unitId, ${state.name}, r=${retrievability.toStringAsFixed(3)})';
}

/// Sorts the due units into the three tiers a session is made of.
///
/// 1. `learning` / `relearning`, oldest first. They are on a minute-scale
///    ladder inside this session and finishing them is what makes a short step
///    actually mean a short step.
/// 2. `review`, by ASCENDING RETRIEVABILITY. Once `due_at` is snapped to the
///    day boundary dozens of cards share a due day, so `due_at` stops
///    discriminating between them entirely; retrievability does not. Putting
///    the genuinely at-risk words first means a session cut short after six
///    cards loses the least.
/// 3. `fresh`, by `frequency_rank` with unranked words LAST — a word the user
///    captured themselves has no rank and belongs after the textbook words, not
///    before all of them, which is what a raw NULL would do.
///
/// Every tie breaks on `unitId` so the order is total and reproducible.
List<QueueEntry> orderTiers(List<QueueEntry> entries) {
  int tierOf(QueueEntry e) {
    if (e.isOnStepLadder) return 0;
    if (e.isReview) return 1;
    return 2;
  }

  const unranked = 1 << 30;

  final sorted = [...entries];
  sorted.sort((a, b) {
    final byTier = tierOf(a).compareTo(tierOf(b));
    if (byTier != 0) return byTier;

    if (tierOf(a) == 1) {
      final byRisk = a.retrievability.compareTo(b.retrievability);
      if (byRisk != 0) return byRisk;
    } else if (tierOf(a) == 2) {
      final byRank = (a.frequencyRank ?? unranked).compareTo(
        b.frequencyRank ?? unranked,
      );
      if (byRank != 0) return byRank;
    }

    final byDue = a.dueAt.compareTo(b.dueAt);
    return byDue != 0 ? byDue : a.unitId.compareTo(b.unitId);
  });
  return sorted;
}

/// Caps review-state units at [limit], keeping the OLDEST-DUE ones.
///
/// Two different orders, on purpose. Which cards survive is decided
/// oldest-due-first, because the words waiting longest are the ones a cap must
/// not lose; the order they are then asked in stays whatever [orderTiers] set,
/// which is by risk. Learning, relearning and fresh units are untouched — this
/// is one of two independent pacing knobs, and the other one is the fresh
/// budget.
List<QueueEntry> applyReviewLimit(List<QueueEntry> entries, int limit) {
  final reviews = [
    for (final entry in entries)
      if (entry.isReview) entry,
  ];
  if (reviews.length <= limit) return [...entries];

  reviews.sort((a, b) {
    final byDue = a.dueAt.compareTo(b.dueAt);
    return byDue != 0 ? byDue : a.unitId.compareTo(b.unitId);
  });
  final kept = {
    for (final entry in reviews.take(math.max(0, limit))) entry.unitId,
  };

  return [
    for (final entry in entries)
      if (!entry.isReview || kept.contains(entry.unitId)) entry,
  ];
}

/// Admits at most [limit] fresh units, in the order they already have.
///
/// [limit] is `dailyNewUnitLimit` MINUS what has already been introduced today
/// — see `ReviewQueue.introducedToday`. A negative or zero budget admits none.
List<QueueEntry> applyFreshLimit(List<QueueEntry> entries, int limit) {
  var admitted = 0;
  final out = <QueueEntry>[];
  for (final entry in entries) {
    if (!entry.isFresh) {
      out.add(entry);
      continue;
    }
    if (admitted < limit) {
      out.add(entry);
      admitted++;
    }
  }
  return out;
}

/// Drops one fresh unit in after every [everyN] cards the user already knows.
///
/// Front-loading the new words would make the session open with its hardest
/// stretch; leaving them all to the end means they are met when attention is
/// lowest. One in four spreads the only genuinely unfamiliar cards across the
/// whole session. Leftover fresh units (more fresh than reviews) simply follow.
List<QueueEntry> interleaveFresh(
  List<QueueEntry> entries, {
  int everyN = ReviewQueue.freshEveryN,
}) {
  assert(everyN >= 1, 'a fresh card cannot be inserted more often than always');

  final fresh = Queue<QueueEntry>.of([
    for (final entry in entries)
      if (entry.isFresh) entry,
  ]);
  final known = Queue<QueueEntry>.of([
    for (final entry in entries)
      if (!entry.isFresh) entry,
  ]);

  final out = <QueueEntry>[];
  var sinceFresh = 0;
  while (known.isNotEmpty) {
    out.add(known.removeFirst());
    sinceFresh++;
    if (sinceFresh >= everyN && fresh.isNotEmpty) {
      out.add(fresh.removeFirst());
      sinceFresh = 0;
    }
  }
  out.addAll(fresh);
  return out;
}

/// Separates units of the same lemma by at least [minGap] other cards.
///
/// Greedy and stable: at each position it takes the first remaining card whose
/// lemma is not among the last [minGap] emitted, and falls back to the first
/// remaining card when every candidate collides. That fallback is the "while
/// non-sibling cards remain" half of the guarantee — at the tail of a session
/// there is nothing else left to interleave with, and asking the last two forms
/// back to back is better than not asking them at all.
List<QueueEntry> spaceSiblings(
  List<QueueEntry> entries, {
  int minGap = ReviewQueue.siblingMinGap,
}) {
  if (minGap < 1) return [...entries];

  final remaining = [...entries];
  final out = <QueueEntry>[];
  final recent = <String?>[];

  while (remaining.isNotEmpty) {
    var pick = 0;
    for (var i = 0; i < remaining.length; i++) {
      final key = remaining[i].siblingKey;
      // A headless phrase has no lemma and therefore no siblings; it can never
      // be the card that gives another one away.
      if (key == null || !recent.contains(key)) {
        pick = i;
        break;
      }
    }

    final chosen = remaining.removeAt(pick);
    out.add(chosen);
    recent.add(chosen.siblingKey);
    if (recent.length > minGap) recent.removeAt(0);
  }
  return out;
}
