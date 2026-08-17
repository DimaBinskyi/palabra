/// The three types the review session, the queue and the exercise engine all
/// speak.
///
/// They live here — outside `data/` and outside `domain/srs/` — for one
/// structural reason: `ReviewRepository` (the write path and the batched read)
/// and the exercise engine are built by different tasks in the same wave, and
/// both need these names. Put them in either file and one becomes a dependency
/// of the other for nothing but a data class.
///
/// Nothing in here schedules, grades or queries. [AnswerOutcome] is a record of
/// what the user did; [ReviewResult] is a record of what was written;
/// [ReviewCandidate] is everything one unit needs to be asked about.
library;

import 'package:flutter/foundation.dart' show immutable;

import '../../data/db/app_database.dart';
import '../../data/db/tables.dart';
import '../srs/answer_match.dart';
import '../srs/fsrs_memory.dart';
import '../srs/grade_derivation.dart';
import '../srs/palabra_scheduler.dart';

/// One unit, with every reference row an exercise could need, already loaded.
///
/// Built in bulk by `ReviewRepository.loadCandidates` — six queries for the
/// whole queue rather than six per card. That matters because the alternative
/// is a round trip inside the answer→next-card transition, which is the one
/// place in this app where a frame drop is unmissable.
///
/// Exactly one of [sense], [phrase] and [form] is non-null, matching
/// [LearningUnit.kind]; the [LearningUnits] CHECK constraints guarantee it at
/// the database level.
@immutable
class ReviewCandidate {
  const ReviewCandidate({
    required this.unit,
    this.lemma,
    this.sense,
    this.phrase,
    this.form,
    this.siblingForms = const [],
    this.examples = const [],
    this.sources = const [],
    this.lastExerciseType,
    this.lemmaHasOtherSenseUnit = false,
  });

  final LearningUnit unit;

  /// The headword. Null only for a phrase with no head lemma.
  final Lemma? lemma;

  /// Set when `kind == sense`.
  final Sense? sense;

  /// Set when `kind == phrase`.
  final Phrase? phrase;

  /// Set when `kind == conjugationForm`.
  final ConjugationForm? form;

  /// Every form of the same verb — the WHOLE paradigm, 123 rows across 25
  /// tenses for a regular verb, not the six presente forms this used to hold.
  ///
  /// A conjugation drill needs them as distractors and the word card needs them
  /// as a grid; loading them per card would be a query inside the transition.
  ///
  /// Consumers must filter. `ExerciseBuilder._siblingFormOptions` narrows to the
  /// asked mood and tense, because `hablado` is not a wrong answer to «tú,
  /// presente» — it is the answer to a different question. `ClozeBuilder` wants
  /// the opposite and takes the lot: a sentence may contain any inflected form
  /// of the verb.
  final List<ConjugationForm> siblingForms;

  /// Example sentences for [sense], best first. Empty for most units — 494 of
  /// the bundle's 5272 senses carry one — which is why cloze is ineligible far
  /// more often than it is eligible.
  final List<ExampleSentence> examples;

  /// Where and when the user met this word. Newest first.
  ///
  /// Two jobs: `contextPhrase` is the FIRST source a cloze looks at (their own
  /// sentence beats a Wiktionary one), and on a lapse the feedback panel shows
  /// where the word was met, which is what makes a forgotten word feel like a
  /// memory rather than a failure.
  final List<Source> sources;

  /// What this unit was last asked as, so the selector can avoid repeating it.
  /// Null when it has never been reviewed.
  final ExerciseType? lastExerciseType;

  /// True when another live unit on the same lemma points at a DIFFERENT sense.
  ///
  /// Kills `mcRecognition` for this unit: es→ru with two senses of one word in
  /// the deck is genuinely ambiguous — the user is shown `hacer` and cannot
  /// know which of «делать» and «создавать» is being asked for, and the bundle
  /// has no `definition` to discriminate with. ru→es stays unambiguous, so
  /// `mcProduction` survives.
  final bool lemmaHasOtherSenseUnit;

  String get unitId => unit.id;

  UnitKind get kind => unit.kind;

  /// The unit's FSRS state, for the queue's retrievability ordering.
  FsrsMemory get memory => FsrsMemory.fromRow(unit);

  /// The lemma this unit hangs off, or null for a headless phrase.
  ///
  /// This — not the sense or the form — is the sibling key. After the promotion
  /// cascade a verb has seven units on one lemma, and the sense unit is the one
  /// that gives the conjugations away, so spacing by form id would leave the
  /// giveaway adjacent to all six.
  String? get lemmaId => lemma?.id;

  /// Ordering key for fresh units: most frequent in the A1–A2 textbooks first.
  int? get frequencyRank => lemma?.frequencyRank;

  /// The Russian side of the card — what a ru→es prompt shows and what the
  /// synonym tier is keyed on.
  ///
  /// Null for a conjugation form: its content is a grammatical slot («tú,
  /// presente»), not a meaning, which is why those units are only ever asked as
  /// a drill or a cloze.
  String? get promptGloss => switch (kind) {
    UnitKind.sense => sense?.gloss,
    UnitKind.phrase => phrase?.translation,
    UnitKind.conjugationForm => null,
  };

  /// The Spanish string the user must produce — `hago`, never `hacer`, when the
  /// unit is a conjugation form.
  String? get targetSurface => switch (kind) {
    UnitKind.sense => lemma?.word,
    UnitKind.phrase => phrase?.phrase,
    UnitKind.conjugationForm => form?.form,
  };

  @override
  String toString() =>
      'ReviewCandidate(${unit.id}, ${kind.name}, "$targetSurface")';
}

/// Everything the review session observed about ONE answer.
///
/// The richer sibling of [GradeInput]: the same signals, plus what the user
/// actually did ([chosenKey] / [typedText]), which the grader has no use for
/// but the feedback panel and any later retuning of the thresholds do.
/// [toGradeInput] is the whole of the relationship between them, and it is
/// one-way — `grade_derivation.dart` never learns this type exists.
///
/// TIMER SEMANTICS BELONG TO WHOEVER FILLS THIS IN, and they are part of the
/// contract: start on the post-frame callback after the prompt is interactive
/// (not on route push, which includes the transition animation), stop at the
/// graded action, pause on `AppLifecycleState.paused/inactive`, and exclude any
/// audio playback.
@immutable
class AnswerOutcome {
  const AnswerOutcome({
    required this.exerciseType,
    required this.durationMs,
    this.match = AnswerMatch.exact,
    this.typed = false,
    this.answerLength = 0,
    this.timeToFirstKeystrokeMs,
    this.revealed = false,
    this.gaveUp = false,
    this.hintUsed = false,
    this.attemptCount = 1,
    this.userSaidEasy = false,
    this.chosenKey,
    this.typedText,
  }) : assert(attemptCount >= 1, 'an answer is at least one attempt');

  /// A tapped multiple-choice option. There is no partial credit in picking.
  factory AnswerOutcome.choice({
    required ExerciseType exerciseType,
    required bool isCorrect,
    required int durationMs,
    String? chosenKey,
    bool hintUsed = false,
    int attemptCount = 1,
    bool userSaidEasy = false,
  }) => AnswerOutcome(
    exerciseType: exerciseType,
    durationMs: durationMs,
    match: isCorrect ? AnswerMatch.exact : AnswerMatch.wrong,
    chosenKey: chosenKey,
    hintUsed: hintUsed,
    attemptCount: attemptCount,
    userSaidEasy: userSaidEasy,
  );

  /// A typed answer, already judged by `AnswerMatcher`.
  ///
  /// [answerLength] is the EXPECTED answer's length, not the typed one: the
  /// per-character time allowance pays for the word the user had to produce,
  /// and keying it on what they typed would hand a slow guesser a bigger budget
  /// the longer they flailed.
  factory AnswerOutcome.typedAnswer({
    required ExerciseType exerciseType,
    required AnswerMatch match,
    required String typedText,
    required int expectedLength,
    required int durationMs,
    int? timeToFirstKeystrokeMs,
    bool hintUsed = false,
    int attemptCount = 1,
    bool userSaidEasy = false,
  }) => AnswerOutcome(
    exerciseType: exerciseType,
    durationMs: durationMs,
    match: match,
    typed: true,
    answerLength: expectedLength,
    timeToFirstKeystrokeMs: timeToFirstKeystrokeMs,
    typedText: typedText,
    hintUsed: hintUsed,
    attemptCount: attemptCount,
    userSaidEasy: userSaidEasy,
  );

  /// «Показать ответ» or a skip. Both mean the word was not recalled.
  factory AnswerOutcome.notRecalled({
    required ExerciseType exerciseType,
    required int durationMs,
    bool revealed = true,
  }) => AnswerOutcome(
    exerciseType: exerciseType,
    durationMs: durationMs,
    match: AnswerMatch.wrong,
    revealed: revealed,
    gaveUp: !revealed,
  );

  final ExerciseType exerciseType;

  /// Wall time on the graded action, as measured. Never pre-adjusted — the
  /// keyboard-switch subtraction happens in `derive`, and `review_logs` stores
  /// this value raw (capped) so the thresholds stay retunable.
  final int durationMs;

  final AnswerMatch match;

  /// Whether the answer was TYPED rather than tapped. A property of the
  /// delivery: cloze and conjugation drills start as a choice and become typed
  /// at higher stages.
  final bool typed;

  /// Characters in the EXPECTED answer.
  final int answerLength;

  /// Milliseconds before the first character appeared.
  ///
  /// A Russian speaker's phone sits in the Cyrillic layout, so every typed
  /// Spanish answer opens with a layout switch that has nothing to do with
  /// recall. Subtracted from the graded duration, capped at
  /// [maxKeystrokeAllowanceMs].
  final int? timeToFirstKeystrokeMs;

  final bool revealed;
  final bool gaveUp;

  /// A hint was shown. Caps the grade at Hard.
  final bool hintUsed;

  /// Attempts within this single exposure. 1 = first time.
  final int attemptCount;

  /// The «легко» affordance, offered only after a clean, fast, correct answer.
  final bool userSaidEasy;

  /// Which option was tapped, as `McOption.key` — a bundle sense or lemma id.
  ///
  /// Logged rather than the option's index so a wrong choice stays meaningful
  /// after the shuffle that produced it is gone.
  final String? chosenKey;

  /// What the user typed, verbatim.
  final String? typedText;

  /// True when the answer counts as correct. Mirrors `derive`'s rule 1: a
  /// tolerated miss is still a correct recall, just an expensive one.
  bool get isCorrect => !revealed && !gaveUp && match != AnswerMatch.wrong;

  /// The grader's view of this answer.
  GradeInput toGradeInput() => GradeInput(
    exerciseType: exerciseType,
    durationMs: durationMs,
    match: match,
    typed: typed,
    answerLength: answerLength,
    timeToFirstKeystrokeMs: timeToFirstKeystrokeMs,
    revealed: revealed,
    gaveUp: gaveUp,
    hintUsed: hintUsed,
    attemptCount: attemptCount,
    userSaidEasy: userSaidEasy,
  );

  @override
  String toString() =>
      'AnswerOutcome(${exerciseType.name}, ${match.name}, ${durationMs}ms'
      '${typed ? ', typed' : ''}${hintUsed ? ', hint' : ''})';
}

/// What `ReviewRepository.recordAnswer` actually did with the answer.
///
/// Four outcomes, not a bool, because three of them write different amounts and
/// the session behaves differently for each. Collapsing them would leave the
/// caller guessing whether to requeue.
enum ReviewWrite {
  /// FSRS ran; the unit UPDATE and the ReviewLog INSERT both landed.
  scheduled,

  /// A same-session re-exposure: one ReviewLog with `newStability: null`, no
  /// FSRS call, no change to the unit. It is evidence, not a schedule.
  logged,

  /// Under 350ms. NOTHING was written — a mis-tap is not training data — and
  /// the unit must be requeued.
  misTap,

  /// The unit was suspended or soft-deleted between the queue being built and
  /// the answer arriving. Writing would have resurrected it.
  rejected,
}

/// The result of one answer, ready for the feedback panel and the session log.
@immutable
class ReviewResult {
  const ReviewResult({
    required this.unitId,
    required this.write,
    this.derived,
    this.schedule,
    this.becameLeech = false,
  });

  /// The unit was suspended or deleted under the session's feet.
  const ReviewResult.rejected(String unitId)
    : this(unitId: unitId, write: ReviewWrite.rejected);

  final String unitId;

  final ReviewWrite write;

  /// The grade and the evidence for it. Null only when [write] is
  /// [ReviewWrite.rejected] — the guard runs before the grader.
  final DerivedGrade? derived;

  /// The FSRS transition. Null unless [write] is [ReviewWrite.scheduled].
  final ScheduleOutcome? schedule;

  /// This answer pushed the unit over `AppSettings.leechThreshold` for the
  /// first time since the last acknowledgement.
  ///
  /// The unit is NEVER auto-suspended: the product's thesis is that these are
  /// words from the user's life, so the answer to «I keep forgetting this» is
  /// «here is where you met it», not «removed».
  final bool becameLeech;

  ReviewGrade? get grade => derived?.grade;

  GradeReason? get reason => derived?.reason;

  /// When the unit next surfaces, for «через 12 дней».
  DateTime? get dueAt => schedule?.dueAt;

  /// Whether anything at all reached the database.
  bool get wasWritten =>
      write == ReviewWrite.scheduled || write == ReviewWrite.logged;

  /// Whether the session should show this unit again before the session ends.
  ///
  /// A mis-tap requeues because it was never really answered; an `Again`
  /// requeues once, with an easier exercise, and that second exposure is
  /// recorded with [ReviewWrite.logged] rather than scheduled.
  bool get shouldRequeue =>
      write == ReviewWrite.misTap || grade == ReviewGrade.again;

  @override
  String toString() =>
      'ReviewResult($unitId, ${write.name}, ${grade?.name ?? '-'}'
      '${becameLeech ? ', leech' : ''})';
}
