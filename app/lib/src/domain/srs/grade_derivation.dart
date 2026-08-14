/// Turns what the user did into an FSRS grade.
///
/// Palabra never asks «как вам это далось?». The grade is DERIVED from
/// correctness, tolerance tier, retries, hints and speed (decision 2026-07-10),
/// because a self-rating is a second task layered on the first: it slows the
/// session, it drifts as the user's mood does, and it is the one input FSRS
/// cannot sanity-check.
///
/// The rules below are evaluated STRICTLY IN ORDER and the first that fires
/// wins. That order is the contract — `grade_derivation_test.dart` pins it,
/// along with every threshold, so that changing 6s to 7s fails a test rather
/// than silently reshaping everyone's schedule.
library;

import 'package:flutter/foundation.dart' show immutable;

import '../../data/db/tables.dart';
import 'answer_match.dart';

/// Why [derive] returned the grade it did.
///
/// Carried so the feedback line can be specific («почти — не хватает
/// ударения») and so the thresholds stay retunable against real history: the
/// reason is what makes a row in `review_logs` interpretable years later.
enum GradeReason {
  /// Correct, first try, no hint, inside the time budget.
  clean,

  /// Correct but over the type's time budget.
  slow,

  hint,

  /// Correct, but not on the first attempt within this exposure.
  retry,

  accent,
  typo,
  synonym,

  /// Wrong, revealed or given up.
  wrong,

  /// Answered too fast for a human to have read the prompt. Not training data.
  misTap;

  /// The stable string form, for logs and for anything that must not shift when
  /// this enum is reordered.
  String get code => switch (this) {
    GradeReason.clean => 'clean',
    GradeReason.slow => 'slow',
    GradeReason.hint => 'hint',
    GradeReason.retry => 'retry',
    GradeReason.accent => 'accent',
    GradeReason.typo => 'typo',
    GradeReason.synonym => 'synonym',
    GradeReason.wrong => 'wrong',
    GradeReason.misTap => 'mis-tap',
  };
}

/// Everything [derive] needs about one answer.
///
/// A value type rather than a pile of parameters so the table-driven tests read
/// as a specification. The review session owns the richer `AnswerOutcome`
/// (`domain/review/review_candidate.dart`); it builds one of these from it, and
/// the split keeps this file free of any dependency on the session.
///
/// TIMER SEMANTICS ARE PART OF THE CONTRACT and belong to whoever fills
/// [durationMs] in: start on the post-frame callback after the prompt is
/// actually interactive (NOT on route push, which includes the transition
/// animation), stop at the graded action, pause on
/// `AppLifecycleState.paused/inactive`, and exclude any audio playback. A timer
/// that starts early makes every card look slow, and the user is then punished
/// with shorter intervals for the app's own frame budget.
@immutable
class GradeInput {
  const GradeInput({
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
  }) : assert(attemptCount >= 1, 'an answer is at least one attempt');

  final ExerciseType exerciseType;

  /// How close the answer came. For a multiple-choice tap this is [
  /// AnswerMatch.exact] or [AnswerMatch.wrong] — there is no partial credit in
  /// picking an option.
  final AnswerMatch match;

  /// Whether the answer was TYPED rather than tapped.
  ///
  /// A property of the delivery, not of the type: cloze and conjugation drills
  /// start as a choice and become typed at higher stages, and it is the typing
  /// that earns both the per-character time allowance and the keyboard-switch
  /// subtraction.
  final bool typed;

  /// Characters in the EXPECTED answer. Drives the per-character allowance.
  final int answerLength;

  /// Milliseconds the user spent before the first character appeared.
  ///
  /// A Russian speaker's phone sits in the Cyrillic layout, so a typed Spanish
  /// answer begins with a layout switch that has nothing to do with recall.
  /// Subtracted from the graded duration (capped at
  /// [maxKeystrokeAllowanceMs]); [durationMs] is still stored unadjusted.
  final int? timeToFirstKeystrokeMs;

  /// The user pressed «показать ответ».
  final bool revealed;

  /// The user skipped without answering.
  final bool gaveUp;

  /// A hint was shown. Caps the grade at Hard — a hint the user needed is a
  /// recall failure, and the cloze length hint in particular is a free tell.
  final bool hintUsed;

  /// Attempts within this single exposure. 1 = got it first time.
  final int attemptCount;

  /// The user took the explicit «легко» affordance, which is only offered after
  /// a clean, fast, correct answer.
  final bool userSaidEasy;

  /// Wall time on the graded action, as measured. Never pre-adjusted.
  final int durationMs;
}

/// The grade, and the evidence for it.
@immutable
class DerivedGrade {
  const DerivedGrade({
    required this.grade,
    required this.reason,
    required this.isCorrect,
    required this.gradedDurationMs,
    required this.persistedDurationMs,
    required this.slowThresholdMs,
  });

  /// Null ⇒ MIS-TAP: write nothing at all and requeue. Not "grade it Again".
  final ReviewGrade? grade;

  final GradeReason reason;

  /// The raw signal, kept in `review_logs` next to the derived [grade] so the
  /// thresholds can be retuned later without having lost the evidence.
  final bool isCorrect;

  /// The duration the slow test actually used: [GradeInput.durationMs] minus
  /// the keyboard-switch allowance.
  final int gradedDurationMs;

  /// What goes in the `duration_ms` column — raw, capped at
  /// [maxPersistedDurationMs].
  final int persistedDurationMs;

  /// The budget [gradedDurationMs] was compared against. Exposed so a debug
  /// panel can show why a card was called slow.
  final int slowThresholdMs;

  /// True when nothing may be written and the unit must be requeued.
  bool get isMisTap => grade == null;

  @override
  String toString() =>
      'DerivedGrade(${grade?.name ?? 'mis-tap'}, ${reason.code}, '
      '${gradedDurationMs}ms of ${slowThresholdMs}ms)';
}

/// Below this, nobody read anything. See rule 0 in [derive].
const int misTapFloorMs = 350;

/// The most a typed answer may claim for switching keyboard layouts.
const int maxKeystrokeAllowanceMs = 8000;

/// The `duration_ms` column's ceiling.
///
/// A card the user walked away from is not two hours of recall effort, and an
/// unbounded value would poison any later analysis of the timing thresholds.
const int maxPersistedDurationMs = 120000;

/// How long each exercise type may take before the answer counts as slow.
///
/// The numbers differ because the tasks differ: picking one of four Russian
/// glosses is reading, producing a Spanish word from a Russian one is recall,
/// and typing it is recall plus motor work. They are pinned by test — a
/// threshold nobody can change accidentally is the only kind worth having.
abstract final class SlowThresholds {
  static const Map<ExerciseType, int> base = {
    ExerciseType.mcProduction: 5000,
    ExerciseType.mcRecognition: 6000,
    // Listening ships opt-in and off by default; audio playback is excluded
    // from the timer, so this budgets comprehension of a spoken form, which
    // sits between reading a gloss and producing a word.
    ExerciseType.listening: 8000,
    ExerciseType.conjugationDrill: 9000,
    ExerciseType.typedProduction: 10000,
    ExerciseType.cloze: 12000,
  };

  /// Characters a typed answer gets for free before the allowance starts.
  static const int freeChars = 6;

  /// Added per character beyond [freeChars].
  static const int perExtraCharMs = 300;

  /// The allowance never more than doubles the base budget: past that the
  /// length of the word stops being the reason the answer was slow.
  static const int maxAllowanceFactor = 2;

  /// The budget for one answer.
  static int forAnswer({
    required ExerciseType exerciseType,
    required bool typed,
    required int answerLength,
  }) {
    final budget = base[exerciseType] ?? base[ExerciseType.typedProduction]!;
    if (!typed) return budget;

    final extra = (answerLength - freeChars).clamp(0, 1 << 20) * perExtraCharMs;
    final capped = budget * maxAllowanceFactor;
    final withAllowance = budget + extra;
    return withAllowance > capped ? capped : withAllowance;
  }
}

/// Derives the FSRS grade for one answer.
///
/// Rule order, first match wins:
///
/// 0. under [misTapFloorMs] ⇒ mis-tap, grade null, WRITE NOTHING;
/// 1. wrong / revealed / gave up ⇒ Again;
/// 2. accent-only, typo or synonym ⇒ Hard;
/// 3. more than one attempt ⇒ Hard;
/// 4. hint used ⇒ Hard;
/// 5. over the time budget ⇒ Hard;
/// 6. user said «легко» ⇒ Easy;
/// 7. otherwise Good.
DerivedGrade derive(GradeInput answer) {
  final persisted = answer.durationMs > maxPersistedDurationMs
      ? maxPersistedDurationMs
      : answer.durationMs;

  // Only typed answers get the keyboard-switch subtraction, and only up to the
  // cap: past eight seconds the user was not switching layouts, they were
  // thinking, and thinking is exactly what is being measured.
  final allowance = answer.typed
      ? (answer.timeToFirstKeystrokeMs ?? 0).clamp(0, maxKeystrokeAllowanceMs)
      : 0;
  final graded = answer.durationMs - allowance < 0
      ? 0
      : answer.durationMs - allowance;

  final threshold = SlowThresholds.forAnswer(
    exerciseType: answer.exerciseType,
    typed: answer.typed,
    answerLength: answer.answerLength,
  );

  DerivedGrade result(ReviewGrade? grade, GradeReason reason, bool correct) =>
      DerivedGrade(
        grade: grade,
        reason: reason,
        isCorrect: correct,
        gradedDurationMs: graded,
        persistedDurationMs: persisted,
        slowThresholdMs: threshold,
      );

  // 0. Nobody reads four Russian glosses in a third of a second. Letting a
  // fat-finger count as a fast correct would push a word weeks into the future
  // — and a mis-tap is not evidence about memory, so it is not written down.
  // Measured on the RAW duration: the keyboard allowance describes typing, and
  // a sub-350ms event never involved any.
  if (answer.durationMs < misTapFloorMs) {
    return result(null, GradeReason.misTap, false);
  }

  // 1. A revealed answer and a wrong one are the same event: the word was not
  // recalled.
  if (answer.match == AnswerMatch.wrong || answer.revealed || answer.gaveUp) {
    return result(ReviewGrade.again, GradeReason.wrong, false);
  }

  // 2. Tolerated misses are Hard, never Again — including `accentOnly` in a
  // conjugation drill. Hardening that one case would contradict the locked
  // "typo/accent tolerance counts as Hard" rule; if accent precision in drills
  // ever matters, the fix is to stop offering accent tolerance there, not to
  // punish the same miss differently depending on the screen it happened on.
  final tolerated = switch (answer.match) {
    AnswerMatch.accentOnly => GradeReason.accent,
    AnswerMatch.typo => GradeReason.typo,
    AnswerMatch.synonym => GradeReason.synonym,
    AnswerMatch.exact || AnswerMatch.wrong => null,
  };
  if (tolerated != null) return result(ReviewGrade.hard, tolerated, true);

  // 3. Getting there on the second try is recall with a running start.
  if (answer.attemptCount > 1) {
    return result(ReviewGrade.hard, GradeReason.retry, true);
  }

  // 4. A hint the user needed is a recall failure with help.
  if (answer.hintUsed) return result(ReviewGrade.hard, GradeReason.hint, true);

  // 5. Slow but right is the textbook definition of Hard in FSRS.
  if (graded > threshold) {
    return result(ReviewGrade.hard, GradeReason.slow, true);
  }

  // 6. Easy is only reachable here — after a clean, fast, first-try correct —
  // which is why the affordance is offered only in that state.
  if (answer.userSaidEasy) {
    return result(ReviewGrade.easy, GradeReason.clean, true);
  }

  return result(ReviewGrade.good, GradeReason.clean, true);
}
