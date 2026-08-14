import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/domain/review/cloze_builder.dart';
import 'package:palabra/src/domain/review/exercise.dart' show ClozeOrigin;
import 'package:palabra/src/domain/review/review_candidate.dart';

/// The one rule this whole file protects: NO SENTENCE IS EVER INVENTED.
///
/// Everything else follows from it. Cloze is ineligible far more often than it
/// is eligible — the bundle carries 512 examples over 5272 senses — and the
/// honest response to that is `null`, not a generated frame.
void main() {
  const builder = ClozeBuilder();

  group('the offsets path', () {
    test('honours the pipeline\'s span verbatim', () {
      // The offsets were computed at build time against this exact string.
      // Re-deriving them here would be a second definition of "where the blank
      // goes", and the two would disagree the first time a sentence repeated a
      // prefix.
      const sentence = 'Yo hago la cama cada mañana.';
      final source = builder.build(
        _candidate(
          lemma: _lemma(word: 'hacer'),
          sense: _sense(gloss: 'делать'),
          examples: [_example(sentence: sentence, blankStart: 3, blankEnd: 7)],
          siblingForms: [_form(form: 'hago', person: 1)],
        ),
      )!;

      expect(source.answer, 'hago');
      expect(source.spans, [const ClozeSpan(3, 7)]);
      expect(source.origin, ClozeOrigin.bundledExample);
      expect(source.blanked, 'Yo _____ la cama cada mañana.');
    });

    test('falls back to searching when the span is out of range', () {
      // The offsets are re-checked rather than trusted: they were produced in
      // Python over code points and are consumed in Dart over UTF-16 code
      // units. An out-of-range substring inside a review session is a crash on
      // the one screen that must never crash.
      final source = builder.build(
        _candidate(
          lemma: _lemma(word: 'casa'),
          sense: _sense(gloss: 'дом'),
          examples: [
            _example(
              sentence: 'Vivo en una casa pequeña.',
              blankStart: 900,
              blankEnd: 904,
            ),
          ],
        ),
      )!;

      expect(source.answer, 'casa');
      expect(source.blanked, 'Vivo en una _____ pequeña.');
    });

    test('ignores a span pointing at a form this unit does not teach', () {
      // A `nosotros` sentence filed under the `yo` card. Discarding the whole
      // sentence would throw away material this app has very little of, so the
      // search runs instead — and here finds nothing, which is the honest
      // answer.
      final source = builder.build(
        _candidate(
          kind: UnitKind.conjugationForm,
          lemma: _lemma(word: 'hacer'),
          form: _form(form: 'hago', person: 1),
          examples: [
            _example(
              sentence: 'Nosotros hacemos la cena juntos.',
              blankStart: 9,
              blankEnd: 16,
            ),
          ],
        ),
      );

      expect(source, isNull);
    });
  });

  group('the search path', () {
    test('finds hago for the lemma hacer, and the answer is hago', () {
      // The graded answer is the SURFACE FORM in the sentence, never the
      // headword: a user who types `hacer` into «Yo _____ la cama» has not
      // produced Spanish.
      final source = builder.build(
        _candidate(
          lemma: _lemma(word: 'hacer'),
          sense: _sense(gloss: 'делать'),
          examples: [_example(sentence: 'Yo hago la cama cada mañana.')],
          siblingForms: [
            _form(form: 'hago', person: 1),
            _form(form: 'haces', person: 2),
            _form(form: 'hacemos', person: 1, number: 'pl'),
          ],
        ),
      )!;

      expect(source.answer, 'hago');
      expect(source.blanked, 'Yo _____ la cama cada mañana.');
    });

    test('the longest matching form wins', () {
      // `hacemos` and `hace` both occur; blanking the shorter one would leave
      // the longer one on screen and grade the user against the wrong slot.
      final source = builder.build(
        _candidate(
          lemma: _lemma(word: 'hacer'),
          sense: _sense(gloss: 'делать'),
          examples: [_example(sentence: 'Hoy hacemos la cena entre todos.')],
          siblingForms: [
            _form(form: 'hace', person: 3),
            _form(form: 'hacemos', person: 1, number: 'pl'),
          ],
        ),
      )!;

      expect(source.answer, 'hacemos');
    });

    test('matches on word boundaries only', () {
      // `casa` occurs inside `casarse`, and blanking that would produce
      // «Quiere _____rse», which is not a question about anything.
      final source = builder.build(
        _candidate(
          lemma: _lemma(word: 'casa'),
          sense: _sense(gloss: 'дом'),
          examples: [_example(sentence: 'Quiere casarse en verano.')],
        ),
      );

      expect(source, isNull);
    });

    test(
      'forgives a missing accent and keeps the sentence\'s own spelling',
      () {
        final source = builder.build(
          _candidate(
            lemma: _lemma(word: 'esta'),
            sense: _sense(gloss: 'этот'),
            examples: [_example(sentence: 'Está en la mesa de la cocina.')],
          ),
        )!;

        // Folded to find it, but the answer is what the sentence really says.
        expect(source.answer, 'Está');
        expect(source.blanked, '_____ en la mesa de la cocina.');
      },
    );
  });

  group('blanking', () {
    test('blanks every occurrence of the target', () {
      // A sentence that repeats the word would otherwise hand the answer over
      // in its second half — and discarding such sentences instead would throw
      // away usable material.
      final source = builder.build(
        _candidate(
          lemma: _lemma(word: 'casa'),
          sense: _sense(gloss: 'дом'),
          examples: [_example(sentence: 'Mi casa es tu casa, dijo el vecino.')],
        ),
      )!;

      expect(source.spans, hasLength(2));
      expect(source.blanked, 'Mi _____ es tu _____, dijo el vecino.');
    });

    test('the blank is fixed width and never encodes the answer\'s length', () {
      // Length is a free hint, and because the grade is DERIVED from
      // correctness and speed rather than self-rated, a free hint does not
      // merely flatter the user — it corrupts the scheduler's input.
      String blankFor(String word, String sentence) => builder
          .build(
            _candidate(
              lemma: _lemma(word: word),
              sense: _sense(gloss: 'x'),
              examples: [_example(sentence: sentence)],
            ),
          )!
          .blanked;

      final short = blankFor('sol', 'Hoy el sol está muy alto.');
      final long = blankFor('desayunar', 'Vamos a desayunar antes de salir.');

      expect(short, contains(clozeBlank));
      expect(long, contains(clozeBlank));
      expect(clozeBlank, '_____');
      // Same five characters for a three-letter word and a nine-letter one.
      expect(short.split(clozeBlank).length, long.split(clozeBlank).length);
    });

    test('blankedWith takes the localised placeholder', () {
      // The user-visible string lives in `app_ru.arb` as `reviewClozeBlank`;
      // this is the seam that keeps the domain default from becoming a second
      // copy of it.
      final source = builder.build(
        _candidate(
          lemma: _lemma(word: 'casa'),
          sense: _sense(gloss: 'дом'),
          examples: [_example(sentence: 'Vivo en una casa pequeña.')],
        ),
      )!;

      expect(source.blankedWith('___'), 'Vivo en una ___ pequeña.');
    });
  });

  group('resolution order', () {
    test('the user\'s own sentence beats a bundled example', () {
      // Theirs, real, and the whole of the product's «emotional return»: a word
      // returns wearing the sentence the user met it in.
      final source = builder.build(
        _candidate(
          lemma: _lemma(word: 'casa'),
          sense: _sense(gloss: 'дом'),
          examples: [
            _example(
              sentence: 'Vivo en una casa pequeña.',
              translation: 'Я живу в маленьком доме.',
              attribution: 'Wiktionary',
            ),
          ],
          sources: [_source(contextPhrase: 'La casa de Marta en Sevilla')],
        ),
      )!;

      expect(source.origin, ClozeOrigin.userContext);
      expect(source.sentence, 'La casa de Marta en Sevilla');
      expect(source.blanked, 'La _____ de Marta en Sevilla');
      // Nothing is borrowed from the bundled example it beat.
      expect(source.translation, isNull);
      expect(source.attribution, isNull);
    });

    test('a context phrase without the word does not win', () {
      final source = builder.build(
        _candidate(
          lemma: _lemma(word: 'casa'),
          sense: _sense(gloss: 'дом'),
          examples: [
            _example(
              sentence: 'Vivo en una casa pequeña.',
              translation: 'Я живу в маленьком доме.',
              attribution: 'Wiktionary',
            ),
          ],
          sources: [_source(contextPhrase: 'услышал в метро')],
        ),
      )!;

      expect(source.origin, ClozeOrigin.bundledExample);
      expect(source.translation, 'Я живу в маленьком доме.');
      expect(source.attribution, 'Wiktionary');
    });

    test('a conjugation unit accepts only its own form', () {
      // The unit's content is the grammatical slot, so a sentence using
      // `hacemos` teaches nothing about the `yo` card.
      ReviewCandidate yoCard(String sentence) => _candidate(
        kind: UnitKind.conjugationForm,
        lemma: _lemma(word: 'hacer'),
        form: _form(form: 'hago', person: 1),
        siblingForms: [
          _form(form: 'hago', person: 1),
          _form(form: 'hacemos', person: 1, number: 'pl'),
        ],
        examples: [_example(sentence: sentence)],
      );

      expect(builder.build(yoCard('Nosotros hacemos la cena.')), isNull);
      final hit = builder.build(yoCard('Yo hago la cama cada mañana.'))!;
      expect(hit.answer, 'hago');
    });
  });

  group('when there is nothing to use', () {
    test('no source at all returns null rather than crashing', () {
      expect(
        builder.build(
          _candidate(
            lemma: _lemma(word: 'casa'),
            sense: _sense(gloss: 'дом'),
          ),
        ),
        isNull,
      );
    });

    test('a sentence that is only the word is not context', () {
      // «Casa.» is the answer with a full stop on it.
      expect(
        builder.build(
          _candidate(
            lemma: _lemma(word: 'casa'),
            sense: _sense(gloss: 'дом'),
            examples: [_example(sentence: 'Casa.')],
          ),
        ),
        isNull,
      );
    });

    test('a pasted paragraph is refused', () {
      // A cloze the user has to read a paragraph for stops measuring recall and
      // starts measuring patience.
      final long = 'La casa ${'muy grande y luminosa ' * 12}del pueblo.';
      expect(long.length, greaterThan(ClozeBuilder.maxSentenceLength));
      expect(
        builder.build(
          _candidate(
            lemma: _lemma(word: 'casa'),
            sense: _sense(gloss: 'дом'),
            sources: [_source(contextPhrase: long)],
          ),
        ),
        isNull,
      );
    });

    test('a unit with no surface at all yields nothing', () {
      expect(
        builder.build(
          _candidate(
            sense: _sense(gloss: 'дом'),
            examples: [_example(sentence: 'Vivo en una casa pequeña.')],
          ),
        ),
        isNull,
      );
    });
  });
}

// --- fixtures -------------------------------------------------------------
//
// Plain drift data classes rather than a real database: everything under test
// here is a pure function of the rows, and an in-memory schema would only slow
// the file down without exercising a single extra branch.

ReviewCandidate _candidate({
  UnitKind kind = UnitKind.sense,
  Lemma? lemma,
  Sense? sense,
  ConjugationForm? form,
  List<ConjugationForm> siblingForms = const [],
  List<ExampleSentence> examples = const [],
  List<Source> sources = const [],
}) => ReviewCandidate(
  unit: LearningUnit(
    id: 'unit-1',
    createdAt: 0,
    updatedAt: 0,
    kind: kind,
    senseId: kind == UnitKind.sense ? sense?.id : null,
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
  form: form,
  siblingForms: siblingForms,
  examples: examples,
  sources: sources,
);

Lemma _lemma({required String word, String partOfSpeech = 'noun'}) => Lemma(
  id: 'lemma-1',
  createdAt: 0,
  updatedAt: 0,
  word: word,
  wordFolded: word.toLowerCase(),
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

var _formCounter = 0;

ConjugationForm _form({
  required String form,
  required int person,
  String number = 'sg',
}) => ConjugationForm(
  id: 'form-${_formCounter++}',
  createdAt: 0,
  updatedAt: 0,
  lemmaId: 'lemma-1',
  form: form,
  tense: 'presente',
  mood: 'indicativo',
  person: person,
  number: number,
  isIrregular: false,
);

var _exampleCounter = 0;

ExampleSentence _example({
  required String sentence,
  String? translation,
  int? blankStart,
  int? blankEnd,
  String? attribution,
}) => ExampleSentence(
  id: 'example-${_exampleCounter++}',
  createdAt: 0,
  updatedAt: 0,
  senseId: 'sense-1',
  sentence: sentence,
  translation: translation,
  blankStart: blankStart,
  blankEnd: blankEnd,
  attribution: attribution,
  orderIndex: 0,
  dataSource: DataSource.openData,
);

var _sourceCounter = 0;

Source _source({String? contextPhrase}) => Source(
  id: 'source-${_sourceCounter++}',
  createdAt: 0,
  updatedAt: 0,
  learningUnitId: 'unit-1',
  kind: SourceKind.manual,
  capturedAt: 0,
  contextPhrase: contextPhrase,
);
