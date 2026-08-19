import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/review/distractor_selector.dart'
    show DistractorMode;
import 'package:palabra/src/domain/review/exercise_eligibility.dart';
import 'package:palabra/src/domain/review/review_candidate.dart';
import 'package:palabra/src/domain/text/gloss_text.dart';

/// What a unit may be asked, and — when the answer is "nothing" — why.
///
/// The defect path is the one that matters most. In bundle v3 exactly 1 sense
/// still ships with an unusable gloss (the Wiktionary artifact `[[]]`, on
/// `drama`'s only sense — down from 122 in bundle v2, since `ai_fill_v3.tsv`
/// filled the 121 that were literally empty) and it is its lemma's only
/// sense; grading such a unit `Again` would train FSRS to resurface, ever
/// more often, a word the app has no question for.
void main() {
  const rules = ExerciseEligibility();
  const withTts = ExerciseEligibility(ttsAvailable: true);

  bool always(DistractorMode mode) => true;
  bool never(DistractorMode mode) => false;

  group('defects', () {
    test('a real empty-gloss lemma from the bundle is skipped, not graded', () {
      final dictionary = BundledDictionary.fromFile(
        'assets/dictionary/dictionary.sqlite',
      );
      addTearDown(dictionary.dispose);

      // Read out of the shipped artifact rather than typed in: the point is
      // that these rows EXIST, and a rebuilt bundle that fixed them should make
      // this test fail loudly rather than pass on a fixture.
      final unusable = [
        for (final row in dictionary.db.select(
          'SELECT lemma_id, gloss FROM sense',
        ))
          if (GlossText.isEmpty(row['gloss'] as String)) row['gloss'] as String,
      ];
      expect(unusable, hasLength(1));

      for (final gloss in unusable.take(20)) {
        final verdict = rules.evaluate(
          candidate: _candidate(
            lemma: _lemma(word: 'palabra'),
            sense: _sense(gloss: gloss),
          ),
          hasDistractors: always,
          hasClozeSource: true,
        );

        expect(verdict.isDefective, isTrue, reason: 'gloss "$gloss"');
        expect(verdict.defect, UnitDefect.noUsableGloss);
        expect(verdict.types, isEmpty);
      }
    });

    test('a bare register label is empty even though the string is not', () {
      // One of the 122 is the Wiktionary artifact `[[]]` and others are bare
      // domain labels. `gloss.isEmpty` would let every one of them through.
      final verdict = rules.evaluate(
        candidate: _candidate(
          lemma: _lemma(word: 'palabra'),
          sense: _sense(gloss: 'юр. '),
        ),
        hasDistractors: always,
        hasClozeSource: false,
      );

      expect(verdict.defect, UnitDefect.noUsableGloss);
    });

    test('a unit whose lemma vanished under it is a defect, not an empty set', () {
      // A lemma can be soft-deleted from the word card while a session holds
      // the unit in memory. Without this the eligible set would come back empty
      // with no defect, and the builder's «non-defective ⇒ askable» invariant
      // would silently be false.
      final verdict = rules.evaluate(
        candidate: _candidate(sense: _sense(gloss: 'дом')),
        hasDistractors: always,
        hasClozeSource: true,
      );

      expect(verdict.defect, UnitDefect.missingTarget);
      expect(verdict.types, isEmpty);
    });

    test('a conjugation unit needs its form and its headword, not a gloss', () {
      final noForm = rules.evaluate(
        candidate: _candidate(
          kind: UnitKind.conjugationForm,
          lemma: _lemma(word: 'hacer'),
        ),
        hasDistractors: always,
        hasClozeSource: false,
      );
      expect(noForm.defect, UnitDefect.missingTarget);

      final noLemma = rules.evaluate(
        candidate: _candidate(
          kind: UnitKind.conjugationForm,
          form: _form('hago'),
        ),
        hasDistractors: always,
        hasClozeSource: false,
      );
      expect(noLemma.defect, UnitDefect.missingTarget);
    });
  });

  group('conjugation units', () {
    test('are a drill and nothing else', () {
      // The content is a grammatical slot, not a meaning: there is no gloss to
      // recognise or produce, however rich the parent verb's entry is.
      final verdict = rules.evaluate(
        candidate: _candidate(
          kind: UnitKind.conjugationForm,
          lemma: _lemma(word: 'hacer'),
          form: _form('hago'),
        ),
        hasDistractors: always,
        hasClozeSource: false,
      );

      expect(verdict.types, {ExerciseType.conjugationDrill});
    });

    test('gain cloze when a sentence contains that exact form', () {
      final verdict = rules.evaluate(
        candidate: _candidate(
          kind: UnitKind.conjugationForm,
          lemma: _lemma(word: 'hacer'),
          form: _form('hago'),
        ),
        hasDistractors: always,
        hasClozeSource: true,
      );

      expect(verdict.types, {
        ExerciseType.conjugationDrill,
        ExerciseType.cloze,
      });
    });
  });

  group('the ambiguity clause', () {
    test('two senses of one lemma cost mcRecognition but not mcProduction', () {
      // «You learn meanings, not words» makes es→ru genuinely unanswerable
      // here: shown `hacer`, the user cannot know whether «делать» or
      // «создавать» is being asked for, and the bundle has no `definition` to
      // discriminate with. ru→es stays unambiguous.
      final ambiguous = rules.evaluate(
        candidate: _candidate(
          lemma: _lemma(word: 'hacer'),
          sense: _sense(gloss: 'делать'),
          lemmaHasOtherSenseUnit: true,
        ),
        hasDistractors: always,
        hasClozeSource: false,
      );

      expect(ambiguous.types, isNot(contains(ExerciseType.mcRecognition)));
      expect(ambiguous.types, contains(ExerciseType.mcProduction));
      expect(ambiguous.types, contains(ExerciseType.typedProduction));
    });

    test('and it costs listening too, for the same reason', () {
      // Hearing `hacer` narrows nothing that seeing it would not.
      final verdict = withTts.evaluate(
        candidate: _candidate(
          lemma: _lemma(word: 'hacer'),
          sense: _sense(gloss: 'делать'),
          lemmaHasOtherSenseUnit: true,
        ),
        hasDistractors: always,
        hasClozeSource: false,
      );

      expect(verdict.types, isNot(contains(ExerciseType.listening)));
    });
  });

  group('listening', () {
    test('is invisible without a Spanish voice', () {
      final candidate = _candidate(
        lemma: _lemma(word: 'casa'),
        sense: _sense(gloss: 'дом'),
      );

      expect(
        rules
            .evaluate(
              candidate: candidate,
              hasDistractors: always,
              hasClozeSource: false,
            )
            .types,
        isNot(contains(ExerciseType.listening)),
      );
      expect(
        withTts
            .evaluate(
              candidate: candidate,
              hasDistractors: always,
              hasClozeSource: false,
            )
            .types,
        contains(ExerciseType.listening),
      );
    });
  });

  group('distractor availability', () {
    test('a pool that cannot fill four options removes both MC types', () {
      final verdict = rules.evaluate(
        candidate: _candidate(
          lemma: _lemma(word: 'casa'),
          sense: _sense(gloss: 'дом'),
        ),
        hasDistractors: never,
        hasClozeSource: false,
      );

      // typedProduction needs nothing but a gloss and a surface, which is what
      // makes it the floor of the eligible set for every meaning unit.
      expect(verdict.types, {ExerciseType.typedProduction});
    });

    test('the two sides are asked about separately', () {
      final verdict = rules.evaluate(
        candidate: _candidate(
          lemma: _lemma(word: 'casa'),
          sense: _sense(gloss: 'дом'),
        ),
        hasDistractors: (mode) => mode == DistractorMode.production,
        hasClozeSource: false,
      );

      expect(verdict.types, {
        ExerciseType.mcProduction,
        ExerciseType.typedProduction,
      });
    });
  });

  test('a non-defective unit always has something to be asked as', () {
    // The invariant `ExerciseBuilder` leans on. Without it a session stalls on
    // a card it is perfectly able to ask.
    for (final tts in [false, true]) {
      final engine = ExerciseEligibility(ttsAvailable: tts);
      for (final hasDistractors in [always, never]) {
        for (final hasCloze in [false, true]) {
          for (final ambiguous in [false, true]) {
            final meaning = engine.evaluate(
              candidate: _candidate(
                lemma: _lemma(word: 'casa'),
                sense: _sense(gloss: 'дом'),
                lemmaHasOtherSenseUnit: ambiguous,
              ),
              hasDistractors: hasDistractors,
              hasClozeSource: hasCloze,
            );
            expect(meaning.isDefective, isFalse);
            expect(meaning.types, isNotEmpty);

            final form = engine.evaluate(
              candidate: _candidate(
                kind: UnitKind.conjugationForm,
                lemma: _lemma(word: 'hacer'),
                form: _form('hago'),
              ),
              hasDistractors: hasDistractors,
              hasClozeSource: hasCloze,
            );
            expect(form.isDefective, isFalse);
            expect(form.types, isNotEmpty);
          }
        }
      }
    }
  });

  test('a phrase is asked like a meaning', () {
    final verdict = rules.evaluate(
      candidate: _candidate(
        kind: UnitKind.phrase,
        phrase: _phrase(phrase: 'por supuesto', translation: 'конечно'),
      ),
      hasDistractors: always,
      hasClozeSource: false,
    );

    expect(verdict.types, contains(ExerciseType.mcRecognition));
    expect(verdict.types, contains(ExerciseType.typedProduction));
    expect(verdict.types, isNot(contains(ExerciseType.conjugationDrill)));
  });
}

// --- fixtures -------------------------------------------------------------

ReviewCandidate _candidate({
  UnitKind kind = UnitKind.sense,
  Lemma? lemma,
  Sense? sense,
  Phrase? phrase,
  ConjugationForm? form,
  bool lemmaHasOtherSenseUnit = false,
}) => ReviewCandidate(
  unit: LearningUnit(
    id: 'unit-1',
    createdAt: 0,
    updatedAt: 0,
    kind: kind,
    senseId: kind == UnitKind.sense ? sense?.id : null,
    phraseId: kind == UnitKind.phrase ? phrase?.id : null,
    conjugationFormId: kind == UnitKind.conjugationForm ? form?.id : null,
    status: UnitStatus.active,
    fsrsStability: 0,
    fsrsDifficulty: 0,
    fsrsState: FsrsState.fresh,
    reps: 0,
    lapses: 0,
  ),
  lemma: lemma,
  sense: sense,
  phrase: phrase,
  form: form,
  lemmaHasOtherSenseUnit: lemmaHasOtherSenseUnit,
);

Lemma _lemma({required String word, String partOfSpeech = 'noun'}) => Lemma(
  id: 'lemma-1',
  createdAt: 0,
  updatedAt: 0,
  word: word,
  wordFolded: word,
  language: 'es',
  partOfSpeech: partOfSpeech,
  dataSource: DataSource.openData,
);

Sense _sense({required String gloss}) => Sense(
  id: 'sense-1',
  createdAt: 0,
  updatedAt: 0,
  lemmaId: 'lemma-1',
  gloss: gloss,
  glossFolded: gloss,
  orderIndex: 0,
  dataSource: DataSource.openData,
);

Phrase _phrase({required String phrase, required String translation}) => Phrase(
  id: 'phrase-1',
  createdAt: 0,
  updatedAt: 0,
  phrase: phrase,
  language: 'es',
  translation: translation,
  dataSource: DataSource.openData,
);

ConjugationForm _form(String form) => ConjugationForm(
  id: 'form-1',
  createdAt: 0,
  updatedAt: 0,
  lemmaId: 'lemma-1',
  form: form,
  tense: 'presente',
  mood: 'indicativo',
  person: 1,
  number: 'sg',
  isIrregular: false,
);
