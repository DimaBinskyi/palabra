import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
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

  Future<dynamic> lookup(String word) =>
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

  test('a verb carries its six presente forms', () async {
    final result = await lookup('hablar');

    expect(result!.conjugations, hasLength(6));
    expect(result.conjugations.map((c) => c.form), contains('hablo'));
    // Ordered sg 1-3 then pl 1-3, so the UI can render a conjugation table
    // without sorting it itself.
    expect(result.conjugations.first.pronoun, 'yo');
    expect(result.conjugations.last.pronoun, 'ellos/ellas');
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
    expect(
      await provider.lookup('hacer', lang: 'es', glossLang: 'en'),
      isNull,
    );
    expect(
      await provider.lookup('hacer', lang: 'fr', glossLang: 'ru'),
      isNull,
    );
  });

  test('accent folding keeps n-tilde distinct', () {
    // Folding it would merge `año` and `ano`.
    expect(BundledDictionary.foldAccents('AÑO'), 'año');
    expect(BundledDictionary.foldAccents('está'), 'esta');
  });
}
