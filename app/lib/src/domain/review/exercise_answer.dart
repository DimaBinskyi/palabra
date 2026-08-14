/// What the user DID with an exercise, and what they are told afterwards.
///
/// The seam this file exists for is [resolveOutcome]: an [Exercise] plus an
/// [AnswerAttempt] becomes exactly one `AnswerOutcome`, which becomes exactly
/// one `GradeInput`. Without a single crossing, every caller would decide for
/// itself whether a tapped option was correct and how long the answer took —
/// and the grade, which is DERIVED rather than self-rated, would quietly mean
/// something different on each screen.
///
/// No Russian copy lives here either. [FeedbackNote] names WHICH line to show;
/// the words are in `l10n/app_ru.arb` (`reviewAccentMissing`,
/// `reviewSynonymHint`).
library;

import 'package:flutter/foundation.dart' show immutable;

import '../srs/answer_match.dart';
import '../srs/grade_derivation.dart';
import 'exercise.dart';
import 'review_candidate.dart';

/// The four things a user can do with a question.
sealed class Answer {
  const Answer();
}

/// Tapped one of the options. [key] is an [McOption.key], never an index.
class ChoiceAnswer extends Answer {
  const ChoiceAnswer(this.key);

  final String key;

  @override
  String toString() => 'ChoiceAnswer($key)';
}

/// Typed something and submitted it.
class TypedAnswer extends Answer {
  const TypedAnswer(this.text, {this.timeToFirstKeystrokeMs});

  final String text;

  /// Milliseconds before the first character appeared.
  ///
  /// A Russian speaker's phone sits in the Cyrillic layout, so every typed
  /// Spanish answer opens with a layout switch that has nothing to do with
  /// recall. The grader subtracts it, capped; the raw duration is still stored.
  final int? timeToFirstKeystrokeMs;

  @override
  String toString() => 'TypedAnswer("$text")';
}

/// Pressed «показать ответ».
class RevealedAnswer extends Answer {
  const RevealedAnswer();
}

/// Skipped without answering. Same memory verdict as [RevealedAnswer], kept
/// apart because the feedback panel says different things about them.
class SkippedAnswer extends Answer {
  const SkippedAnswer();
}

/// One exposure of one exercise, as observed by the session.
///
/// [elapsed] carries the timer contract: it starts on the post-frame callback
/// after the prompt is interactive (NOT on route push, which includes the
/// transition animation), stops at the graded action, pauses on
/// `AppLifecycleState.paused/inactive`, and excludes any audio playback. A
/// timer that starts early makes every card look slow, and the user is then
/// punished with shorter intervals for the app's own frame budget.
@immutable
class AnswerAttempt {
  const AnswerAttempt({
    required this.answer,
    required this.elapsed,
    this.attemptNumber = 1,
    this.hintUsed = false,
    this.selfEasy = false,
  }) : assert(attemptNumber >= 1, 'an answer is at least one attempt');

  final Answer answer;

  final Duration elapsed;

  /// Attempts within this single exposure. 1 = got it first time.
  final int attemptNumber;

  /// A hint was shown. Caps the grade at Hard — which is why the length hint
  /// lives behind this button and not in the width of the cloze blank.
  final bool hintUsed;

  /// The user took the «легко» affordance, offered only after a clean, fast,
  /// first-try correct answer.
  final bool selfEasy;

  @override
  String toString() =>
      'AnswerAttempt($answer, ${elapsed.inMilliseconds}ms, '
      'attempt $attemptNumber${hintUsed ? ', hint' : ''})';
}

/// Which post-answer line to show. The words are in the ARB.
enum FeedbackNoteKind {
  /// «почти — не хватает ударения» (`reviewAccentMissing`).
  accentMissing,

  /// A one-edit slip, forgiven. Shown with the correct spelling.
  typoForgiven,

  /// «Тоже верно — но здесь мы учим …» (`reviewSynonymHint`), followed by
  /// [FeedbackNote.target] in italic serif.
  synonymAccepted,
}

/// The «почти» line under a tolerated miss.
@immutable
class FeedbackNote {
  const FeedbackNote(this.kind, {this.target});

  final FeedbackNoteKind kind;

  /// The word the card is actually teaching — `pintor` in «тоже верно, но
  /// здесь мы учим _pintor_». Null when the line needs no word.
  final String? target;

  /// The note a derived grade calls for, or null when there is nothing to say.
  ///
  /// Keyed on [GradeReason] rather than on [AnswerMatch] so that the line the
  /// user reads and the grade their schedule receives can never disagree: both
  /// come from the same verdict.
  static FeedbackNote? forReason(GradeReason reason, {String? target}) =>
      switch (reason) {
        GradeReason.accent => const FeedbackNote(
          FeedbackNoteKind.accentMissing,
        ),
        GradeReason.typo => FeedbackNote(
          FeedbackNoteKind.typoForgiven,
          target: target,
        ),
        GradeReason.synonym => FeedbackNote(
          FeedbackNoteKind.synonymAccepted,
          target: target,
        ),
        GradeReason.clean ||
        GradeReason.slow ||
        GradeReason.hint ||
        GradeReason.retry ||
        GradeReason.wrong ||
        GradeReason.misTap => null,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FeedbackNote && other.kind == kind && other.target == target;

  @override
  int get hashCode => Object.hash(kind, target);

  @override
  String toString() => 'FeedbackNote(${kind.name}${target ?? ''})';
}

/// Everything the panel under an answered question shows.
@immutable
class AnswerFeedback {
  const AnswerFeedback({
    required this.result,
    required this.correctAnswerDisplay,
    this.note,
    this.sourceContext,
  });

  /// What `ReviewRepository.recordAnswer` actually wrote.
  final ReviewResult result;

  /// The right answer, exactly as the exercise renders it.
  final String correctAnswerDisplay;

  /// The «почти» / «тоже верно» line, or null.
  final FeedbackNote? note;

  /// Where and when the user met this word.
  ///
  /// Non-empty ONLY on a lapse. This is the product's emotional return and the
  /// leech re-anchoring in one: the answer to «I keep forgetting this» is «here
  /// is where you met it», not a counter. Showing it after every correct answer
  /// would spend it until it means nothing.
  final String? sourceContext;

  /// Builds the panel for a result that has just been written.
  ///
  /// [synonymTarget] is the word the card is teaching, needed only for the
  /// synonym line. [lapseContext] is offered by the caller for every answer and
  /// used only when the FSRS transition was a genuine lapse — a card failed
  /// while still on the step ladder was never learned, so there is nothing to
  /// return to.
  factory AnswerFeedback.of({
    required ReviewResult result,
    required Exercise exercise,
    String? synonymTarget,
    String? lapseContext,
  }) {
    final reason = result.reason;
    final isLapse = result.schedule?.isLapse ?? false;
    return AnswerFeedback(
      result: result,
      correctAnswerDisplay: exercise.answerDisplay,
      note: reason == null
          ? null
          : FeedbackNote.forReason(
              reason,
              target: switch (reason) {
                GradeReason.synonym => synonymTarget ?? exercise.answerDisplay,
                GradeReason.typo => exercise.answerDisplay,
                _ => null,
              },
            ),
      sourceContext: isLapse && (lapseContext?.isNotEmpty ?? false)
          ? lapseContext
          : null,
    );
  }

  @override
  String toString() =>
      'AnswerFeedback($result, "$correctAnswerDisplay"'
      '${note == null ? '' : ', $note'})';
}

/// Turns one attempt at one exercise into the grader's view of it.
///
/// The ONLY place that decides whether an answer was right. A tapped option is
/// compared against [Exercise.correctKey]; a typed one goes through
/// [AcceptedAnswers.judge], which is where the accent, typo and synonym tiers
/// live; a reveal and a skip are the same memory event and differ only in what
/// the panel says.
///
/// [matcher] is injected so this stays pure. Wire it to
/// `DistractorPool.matcher` in a real session: without the bundle behind it the
/// typo guard cannot tell `haber` from a slip of the thumb, and the synonym
/// tier cannot fire at all.
AnswerOutcome resolveOutcome({
  required Exercise exercise,
  required AnswerAttempt attempt,
  AnswerMatcher matcher = const AnswerMatcher(),
}) {
  final durationMs = attempt.elapsed.inMilliseconds;

  switch (attempt.answer) {
    case ChoiceAnswer(:final key):
      return AnswerOutcome.choice(
        exerciseType: exercise.type,
        isCorrect: exercise.isCorrectKey(key),
        durationMs: durationMs,
        chosenKey: key,
        hintUsed: attempt.hintUsed,
        attemptCount: attempt.attemptNumber,
        userSaidEasy: attempt.selfEasy,
      );

    case TypedAnswer(:final text, :final timeToFirstKeystrokeMs):
      final accepted = exercise.accepted;
      if (accepted == null) {
        // A typed answer to a choice exercise. Unreachable through the UI, and
        // graded as a miss rather than thrown: nothing about a review session
        // is worth crashing for.
        return AnswerOutcome.notRecalled(
          exerciseType: exercise.type,
          durationMs: durationMs,
          revealed: false,
        );
      }
      return AnswerOutcome.typedAnswer(
        exerciseType: exercise.type,
        match: accepted.judge(text, matcher: matcher),
        typedText: text,
        expectedLength: accepted.expectedLength,
        durationMs: durationMs,
        timeToFirstKeystrokeMs: timeToFirstKeystrokeMs,
        hintUsed: attempt.hintUsed,
        attemptCount: attempt.attemptNumber,
        userSaidEasy: attempt.selfEasy,
      );

    case RevealedAnswer():
      return AnswerOutcome.notRecalled(
        exerciseType: exercise.type,
        durationMs: durationMs,
      );

    case SkippedAnswer():
      return AnswerOutcome.notRecalled(
        exerciseType: exercise.type,
        durationMs: durationMs,
        revealed: false,
      );
  }
}
