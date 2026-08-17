/// The one piece of state in this app that is not database state.
///
/// Everything else the user sees is a projection of the user DB and arrives as
/// a Drift `.watch()` stream, which is auto-invalidating and therefore cannot go
/// stale. A review session is the exception: the working queue, the current
/// index, the elapsed timer, the hint flag, the attempt count and the running
/// tally are genuinely ephemeral, shared by half a dozen exercise widgets, and
/// gone the moment the route pops. `setState` plus prop drilling would not carry
/// them; a state-management package would be a second cache over a cache that is
/// already correct.
///
/// So: `ChangeNotifier` from `flutter/foundation`, published through
/// `ReviewSessionScope` (an `InheritedNotifier`) and consumed with
/// `ListenableBuilder` AT THE LEAVES, so that answering a question repaints the
/// answer area rather than the whole scaffold.
///
/// **Every answer commits immediately.** There is no session-level transaction
/// and no session state on disk: abandoning a session loses nothing, and a
/// resumable session would need invalidation logic for units edited, suspended
/// or deleted on another screen — a lot of machinery for a five-minute activity
/// that is trivially restartable.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ChangeNotifier, immutable;
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;

import '../../data/capture_repository.dart';
import '../../data/db/tables.dart';
import '../../data/dictionary/bundled_dictionary.dart';
import '../../data/review_repository.dart';
import '../../data/vocabulary_repository.dart';
import '../../domain/conjugation/conjugation_paradigm.dart';
import '../../domain/review/distractor_pool.dart';
import '../../domain/review/exercise.dart';
import '../../domain/review/exercise_answer.dart';
import '../../domain/review/exercise_builder.dart';
import '../../domain/review/exercise_eligibility.dart';
import '../../domain/review/exercise_selector.dart';
import '../../domain/review/review_candidate.dart';
import '../../domain/speech/tts_service.dart';
import '../../domain/srs/answer_match.dart';
import '../../domain/srs/fsrs_memory.dart';
import '../../domain/srs/grade_derivation.dart';
import '../../domain/srs/palabra_scheduler.dart';
import '../../domain/time/clock.dart';
import 'answer_timer.dart';

/// Where a session is in its one-question-at-a-time loop.
enum SessionPhase {
  /// Before the first question has been built. [ReviewSessionController.start]
  /// never hands out a controller in this phase — the screen renders its own
  /// spinner while that future is pending — but the value exists so the phase
  /// switch in the widget tree is total.
  loading,

  /// A question is on screen and unanswered.
  question,

  /// The question has been answered and committed; the panel is showing.
  feedback,

  /// The queue is empty. [ReviewSessionController.summary] is final.
  finished,
}

/// The four services a session needs, and nothing else.
///
/// A narrow record rather than the app's whole `PalabraServices` for two
/// reasons. It keeps this file compilable and testable on its own — a session
/// test builds one of these from an in-memory database and the real bundle — and
/// it says out loud that a review reads exactly two repositories and one
/// read-only sqlite handle. The app's service graph builds one of these in a
/// single expression at the call site.
@immutable
class ReviewSessionDeps {
  const ReviewSessionDeps({
    required this.review,
    required this.dictionary,
    required this.vocabulary,
    this.capture,
    this.tts,
  });

  /// The queue, the batched read and the single write path.
  final ReviewRepository review;

  /// The read-only bundle the distractor pool is built from.
  final BundledDictionary dictionary;

  /// Only for `capturedLemmaKeys()`, which turns on the user-known distractor
  /// boost.
  final VocabularyRepository vocabulary;

  /// The one writer of learning units, needed ONLY by the conjugation mode.
  ///
  /// That mode draws forms which mostly have no card yet — units are created the
  /// first time a form is practised — so assembling its session is the one place
  /// in the review stack that writes a unit. Null everywhere else, which is why
  /// it is optional rather than required: an ordinary session must not be able to
  /// create anything.
  final CaptureRepository? capture;

  /// Absent on a device with no speech. Probed ONLY for a listening-only
  /// session — see [ReviewSessionController.start].
  final TtsService? tts;
}

/// How far through the session the user is. Never a percentage, never a score.
@immutable
class ReviewProgress {
  const ReviewProgress({required this.answered, required this.remaining});

  /// Exposures the user actually completed. A mis-tap is not one of them, and
  /// neither is a unit the engine skipped.
  final int answered;

  /// Cards still to come, the current one included while it is unanswered.
  final int remaining;

  /// [answered] + [remaining]. GROWS when a card is requeued or when a learning
  /// step brings one back inside the session, which is honest: the session
  /// really did get one card longer.
  int get total => answered + remaining;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReviewProgress &&
          other.answered == answered &&
          other.remaining == remaining;

  @override
  int get hashCode => Object.hash(answered, remaining);

  @override
  String toString() => 'ReviewProgress($answered of $total)';
}

/// A word that ended the session unsettled.
///
/// Feeds «{count} пока не улеглись — они придут завтра». One entry per UNIT,
/// however many times it was exposed.
@immutable
class ShakyUnit {
  const ShakyUnit({
    required this.unitId,
    required this.headword,
    this.gloss,
    this.forgotten = false,
  });

  final String unitId;

  /// The Spanish surface, for `SpanishText`.
  final String headword;

  final String? gloss;

  /// True when the scheduled grade was `again` rather than `hard`.
  final bool forgotten;

  @override
  String toString() =>
      'ShakyUnit($headword${forgotten ? ', forgotten' : ', shaky'})';
}

/// A unit the engine could not ask about, and why.
///
/// NEVER graded: no ReviewLog, no FSRS call. 121 of the bundle's senses ship
/// with an unusable gloss, and grading one `Again` would train the scheduler to
/// resurface — ever more often — a word the app has no question for. The
/// summary lists these under «уточните перевод», which is a defect the user can
/// fix in one tap.
@immutable
class DefectiveUnit {
  const DefectiveUnit({
    required this.unitId,
    required this.defect,
    this.headword,
    this.gloss,
  });

  final String unitId;
  final UnitDefect defect;

  /// Whatever surface there was. Null is itself the defect for
  /// [UnitDefect.missingTarget].
  final String? headword;

  final String? gloss;

  @override
  String toString() => 'DefectiveUnit($unitId, ${defect.name})';
}

/// What the session held. A statement, never a score.
///
/// There is no accuracy percentage, no streak and no celebration here, and
/// there will not be: the brief forbids the whole class of mechanic, and a
/// perfect session gets the same flat statement an imperfect one gets. The
/// numbers below are facts the user can act on, which is a different thing.
@immutable
class SessionSummary {
  const SessionSummary({
    this.reviewed = 0,
    this.practiced = 0,
    this.isPractice = false,
    this.solid = 0,
    this.shaky = 0,
    this.forgotten = 0,
    this.toRevisit = const [],
    this.needsAttention = const [],
    this.remainingDue = 0,
    this.excludedByMode = 0,
    this.elapsed = Duration.zero,
  });

  /// SCHEDULED reviews written. Equals `solid + shaky + forgotten`, and equals
  /// exactly the number of `review_logs` rows with a non-null `new_stability`
  /// this session produced — the same predicate `LearningUnits.reps` counts.
  ///
  /// ROWS, not units: a unit whose learning step fell inside the session was
  /// genuinely reviewed twice and counts twice, in this number and in `reps`
  /// alike. Forced retries are the ones deliberately absent — they write a log
  /// with `newStability: null` because they are evidence, not a schedule.
  final int reviewed;

  /// Answers given in a PRACTICE run — a second pass at words the day had
  /// already asked.
  ///
  /// Counted separately from [reviewed] and never folded into it, because
  /// [reviewed] reconciles exactly with the `review_logs` rows that carry a
  /// `new_stability`, and a practice answer deliberately carries none. Keeping
  /// them apart is what lets the app say «вы прошли 12 слов ещё раз» without
  /// claiming twelve reviews that FSRS never saw.
  final int practiced;

  /// Whether this was a practice run rather than the day's session.
  ///
  /// Carried so the summary can say that the schedule did not move — which is
  /// the one thing a user repeating a finished session needs to be told, and the
  /// one thing they cannot see.
  final bool isPractice;

  /// Graded `good` or `easy`.
  final int solid;

  /// Graded `hard` — a tolerated miss, a retry, a hint or a slow answer.
  final int shaky;

  /// Graded `again`.
  final int forgotten;

  /// One entry per unit that ended [shaky] or [forgotten].
  final List<ShakyUnit> toRevisit;

  /// Units skipped for a defect. See [DefectiveUnit].
  final List<DefectiveUnit> needsAttention;

  /// Cards of this session left unanswered. Zero for a session played to the
  /// end; non-zero only when the user walked away, which is allowed and costs
  /// nothing.
  final int remainingDue;

  /// Due units a single-type drill passed over.
  ///
  /// Exists so that «5 пропущено — они не подходят выбранному режиму» can be
  /// said out loud. A mode that silently serves a third of the queue looks
  /// broken; one that says how much it skipped looks deliberate.
  final int excludedByMode;

  /// Wall time from the first question to the last, feedback included.
  final Duration elapsed;

  /// True when the session ended without a single question being asked.
  bool get isEmpty => reviewed == 0 && practiced == 0 && needsAttention.isEmpty;

  @override
  String toString() =>
      'SessionSummary(${isPractice ? '$practiced practised' : '$reviewed reviewed'} '
      '= $solid solid + $shaky shaky + $forgotten forgotten, '
      '${needsAttention.length} defective, $excludedByMode excluded)';
}

/// One planned exposure of one unit.
///
/// A unit can appear twice: once as it came off the queue and once as a
/// requeue. They differ in [forcedType], [eased] and [stepReturn], which is why
/// this is a value beside the candidate rather than just an index into a list
/// of them.
class _SessionItem {
  _SessionItem(
    this.candidate, {
    this.forcedType,
    this.eased = false,
    this.stepReturn = false,
  });

  final ReviewCandidate candidate;

  /// The type this exposure should use if it can — the easier rung, after a
  /// failure. A PREFERENCE: if the unit is not eligible for it, the exposure
  /// still happens with whatever it is eligible for.
  final ExerciseType? forcedType;

  /// Forces the gentler input mode: a cloze back to a choice, a typed drill
  /// back to six buttons.
  final bool eased;

  /// This exposure exists because the unit's OWN schedule made it due again
  /// before the session ends — not because the user failed it. It therefore
  /// schedules: see [ReviewSessionController.maxStepReturns].
  final bool stepReturn;

  String get unitId => candidate.unitId;
}

/// What this session has already done to one unit.
class _UnitState {
  /// FSRS has run for this unit at least once. A FORCED retry (an `again`
  /// requeue) after this point is logged with `newStability: null` and does not
  /// schedule; a step return is the one exception — see
  /// [ReviewSessionController.maxStepReturns].
  bool scheduled = false;

  /// The one `again` requeue has been spent.
  bool requeuedAfterAgain = false;

  /// Sub-350ms events so far. See [ReviewSessionController.maxMisTapRequeues].
  int misTaps = 0;

  /// Step returns already granted. See
  /// [ReviewSessionController.maxStepReturns].
  int stepReturns = 0;

  /// An exposure of this unit is already waiting — a requeue in the working
  /// queue, or a step return not yet admitted. Stops the two mechanisms from
  /// queueing the same unit twice for one answer.
  bool exposurePending = false;

  /// The state the unit's last SCHEDULED answer left it in, which is what the
  /// review queue will read the moment this session ends.
  ///
  /// Null until FSRS has run for it this session. Not re-read from the
  /// database: `recordAnswer` returns exactly what it wrote, and a second read
  /// inside the answer→next-card transition is the round trip the batched
  /// hydration exists to avoid.
  FsrsMemory? memory;
}

/// A running review session.
///
/// **A SESSION FINISHES WHAT IT STARTED.** The queue it is handed is a
/// snapshot, but the schedule it writes is not: `PalabraScheduler.learningSteps`
/// are 1 and 10 minutes and [PalabraScheduler.learnAhead] is 20, so a unit
/// answered Good at step 0 is due again — by the queue's own predicate —
/// while the user is still in the session that answered it. A session that
/// ignored that would end, show a summary, and be contradicted by «Сегодня» one
/// tap later with the same ten cards.
///
/// So a unit comes back for one of two reasons, and the difference is
/// load-bearing:
///
/// * **A forced retry.** The user failed it ([ReviewGrade.again]) or fat-fingered
///   it. Inserted [requeueGap] cards later, at most once for an `again` and at
///   most [maxMisTapRequeues] times for a mis-tap. It NEVER schedules: FSRS
///   already ran on that answer and running it again a minute later would rate
///   the same recall twice.
/// * **A step return.** The unit's own stored schedule puts it back on the
///   minute-scale ladder inside this session — this is what a one-minute step
///   MEANS. Admitted only once the working queue is exhausted, at most
///   [maxStepReturns] times per unit, and it DOES schedule, because it is a
///   review the scheduler itself asked for and nothing else can move the unit
///   out of the queue's window.
///
/// Both caps are absolute, so a unit is exposed at most
/// `1 + 1 + maxMisTapRequeues + maxStepReturns` times and the session always
/// ends. When the cap stops a unit that is still due, it stays due and
/// «Сегодня» will offer it again — which is honest for a word the user has just
/// failed three times running, and is the only case in which the summary and
/// the tab disagree.
///
/// **A PRACTICE run is the same loop with the schedule switched off.** See
/// [practice]: it draws from a different queue (the words today already asked),
/// writes every answer as evidence rather than as a review, and therefore has no
/// step returns at all. Everything else — the exercise draw, the requeue after a
/// failure, the mis-tap guard, the summary — is shared, because a second pass
/// that behaved differently would be a second product.
class ReviewSessionController extends ChangeNotifier
    with WidgetsBindingObserver {
  /// Builds a session over already-loaded candidates.
  ///
  /// The public seam: [start] is the convenience that fetches them. Taking the
  /// builder and the candidates as arguments is what lets a test drive the
  /// requeue rules with a pinned exercise type instead of hoping the weighted
  /// draw cooperates.
  ReviewSessionController({
    required ReviewRepository review,
    required ExerciseBuilder builder,
    required List<ReviewCandidate> candidates,
    this.only,
    this.practice = false,
    int? seed,
    AnswerMatcher? matcher,
    AnswerTimer? timer,
    bool observeLifecycle = true,
  }) : _review = review,
       _builder = builder,
       _matcher = matcher ?? builder.pool.matcher,
       _clock = review.scheduler.clock,
       _observesLifecycle = observeLifecycle,
       _items = [for (final candidate in candidates) _SessionItem(candidate)] {
    _sessionSeed = 'session-${seed ?? _clock.nowMs()}';
    _timer = timer ?? AnswerTimer(clock: _clock);
    _startedAtMs = _clock.nowMs();
    if (_observesLifecycle) WidgetsBinding.instance.addObserver(this);
    _buildCurrent();
  }

  /// Cards between a failed question and its retry.
  ///
  /// Four is enough to break the "I just saw the answer" effect without pushing
  /// the retry past the end of a short session, where it would never happen.
  static const int requeueGap = 4;

  /// Mis-taps a unit may spend on requeues before it is graded anyway.
  ///
  /// Correction B8. Unbounded requeue on a sticky digitizer is a soft lock: the
  /// same card returns forever and the session cannot end. On the third, the
  /// session lifts the reported duration to [misTapFloorMs] so the answer is
  /// graded like any other — a fast one, which is exactly what it looked like.
  static const int maxMisTapRequeues = 2;

  /// Times one unit may be brought back by its OWN schedule in one session.
  ///
  /// Two is what the ladder needs and no more: a unit answered Good at step 0
  /// is due again in ten minutes and graduates on its second exposure, so one
  /// return finishes the ordinary card. The second covers the unit that was
  /// failed on its return and dropped back to step 0. A third would be a loop —
  /// a card the user keeps failing regenerates a one-minute step every time,
  /// and «this session never ends» is a worse outcome than «this word is still
  /// due», which the next session handles anyway.
  static const int maxStepReturns = 2;

  final ReviewRepository _review;
  final ExerciseBuilder _builder;
  final AnswerMatcher _matcher;
  final Clock _clock;
  final bool _observesLifecycle;

  /// The single type the user pinned in the mode selector, or null for the mix.
  final ExerciseType? only;

  /// A SECOND run at words the day has already asked. Nothing here schedules.
  ///
  /// «Сегодня» serves each word once a day — that is what spaced repetition
  /// means — and for a long time that was also the whole of what a user was
  /// allowed to do in a day, so a finished session left «На сегодня всё» as a
  /// dead end. Practice is the way back in, and it is only safe because of what
  /// it does NOT do: every answer is written with `schedules: false`, so FSRS is
  /// never called twice for one recall, `due_at` and `stability` do not move, and
  /// `reps` and the introduction budget — both of which count only scheduled
  /// rows — cannot be spent by practising.
  ///
  /// One consequence is deliberate: a practice run cannot bring a word BACK
  /// either. There are no step returns (they are computed from the memory a
  /// scheduled write returns, and there is none), so the queue is exactly the
  /// cards it was handed plus at most one retry each.
  final bool practice;

  /// The working queue. Grows when a card is requeued; never shrinks.
  final List<_SessionItem> _items;

  /// Units whose learning step landed inside this session, waiting for the
  /// working queue to run dry.
  ///
  /// Held back rather than inserted at once, so that everything still to come
  /// sits between an answer and its return: a card asked twice in a row is
  /// answered once from memory and once from the screen. In a session with
  /// nothing left to interleave with — one card, or the very last of them —
  /// the return is immediate, which is the same trade `spaceSiblings` makes at
  /// the tail and for the same reason: asking it now beats not asking it.
  final List<_SessionItem> _stepReturns = [];

  final Map<String, _UnitState> _units = {};

  /// Newest first, for the selector's "not three typed answers in a row" damper.
  final List<ExerciseType> _recentTypes = [];

  final Map<String, ShakyUnit> _toRevisit = {};
  final Map<String, DefectiveUnit> _needsAttention = {};
  final Set<String> _excludedByMode = {};

  late final String _sessionSeed;
  late final AnswerTimer _timer;
  late final int _startedAtMs;

  int _index = 0;
  int _answered = 0;
  int _reviewed = 0;
  int _practiced = 0;
  int _solid = 0;
  int _shaky = 0;
  int _forgotten = 0;
  int? _finishedAtMs;

  /// Bumped for every built question, so [promptReady] can tell a fresh
  /// question from a rebuild of the one already on screen.
  int _questionSerial = 0;
  int _timedSerial = -1;

  SessionPhase _phase = SessionPhase.loading;
  Exercise? _current;
  AnswerFeedback? _feedback;
  bool _disposed = false;

  /// Assembles a session: the queue, the candidates, the distractor pool and
  /// the exercise engine.
  ///
  /// The pool is built HERE and not in the app's service graph. It is three
  /// queries over 2920 lemmas — tens of milliseconds and well under a megabyte
  /// — which a user who opened the app to catch one word on a bus should not
  /// pay for. Building it lazily is also what keeps `app.dart` free of the
  /// exercise stack entirely, so that file lands once.
  ///
  /// [only] pins the mode selector's choice; [seed] pins the option shuffles,
  /// and is the whole of what a test needs to replay a session.
  static Future<ReviewSessionController> start({
    required ReviewSessionDeps deps,
    ExerciseType? only,
    bool practice = false,
    ConjugationDrillFilter? conjugation,
    int? seed,
  }) async {
    final review = deps.review;
    // THREE queues now, each answering a different question, and this is the only
    // place that chooses between them:
    //
    // * [conjugation] — «what did the user pick to drill», over forms that mostly
    //   have no card yet;
    // * [practice] — «what did today already ask», scheduling nothing;
    // * otherwise — «what is due».
    final unitIds = conjugation != null
        ? await _conjugationUnitIds(deps, conjugation)
        : [
            for (final entry in practice
                ? await review.queue.practiceEntries()
                : await review.queue.build())
              entry.unitId,
          ];
    // Order-preserving — `loadCandidates` returns candidates in the order the
    // ids arrive, which is how the queue's ordering survives into the session.
    final candidates = await review.loadCandidates(unitIds);

    final pool = DistractorPool.fromBundle(
      deps.dictionary,
      userKnownKeys: await deps.vocabulary.capturedLemmaKeys(),
    );

    // Probed only for a listening-ONLY session. The probe can cost up to
    // `TtsService.probeTimeout` on a misconfigured Android engine, and listening
    // is weight 0 in every stage of the default mix — so paying for it on the
    // way into an ordinary session would be seconds of spinner for a type that
    // cannot be drawn anyway.
    final ttsAvailable =
        only == ExerciseType.listening &&
        (await deps.tts?.isAvailable ?? false);

    return ReviewSessionController(
      review: review,
      builder: ExerciseBuilder(
        pool: pool,
        eligibility: ExerciseEligibility(ttsAvailable: ttsAvailable),
      ),
      candidates: candidates,
      only: conjugation != null ? ExerciseType.conjugationDrill : only,
      practice: practice,
      seed: seed,
    );
  }

  /// The units a conjugation session will ask, creating the missing ones.
  ///
  /// THIS is where "units are created lazily" actually happens. The queue hands
  /// over slots, most of which have never been practised and therefore have no
  /// card; each one gets a unit here, and only here, bounded by the session size.
  /// Twenty forms drilled makes twenty units — never the 123 a verb owns.
  ///
  /// A slot whose unit cannot be created is dropped rather than fatal: the
  /// session is worth serving with nineteen cards, and a form whose row went
  /// away between the query and the write is a race, not a bug worth crashing a
  /// screen over.
  static Future<List<String>> _conjugationUnitIds(
    ReviewSessionDeps deps,
    ConjugationDrillFilter filter,
  ) async {
    final capture = deps.capture;
    assert(
      capture != null,
      'a conjugation session needs CaptureRepository to create the units for '
      'forms that have never been practised',
    );
    if (capture == null) return const [];

    final slots = await deps.review.queue.conjugationSlots(filter);
    final ids = <String>[];
    for (final slot in slots) {
      final existing = slot.unitId;
      if (existing != null) {
        ids.add(existing);
        continue;
      }
      // Due now: the user asked for this form, so there is nothing to wait for.
      // The introduction budget is deliberately not consulted — see
      // `ReviewQueue.conjugationSlots`.
      ids.add(
        await capture.ensureUnitForForm(
          slot.formId,
          dueAt: deps.review.scheduler.clock.nowMs(),
        ),
      );
    }
    return ids;
  }

  // --- what the widgets read -------------------------------------------------

  SessionPhase get phase => _phase;

  /// The question on screen, or null in [SessionPhase.finished].
  Exercise? get current => _current;

  /// The candidate behind [current] — the sources for the lapse panel, the
  /// paradigm for the word card, the lemma for «показать карточку».
  ReviewCandidate? get currentCandidate =>
      _index < _items.length ? _items[_index].candidate : null;

  /// The panel under an answered question. Null until the first answer.
  AnswerFeedback? get feedback => _feedback;

  /// The stopwatch. Widgets call [promptReady], [noteKeystroke] and the audio
  /// pair on it through this controller rather than reaching in directly.
  AnswerTimer get timer => _timer;

  /// The session seed. Exposed so a bug report can replay the exact screens.
  String get sessionSeed => _sessionSeed;

  ReviewProgress get progress =>
      ReviewProgress(answered: _answered, remaining: _remaining);

  /// Valid at ANY moment, not only at the end — the summary of an abandoned
  /// session is just the summary so far, because every answer already committed.
  SessionSummary get summary => SessionSummary(
    reviewed: _reviewed,
    practiced: _practiced,
    isPractice: practice,
    solid: _solid,
    shaky: _shaky,
    forgotten: _forgotten,
    toRevisit: List.unmodifiable(_toRevisit.values),
    needsAttention: List.unmodifiable(_needsAttention.values),
    remainingDue: _remaining,
    excludedByMode: _excludedByMode.length,
    elapsed: Duration(
      milliseconds: (_finishedAtMs ?? _clock.nowMs()) - _startedAtMs,
    ),
  );

  /// Unanswered cards left, the current one included while it is unanswered.
  ///
  /// Step returns count from the moment they are registered, not from the
  /// moment they are admitted: they are cards of this session that the user has
  /// not answered yet, and a progress line that dropped to zero and then grew a
  /// second tail would be worse than one that simply says there is more to do.
  int get _remaining {
    final left =
        _items.length +
        _stepReturns.length -
        _index -
        (_phase == SessionPhase.feedback ? 1 : 0);
    return left < 0 ? 0 : left;
  }

  // --- timing ---------------------------------------------------------------

  /// The prompt is now interactive: start measuring.
  ///
  /// Call from `addPostFrameCallback` on the frame that first paints the
  /// question. Only the first call per question is honoured, so a rebuild —
  /// a keystroke, a hint, an orientation change — cannot reset the clock and
  /// make a slow answer look fast.
  void promptReady() {
    if (_phase != SessionPhase.question) return;
    if (_timedSerial == _questionSerial) return;
    _timedSerial = _questionSerial;
    _timer.start();
  }

  /// The user has begun typing. Feeds the keyboard-switch subtraction.
  void noteKeystroke() => _timer.markFirstKeystroke();

  void audioStarted() => _timer.audioStarted();

  void audioFinished() => _timer.audioFinished();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _timer.handleLifecycle(state);

  // --- answering ------------------------------------------------------------

  /// Records one answer. Does NOT advance — [next] does.
  ///
  /// Returns null when the tap was swallowed: the double-tap guard flips the
  /// phase to [SessionPhase.feedback] BEFORE the first `await`, so the second
  /// half of a fat-fingered double tap cannot grade the same card twice while
  /// the first write is still in flight.
  ///
  /// The one exception to "does not advance" is a mis-tap, which is not an
  /// answer at all: it writes nothing, goes back into the queue and the next
  /// question appears immediately. Showing a feedback panel for a fat-finger
  /// would be telling the user they were wrong about a card they never read.
  Future<AnswerFeedback?> submit(AnswerAttempt attempt) async {
    if (_phase != SessionPhase.question) return null;
    final exercise = _current;
    if (exercise == null) return null;

    final item = _items[_index];
    final answeredIndex = _index;
    _phase = SessionPhase.feedback;
    _timer.stop();
    notifyListeners();

    final state = _units.putIfAbsent(item.unitId, _UnitState.new);
    // Whatever this exposure was waiting to be, it is happening now, so the
    // unit is free to earn one more.
    state.exposurePending = false;
    final outcome = resolveOutcome(
      exercise: exercise,
      attempt: attempt,
      matcher: _matcher,
    );

    // The grader is the single authority on what a mis-tap IS, so the cap is
    // applied by asking it rather than by re-reading the clock here. Past the
    // cap the reported duration is lifted to the floor, which grades the answer
    // normally instead of requeueing a card a stuck digitizer will never let go.
    final capped =
        state.misTaps >= maxMisTapRequeues &&
        derive(outcome.toGradeInput()).isMisTap;
    final result = await _review.recordAnswer(
      unitId: item.unitId,
      outcome: capped ? _liftedToFloor(outcome) : outcome,
      // A FORCED retry never schedules. FSRS has already rated this recall, and
      // rating it again four cards later corrupts `elapsed_days` and inflates
      // stability for a word the user just failed, so the retry is logged as
      // evidence instead.
      //
      // A step return does schedule, and must: it is not a retry of an answer
      // but the review the scheduler itself put one or ten minutes out, and
      // leaving it unscheduled would leave the unit due — the session would
      // finish while «Сегодня» still held every card it had just asked.
      //
      // A PRACTICE run schedules nothing at all, and the flag is checked first
      // so no later clause can talk its way past it. This is the whole safety
      // property of practice: FSRS rated today's recall in the day's session,
      // and rating the same word again ten minutes later would corrupt
      // `elapsed_days` and inflate stability for a word nothing new was learned
      // about. See [practice].
      schedules: !practice && (item.stepReturn || !state.scheduled),
    );

    final feedback = _record(result, item, exercise, answeredIndex, state);
    if (_disposed) return feedback;
    notifyListeners();
    return feedback;
  }

  /// Convenience for a tapped option.
  Future<AnswerFeedback?> submitChoice(
    String key, {
    bool hintUsed = false,
    int attemptNumber = 1,
    bool selfEasy = false,
  }) => submit(
    AnswerAttempt(
      answer: ChoiceAnswer(key),
      elapsed: _timer.elapsed,
      attemptNumber: attemptNumber,
      hintUsed: hintUsed,
      selfEasy: selfEasy,
    ),
  );

  /// Convenience for a typed answer. Carries the keyboard-switch measurement
  /// off the timer so no caller has to remember it.
  Future<AnswerFeedback?> submitTyped(
    String text, {
    bool hintUsed = false,
    int attemptNumber = 1,
    bool selfEasy = false,
  }) => submit(
    AnswerAttempt(
      answer: TypedAnswer(
        text,
        timeToFirstKeystrokeMs: _timer.timeToFirstKeystrokeMs,
      ),
      elapsed: _timer.elapsed,
      attemptNumber: attemptNumber,
      hintUsed: hintUsed,
      selfEasy: selfEasy,
    ),
  );

  /// «Показать ответ».
  Future<AnswerFeedback?> reveal({bool hintUsed = false}) => submit(
    AnswerAttempt(
      answer: const RevealedAnswer(),
      elapsed: _timer.elapsed,
      hintUsed: hintUsed,
    ),
  );

  /// Skipped without answering. The same memory verdict as [reveal].
  Future<AnswerFeedback?> giveUp() => submit(
    AnswerAttempt(answer: const SkippedAnswer(), elapsed: _timer.elapsed),
  );

  /// Moves to the next question, or finishes.
  void next() {
    if (_phase != SessionPhase.feedback) return;
    _advance();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_observesLifecycle) WidgetsBinding.instance.removeObserver(this);
    _timer.stop();
    super.dispose();
  }

  // --- internals ------------------------------------------------------------

  /// Applies one write's consequences: the tally, the requeue rules, the panel.
  ///
  /// Always returns the panel the answer earned, but only STORES it when there
  /// is a panel to show. A mis-tap is the exception both ways: the caller gets
  /// a result it can distinguish from a swallowed double tap, and the session
  /// has already moved on to the next question by the time it does.
  AnswerFeedback _record(
    ReviewResult result,
    _SessionItem item,
    Exercise exercise,
    int answeredIndex,
    _UnitState state,
  ) {
    switch (result.write) {
      case ReviewWrite.scheduled:
        state.scheduled = true;
        // What the queue would now read for this unit, and therefore the whole
        // input to the step-return decision below.
        state.memory = result.schedule?.memory;
        _answered++;
        _tally(result, item);

      case ReviewWrite.logged:
        // An in-session re-exposure. Evidence, not a schedule: it does not
        // touch the tally, because the tally reconciles with the scheduled
        // rows and `reps` counts exactly those.
        _answered++;
        // A practice run is ALL logged writes, so without this its summary
        // would report a session in which nothing happened. `_practiced` is a
        // separate counter for exactly that reason — see
        // [SessionSummary.practiced] — and the words that came loose are still
        // collected, because «which ones did I stumble on» is the only thing a
        // practice run has to say.
        if (practice) {
          _practiced++;
          _noteUnsettled(result.grade, item);
        }

      case ReviewWrite.misTap:
        state.misTaps++;

      case ReviewWrite.rejected:
        // Suspended or removed from another screen while the session held it.
        // Nothing was written and there is nothing to say about it.
        break;
    }

    final feedback = AnswerFeedback.of(
      result: result,
      exercise: exercise,
      synonymTarget: item.candidate.targetSurface,
      lapseContext: item.candidate.sources
          .map((source) => source.contextPhrase)
          .nonNulls
          .firstOrNull,
    );

    if (result.write == ReviewWrite.misTap) {
      // Belt and braces: past the cap the answer was lifted to the floor and
      // cannot come back as a mis-tap at all, so this guard should never fire.
      // If a future change makes it fire, a skipped requeue is a lost card and
      // an unguarded one is a session that never ends.
      if (state.misTaps <= maxMisTapRequeues) {
        _requeue(item, answeredIndex);
      }
      _advance();
      return feedback;
    }

    // `wasWritten` rather than `scheduled`, so a practice run — whose every
    // write is `logged` — still ends a failed word on a gentler question the
    // user gets right. That second exposure is the point of drilling, and the
    // one-per-unit cap below is what keeps the run finite either way.
    if (result.wasWritten &&
        result.grade == ReviewGrade.again &&
        !state.requeuedAfterAgain) {
      state.requeuedAfterAgain = true;
      _requeue(item, answeredIndex, after: exercise.type);
    }

    // After the forced retry, never instead of it: the retry is already an
    // exposure, and the unit will still be sitting on its step when that one
    // resolves, so the return is simply earned one answer later.
    if (result.wasWritten) _registerStepReturn(item, state);

    _feedback = feedback;
    return feedback;
  }

  void _tally(ReviewResult result, _SessionItem item) {
    _reviewed++;
    switch (result.grade) {
      case ReviewGrade.good || ReviewGrade.easy:
        _solid++;
      case ReviewGrade.hard:
        _shaky++;
      case ReviewGrade.again:
        _forgotten++;
      case null:
        // Unreachable: a scheduled write always carries a grade.
        break;
    }

    _noteUnsettled(result.grade, item);
  }

  /// Files a word that did not settle, for the summary's list.
  ///
  /// Split out of [_tally] because a practice run needs this half and must not
  /// have the other: the counters above reconcile with the scheduled
  /// `review_logs` rows, and practice writes none — but «which words did I
  /// stumble on» is exactly what a second pass is for.
  void _noteUnsettled(ReviewGrade? grade, _SessionItem item) {
    if (grade != ReviewGrade.hard && grade != ReviewGrade.again) return;
    _toRevisit[item.unitId] = ShakyUnit(
      unitId: item.unitId,
      headword: item.candidate.targetSurface ?? '',
      gloss: item.candidate.promptGloss,
      forgotten: grade == ReviewGrade.again,
    );
  }

  /// Puts a unit back into the session, [requeueGap] cards later.
  ///
  /// [after] is the type the user just failed, and asks for the next rung DOWN
  /// the ladder — cloze to typed, typed to choice, ru→es to es→ru. The point of
  /// the second exposure is to end the card on something the user gets right,
  /// so the retry must be gentler than what beat them. In a pinned-mode session
  /// there is no ladder to walk: the user asked for one type and gets it, eased
  /// only in its input.
  void _requeue(_SessionItem item, int answeredIndex, {ExerciseType? after}) {
    final easier = after == null || only != null
        ? null
        : ExerciseSelector.easier(after);
    _units[item.unitId]?.exposurePending = true;
    _items.insert(
      math.min(answeredIndex + requeueGap, _items.length),
      _SessionItem(item.candidate, forcedType: easier, eased: after != null),
    );
  }

  /// Books a unit back into this session when its own step lands inside it.
  ///
  /// The test is the queue's test, taken from the same scheduler: on the
  /// minute-scale ladder and due within [PalabraScheduler.learnAhead]. A
  /// `review`-state unit is due by DAY and belongs to another morning, so it is
  /// never brought back — which is also why answering a mature card correctly
  /// ends it here, exactly as it does today.
  ///
  /// Asked of the state the last SCHEDULED answer wrote rather than of the
  /// queue, because `next()` is synchronous: re-running `queue.build()` between
  /// two cards would put a round trip inside the one transition in this app
  /// where a dropped frame is unmissable, and would have to be re-run after
  /// every answer to be worth anything.
  void _registerStepReturn(_SessionItem item, _UnitState state) {
    if (state.exposurePending) return;
    if (state.stepReturns >= maxStepReturns) return;

    final memory = state.memory;
    if (memory == null || !memory.isOnStepLadder) return;
    if (!_review.scheduler.isDue(memory)) return;

    state.stepReturns++;
    state.exposurePending = true;
    // No forced type and no easing: this is a fresh review, not a consolation
    // rung, so the selector draws for it exactly as it did the first time.
    _stepReturns.add(_SessionItem(item.candidate, stepReturn: true));
  }

  /// Moves every booked step return into the working queue, soonest-due first.
  ///
  /// Returns whether anything moved, so [_buildCurrent] can use it as the
  /// second half of its loop condition.
  bool _admitStepReturns() {
    if (_stepReturns.isEmpty) return false;
    // The queue's own tier-1 rule — units on the ladder oldest-due first — over
    // the handful of units this session put back on it.
    _stepReturns.sort((a, b) => _dueMs(a).compareTo(_dueMs(b)));
    _items.addAll(_stepReturns);
    _stepReturns.clear();
    return true;
  }

  int _dueMs(_SessionItem item) =>
      _units[item.unitId]?.memory?.dueAt?.millisecondsSinceEpoch ?? 0;

  void _advance() {
    _index++;
    _buildCurrent();
  }

  /// Builds questions from [_index] forward until one sticks, or the session is
  /// genuinely over — the queue exhausted AND nothing due again inside it.
  void _buildCurrent() {
    while (_index < _items.length || _admitStepReturns()) {
      final item = _items[_index];
      var outcome = _build(item, item.forcedType ?? only);

      // A requeue must never be dropped for failing to match the type it was
      // requeued AS. The easier rung is a preference; the second exposure is
      // not, and losing it would leave the user's last memory of the word being
      // the one they got wrong.
      if (item.forcedType != null &&
          outcome is SkippedUnit &&
          outcome.reason == SkipReason.modeMismatch) {
        outcome = _build(item, only);
      }

      switch (outcome) {
        case BuiltExercise(:final exercise):
          _current = exercise;
          _feedback = null;
          _phase = SessionPhase.question;
          _questionSerial++;
          _recentTypes.insert(0, exercise.type);
          if (_recentTypes.length > ExerciseSelector.recentWindow) {
            _recentTypes.removeLast();
          }
          // Started here as well as from `promptReady`, so a screen that forgets
          // the post-frame callback measures slightly too much rather than zero
          // — which would make every answer a mis-tap and grade nothing at all.
          _timer.start();
          return;

        case SkippedUnit(:final unitId, :final reason, :final defect):
          switch (reason) {
            case SkipReason.defect:
              _needsAttention[unitId] = DefectiveUnit(
                unitId: unitId,
                defect: defect ?? UnitDefect.missingTarget,
                headword: item.candidate.targetSurface,
                gloss: item.candidate.promptGloss,
              );
            case SkipReason.modeMismatch:
              _excludedByMode.add(unitId);
          }
          _index++;
      }
    }

    _current = null;
    _phase = SessionPhase.finished;
    _finishedAtMs ??= _clock.nowMs();
  }

  BuildOutcome _build(_SessionItem item, ExerciseType? forcedType) =>
      _builder.build(
        candidate: item.candidate,
        sessionSeed: _sessionSeed,
        questionIndex: _index,
        forcedType: forcedType,
        recentTypes: _recentTypes,
        eased: item.eased,
      );

  /// The same answer, reported as having taken exactly the mis-tap floor.
  ///
  /// Used once per unit per session at most, on the third sub-350ms event —
  /// see [maxMisTapRequeues]. The keystroke allowance is dropped with it: it
  /// describes typing, and nothing under a third of a second involved any.
  static AnswerOutcome _liftedToFloor(AnswerOutcome outcome) => AnswerOutcome(
    exerciseType: outcome.exerciseType,
    durationMs: misTapFloorMs,
    match: outcome.match,
    typed: outcome.typed,
    answerLength: outcome.answerLength,
    revealed: outcome.revealed,
    gaveUp: outcome.gaveUp,
    hintUsed: outcome.hintUsed,
    attemptCount: outcome.attemptCount,
    userSaidEasy: outcome.userSaidEasy,
    chosenKey: outcome.chosenKey,
    typedText: outcome.typedText,
  );
}
