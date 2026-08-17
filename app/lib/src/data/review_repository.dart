import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:uuid/uuid.dart';

import '../domain/review/review_candidate.dart';
import '../domain/srs/fsrs_memory.dart';
import '../domain/srs/grade_derivation.dart';
import '../domain/srs/palabra_scheduler.dart';
import '../domain/time/clock.dart';
import 'db/app_database.dart';
import 'db/tables.dart';
import 'queries.dart';
import 'review_queue.dart';
import 'settings_repository.dart';
import 'stream_utils.dart';

/// The review loop's only door to the database.
///
/// [recordAnswer] is the SINGLE WRITE PATH into FSRS state, and the rule has
/// teeth: no other class may call [PalabraScheduler], and every answer lands as
/// one transaction — the unit UPDATE and the ReviewLog INSERT, both or neither.
/// `ReviewLogs` is the only record from which FSRS parameters could ever be
/// re-optimised for this user, and with no server and no sync a torn write
/// corrupts that history silently and permanently.
///
/// Everything else here is read-only: [loadCandidates] hydrates a whole queue
/// in a fixed number of queries, and the two streams answer «сколько сегодня»
/// with the size of the session, never with the overdue count.
///
/// Deliberately absent: `promote()` (that is `PromotionService` — promotion is
/// a triage decision, not a review one) and `distractors()` (that is
/// `DistractorPool`, which reads the bundle this class cannot see).
class ReviewRepository {
  ReviewRepository(
    AppDatabase db, {
    required PalabraScheduler scheduler,
    ReviewQueue? queue,
  }) : _db = db,
       scheduler = scheduler,
       queue = queue ?? ReviewQueue(db, scheduler: scheduler);

  final AppDatabase _db;

  /// The only scheduler, and — through it — the only clock and day cutoff.
  final PalabraScheduler scheduler;

  /// What to ask and in what order. Shared with whoever builds the session so
  /// that the badge and the queue are computed by the same code.
  final ReviewQueue queue;

  static const _uuid = Uuid();

  /// Mirrors `AppSettings.leechThreshold`, for a database with no settings row.
  static const defaultLeechThreshold = 6;

  /// Further lapses before a flagged word may be raised again.
  ///
  /// Matches the refractory in `isLeech`. Without it the same word is offered
  /// every session, which is nagging, and the user stops reading the
  /// suggestion at all.
  static const leechRefractoryLapses = 4;

  Clock get _clock => scheduler.clock;

  // --- the write path -------------------------------------------------------

  /// Records ONE answer. The only method in the app that schedules anything.
  ///
  /// The sequence, and why each step is where it is:
  ///
  /// 1. **Read the unit under the `active && deleted_at IS NULL` guard.** A
  ///    unit can be suspended or removed from the word card while a session
  ///    still holds it in memory; writing FSRS state to it is how a paused word
  ///    silently resumes. Returns [ReviewWrite.rejected] and writes nothing.
  /// 2. **Derive the grade.** Palabra never asks «как вам это далось?».
  /// 3. **A mis-tap (< 350ms) writes NOTHING AT ALL** — not a log, not a
  ///    schedule. Nobody reads four Russian glosses in a third of a second, and
  ///    letting a fat-finger count as a fast correct would push a word weeks
  ///    into the future. The session requeues it.
  /// 4. **[schedules] `false` is an in-session re-exposure**: one ReviewLog
  ///    with `new_stability: null`, no scheduler call, no change to the unit.
  ///    FSRS runs at most once per unit per session — calling it twice corrupts
  ///    `elapsed_days` and inflates stability for a word the user just failed —
  ///    and `reps` counts only scheduled reviews, so the log is evidence rather
  ///    than a rep.
  /// 5. Otherwise apply FSRS and write both rows in one transaction.
  Future<ReviewResult> recordAnswer({
    required String unitId,
    required AnswerOutcome outcome,
    bool schedules = true,
  }) {
    return _db.transaction(() async {
      final unit = await (_db.select(
        _db.learningUnits,
      )..where((u) => u.id.equals(unitId) & inDictionary(u))).getSingleOrNull();
      if (unit == null) return ReviewResult.rejected(unitId);

      final derived = derive(outcome.toGradeInput());
      final grade = derived.grade;
      if (grade == null) {
        return ReviewResult(
          unitId: unitId,
          write: ReviewWrite.misTap,
          derived: derived,
        );
      }

      final now = _clock.nowUtc();
      final nowMs = now.millisecondsSinceEpoch;

      if (!schedules) {
        await _insertLog(
          unitId: unitId,
          grade: grade,
          derived: derived,
          outcome: outcome,
          atMs: nowMs,
        );
        return ReviewResult(
          unitId: unitId,
          write: ReviewWrite.logged,
          derived: derived,
        );
      }

      final schedule = scheduler.apply(
        FsrsMemory.fromRow(unit),
        grade,
        at: now,
      );

      // Leech flagging is a product decision taken against the NEW lapse count,
      // which is why the scheduler carries `leechFlaggedAtLapses` through
      // untouched and it is decided here.
      final threshold =
          (await _settings())?.leechThreshold ?? defaultLeechThreshold;
      final lapses = schedule.memory.lapses;
      final becameLeech = _becameLeech(
        lapses: lapses,
        flaggedAt: unit.leechFlaggedAtLapses,
        threshold: threshold,
      );

      await (_db.update(
        _db.learningUnits,
      )..where((u) => u.id.equals(unitId) & inDictionary(u))).write(
        schedule.memory.toCompanion().copyWith(
          // Stamped at flagging time so the suggestion is offered ONCE per
          // refractory window. The unit is never auto-suspended: these are
          // words from the user's life, so the answer to «I keep forgetting
          // this» is «here is where you met it», not «removed».
          leechFlaggedAtLapses: Value(
            becameLeech ? lapses : unit.leechFlaggedAtLapses,
          ),
          updatedAt: Value(nowMs),
        ),
      );

      await _insertLog(
        unitId: unitId,
        grade: grade,
        derived: derived,
        outcome: outcome,
        atMs: nowMs,
        schedule: schedule,
      );

      return ReviewResult(
        unitId: unitId,
        write: ReviewWrite.scheduled,
        derived: derived,
        schedule: schedule,
        becameLeech: becameLeech,
      );
    });
  }

  /// Silences a leech suggestion for [leechRefractoryLapses] more lapses.
  ///
  /// The stamp is the lapse count at the moment the user was last told, so
  /// pushing it to the CURRENT count restarts the refractory — which is what
  /// «понятно» on the suggestion means, and the only reason this is an integer
  /// rather than a boolean.
  Future<void> acknowledgeLeech(String unitId) async {
    final unit = await (_db.select(
      _db.learningUnits,
    )..where((u) => alive(u) & u.id.equals(unitId))).getSingleOrNull();
    if (unit == null) return;

    await (_db.update(
      _db.learningUnits,
    )..where((u) => u.id.equals(unitId))).write(
      LearningUnitsCompanion(
        leechFlaggedAtLapses: Value(unit.lapses),
        updatedAt: Value(_clock.nowMs()),
      ),
    );
  }

  // --- the batched read -----------------------------------------------------

  /// Hydrates a whole queue: every reference row an exercise could need, for
  /// every unit, in a fixed number of queries.
  ///
  /// Batched per TABLE rather than per unit. The alternative is a round trip
  /// inside the answer→next-card transition, which is the one place in this app
  /// where a dropped frame is unmissable — and at 50 cards a naive hydration is
  /// 300 queries.
  ///
  /// Returns candidates in the order [unitIds] was given, which is the queue's
  /// order. Ids that no longer resolve — suspended or removed while the queue
  /// was being built — are simply absent: a unit that cannot be graded has no
  /// business being rendered as a card.
  Future<List<ReviewCandidate>> loadCandidates(List<String> unitIds) async {
    if (unitIds.isEmpty) return const [];

    final units = await (_db.select(
      _db.learningUnits,
    )..where((u) => inDictionary(u) & u.id.isIn(unitIds))).get();
    if (units.isEmpty) return const [];

    final senseIds = <String>[for (final unit in units) ?unit.senseId];
    final formIds = <String>[for (final unit in units) ?unit.conjugationFormId];
    final phraseIds = <String>[for (final unit in units) ?unit.phraseId];

    final lemmas = <String, Lemma>{};

    final senses = await _senses(senseIds, lemmas);
    final forms = await _forms(
      formIds: formIds,
      lemmaIds: {for (final sense in senses.values) sense.lemmaId},
      lemmas: lemmas,
    );
    final phrases = await _phrases(phraseIds, lemmas);
    final examples = await _examplesBySense(senseIds);
    final sources = await _sourcesByUnit(unitIds);
    final lastTypes = await _lastExerciseTypeByUnit(unitIds);
    final senseUnits = await _senseUnitCountByLemma(lemmas.keys.toSet());

    final byId = <String, ReviewCandidate>{};
    for (final unit in units) {
      final sense = senses[unit.senseId];
      final form = forms.byId[unit.conjugationFormId];
      final phrase = phrases[unit.phraseId];
      final lemmaId = sense?.lemmaId ?? form?.lemmaId ?? phrase?.headLemmaId;

      byId[unit.id] = ReviewCandidate(
        unit: unit,
        lemma: lemmas[lemmaId],
        sense: sense,
        phrase: phrase,
        form: form,
        siblingForms: forms.byLemma[lemmaId] ?? const [],
        examples: examples[unit.senseId] ?? const [],
        sources: sources[unit.id] ?? const [],
        lastExerciseType: lastTypes[unit.id],
        // Two live units on one lemma necessarily point at two DIFFERENT senses
        // — the unique index on `sense_id` guarantees it — which makes es→ru
        // genuinely ambiguous for every unit of that lemma, the conjugation
        // forms included.
        lemmaHasOtherSenseUnit: (senseUnits[lemmaId] ?? 0) > 1,
      );
    }

    return [for (final id in unitIds) ?byId[id]];
  }

  // --- reactive counts ------------------------------------------------------

  /// How many cards today's session holds. THE BADGE.
  ///
  /// Bounded by `dailyReviewLimit` + `dailyNewUnitLimit`, because it is the
  /// length of the queue that will actually be served. There is no API on this
  /// class that returns the overdue count, and there will not be one: «412
  /// просрочено» is the exact guilt mechanic the brief forbids, and the number
  /// that makes people delete the app.
  Stream<int> watchDueCount() =>
      watchOverview().map((overview) => overview.sessionSize);

  /// The «Сегодня» screen's whole state, live.
  ///
  /// Time-dependent, so a plain drift `.watch()` is not enough — see
  /// [mergeWithPulse]. The subscription must be cancelled on
  /// `AppLifecycleState.paused`.
  ///
  /// **`app_settings` is one of the three tables watched**, and it has to be:
  /// [overview] reads `dailyNewUnitLimit` and [ReviewQueue.build] reads both
  /// pacing limits, so a session size computed here is a function of that row
  /// as much as of the units. Without it, changing «Новых слов в день» in
  /// Settings and walking back to «Сегодня» left the screen promising the old
  /// number for up to a whole [pulse] — measured on a device: the screen said
  /// «10 слов ждут возвращения» after the limit had been cut to five, which is
  /// the app quoting a figure it will not honour.
  Stream<ReviewOverview> watchOverview({
    Duration pulse = const Duration(seconds: 60),
  }) => mergeWithPulse(
    updates: _db
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            _db.learningUnits,
            _db.reviewLogs,
            _db.appSettings,
          ]),
        )
        .map<void>((_) {}),
    pulse: pulse,
    query: overview,
  );

  /// One read of [watchOverview].
  Future<ReviewOverview> overview() async {
    final entries = await queue.build();
    final stats = await statsForToday();

    final u = _db.learningUnits;
    final active = u.id.count();
    final activeQuery = _db.selectOnly(u)
      ..addColumns([active])
      ..where(inDictionary(u));

    // The remaining budget is derived from the count [statsForToday] already
    // paid for rather than re-asked of `ReviewQueue.freshBudgetToday`: the
    // first-exposure query groups the whole log table, and this method runs on
    // every pulse.
    final newLimit =
        (await _settings())?.dailyNewUnitLimit ??
        ReviewQueue.defaultDailyNewUnitLimit;

    return ReviewOverview(
      sessionSize: entries.length,
      // One more indexed read per pulse, and it buys a button that cannot lie:
      // «Ещё раз» is offered only when there is actually something to run again,
      // rather than whenever the day's counters say something happened. A word
      // answered today and then suspended from the word card is exactly the case
      // that would otherwise open an empty session.
      practiceSize: (await queue.practiceEntries()).length,
      learningDue: entries.where((e) => e.isOnStepLadder).length,
      reviewDue: entries.where((e) => e.isReview).length,
      freshDue: entries.where((e) => e.isFresh).length,
      reviewedToday: stats.reviewed,
      introducedToday: stats.introduced,
      remainingNewToday: math.max(0, newLimit - stats.introduced),
      activeUnits: (await activeQuery.getSingle()).read(active) ?? 0,
    );
  }

  /// What happened in this review day so far.
  ///
  /// Scheduled reviews only, so an in-session re-exposure is not counted twice
  /// — the same rule `LearningUnits.reps` follows.
  Future<ReviewStats> statsForToday() async {
    final day = ReviewDay.today(_clock, cutoffHour: scheduler.dayCutoffHour);

    final r = _db.reviewLogs;
    final scheduled = r.newStability.isNotNull();
    final reviewed = r.id.count(filter: scheduled);
    final correct = r.id.count(filter: scheduled & r.isCorrect.equals(true));
    final again = r.id.count(
      filter: scheduled & r.grade.equalsValue(ReviewGrade.again),
    );
    final spent = r.durationMs.sum(filter: scheduled);

    final query = _db.selectOnly(r)
      ..addColumns([reviewed, correct, again, spent])
      ..where(
        alive(r) &
            r.reviewedAt.isBiggerOrEqualValue(day.startMs) &
            r.reviewedAt.isSmallerThanValue(day.endMs),
      );

    final row = await query.getSingle();
    return ReviewStats(
      reviewed: row.read(reviewed) ?? 0,
      correct: row.read(correct) ?? 0,
      again: row.read(again) ?? 0,
      introduced: await queue.introducedToday(),
      durationMs: row.read(spent) ?? 0,
    );
  }

  // --- leeches --------------------------------------------------------------

  /// Words the app has recognised as leeches, worst first.
  ///
  /// Every unit [recordAnswer] has flagged, not `isLeech`'s refractory subset:
  /// that predicate answers «should this be RAISED again», and it is false by
  /// construction for everything just flagged, so a list built on it would be
  /// empty exactly when the user went looking. Each entry carries where the
  /// word was met, because that — not a badge — is the whole point.
  Future<List<LeechEntry>> leeches({int limit = 20}) async {
    final threshold =
        (await _settings())?.leechThreshold ?? defaultLeechThreshold;

    final u = _db.learningUnits;
    final query = _db.select(u)
      ..where(
        (u) =>
            alive(u) &
            u.lapses.isBiggerOrEqualValue(threshold) &
            u.leechFlaggedAtLapses.isNotNull(),
      )
      ..orderBy([
        (u) => OrderingTerm.desc(u.lapses),
        (u) => OrderingTerm.desc(u.lastReviewedAt),
        (u) => OrderingTerm.asc(u.id),
      ])
      ..limit(limit);

    final units = await query.get();
    if (units.isEmpty) return const [];

    // Reuses the batched hydration rather than re-deriving headword, gloss and
    // provenance with a second set of joins that would have to agree with it.
    final candidates = await loadCandidates([
      for (final unit in units) unit.id,
    ]);

    return [
      for (final candidate in candidates)
        LeechEntry(
          unitId: candidate.unitId,
          lemmaId: candidate.lemmaId,
          headword: candidate.targetSurface ?? '?',
          gloss: candidate.promptGloss ?? '',
          lapses: candidate.unit.lapses,
          contextPhrase: candidate.sources
              .map((source) => source.contextPhrase)
              .nonNulls
              .firstOrNull,
          placeName: candidate.sources
              .map((source) => source.placeName)
              .nonNulls
              .firstOrNull,
          metAt: candidate.sources.firstOrNull?.capturedAt,
        ),
    ];
  }

  // --- internals ------------------------------------------------------------

  /// Mirrors the SQL predicate `isLeech` in `queries.dart`, in Dart, against
  /// the values this transaction already holds.
  bool _becameLeech({
    required int lapses,
    required int? flaggedAt,
    required int threshold,
  }) =>
      lapses >= threshold &&
      (flaggedAt == null || lapses >= flaggedAt + leechRefractoryLapses);

  /// The one INSERT into `review_logs`.
  ///
  /// [schedule] is null for an in-session re-exposure, and then EVERY
  /// scheduling column stays null — the row says what the user did and nothing
  /// about where the card went, because the card did not go anywhere. That is
  /// what makes `new_stability IS NOT NULL` the exact discriminator behind the
  /// `reps` invariant.
  Future<void> _insertLog({
    required String unitId,
    required ReviewGrade grade,
    required DerivedGrade derived,
    required AnswerOutcome outcome,
    required int atMs,
    ScheduleOutcome? schedule,
  }) => _db
      .into(_db.reviewLogs)
      .insert(
        ReviewLogsCompanion.insert(
          id: _uuid.v4(),
          learningUnitId: unitId,
          reviewedAt: atMs,
          grade: grade,
          prevStability: Value(schedule?.prevStability),
          newStability: Value(schedule?.newStability),
          prevDifficulty: Value(schedule?.prevDifficulty),
          newDifficulty: Value(schedule?.newDifficulty),
          elapsedDays: Value(schedule?.elapsedDays),
          scheduledDays: Value(schedule?.scheduledDays),
          // Raw (capped), never the keyboard-adjusted value the grader used:
          // the thresholds have to stay retunable against real history.
          durationMs: Value(derived.persistedDurationMs),
          exerciseType: outcome.exerciseType,
          isCorrect: derived.isCorrect,
          createdAt: atMs,
          updatedAt: atMs,
        ),
      );

  Future<Map<String, Sense>> _senses(
    List<String> senseIds,
    Map<String, Lemma> lemmas,
  ) async {
    if (senseIds.isEmpty) return const {};

    final s = _db.senses;
    final l = _db.lemmas;
    final rows = await (_db.select(s).join([
      innerJoin(l, l.id.equalsExp(s.lemmaId) & alive(l)),
    ])..where(alive(s) & s.id.isIn(senseIds))).get();

    final out = <String, Sense>{};
    for (final row in rows) {
      final lemma = row.readTable(l);
      lemmas[lemma.id] = lemma;
      final sense = row.readTable(s);
      out[sense.id] = sense;
    }
    return out;
  }

  /// The units' own conjugation forms AND every sibling form, in one query.
  ///
  /// A conjugation drill needs the other five as distractors and the word card
  /// needs the grid, so the query reaches by LEMMA — via a subquery for the
  /// forms the queue actually holds, plus the lemmas the sense units already
  /// resolved, so a verb's sense unit carries its paradigm too.
  Future<
    ({
      Map<String, ConjugationForm> byId,
      Map<String, List<ConjugationForm>> byLemma,
    })
  >
  _forms({
    required List<String> formIds,
    required Set<String> lemmaIds,
    required Map<String, Lemma> lemmas,
  }) async {
    if (formIds.isEmpty && lemmaIds.isEmpty) {
      return (
        byId: const <String, ConjugationForm>{},
        byLemma: const <String, List<ConjugationForm>>{},
      );
    }

    final f = _db.conjugationForms;
    final l = _db.lemmas;

    // Aliased because the subquery reads the same table the outer query does.
    final target = f.createAlias('queued_form');
    final targetLemmas = _db.selectOnly(target)
      ..addColumns([target.lemmaId])
      ..where(alive(target) & target.id.isIn(formIds));

    final reach = formIds.isEmpty
        ? _anyOf(f.lemmaId, lemmaIds)
        : _anyOf(f.lemmaId, lemmaIds) | f.lemmaId.isInQuery(targetLemmas);

    final rows = await (_db.select(f).join([
      innerJoin(l, l.id.equalsExp(f.lemmaId) & alive(l)),
    ])..where(alive(f) & reach)).get();

    final byId = <String, ConjugationForm>{};
    final byLemma = <String, List<ConjugationForm>>{};
    for (final row in rows) {
      final lemma = row.readTable(l);
      lemmas[lemma.id] = lemma;
      final form = row.readTable(f);
      byId[form.id] = form;
      (byLemma[form.lemmaId] ??= []).add(form);
    }

    // Pronoun order — yo, tú, él, nosotros, vosotros, ellos. Sorted here rather
    // than in SQL, where `ORDER BY number` puts `pl` before `sg` and the drill's
    // options read as a bug.
    for (final forms in byLemma.values) {
      forms.sort((a, b) {
        final byNumber = _numberRank(a.number).compareTo(_numberRank(b.number));
        return byNumber != 0 ? byNumber : a.person.compareTo(b.person);
      });
    }
    return (byId: byId, byLemma: byLemma);
  }

  Future<Map<String, Phrase>> _phrases(
    List<String> phraseIds,
    Map<String, Lemma> lemmas,
  ) async {
    if (phraseIds.isEmpty) return const {};

    final p = _db.phrases;
    final l = _db.lemmas;
    final rows = await (_db.select(p).join([
      // Left, not inner: a phrase need not hang off any lemma.
      leftOuterJoin(l, l.id.equalsExp(p.headLemmaId) & alive(l)),
    ])..where(alive(p) & p.id.isIn(phraseIds))).get();

    final out = <String, Phrase>{};
    for (final row in rows) {
      final lemma = row.readTableOrNull(l);
      if (lemma != null) lemmas[lemma.id] = lemma;
      final phrase = row.readTable(p);
      out[phrase.id] = phrase;
    }
    return out;
  }

  Future<Map<String, List<ExampleSentence>>> _examplesBySense(
    List<String> senseIds,
  ) async {
    if (senseIds.isEmpty) return const {};

    final rows =
        await (_db.select(_db.exampleSentences)
              ..where((e) => alive(e) & e.senseId.isIn(senseIds))
              ..orderBy([
                // The user's own sentence beats a Wiktionary one, then
                // `orderIndex` decides which of several equally usable examples
                // a cloze picks.
                (e) => OrderingTerm.desc(
                  e.dataSource.equalsValue(DataSource.user),
                ),
                (e) => OrderingTerm.asc(e.orderIndex),
                (e) => OrderingTerm.asc(e.id),
              ]))
            .get();

    final out = <String, List<ExampleSentence>>{};
    for (final row in rows) {
      (out[row.senseId] ??= []).add(row);
    }
    return out;
  }

  Future<Map<String, List<Source>>> _sourcesByUnit(List<String> unitIds) async {
    final rows =
        await (_db.select(_db.sources)
              ..where((s) => alive(s) & s.learningUnitId.isIn(unitIds))
              ..orderBy([
                (s) => OrderingTerm.desc(s.capturedAt),
                (s) => OrderingTerm.asc(s.id),
              ]))
            .get();

    final out = <String, List<Source>>{};
    for (final row in rows) {
      (out[row.learningUnitId] ??= []).add(row);
    }
    return out;
  }

  /// The exercise each unit was last delivered as, so the selector can avoid
  /// asking the same question twice running.
  ///
  /// Relies on SQLite's bare-column rule: with EXACTLY ONE `min()`/`max()`
  /// aggregate in the select list, the other columns are taken from the row
  /// that produced the extreme. Documented and stable, and this app runs on no
  /// other engine — but it does mean no second aggregate may join this query.
  Future<Map<String, ExerciseType>> _lastExerciseTypeByUnit(
    List<String> unitIds,
  ) async {
    final r = _db.reviewLogs;
    final newest = r.reviewedAt.max();
    final query = _db.selectOnly(r)
      ..addColumns([r.learningUnitId, r.exerciseType, newest])
      ..where(alive(r) & r.learningUnitId.isIn(unitIds))
      ..groupBy([r.learningUnitId]);

    return {
      for (final row in await query.get())
        if (row.readWithConverter(r.exerciseType) case final ExerciseType type)
          row.read(r.learningUnitId)!: type,
    };
  }

  /// `lemma_id -> how many of its senses are being learned`.
  ///
  /// Feeds `ReviewCandidate.lemmaHasOtherSenseUnit`, which kills es→ru
  /// recognition for the lemma: shown `hacer` with «делать» and «создавать»
  /// both in the deck, the user cannot know which is being asked for, and the
  /// bundle has no `definition` to discriminate with.
  Future<Map<String, int>> _senseUnitCountByLemma(Set<String> lemmaIds) async {
    if (lemmaIds.isEmpty) return const {};

    final u = _db.learningUnits;
    final s = _db.senses;
    final senses = s.id.count(distinct: true);
    final query = _db.selectOnly(u)
      ..join([innerJoin(s, s.id.equalsExp(u.senseId) & alive(s))])
      ..addColumns([s.lemmaId, senses])
      ..where(inDictionary(u) & s.lemmaId.isIn(lemmaIds))
      ..groupBy([s.lemmaId]);

    return {
      for (final row in await query.get())
        row.read(s.lemmaId)!: row.read(senses) ?? 0,
    };
  }

  Future<AppSetting?> _settings() =>
      (_db.select(_db.appSettings)
            ..where((s) => s.id.equals(SettingsRepository.rowId))
            ..limit(1))
          .getSingleOrNull();

  /// `column IN (...)`, or a constant false for an empty set.
  ///
  /// SQL's `IN ()` is not portable and drift would have to guess; an empty set
  /// matching nothing is the only reading that composes with `|`.
  static Expression<bool> _anyOf(
    GeneratedColumn<String> column,
    Set<String> values,
  ) => values.isEmpty ? const Constant(false) : column.isIn(values.toList());

  static int _numberRank(String number) => number == 'sg' ? 0 : 1;
}

/// Everything the «Сегодня" screen shows, and nothing it must not.
///
/// There is no `overdue` field. The counts here describe the session that will
/// be served — all three are already capped by the two pacing limits — so the
/// screen can be specific without ever being able to accuse the user of a debt.
@immutable
class ReviewOverview {
  const ReviewOverview({
    required this.sessionSize,
    required this.learningDue,
    required this.reviewDue,
    required this.freshDue,
    required this.reviewedToday,
    required this.introducedToday,
    required this.remainingNewToday,
    required this.activeUnits,
    this.practiceSize = 0,
  });

  /// Cards in today's session: [learningDue] + [reviewDue] + [freshDue].
  final int sessionSize;

  /// Cards a SECOND, unscheduled run at today's words would hold.
  ///
  /// Zero before the day's first answer, which is what hides «Ещё раз» until
  /// there is something to repeat. Not part of [isEmpty]: a day with nothing
  /// left to review is still «На сегодня всё» — the schedule really is clear —
  /// and practice is an offer beside that sentence, not a contradiction of it.
  final int practiceSize;

  /// Units on the minute-scale ladder, due by exact instant.
  final int learningDue;

  /// Review-state units admitted, after `dailyReviewLimit`.
  final int reviewDue;

  /// Fresh units admitted, after what has already been introduced today.
  final int freshDue;

  /// Scheduled reviews already done in this review day.
  final int reviewedToday;

  /// Units met for the first time in this review day.
  final int introducedToday;

  /// `dailyNewUnitLimit` minus [introducedToday].
  final int remainingNewToday;

  /// Units in «Словарь» that are schedulable at all — the size of the archive
  /// in units, not the size of the debt.
  final int activeUnits;

  bool get isEmpty => sessionSize == 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReviewOverview &&
          other.sessionSize == sessionSize &&
          other.practiceSize == practiceSize &&
          other.learningDue == learningDue &&
          other.reviewDue == reviewDue &&
          other.freshDue == freshDue &&
          other.reviewedToday == reviewedToday &&
          other.introducedToday == introducedToday &&
          other.remainingNewToday == remainingNewToday &&
          other.activeUnits == activeUnits;

  @override
  int get hashCode => Object.hash(
    sessionSize,
    practiceSize,
    learningDue,
    reviewDue,
    freshDue,
    reviewedToday,
    introducedToday,
    remainingNewToday,
    activeUnits,
  );

  @override
  String toString() =>
      'ReviewOverview(session: $sessionSize = $learningDue learning + '
      '$reviewDue review + $freshDue fresh, done: $reviewedToday)';
}

/// What this review day has held so far. Facts, never a score.
///
/// No streak, no XP, no "personal best": the brief forbids the whole class of
/// mechanic, and a count of what was done is the honest half of it.
@immutable
class ReviewStats {
  const ReviewStats({
    required this.reviewed,
    required this.correct,
    required this.again,
    required this.introduced,
    required this.durationMs,
  });

  /// Scheduled reviews, `Again` included.
  final int reviewed;

  final int correct;
  final int again;

  /// Units met for the first time today.
  final int introduced;

  /// Time on the graded actions, summed from the raw (capped) durations.
  final int durationMs;

  /// In [0, 1]. Zero when nothing was reviewed — not undefined, and not shown
  /// as a percentage anywhere it could read as a grade.
  double get accuracy => reviewed == 0 ? 0 : correct / reviewed;

  @override
  String toString() =>
      'ReviewStats(reviewed: $reviewed, correct: $correct, again: $again, '
      'introduced: $introduced)';
}

/// A word the user keeps forgetting, with where they met it.
@immutable
class LeechEntry {
  const LeechEntry({
    required this.unitId,
    required this.headword,
    required this.gloss,
    required this.lapses,
    this.lemmaId,
    this.contextPhrase,
    this.placeName,
    this.metAt,
  });

  final String unitId;

  /// Null only for a headless phrase — the one shape with no word card.
  final String? lemmaId;

  final String headword;
  final String gloss;
  final int lapses;

  /// The sentence the word was caught in, newest first. The answer to «I keep
  /// forgetting this» is «here is where you met it».
  final String? contextPhrase;

  final String? placeName;

  /// When it was most recently met, ms epoch.
  final int? metAt;

  @override
  String toString() => 'LeechEntry("$headword", $lapses lapses)';
}
