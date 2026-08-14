import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/domain/srs/answer_match.dart';
import 'package:palabra/src/domain/srs/grade_derivation.dart';

/// Pins the derived-grade rules and every threshold behind them.
///
/// These numbers decide when the user next sees a word, and they are invisible:
/// nothing on screen says «6 секунд». Changing 6s to 7s must therefore fail a
/// test rather than quietly reshape a year of someone's schedule — which is why
/// the table below repeats the constants instead of importing them.
void main() {
  group('rule 0 — mis-tap', () {
    test('under 350ms nothing is written and nothing is graded', () {
      // No human reads four Russian glosses in a third of a second. Counting a
      // fat-finger as a fast correct would push the word weeks out, and a
      // mis-tap is not evidence about memory, so there is no log to keep.
      final result = derive(
        const GradeInput(
          exerciseType: ExerciseType.mcRecognition,
          durationMs: 340,
        ),
      );

      expect(result.grade, isNull);
      expect(result.isMisTap, isTrue);
      expect(result.reason, GradeReason.misTap);
      expect(result.reason.code, 'mis-tap');
      expect(result.isCorrect, isFalse);
    });

    test('350ms exactly is a real answer', () {
      expect(
        derive(
          const GradeInput(
            exerciseType: ExerciseType.mcRecognition,
            durationMs: 350,
          ),
        ).grade,
        ReviewGrade.good,
      );
    });

    test('a fast WRONG tap is also a mis-tap, because rule 0 comes first', () {
      final result = derive(
        const GradeInput(
          exerciseType: ExerciseType.mcRecognition,
          durationMs: 120,
          match: AnswerMatch.wrong,
        ),
      );

      expect(result.isMisTap, isTrue);
      expect(result.grade, isNull);
    });

    test('measured on the raw duration, not the keystroke-adjusted one', () {
      // A sub-350ms event never involved any typing, so the keyboard allowance
      // cannot manufacture a mis-tap out of a real answer.
      final result = derive(
        const GradeInput(
          exerciseType: ExerciseType.typedProduction,
          durationMs: 3200,
          typed: true,
          answerLength: 4,
          timeToFirstKeystrokeMs: 3000,
        ),
      );

      expect(result.isMisTap, isFalse);
      expect(result.gradedDurationMs, 200);
      expect(result.grade, ReviewGrade.good);
    });
  });

  group('rule order', () {
    // Each row states the LEAST forgiving rule that should fire, so the table
    // reads as the order itself.
    final cases =
        <
          ({
            String name,
            GradeInput input,
            ReviewGrade? grade,
            GradeReason reason,
          })
        >[
          (
            name: 'wrong beats everything below it',
            input: const GradeInput(
              exerciseType: ExerciseType.mcRecognition,
              durationMs: 1000,
              match: AnswerMatch.wrong,
              userSaidEasy: true,
            ),
            grade: ReviewGrade.again,
            reason: GradeReason.wrong,
          ),
          (
            name: 'a revealed answer is Again even when fast and correct',
            input: const GradeInput(
              exerciseType: ExerciseType.typedProduction,
              durationMs: 900,
              revealed: true,
            ),
            grade: ReviewGrade.again,
            reason: GradeReason.wrong,
          ),
          (
            name: 'giving up is Again',
            input: const GradeInput(
              exerciseType: ExerciseType.cloze,
              durationMs: 4000,
              gaveUp: true,
            ),
            grade: ReviewGrade.again,
            reason: GradeReason.wrong,
          ),
          (
            name: 'an accent miss is Hard, not Again',
            input: const GradeInput(
              exerciseType: ExerciseType.typedProduction,
              durationMs: 2000,
              typed: true,
              answerLength: 5,
              match: AnswerMatch.accentOnly,
            ),
            grade: ReviewGrade.hard,
            reason: GradeReason.accent,
          ),
          (
            name: 'a typo is Hard',
            input: const GradeInput(
              exerciseType: ExerciseType.typedProduction,
              durationMs: 2000,
              typed: true,
              answerLength: 9,
              match: AnswerMatch.typo,
            ),
            grade: ReviewGrade.hard,
            reason: GradeReason.typo,
          ),
          (
            name: 'a synonym is Hard',
            input: const GradeInput(
              exerciseType: ExerciseType.typedProduction,
              durationMs: 2000,
              typed: true,
              answerLength: 6,
              match: AnswerMatch.synonym,
            ),
            grade: ReviewGrade.hard,
            reason: GradeReason.synonym,
          ),
          (
            name: 'a second attempt is Hard even when fast and exact',
            input: const GradeInput(
              exerciseType: ExerciseType.mcProduction,
              durationMs: 800,
              attemptCount: 2,
            ),
            grade: ReviewGrade.hard,
            reason: GradeReason.retry,
          ),
          (
            name: 'a hint caps the grade at Hard however fast the answer',
            input: const GradeInput(
              exerciseType: ExerciseType.mcProduction,
              durationMs: 700,
              hintUsed: true,
            ),
            grade: ReviewGrade.hard,
            reason: GradeReason.hint,
          ),
          (
            name: 'slow but right is Hard',
            input: const GradeInput(
              exerciseType: ExerciseType.mcProduction,
              durationMs: 5001,
            ),
            grade: ReviewGrade.hard,
            reason: GradeReason.slow,
          ),
          (
            name: 'a hinted answer stays Hard even when the user says easy',
            input: const GradeInput(
              exerciseType: ExerciseType.mcProduction,
              durationMs: 700,
              hintUsed: true,
              userSaidEasy: true,
            ),
            grade: ReviewGrade.hard,
            reason: GradeReason.hint,
          ),
          (
            name: 'easy is reachable only after a clean fast first-try correct',
            input: const GradeInput(
              exerciseType: ExerciseType.mcProduction,
              durationMs: 700,
              userSaidEasy: true,
            ),
            grade: ReviewGrade.easy,
            reason: GradeReason.clean,
          ),
          (
            name: 'otherwise Good',
            input: const GradeInput(
              exerciseType: ExerciseType.mcProduction,
              durationMs: 700,
            ),
            grade: ReviewGrade.good,
            reason: GradeReason.clean,
          ),
        ];

    for (final c in cases) {
      test(c.name, () {
        final result = derive(c.input);
        expect(result.grade, c.grade, reason: '$result');
        expect(result.reason, c.reason, reason: '$result');
      });
    }

    test('accentOnly in a conjugation drill is Hard, like everywhere else', () {
      // Deliberate: the plan floated `accentOnly => Again` for drills, and that
      // contradicts the locked "typo/accent tolerance counts as Hard" rule.
      // Grading the same miss differently depending on the screen it happened
      // on is not a tolerance policy, it is two of them.
      final result = derive(
        const GradeInput(
          exerciseType: ExerciseType.conjugationDrill,
          durationMs: 2000,
          typed: true,
          answerLength: 6,
          match: AnswerMatch.accentOnly,
        ),
      );

      expect(result.grade, ReviewGrade.hard);
      expect(result.reason, GradeReason.accent);
      expect(result.isCorrect, isTrue);
    });
  });

  group('slow thresholds', () {
    // The whole table, pinned. Tapping one of four glosses is reading;
    // producing a word is recall; typing it is recall plus motor work.
    const expected = {
      ExerciseType.mcProduction: 5000,
      ExerciseType.mcRecognition: 6000,
      ExerciseType.listening: 8000,
      ExerciseType.conjugationDrill: 9000,
      ExerciseType.typedProduction: 10000,
      ExerciseType.cloze: 12000,
    };

    test('every exercise type has its budget, and it is this one', () {
      for (final entry in expected.entries) {
        expect(
          SlowThresholds.forAnswer(
            exerciseType: entry.key,
            typed: false,
            answerLength: 0,
          ),
          entry.value,
          reason: entry.key.name,
        );
      }
      // Nothing may be added to the enum without a budget being chosen for it.
      expect(expected.keys, containsAll(ExerciseType.values));
    });

    test('each budget is exclusive: at it Good, one millisecond over Hard', () {
      for (final entry in expected.entries) {
        GradeInput at(int ms) =>
            GradeInput(exerciseType: entry.key, durationMs: ms);

        expect(derive(at(entry.value)).grade, ReviewGrade.good);
        expect(derive(at(entry.value + 1)).grade, ReviewGrade.hard);
        expect(derive(at(entry.value + 1)).reason, GradeReason.slow);
      }
    });

    test('4.9s on mcProduction is Good and 5.1s is Hard', () {
      const type = ExerciseType.mcProduction;
      expect(
        derive(const GradeInput(exerciseType: type, durationMs: 4900)).grade,
        ReviewGrade.good,
      );
      expect(
        derive(const GradeInput(exerciseType: type, durationMs: 5100)).grade,
        ReviewGrade.hard,
      );
    });

    test('typed answers get 300ms per character past six', () {
      // `desayunar` is 9 characters, so the budget is 10000 + 3*300 = 10900 and
      // 11s is over it by 100ms — but 10.8s is not.
      const nineChars = GradeInput(
        exerciseType: ExerciseType.typedProduction,
        durationMs: 10800,
        typed: true,
        answerLength: 9,
      );

      expect(
        SlowThresholds.forAnswer(
          exerciseType: ExerciseType.typedProduction,
          typed: true,
          answerLength: 9,
        ),
        10900,
      );
      expect(derive(nineChars).grade, ReviewGrade.good);
      expect(derive(nineChars).slowThresholdMs, 10900);
      expect(
        derive(
          const GradeInput(
            exerciseType: ExerciseType.typedProduction,
            durationMs: 11000,
            typed: true,
            answerLength: 9,
          ),
        ).grade,
        ReviewGrade.hard,
      );
    });

    test('the allowance never more than doubles the budget', () {
      // Past that, the length of the word has stopped being the reason the
      // answer was slow.
      expect(
        SlowThresholds.forAnswer(
          exerciseType: ExerciseType.typedProduction,
          typed: true,
          answerLength: 60,
        ),
        20000,
      );
      expect(
        SlowThresholds.forAnswer(
          exerciseType: ExerciseType.cloze,
          typed: true,
          answerLength: 200,
        ),
        24000,
      );
    });

    test('a tapped answer gets no per-character allowance', () {
      // Picking one of four options takes the same time whatever the word is.
      expect(
        SlowThresholds.forAnswer(
          exerciseType: ExerciseType.cloze,
          typed: false,
          answerLength: 40,
        ),
        12000,
      );
    });
  });

  group('time to first keystroke', () {
    // A Russian speaker's phone sits in the Cyrillic layout, so every typed
    // Spanish answer opens with a layout switch that has nothing to do with
    // recall. Without this, typed exercises would read as chronically slow and
    // FSRS would shorten intervals for a keyboard.
    test('is subtracted from the graded duration for typed answers', () {
      final result = derive(
        const GradeInput(
          exerciseType: ExerciseType.typedProduction,
          durationMs: 13000,
          typed: true,
          answerLength: 9,
          timeToFirstKeystrokeMs: 3000,
        ),
      );

      expect(result.gradedDurationMs, 10000);
      expect(result.grade, ReviewGrade.good);
    });

    test('is capped at eight seconds', () {
      // Past eight seconds the user was not switching layouts, they were
      // thinking — and thinking is exactly what is being measured.
      final result = derive(
        const GradeInput(
          exerciseType: ExerciseType.typedProduction,
          durationMs: 20000,
          typed: true,
          answerLength: 9,
          timeToFirstKeystrokeMs: 12000,
        ),
      );

      expect(result.gradedDurationMs, 12000);
      expect(result.grade, ReviewGrade.hard);
      expect(result.reason, GradeReason.slow);
    });

    test('never applies to a tapped answer', () {
      final result = derive(
        const GradeInput(
          exerciseType: ExerciseType.mcRecognition,
          durationMs: 6500,
          timeToFirstKeystrokeMs: 4000,
        ),
      );

      expect(result.gradedDurationMs, 6500);
      expect(result.grade, ReviewGrade.hard);
    });

    test('leaves the persisted duration unadjusted', () {
      // `duration_ms` keeps the raw measurement: the subtraction is a grading
      // policy, and a policy baked into stored data cannot be retuned later.
      final result = derive(
        const GradeInput(
          exerciseType: ExerciseType.typedProduction,
          durationMs: 13000,
          typed: true,
          answerLength: 9,
          timeToFirstKeystrokeMs: 3000,
        ),
      );

      expect(result.persistedDurationMs, 13000);
    });
  });

  group('persisted duration', () {
    test('is capped at two minutes', () {
      // A card the user walked away from is not two hours of recall effort, and
      // an unbounded value would poison any later retuning of these thresholds.
      final result = derive(
        const GradeInput(exerciseType: ExerciseType.cloze, durationMs: 7200000),
      );

      expect(result.persistedDurationMs, maxPersistedDurationMs);
      expect(result.persistedDurationMs, 120000);
      expect(result.grade, ReviewGrade.hard, reason: 'still slow, still right');
    });

    test('is untouched below the cap', () {
      expect(
        derive(
          const GradeInput(
            exerciseType: ExerciseType.cloze,
            durationMs: 119999,
          ),
        ).persistedDurationMs,
        119999,
      );
    });
  });

  group('isCorrect', () {
    test('tracks what the user did, not what FSRS was told', () {
      // The raw signal is kept next to the derived grade so the thresholds can
      // be retuned against real history. A hinted, slow, accent-missing answer
      // is graded Hard and is still a correct answer.
      GradeInput input({
        AnswerMatch match = AnswerMatch.exact,
        bool revealed = false,
        bool gaveUp = false,
        bool hintUsed = false,
      }) => GradeInput(
        exerciseType: ExerciseType.typedProduction,
        durationMs: 30000,
        typed: true,
        answerLength: 8,
        match: match,
        revealed: revealed,
        gaveUp: gaveUp,
        hintUsed: hintUsed,
      );

      expect(derive(input()).isCorrect, isTrue);
      expect(derive(input(hintUsed: true)).isCorrect, isTrue);
      expect(derive(input(match: AnswerMatch.accentOnly)).isCorrect, isTrue);
      expect(derive(input(match: AnswerMatch.synonym)).isCorrect, isTrue);
      expect(derive(input(match: AnswerMatch.wrong)).isCorrect, isFalse);
      expect(derive(input(revealed: true)).isCorrect, isFalse);
      expect(derive(input(gaveUp: true)).isCorrect, isFalse);
    });
  });

  group('reason codes', () {
    test('are stable strings, independent of the enum order', () {
      // They end up in logs and in the feedback line; reordering the enum must
      // not silently rewrite either.
      expect(GradeReason.values.map((r) => r.code), [
        'clean',
        'slow',
        'hint',
        'retry',
        'accent',
        'typo',
        'synonym',
        'wrong',
        'mis-tap',
      ]);
    });
  });
}
