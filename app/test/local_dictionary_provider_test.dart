import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/enrichment/enrichment_provider.dart';
import 'package:palabra/src/domain/enrichment/local_dictionary_provider.dart';

/// Runs against the real shipped bundle, not a fixture: the point of these
/// tests is that offline enrichment works on the data users actually get.
void main() {
  late BundledDictionary dictionary;
  late LocalDictionaryProvider provider;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
    provider = LocalDictionaryProvider(dictionary);
  });

  tearDownAll(() => dictionary.dispose());

  Future<LemmaEnrichment?> lookup(String word) =>
      provider.lookup(word, lang: 'es', glossLang: 'ru');

  test('the bundle declares the es->ru pair it was built for', () {
    expect(dictionary.meta['lang'], 'es');
    expect(dictionary.meta['gloss_lang'], 'ru');
    expect(dictionary.meta['license'], contains('CC BY-SA'));
  });

  test('a known headword returns its senses', () async {
    final result = await lookup('hacer');

    expect(result, isNotNull);
    expect(result!.text, 'hacer');
    expect(result.isVerb, isTrue);
    expect(result.senses, hasLength(6));
    expect(result.senses.first.gloss, isNotEmpty);
  });

  test('a verb carries its whole paradigm, not just presente', () async {
    final result = await lookup('hablar');

    // 123 for a regular verb: nine simple tenses and nine compound ones at six
    // persons each, two imperatives at five, five non-finite forms.
    expect(result!.conjugations, hasLength(123));
    expect(result.conjugations.map((c) => c.form), contains('hablo'));
    // Tenses the presente-only bundle never had.
    expect(result.conjugations.map((c) => c.form), contains('hablé'));
    expect(result.conjugations.map((c) => c.form), contains('hablaría'));
    expect(result.conjugations.map((c) => c.form), contains('he hablado'));

    // This list is NOT in display order any more, and nothing should read it as
    // if it were: the meaningful ordering lives in `ConjugationTense` and is
    // applied by `VocabularyRepository.wordCard`. What the query still owes is
    // determinism, so the same lookup twice returns the same sequence.
    final again = await lookup('hablar');
    expect(
      again!.conjugations.map((c) => c.form).toList(),
      result.conjugations.map((c) => c.form).toList(),
    );
  });

  test('an ambiguous form resolves the same way every time', () async {
    // `hablamos` is both the present and the preterite first person plural, and
    // `findByForm` used to take whichever row SQLite reached first. Present
    // indicative wins, because that is what somebody typing a verb form means.
    final result = await lookup('hablamos');

    expect(result, isNotNull);
    expect(result!.text, 'hablar');
    expect(result.matchedForm!.tense, 'presente');
    expect(result.matchedForm!.mood, 'indicative');
    expect(result.matchedForm!.pronoun, 'nosotros');
  });

  test('an inflected form resolves to its lemma and says so', () async {
    // `hablo` is not a headword; it is only reachable through the form index.
    final result = await lookup('hablo');

    expect(result, isNotNull);
    expect(result!.text, 'hablar');
    expect(result.matchedForm, isNotNull);
    expect(result.matchedForm!.form, 'hablo');
    expect(result.matchedForm!.pronoun, 'yo');
  });

  test('a headword wins over an identical verb form', () async {
    // 114 forms in the bundle are also headwords. `habla` is both the 3sg of
    // `hablar` and a noun; the headword reading is what the user likely meant.
    final result = await lookup('habla');

    expect(result!.text, 'habla');
    expect(result.matchedForm, isNull);
  });

  test('input typed without accents still finds the word', () async {
    final result = await lookup('cafe');

    expect(result, isNotNull);
    expect(result!.text, 'café');
  });

  test('case is ignored', () async {
    expect((await lookup('HACER'))!.text, 'hacer');
  });

  test('dev-time gap-fills are marked as such', () async {
    final result = await lookup('ordenador');

    expect(result!.dataSource, DataSource.aiFilled);
    expect(result.senses.single.gloss, 'компьютер');
  });

  test('an unknown word is a miss, not an error', () async {
    expect(await lookup('zzzqxwv'), isNull);
    expect(await lookup('   '), isNull);
  });

  test('a language pair the bundle does not hold returns nothing', () async {
    // Guards against silently answering in the wrong gloss language once more
    // than one bundle exists.
    expect(await provider.lookup('hacer', lang: 'es', glossLang: 'en'), isNull);
    expect(await provider.lookup('hacer', lang: 'fr', glossLang: 'ru'), isNull);
  });

  test('accent folding keeps n-tilde distinct', () {
    // Folding it would merge `año` and `ano`.
    expect(BundledDictionary.foldAccents('AÑO'), 'año');
    expect(BundledDictionary.foldAccents('está'), 'esta');
  });

  test('a noun carries its grammatical gender', () async {
    // For a Russian speaker learning Spanish this is one of the densest error
    // classes, and `el agua` is the trap everybody falls into.
    expect((await lookup('casa'))!.gender, 'f');
    expect((await lookup('libro'))!.gender, 'm');
    // Nothing invents a gender for a verb.
    expect((await lookup('hablar'))!.gender, isNull);
  });

  group('examples', () {
    test('a sense carries the sentences it was attested in', () async {
      final casa = (await lookup('casa'))!;
      final example = casa.senses.first.examples.single;

      expect(example.text, contains('casas'));
      expect(example.translation, isNotNull);
      expect(example.isClozeEligible, isTrue);
      expect(example.answer, 'casas');
      // The graded answer is the SURFACE form found in the sentence, not the
      // headword — otherwise a cloze asks for a word that is not in the blank.
      expect(example.answer, isNot(casa.text));
    });

    test('a cloze-ready example outranks bundle order', () async {
      // `quince` has two examples on one sense and only the SECOND carries a
      // blank. Bundle order alone would hand the cloze builder a sentence it
      // cannot use, and the exercise would silently disappear.
      final sense = (await lookup('quince'))!.senses.first;

      expect(sense.examples, hasLength(2));
      expect(sense.examples.first.orderIndex, 1);
      expect(sense.examples.first.isClozeEligible, isTrue);
      expect(sense.examples.last.isClozeEligible, isFalse);
      expect(sense.clozeExample, same(sense.examples.first));
    });

    test('examples land on the sense they belong to', () async {
      // `ir` has one example per sense; putting them all on sense 0 would be
      // invisible in the UI and wrong in every cloze.
      final ir = (await lookup('ir'))!;

      expect(ir.senses.length, greaterThanOrEqualTo(3));
      for (final sense in ir.senses.take(3)) {
        expect(sense.examples, hasLength(1), reason: sense.gloss);
      }
      expect(ir.senses[0].examples.single.answer, 'Voy');
      expect(ir.senses[1].examples.single.answer, 'irán');
    });

    test('a sense with no attested sentence says so, quietly', () async {
      // 3464 of 12648 senses have no example — down from 4778 of 5272 in
      // bundle v2, since `ai_examples.py` backfilled a generated example onto
      // most gloss-bearing senses that shipped without one. It is thorough
      // rather than exhaustive, one lemma at a time: `comer`'s first sense
      // («есть, питаться») now has one and its second («обедать») still does
      // not, so that second sense is what stands in for "no attested
      // sentence" now. Either way, that remains the honest state of the data,
      // not an error: no sentence is ever invented.
      final sense = (await lookup('comer'))!.senses[1];

      expect(sense.gloss, 'обедать');
      expect(sense.examples, isEmpty);
      expect(sense.clozeExample, isNull);
    });

    test('an example without a usable blank refuses to be answered', () {
      const broken = ExampleEnrichment(
        text: 'Voy a la tienda.',
        orderIndex: 0,
        dataSource: DataSource.openData,
        blankStart: 0,
        blankEnd: 99,
      );

      expect(broken.isClozeEligible, isFalse);
      expect(() => broken.answer, throwsStateError);
    });
  });

  group('reverse lookup', () {
    test('a Russian word finds the Spanish one', () async {
      // The phone sits in the Cyrillic layout; before this, «дом» produced
      // «НЕТ В СЛОВАРЕ», which is both wrong and slightly insulting.
      final hits = await provider.reverseLookup('дом');

      expect(hits, isNotEmpty);
      expect(hits.first.word, 'casa');
      expect(hits.first.gloss, 'дом');
      expect(hits.first.gender, 'f');
      expect(hits.first.senseOrderIndex, 0);
    });

    test('an exact translation beats a word that merely mentions it', () async {
      final words = [
        for (final hit in await provider.reverseLookup('дом', limit: 50))
          hit.word,
      ];

      // Three tiers, in this order:
      //  * `casa`, `vivienda`, `hogar` translate exactly as «дом»;
      //  * `gato` («домкрат») only starts with it — kept, because the same rule
      //    is what lets «маг» find «магазин» while the user is still typing;
      //  * `as` («одно очко (в домино)») merely contains it, and sits last
      //    despite being rank 54, i.e. far more frequent than any of them.
      for (final exact in const ['casa', 'vivienda', 'hogar']) {
        expect(
          words.indexOf(exact),
          lessThan(words.indexOf('gato')),
          reason: exact,
        );
      }
      expect(words.first, 'casa');
      expect(words.indexOf('as'), greaterThan(words.indexOf('gato')));
    });

    test('the fold runs on both sides, so ё is optional', () async {
      // Russian keyboards hide ё, and the bundle spells it out.
      final withYo = await provider.reverseLookup('счёт');
      final withoutYo = await provider.reverseLookup('счет');

      expect(withYo, isNotEmpty);
      expect(
        withoutYo.map((h) => h.word),
        containsAll(withYo.map((h) => h.word)),
      );
    });

    test('one word appears once, however many senses matched', () async {
      final hits = await provider.reverseLookup('делать', limit: 50);
      final keys = [for (final hit in hits) '${hit.word}|${hit.partOfSpeech}'];

      expect(keys.toSet(), hasLength(keys.length));
      expect(hits.first.word, 'hacer');
    });

    test('an empty or unknown query is a miss, not an error', () async {
      expect(await provider.reverseLookup('   '), isEmpty);
      expect(await provider.reverseLookup('щщщыыъ'), isEmpty);
    });

    test('the limit is applied after ranking, not before', () async {
      final all = await provider.reverseLookup('дом', limit: 50);
      final few = await provider.reverseLookup('дом', limit: 2);

      expect(all.length, greaterThan(2));
      expect(few, hasLength(2));
      expect(few.map((h) => h.word), all.take(2).map((h) => h.word));
    });
  });

  test('topByFrequency returns the head of the subtitle-corpus list', () async {
    final top = await provider.topByFrequency(5);

    expect(top, hasLength(5));
    expect(top.first.freqGlobal, 1);
    expect(top.map((l) => l.freqGlobal), orderedEquals([1, 2, 3, 4, 5]));
    expect(top.first.senses, isNotEmpty);
  });
}
