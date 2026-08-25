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

import '../domain/conjugation/conjugation_paradigm.dart';
import '../domain/srs/fsrs_memory.dart';
import '../domain/srs/palabra_scheduler.dart';
import '../domain/time/clock.dart';
import 'db/app_database.dart';
import 'db/tables.dart';
import 'queries.dart';
import 'settings_repository.dart';

/// Builds the ordered queue for one review session.
///
/// **This queue serves MEANINGS only.** Every method here filters on
/// [isMeaningUnit], so a verb's inflected forms never appear however due they
/// are — see that predicate for why, and [conjugationSlots] for the queue
/// that does serve them.
///
/// SIBLING SPACING, stated once. A lemma can still own several units — a word
/// with three senses is three cards — and they can come due on the same day.
/// Back to back they are answerable by pattern rather than by memory, and one
/// sense of a word narrows the others. So units are keyed on THE LEMMA behind
/// them (`sense.lemma_id`, `conjugation_form.lemma_id`, or a phrase's head
/// lemma) and the guarantee is: **two units of the same lemma are separated by
/// at least [siblingMinGap] other cards for as long as any non-sibling card
/// remains**. When the tail of the session is nothing but siblings they do
/// become adjacent, which is correct — burying them to tomorrow instead would
/// strand them every single day.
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
                isMeaningUnit(u) &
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
          freqGlobal: row.readTableOrNull(l)?.freqGlobal,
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
  /// This used to carry one extra rule — a verb's presente forms had to wait a
  /// night behind the meaning they were forms of, because `hablo` on the same
  /// screen as «hablar — говорить» is a spelling exercise rather than a memory
  /// one. That rule is gone with the thing it protected against: forms are not
  /// promoted alongside their sense any more and never enter this queue at all,
  /// so there is no ordering left to get wrong.
  Future<List<QueueEntry>> freshAhead(int limit) async {
    if (limit <= 0) return const [];

    final u = _db.learningUnits;
    final s = _db.senses;
    final f = _db.conjugationForms;
    final p = _db.phrases;
    final l = _db.lemmas;

    final now = scheduler.clock.nowUtc();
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
                inDictionary(u) &
                isMeaningUnit(u) &
                u.fsrsState.equalsValue(FsrsState.fresh) &
                // Strictly AFTER today's bound, so this can never return a unit
                // `dueEntries` already handed over — no de-duplication needed,
                // and none that could rot.
                u.dueAt.isBiggerThanValue(scheduler.dayDueBoundMs(at: now)),
          )
          ..orderBy([
            // Queue position first, then global frequency.
            OrderingTerm.asc(u.dueAt),
            OrderingTerm.asc(coalesce([l.freqGlobal, _unrankedLast])),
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
          freqGlobal: row.readTableOrNull(l)?.freqGlobal,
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
                isMeaningUnit(u) &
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
          freqGlobal: row.readTableOrNull(l)?.freqGlobal,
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

  /// Cards one conjugation session holds.
  ///
  /// A fixed number, and deliberately NOT `dailyReviewLimit`: the conjugation
  /// mode is opened on purpose, outside the mix, and it must neither be bounded
  /// by the mix's pacing nor spend it. Twenty slots is a session somebody
  /// finishes.
  static const conjugationSessionSize = 20;

  /// What the conjugation mode may ask, in the order it will ask it.
  ///
  /// The OTHER queue, and it is shaped by a different question. [build] asks
  /// «what is due»; this asks «what did the user choose to practise», because
  /// the mode exists to be opened deliberately with a tense selection in hand.
  /// Three consequences follow, and each is a deliberate difference from the
  /// ordinary session:
  ///
  /// * **Forms with no card yet are returned.** A verb owns 123 forms and almost
  ///   none of them has a `LearningUnit` — units are created lazily, when a form
  ///   is first practised — so a queue that only returned existing units would
  ///   be empty for every verb the user has never drilled. [ConjugationSlot]
  ///   therefore carries a nullable `unitId`, and the caller creates the missing
  ///   ones through `CaptureRepository.ensureUnitForForm` before the session
  ///   starts.
  /// * **Nothing is capped by the day's budget.** `dailyNewUnitLimit` paces the
  ///   words the app introduces on its own schedule. This is the user asking.
  /// * **Not-yet-due cards are not served.** Due forms first, then never-drilled
  ///   ones. With 123 forms per verb the second group is effectively inexhaustible,
  ///   so the mode has material without ever re-asking a card early.
  ///
  /// Only verbs the user has actually decided to learn are drawn from: the lemma
  /// must own a live `active` sense unit. Conjugating a word still sitting in the
  /// Inbox would be drilling a decision the user has not made.
  Future<List<ConjugationSlot>> conjugationSlots(
    ConjugationDrillFilter filter, {
    int limit = conjugationSessionSize,
  }) async {
    if (filter.isEmpty || limit <= 0) return const [];

    final f = _db.conjugationForms;
    final u = _db.learningUnits;
    final l = _db.lemmas;

    final now = scheduler.clock.nowUtc();

    // Lemmas whose MEANING is in the deck. Read as a subquery rather than a
    // join so the outer query stays one row per form.
    final senseUnit = u.createAlias('learned_unit');
    final sense = _db.senses.createAlias('learned_sense');
    final learnedLemmas = _db.selectOnly(senseUnit)
      ..addColumns([sense.lemmaId])
      ..join([
        innerJoin(sense, sense.id.equalsExp(senseUnit.senseId) & alive(sense)),
      ])
      ..where(inDictionary(senseUnit));

    final query =
        _db.select(f).join([
            innerJoin(l, l.id.equalsExp(f.lemmaId) & alive(l)),
            // Joined on liveness ALONE, and the status is judged in Dart below.
            // Joining on `inDictionary` instead was a bug worth naming: a
            // suspended unit simply failed to join, so the form read as «never
            // practised» and was offered as a new card — the drill handing back
            // the exact form the user had just put away.
            leftOuterJoin(u, u.conjugationFormId.equalsExp(f.id) & alive(u)),
          ])
          ..where(
            alive(f) &
                // Person 0 is an impersonal form: infinitive, gerund,
                // participle. There is no pronoun to prompt with, so there is
                // no question to ask.
                f.person.isBiggerThanValue(0) &
                f.lemmaId.isInQuery(learnedLemmas) &
                _matchesTenses(filter) &
                (filter.irregularOnly
                    ? f.isIrregular.equals(true)
                    : const Constant(true)),
          );

    final due = <ConjugationSlot>[];
    final fresh = <ConjugationSlot>[];
    for (final row in await query.get()) {
      final form = row.readTable(f);
      final unit = row.readTableOrNull(u);
      // A form the user suspended is not a form to offer, and it is not a new
      // one either: skipped outright, so the drill cannot hand back what was
      // deliberately put away.
      if (unit != null && unit.status != UnitStatus.active) continue;
      final tense = ConjugationTense.fromDb(form.mood, form.tense);
      final slot = ConjugationSlot(
        formId: form.id,
        lemmaId: form.lemmaId,
        unitId: unit?.id,
        state: unit?.fsrsState,
        retrievability: unit == null
            ? 0
            : scheduler.retrievability(FsrsMemory.fromRow(unit), at: now),
        rank: row.readTableOrNull(l)?.freqGlobal,
        tenseRank: tense?.index ?? ConjugationTense.values.length,
        personRank: (form.number == 'sg' ? 0 : 3) + form.person,
      );

      if (unit == null) {
        fresh.add(slot);
        continue;
      }
      // The same two due predicates the ordinary queue uses, from the same two
      // bounds, so «due» cannot come to mean two different things in one app.
      final dueAt = unit.dueAt;
      final onLadder =
          unit.fsrsState == FsrsState.learning ||
          unit.fsrsState == FsrsState.relearning;
      final bound = onLadder
          ? scheduler.instantDueBoundMs(at: now)
          : scheduler.dayDueBoundMs(at: now);
      if (dueAt != null && dueAt <= bound) due.add(slot);
    }

    // At-risk first, exactly as `orderTiers` ranks the review tier: once due_at
    // is snapped to a day boundary it stops discriminating, and retrievability
    // does not.
    due.sort((a, b) {
      final byRisk = a.retrievability.compareTo(b.retrievability);
      return byRisk != 0 ? byRisk : a.formId.compareTo(b.formId);
    });

    // Never-drilled forms in TEACHING order: the most frequent verbs in the
    // subtitle corpus first, then the paradigm's own order, then pronoun
    // order. So a learner meets `hablar` in the present before `abandonar`
    // in the conditional.
    fresh.sort((a, b) {
      final byRank = (a.rank ?? 1 << 30).compareTo(b.rank ?? 1 << 30);
      if (byRank != 0) return byRank;
      final byTense = a.tenseRank.compareTo(b.tenseRank);
      if (byTense != 0) return byTense;
      final byPerson = a.personRank.compareTo(b.personRank);
      return byPerson != 0 ? byPerson : a.formId.compareTo(b.formId);
    });

    // Spaced by LEMMA, on the same rule and for a sharper version of the same
    // reason as the ordinary queue: six forms of one verb back to back are
    // answerable by pattern rather than by memory, and «выборочно, а не весь
    // глагол сразу» is what the mode was asked for.
    //
    // SPACED BEFORE CAPPING, and the order matters. Capping first takes the top
    // twenty by frequency, which is the first three verbs' whole paradigms — and
    // no amount of reordering twenty cards drawn from three verbs can keep two
    // of the same verb apart. Spacing the full set and then taking twenty gives
    // twenty cards off twenty different verbs where the material allows it.
    return spaceByKey(
      [...due, ...fresh],
      (slot) => slot.lemmaId,
      minGap: siblingMinGap,
    ).take(limit).toList();
  }

  /// `(mood, tense) IN (...)`, built as an OR of pairs.
  ///
  /// A pair and not two independent `IN` lists: `presente` names a tense in both
  /// the indicative and the subjunctive, so `mood IN (...) AND tense IN (...)`
  /// would admit combinations the user did not tick.
  Expression<bool> _matchesTenses(ConjugationDrillFilter filter) {
    final f = _db.conjugationForms;
    Expression<bool>? matched;
    for (final tense in filter.tenses) {
      final pair =
          f.mood.equals(tense.mood.dbValue) & f.tense.equals(tense.dbTense);
      matched = matched == null ? pair : matched | pair;
    }
    return matched ?? const Constant(false);
  }

  /// Sorts after every real `freq_global`, so an unranked word falls to the
  /// BOTTOM of a frequency tie instead of to the top, which is what a raw
  /// NULL would do in SQLite's ordering. Mirrors the `unranked` sentinel in
  /// [orderTiers].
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
  ///
  /// **Conjugation units are excluded**, and leaving them in was a real bug on
  /// the way here: this budget paces the words the app introduces on its own
  /// schedule, while conjugation forms are introduced by the user opening a mode
  /// and asking for them. Counting them would mean a ten-minute drill on the
  /// subjunctive silently cancelled tomorrow's new words.
  Future<int> introducedToday() async {
    final day = ReviewDay.today(
      scheduler.clock,
      cutoffHour: scheduler.dayCutoffHour,
    );

    final r = _db.reviewLogs;
    final u = _db.learningUnits;
    final firstAt = r.reviewedAt.min();

    // An inner JOIN on the primary key, not `IN (SELECT ...)`. The subquery
    // version was correct and measurably slow: it is uncorrelated, so SQLite
    // scanned every learning unit once per call, and `build()` calls this on
    // every session — which took the test suite from 1:23 to 3:08 on its own.
    final query = _db.selectOnly(r).join([
      innerJoin(u, u.id.equalsExp(r.learningUnitId) & isMeaningUnit(u)),
    ])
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
    this.freqGlobal,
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

  /// Ordering key for fresh units: most frequent in the global subtitle
  /// corpus first, across every enabled level. Null for a word the bundle
  /// has never ranked — the user's own coinages — which sorts LAST.
  final int? freqGlobal;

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

/// One form the conjugation mode may ask, card or no card.
///
/// The nullable [unitId] is the whole point: a verb has 123 forms and units are
/// created lazily, so «this form has never been practised» is the normal state
/// and has to be representable. A slot with no unit is what the session turns
/// into one, through `CaptureRepository.ensureUnitForForm`.
@immutable
class ConjugationSlot {
  const ConjugationSlot({
    required this.formId,
    required this.lemmaId,
    required this.unitId,
    required this.state,
    required this.retrievability,
    required this.rank,
    required this.tenseRank,
    required this.personRank,
  });

  final String formId;

  /// The verb. Also the spacing key — never the form id, which is unique per
  /// slot and would space against nothing.
  final String lemmaId;

  /// Null when this form has never been practised.
  final String? unitId;

  final FsrsState? state;

  /// Predicted recall right now. Zero for a form with no card, which is correct
  /// rather than a sentinel: nothing has been learned, so nothing has decayed.
  final double retrievability;

  /// Subtitle-corpus rank of the verb's lemma (`freq_global`); null sorts
  /// last.
  final int? rank;

  /// Position of this form's tense in `ConjugationTense`'s display order.
  final int tenseRank;

  /// `yo` before `tú` before `él`, singular before plural.
  final int personRank;

  bool get isFresh => unitId == null;

  @override
  String toString() =>
      'ConjugationSlot($formId, ${isFresh ? 'fresh' : unitId})';
}

/// Separates adjacent items sharing a [key] by at least [minGap] others.
///
/// Extracted so [spaceSiblings] and [ReviewQueue.conjugationSlots] cannot drift
/// apart: the guarantee is a product decision about how a session FEELS, and two
/// copies of it is how one queue quietly stops honouring it.
///
/// Greedy and stable: at each position it takes the first remaining item whose
/// key is not among the last [minGap] emitted, and falls back to the first
/// remaining item when every candidate collides. That fallback is the «while
/// non-sibling cards remain» half of the guarantee — at the tail of a session
/// there is nothing else left to interleave with, and asking the last two forms
/// back to back is better than not asking them at all.
List<T> spaceByKey<T>(
  List<T> items,
  String? Function(T) key, {
  required int minGap,
}) {
  if (minGap < 1) return [...items];

  final remaining = [...items];
  final out = <T>[];
  final recent = <String?>[];

  while (remaining.isNotEmpty) {
    var pick = 0;
    for (var i = 0; i < remaining.length; i++) {
      final candidate = key(remaining[i]);
      // A keyless item has no siblings and can never be the card that gives
      // another one away.
      if (candidate == null || !recent.contains(candidate)) {
        pick = i;
        break;
      }
    }

    final chosen = remaining.removeAt(pick);
    out.add(chosen);
    recent.add(key(chosen));
    if (recent.length > minGap) recent.removeAt(0);
  }
  return out;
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
/// 3. `fresh`, by `freq_global` with unranked words LAST — a word the user
///    captured themselves has no rank and belongs after the words the global
///    subtitle corpus has ranked, not before all of them, which is what a raw
///    NULL would do.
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
      final byRank = (a.freqGlobal ?? unranked).compareTo(
        b.freqGlobal ?? unranked,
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
/// The rule itself lives in [spaceByKey]; this names the key. A headless phrase
/// has a null `siblingKey` and therefore no siblings, which is why the generic
/// version treats null as «never collides».
List<QueueEntry> spaceSiblings(
  List<QueueEntry> entries, {
  int minGap = ReviewQueue.siblingMinGap,
}) => spaceByKey(entries, (entry) => entry.siblingKey, minGap: minGap);
