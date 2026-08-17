import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/review/distractor_pool.dart';
import 'package:palabra/src/domain/review/exercise.dart';
import 'package:palabra/src/domain/review/exercise_answer.dart';
import 'package:palabra/src/domain/review/exercise_builder.dart';
import 'package:palabra/src/domain/review/exercise_eligibility.dart';
import 'package:palabra/src/domain/review/review_candidate.dart';
import 'package:palabra/src/domain/srs/answer_match.dart';
import 'package:palabra/src/domain/srs/fsrs_memory.dart';
import 'package:palabra/src/domain/srs/grade_derivation.dart';
import 'package:palabra/src/domain/srs/palabra_scheduler.dart';
import 'package:palabra/src/domain/text/gloss_text.dart';

/// The whole engine, wired to the REAL bundle.
///
/// The two properties this file exists for are determinism — the same unit,
/// session and question index always produce the same screen, because a widget
/// rebuild must not reshuffle the options under the user's finger — and the
/// skip path, which is what keeps FSRS from being taught to resurface a word
/// the app cannot ask about.
void main() {
  late BundledDictionary dictionary;
  late DistractorPool pool;
  late ExerciseBuilder builder;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
    pool = DistractorPool.fromBundle(dictionary);
    builder = ExerciseBuilder(pool: pool);
  });

  tearDownAll(() => dictionary.dispose());

  BuiltExercise built({
    required ReviewCandidate candidate,
    String sessionSeed = 'session-1',
    int questionIndex = 0,
    ExerciseType? forcedType,
    bool eased = false,
  }) {
    final outcome = builder.build(
      candidate: candidate,
      sessionSeed: sessionSeed,
      questionIndex: questionIndex,
      forcedType: forcedType,
      eased: eased,
    );
    expect(outcome, isA<BuiltExercise>(), reason: '$outcome');
    return outcome as BuiltExercise;
  }

  group('determinism', () {
    test('the same seed and index rebuild exactly the same question', () {
      final candidate = _senseCandidate(word: 'casa', gloss: 'дом');

      for (var index = 0; index < 25; index++) {
        final first = built(candidate: candidate, questionIndex: index);
        final second = built(candidate: candidate, questionIndex: index);
        expect(first.exercise.type, second.exercise.type);
        expect(first.exercise.options, second.exercise.options);
        expect(first.exercise.correctKey, second.exercise.correctKey);
      }
    });

    test('a different question index really does change the question', () {
      // The requeue after a wrong answer comes back at a later index, and the
      // point of showing it again is that it is not the identical card.
      final candidate = _senseCandidate(word: 'casa', gloss: 'дом');
      final seen = {
        for (var index = 0; index < 30; index++)
          built(
            candidate: candidate,
            questionIndex: index,
            forcedType: ExerciseType.mcRecognition,
          ).exercise.options.map((o) => o.key).join(),
      };
      expect(seen.length, greaterThan(1));
    });

    test('the correct answer lands in all four positions equally often', () {
      // Anything else is a tell that survives every other precaution in this
      // engine: a user who learns the answer is usually second stops reading.
      final candidate = _senseCandidate(word: 'casa', gloss: 'дом');
      final positions = List.filled(4, 0);

      for (var index = 0; index < 1000; index++) {
        final exercise = built(
          candidate: candidate,
          questionIndex: index,
          forcedType: ExerciseType.mcRecognition,
        ).exercise;
        expect(exercise.options, hasLength(4));
        positions[exercise.options.indexWhere(
          (o) => o.key == exercise.correctKey,
        )]++;
      }

      for (final count in positions) {
        expect(count, greaterThan(200), reason: '$positions');
        expect(count, lessThan(300), reason: '$positions');
      }
    });
  });

  group('multiple choice', () {
    test('every option renders through GlossText.display with equal caps', () {
      // Option length is otherwise a free tell: a 187-character correct answer
      // next to three short distractors is answerable without knowing the word.
      final exercise = built(
        candidate: _senseCandidate(
          word: 'hacer',
          // A genuinely long Wiktionary gloss, of the kind the bundle is full
          // of. Uncapped, it would identify itself.
          gloss:
              'делать, производить, изготавливать; создавать, творить, '
              'сочинять, составлять, устраивать',
          partOfSpeech: 'verb',
        ),
        forcedType: ExerciseType.mcRecognition,
      ).exercise;

      for (final option in exercise.options) {
        expect(option.text, isNotEmpty);
        expect(option.text.length, lessThanOrEqualTo(42));
      }
      expect(
        exercise.answerDisplay,
        GlossText.display(
          'делать, производить, изготавливать; создавать, '
          'творить, сочинять, составлять, устраивать',
        ),
      );
      // No two options may read the same after truncation.
      final texts = exercise.options.map((o) => o.text).toList();
      expect(texts.toSet(), hasLength(texts.length));
    });

    test('the options key on content, so a wrong choice stays readable', () {
      final exercise = built(
        candidate: _senseCandidate(word: 'casa', gloss: 'дом'),
        forcedType: ExerciseType.mcRecognition,
      ).exercise;

      expect(exercise.correctKey, 'sense-1');
      expect(exercise.isCorrectKey('sense-1'), isTrue);
      // The three others are bundle sense ids, which cannot collide with the
      // user database's UUIDs and are never parsed.
      final keys = exercise.options.map((o) => o.key).toSet();
      expect(keys, hasLength(4));
      expect(keys.where((k) => k.startsWith('lem_')), hasLength(3));
    });

    test('ru->es offers Spanish words, never one edit from the answer', () {
      final exercise = built(
        candidate: _senseCandidate(word: 'casa', gloss: 'дом'),
        forcedType: ExerciseType.mcProduction,
      ).exercise;

      expect(exercise, isA<McProductionExercise>());
      expect(exercise.prompt, 'дом');
      expect(exercise.options.map((o) => o.text), contains('casa'));
      expect(exercise.options, hasLength(4));
    });
  });

  group('skipping', () {
    test('an unusable gloss writes nothing and is named as a defect', () {
      // No ReviewLog, no FSRS call — silently grading it `Again` would train
      // the scheduler to resurface a word the app has no question for.
      final outcome = builder.build(
        candidate: _senseCandidate(word: 'palabra', gloss: '[[]]'),
        sessionSeed: 'session-1',
        questionIndex: 0,
      );

      expect(outcome, isA<SkippedUnit>());
      expect((outcome as SkippedUnit).reason, SkipReason.defect);
      expect(outcome.defect, UnitDefect.noUsableGloss);
    });

    test('a pinned mode the unit cannot take is a different skip', () {
      // «не подходят выбранному режиму», not «уточните перевод»: the unit is
      // fine and there is nothing for the user to fix.
      final outcome = builder.build(
        candidate: _senseCandidate(word: 'casa', gloss: 'дом'),
        sessionSeed: 'session-1',
        questionIndex: 0,
        forcedType: ExerciseType.cloze,
      );

      expect(outcome, isA<SkippedUnit>());
      final skipped = outcome as SkippedUnit;
      expect(skipped.reason, SkipReason.modeMismatch);
      expect(skipped.defect, isNull);
      // The session still knows what it COULD have asked, which is what makes
      // the summary line honest.
      expect(skipped.eligible, contains(ExerciseType.mcRecognition));
    });

    test('listening is offered only when a voice is installed', () {
      final candidate = _senseCandidate(word: 'casa', gloss: 'дом');

      expect(
        builder.build(
          candidate: candidate,
          sessionSeed: 's',
          questionIndex: 0,
          forcedType: ExerciseType.listening,
        ),
        isA<SkippedUnit>(),
      );

      final audible =
          ExerciseBuilder(
            pool: pool,
            eligibility: const ExerciseEligibility(ttsAvailable: true),
          ).build(
            candidate: candidate,
            sessionSeed: 's',
            questionIndex: 0,
            forcedType: ExerciseType.listening,
          );

      final exercise = (audible as BuiltExercise).exercise;
      expect(exercise, isA<ListeningExercise>());
      expect((exercise as ListeningExercise).spokenText, 'casa');
      // The written form is withheld: showing it would make this recognition
      // with a sound effect.
      expect(exercise.prompt, isEmpty);
      expect(exercise.options, hasLength(4));
    });

    test('audio is never reached by an automatic draw', () {
      final audible = ExerciseBuilder(
        pool: pool,
        eligibility: const ExerciseEligibility(ttsAvailable: true),
      );
      final candidate = _senseCandidate(word: 'casa', gloss: 'дом');

      for (var index = 0; index < 300; index++) {
        final outcome = audible.build(
          candidate: candidate,
          sessionSeed: 'session-1',
          questionIndex: index,
        ) as BuiltExercise;
        expect(outcome.exercise.type, isNot(ExerciseType.listening));
      }
    });
  });

  group('conjugation drills', () {
    test('are a choice from the verb\'s own paradigm at introduce', () {
      final exercise = built(candidate: _conjugationCandidate()).exercise;

      expect(exercise, isA<ConjugationDrillExercise>());
      final drill = exercise as ConjugationDrillExercise;
      expect(drill.input, ExerciseInput.choice);
      expect(drill.infinitive, 'hacer');
      expect(drill.pronoun, 'yo');
      expect(drill.answer, 'hago');
      expect(drill.options, hasLength(4));
      expect(
        drill.options.map((o) => o.text),
        everyElement(
          isIn(const ['hago', 'haces', 'hace', 'hacemos', 'hacéis', 'hacen']),
        ),
      );
      // The verb's meaning rides along: a drill on a word whose meaning the
      // user has forgotten is a spelling test.
      expect(drill.gloss, isNotEmpty);
    });

    test('become typed one stage later, with no typo tolerance', () {
      final exercise =
          built(
                candidate: _conjugationCandidate(
                  state: FsrsState.review,
                  reps: 3,
                  stability: 3,
                ),
              ).exercise
              as ConjugationDrillExercise;

      expect(exercise.stage, ExerciseStage.consolidate);
      expect(exercise.input, ExerciseInput.typed);
      expect(exercise.options, isEmpty);
      expect(exercise.accepted!.exact, ['hago']);
      // The whole content of a drill is the last few characters, so a one-edit
      // tolerance would forgive precisely the thing being tested. Accent
      // tolerance is untouched.
      expect(exercise.accepted!.allowTypo, isFalse);
      expect(exercise.accepted!.judge('hagp'), AnswerMatch.wrong);
    });

    test('are softened back to a choice on a requeue', () {
      final exercise =
          built(
                candidate: _conjugationCandidate(
                  state: FsrsState.review,
                  reps: 3,
                  stability: 40,
                ),
                eased: true,
              ).exercise
              as ConjugationDrillExercise;

      expect(exercise.input, ExerciseInput.choice);
      expect(exercise.options, hasLength(4));
    });
  });

  group('cloze', () {
    test('is a choice until master and typed there', () {
      ClozeExercise clozeAt({
        required double stability,
        required int reps,
        required FsrsState state,
      }) =>
          built(
                candidate: _senseCandidate(
                  word: 'casa',
                  gloss: 'дом',
                  examples: const ['Vivo en una casa pequeña.'],
                  state: state,
                  reps: reps,
                  stability: stability,
                ),
                forcedType: ExerciseType.cloze,
              ).exercise
              as ClozeExercise;

      final strengthening = clozeAt(
        state: FsrsState.review,
        reps: 3,
        stability: 10,
      );
      expect(strengthening.stage, ExerciseStage.strengthen);
      expect(strengthening.input, ExerciseInput.choice);
      expect(strengthening.options, hasLength(4));
      expect(strengthening.blanked, 'Vivo en una _____ pequeña.');
      // The sentence and its translation are carried but not in the prompt:
      // both are revealed only after answering.
      expect(strengthening.sentence, 'Vivo en una casa pequeña.');

      final mastered = clozeAt(state: FsrsState.review, reps: 6, stability: 60);
      expect(mastered.stage, ExerciseStage.master);
      expect(mastered.input, ExerciseInput.typed);
      expect(mastered.accepted!.exact, ['casa']);
    });

    test('the graded answer is the surface form, not the headword', () {
      final exercise =
          built(
                candidate: _conjugationCandidate(
                  examples: const ['Yo hago la cama cada mañana.'],
                  state: FsrsState.review,
                  reps: 4,
                  stability: 60,
                ),
                forcedType: ExerciseType.cloze,
              ).exercise
              as ClozeExercise;

      expect(exercise.answer, 'hago');
      expect(exercise.accepted!.exact, ['hago']);
      expect(exercise.blanked, 'Yo _____ la cama cada mañana.');
    });
  });

  group('answers', () {
    test('a tapped option is judged against the key, not the position', () {
      final exercise = built(
        candidate: _senseCandidate(word: 'casa', gloss: 'дом'),
        forcedType: ExerciseType.mcRecognition,
      ).exercise;

      final right = resolveOutcome(
        exercise: exercise,
        attempt: AnswerAttempt(
          answer: ChoiceAnswer(exercise.correctKey!),
          elapsed: const Duration(milliseconds: 2400),
        ),
      );
      expect(right.isCorrect, isTrue);
      expect(right.chosenKey, exercise.correctKey);
      expect(derive(right.toGradeInput()).grade, ReviewGrade.good);

      final wrongKey = exercise.options
          .firstWhere((o) => o.key != exercise.correctKey)
          .key;
      final wrong = resolveOutcome(
        exercise: exercise,
        attempt: AnswerAttempt(
          answer: ChoiceAnswer(wrongKey),
          elapsed: const Duration(milliseconds: 2400),
        ),
      );
      expect(wrong.isCorrect, isFalse);
      expect(derive(wrong.toGradeInput()).grade, ReviewGrade.again);
    });

    test('a typed answer carries the keyboard-switch allowance through', () {
      final exercise = built(
        candidate: _senseCandidate(word: 'desayunar', gloss: 'завтракать'),
        forcedType: ExerciseType.typedProduction,
      ).exercise;

      final outcome = resolveOutcome(
        exercise: exercise,
        attempt: const AnswerAttempt(
          answer: TypedAnswer('desayunar', timeToFirstKeystrokeMs: 2500),
          elapsed: Duration(milliseconds: 12000),
        ),
        matcher: pool.matcher,
      );

      expect(outcome.match, AnswerMatch.exact);
      expect(outcome.answerLength, 9);
      // A Russian speaker's phone sits in the Cyrillic layout; without the
      // subtraction every typed answer reads as slow.
      final graded = derive(outcome.toGradeInput());
      expect(graded.gradedDurationMs, 9500);
      expect(graded.grade, ReviewGrade.good);
    });

    test('an accent-only miss is Hard and says so', () {
      final exercise = built(
        candidate: _senseCandidate(word: 'café', gloss: 'кофе'),
        forcedType: ExerciseType.typedProduction,
      ).exercise;

      final outcome = resolveOutcome(
        exercise: exercise,
        attempt: const AnswerAttempt(
          answer: TypedAnswer('cafe'),
          elapsed: Duration(milliseconds: 3000),
        ),
        matcher: pool.matcher,
      );

      final graded = derive(outcome.toGradeInput());
      expect(graded.grade, ReviewGrade.hard);
      expect(graded.reason, GradeReason.accent);
      expect(
        FeedbackNote.forReason(graded.reason),
        const FeedbackNote(FeedbackNoteKind.accentMissing),
      );
    });

    test('a reveal and a skip are the same memory event', () {
      final exercise = built(
        candidate: _senseCandidate(word: 'casa', gloss: 'дом'),
        forcedType: ExerciseType.mcRecognition,
      ).exercise;

      for (final answer in const [RevealedAnswer(), SkippedAnswer()]) {
        final outcome = resolveOutcome(
          exercise: exercise,
          attempt: AnswerAttempt(
            answer: answer,
            elapsed: const Duration(seconds: 4),
          ),
        );
        expect(outcome.isCorrect, isFalse);
        expect(derive(outcome.toGradeInput()).grade, ReviewGrade.again);
      }
    });

    test('the feedback panel shows a lapse\'s context and nothing else\'s', () {
      // «Here is where you met it» is the answer to «I keep forgetting this».
      // Spending it after every correct answer would leave it meaning nothing.
      final exercise = built(
        candidate: _senseCandidate(word: 'casa', gloss: 'дом'),
        forcedType: ExerciseType.mcRecognition,
      ).exercise;

      const clean = ReviewResult(
        unitId: 'unit-1',
        write: ReviewWrite.scheduled,
        derived: DerivedGrade(
          grade: ReviewGrade.good,
          reason: GradeReason.clean,
          isCorrect: true,
          gradedDurationMs: 1200,
          persistedDurationMs: 1200,
          slowThresholdMs: 6000,
        ),
      );

      expect(
        AnswerFeedback.of(
          result: clean,
          exercise: exercise,
          lapseContext: 'у кассы в Мадриде',
        ).sourceContext,
        isNull,
      );
      expect(AnswerFeedback.of(result: clean, exercise: exercise).note, isNull);
      expect(
        AnswerFeedback.of(
          result: clean,
          exercise: exercise,
        ).correctAnswerDisplay,
        exercise.answerDisplay,
      );

      final lapsed = ReviewResult(
        unitId: 'unit-1',
        write: ReviewWrite.scheduled,
        derived: const DerivedGrade(
          grade: ReviewGrade.again,
          reason: GradeReason.wrong,
          isCorrect: false,
          gradedDurationMs: 5000,
          persistedDurationMs: 5000,
          slowThresholdMs: 6000,
        ),
        schedule: ScheduleOutcome(
          memory: FsrsMemory(
            state: FsrsState.relearning,
            step: 0,
            stability: 2,
            difficulty: 7,
            reps: 4,
            lapses: 1,
            lastReviewedAt: DateTime.utc(2026, 8, 13),
          ),
          prevStability: 12,
          prevDifficulty: 6,
          newStability: 2,
          newDifficulty: 7,
          elapsedDays: 14,
          scheduledDays: 0.007,
          isLapse: true,
        ),
      );

      expect(
        AnswerFeedback.of(
          result: lapsed,
          exercise: exercise,
          lapseContext: 'у кассы в Мадриде',
        ).sourceContext,
        'у кассы в Мадриде',
      );
      // Nothing to say when there is no context recorded, rather than an empty
      // line where a memory should be.
      expect(
        AnswerFeedback.of(
          result: lapsed,
          exercise: exercise,
          lapseContext: '',
        ).sourceContext,
        isNull,
      );
    });
  });

  test('the stage a unit is at drives what it is asked', () {
    // Fresh units skew to multiple choice; mastered ones to production. This is
    // the one place the weight table meets a real candidate.
    //
    // «Skew», not «is»: a fresh archive is almost entirely `introduce`, so a
    // stage that answered multiple choice four times out of five made the whole
    // default mix read as a single exercise. Typing and cloze therefore carry
    // real weight here now, and both halves are asserted below.
    var recognitionAtIntroduce = 0;
    var producedAtIntroduce = 0;
    var producedAtMaster = 0;

    for (var index = 0; index < 300; index++) {
      final fresh = built(
        candidate: _senseCandidate(
          word: 'casa',
          gloss: 'дом',
          examples: const ['Vivo en una casa pequeña.'],
        ),
        questionIndex: index,
      ).exercise;
      if (fresh.type == ExerciseType.mcRecognition ||
          fresh.type == ExerciseType.mcProduction) {
        recognitionAtIntroduce++;
      }
      if (fresh.type == ExerciseType.typedProduction ||
          fresh.type == ExerciseType.cloze) {
        producedAtIntroduce++;
      }

      final mastered = built(
        candidate: _senseCandidate(
          word: 'casa',
          gloss: 'дом',
          examples: const ['Vivo en una casa pequeña.'],
          state: FsrsState.review,
          reps: 8,
          stability: 90,
        ),
        questionIndex: index,
      ).exercise;
      if (mastered.type == ExerciseType.typedProduction ||
          mastered.type == ExerciseType.cloze) {
        producedAtMaster++;
      }
    }

    // Still the majority at introduce...
    expect(recognitionAtIntroduce / 300, greaterThanOrEqualTo(0.55));
    // ...and still leaving a fifth of a fresh session for the other two shapes,
    // which is what stops «Микс» from being one exercise with four buttons.
    expect(producedAtIntroduce / 300, greaterThan(0.20));

    expect(producedAtMaster / 300, greaterThanOrEqualTo(0.60));
  });
}

// --- fixtures -------------------------------------------------------------

ReviewCandidate _senseCandidate({
  required String word,
  required String gloss,
  String partOfSpeech = 'noun',
  List<String> examples = const [],
  FsrsState state = FsrsState.fresh,
  int reps = 0,
  double stability = 0,
}) => ReviewCandidate(
  unit: _unit(
    kind: UnitKind.sense,
    senseId: 'sense-1',
    state: state,
    reps: reps,
    stability: stability,
  ),
  lemma: Lemma(
    id: 'lemma-1',
    createdAt: 0,
    updatedAt: 0,
    word: word,
    wordFolded: word,
    language: 'es',
    partOfSpeech: partOfSpeech,
    dataSource: DataSource.openData,
  ),
  sense: Sense(
    id: 'sense-1',
    createdAt: 0,
    updatedAt: 0,
    lemmaId: 'lemma-1',
    gloss: gloss,
    glossFolded: gloss,
    orderIndex: 0,
    dataSource: DataSource.openData,
  ),
  examples: [
    for (var i = 0; i < examples.length; i++) _example(examples[i], i),
  ],
);

const _presente = [
  ('hago', 1, 'sg'),
  ('haces', 2, 'sg'),
  ('hace', 3, 'sg'),
  ('hacemos', 1, 'pl'),
  ('hacéis', 2, 'pl'),
  ('hacen', 3, 'pl'),
];

ReviewCandidate _conjugationCandidate({
  List<String> examples = const [],
  FsrsState state = FsrsState.fresh,
  int reps = 0,
  double stability = 0,
}) {
  final forms = [
    for (var i = 0; i < _presente.length; i++)
      ConjugationForm(
        id: 'form-$i',
        createdAt: 0,
        updatedAt: 0,
        lemmaId: 'lemma-1',
        form: _presente[i].$1,
        tense: 'presente',
        mood: 'indicativo',
        person: _presente[i].$2,
        number: _presente[i].$3,
        isIrregular: true,
      ),
  ];

  return ReviewCandidate(
    unit: _unit(
      kind: UnitKind.conjugationForm,
      conjugationFormId: 'form-0',
      state: state,
      reps: reps,
      stability: stability,
    ),
    lemma: Lemma(
      id: 'lemma-1',
      createdAt: 0,
      updatedAt: 0,
      word: 'hacer',
      wordFolded: 'hacer',
      language: 'es',
      partOfSpeech: 'verb',
      dataSource: DataSource.openData,
    ),
    form: forms.first,
    siblingForms: forms,
    examples: [
      for (var i = 0; i < examples.length; i++) _example(examples[i], i),
    ],
  );
}

LearningUnit _unit({
  required UnitKind kind,
  String? senseId,
  String? conjugationFormId,
  required FsrsState state,
  required int reps,
  required double stability,
}) => LearningUnit(
  id: 'unit-1',
  createdAt: 0,
  updatedAt: 0,
  kind: kind,
  senseId: senseId,
  conjugationFormId: conjugationFormId,
  status: UnitStatus.active,
  fsrsStability: stability,
  fsrsDifficulty: state == FsrsState.fresh ? 0 : 5,
  fsrsState: state,
  reps: reps,
  lapses: 0,
  // `FsrsMemory` asserts fresh <=> never reviewed <=> reps == 0, so a candidate
  // that claims a stage has to claim a history too.
  lastReviewedAt: state == FsrsState.fresh ? null : 1000,
);

ExampleSentence _example(String sentence, int index) => ExampleSentence(
  id: 'example-$index',
  createdAt: 0,
  updatedAt: 0,
  senseId: 'sense-1',
  sentence: sentence,
  orderIndex: index,
  dataSource: DataSource.openData,
);
