import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/domain/review/review_candidate.dart';
import 'package:palabra/src/domain/srs/answer_match.dart';
import 'package:palabra/src/domain/srs/grade_derivation.dart';

/// The seam between the review session and the grader.
///
/// `AnswerOutcome` and `GradeInput` carry the same signals for different
/// readers, and the ONE place they meet is [AnswerOutcome.toGradeInput]. A
/// field silently dropped there does not fail to compile — it produces a grade
/// derived from a default, forever, for every answer of that shape. The
/// keyboard-switch allowance is the one this file exists for: lose it and every
/// typed answer from a Cyrillic layout reads as slow.
void main() {
  group('AnswerOutcome -> GradeInput', () {
    test('carries every signal the grader reads', () {
      const outcome = AnswerOutcome(
        exerciseType: ExerciseType.cloze,
        durationMs: 7400,
        match: AnswerMatch.typo,
        typed: true,
        answerLength: 9,
        timeToFirstKeystrokeMs: 2200,
        revealed: true,
        gaveUp: true,
        hintUsed: true,
        attemptCount: 3,
        userSaidEasy: true,
        chosenKey: 'sense-7',
        typedText: 'desayuner',
      );

      final input = outcome.toGradeInput();
      expect(input.exerciseType, ExerciseType.cloze);
      expect(input.durationMs, 7400);
      expect(input.match, AnswerMatch.typo);
      expect(input.typed, isTrue);
      expect(input.answerLength, 9);
      expect(input.timeToFirstKeystrokeMs, 2200);
      expect(input.revealed, isTrue);
      expect(input.gaveUp, isTrue);
      expect(input.hintUsed, isTrue);
      expect(input.attemptCount, 3);
      expect(input.userSaidEasy, isTrue);
    });

    test('the keyboard-switch allowance survives the crossing', () {
      // 12s wall time on a 9-character typed answer (budget 10.9s) with 2.5s
      // spent finding the Latin layout. Graded on 9.5s, so: Good.
      final withSwitch = derive(
        AnswerOutcome.typedAnswer(
          exerciseType: ExerciseType.typedProduction,
          match: AnswerMatch.exact,
          typedText: 'desayunar',
          expectedLength: 9,
          durationMs: 12000,
          timeToFirstKeystrokeMs: 2500,
        ).toGradeInput(),
      );
      expect(withSwitch.grade, ReviewGrade.good);
      expect(withSwitch.gradedDurationMs, 9500);
      // Stored raw, so the thresholds stay retunable against real history.
      expect(withSwitch.persistedDurationMs, 12000);

      final withoutSwitch = derive(
        AnswerOutcome.typedAnswer(
          exerciseType: ExerciseType.typedProduction,
          match: AnswerMatch.exact,
          typedText: 'desayunar',
          expectedLength: 9,
          durationMs: 12000,
        ).toGradeInput(),
      );
      expect(withoutSwitch.grade, ReviewGrade.hard);
      expect(withoutSwitch.reason, GradeReason.slow);
    });

    test('the three constructors describe the three things a user can do', () {
      final tapped = AnswerOutcome.choice(
        exerciseType: ExerciseType.mcRecognition,
        isCorrect: false,
        durationMs: 3000,
        chosenKey: 'sense-3',
      );
      expect(tapped.match, AnswerMatch.wrong);
      expect(tapped.typed, isFalse);
      expect(tapped.isCorrect, isFalse);
      expect(derive(tapped.toGradeInput()).grade, ReviewGrade.again);

      final typed = AnswerOutcome.typedAnswer(
        exerciseType: ExerciseType.typedProduction,
        match: AnswerMatch.accentOnly,
        typedText: 'cafe',
        expectedLength: 4,
        durationMs: 3000,
      );
      // A tolerated miss is still a correct recall, just an expensive one.
      expect(typed.isCorrect, isTrue);
      expect(derive(typed.toGradeInput()).grade, ReviewGrade.hard);

      final revealed = AnswerOutcome.notRecalled(
        exerciseType: ExerciseType.cloze,
        durationMs: 5000,
      );
      expect(revealed.revealed, isTrue);
      expect(revealed.gaveUp, isFalse);
      expect(revealed.isCorrect, isFalse);

      final skipped = AnswerOutcome.notRecalled(
        exerciseType: ExerciseType.cloze,
        durationMs: 5000,
        revealed: false,
      );
      expect(skipped.gaveUp, isTrue);
    });
  });

  group('ReviewResult', () {
    test('a mis-tap wrote nothing and must come back', () {
      const result = ReviewResult(
        unitId: 'u1',
        write: ReviewWrite.misTap,
        derived: DerivedGrade(
          grade: null,
          reason: GradeReason.misTap,
          isCorrect: false,
          gradedDurationMs: 200,
          persistedDurationMs: 200,
          slowThresholdMs: 6000,
        ),
      );
      expect(result.wasWritten, isFalse);
      expect(result.shouldRequeue, isTrue);
      expect(result.grade, isNull);
      expect(result.dueAt, isNull);
    });

    test('an Again requeues; a Good does not', () {
      DerivedGrade graded(ReviewGrade grade) => DerivedGrade(
        grade: grade,
        reason: GradeReason.clean,
        isCorrect: grade != ReviewGrade.again,
        gradedDurationMs: 2000,
        persistedDurationMs: 2000,
        slowThresholdMs: 6000,
      );

      expect(
        ReviewResult(
          unitId: 'u1',
          write: ReviewWrite.scheduled,
          derived: graded(ReviewGrade.again),
        ).shouldRequeue,
        isTrue,
      );
      expect(
        ReviewResult(
          unitId: 'u1',
          write: ReviewWrite.scheduled,
          derived: graded(ReviewGrade.good),
        ).shouldRequeue,
        isFalse,
      );
    });

    test('a re-exposure is evidence, not a schedule', () {
      const result = ReviewResult(
        unitId: 'u1',
        write: ReviewWrite.logged,
        derived: DerivedGrade(
          grade: ReviewGrade.good,
          reason: GradeReason.clean,
          isCorrect: true,
          gradedDurationMs: 2000,
          persistedDurationMs: 2000,
          slowThresholdMs: 6000,
        ),
      );
      expect(result.wasWritten, isTrue);
      // No FSRS call means no schedule to report.
      expect(result.schedule, isNull);
      expect(result.dueAt, isNull);
    });

    test('a unit suspended mid-session is rejected before the grader runs', () {
      const result = ReviewResult.rejected('u1');
      expect(result.write, ReviewWrite.rejected);
      expect(result.derived, isNull);
      expect(result.reason, isNull);
      expect(result.wasWritten, isFalse);
      expect(result.shouldRequeue, isFalse);
    });
  });
}
