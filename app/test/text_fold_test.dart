import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/domain/text/text_fold.dart';

/// These three functions are the app's only definition of "the same word", so
/// the cases below are contracts other code is allowed to rely on, not
/// examples.
void main() {
  group('foldEs', () {
    test('lowercases and strips vowel accents', () {
      expect(foldEs('Está'), 'esta');
      expect(foldEs('CAFÉ'), 'cafe');
      expect(foldEs('pingüino'), 'pinguino');
      expect(foldEs('canción'), 'cancion');
    });

    test('never folds n-tilde', () {
      // The trap of this language pair: `año` (year) vs `ano` (anus). Folding
      // it would teach the mistake instead of catching it.
      expect(foldEs('año'), 'año');
      expect(foldEs('AÑO'), 'año');
      expect(foldEs('año'), isNot(foldEs('ano')));
      expect(foldEs('mañana'), 'mañana');
    });

    test('leaves text with nothing to fold alone, and is idempotent', () {
      expect(foldEs('casa'), 'casa');
      expect(foldEs(''), '');
      expect(foldEs(foldEs('Está año')), foldEs('Está año'));
    });
  });

  group('foldRu', () {
    test('lowercases and folds yo to ye', () {
      expect(foldRu('Счёт'), 'счет');
      expect(foldRu('ЁЖ'), 'еж');
      expect(foldRu('счет'), foldRu('счёт'));
    });

    test('leaves short-i alone', () {
      // `й` is a letter, not a diacritic: `мой` and `мои` are different words.
      expect(foldRu('Мой'), 'мой');
      expect(foldRu('мой'), isNot(foldRu('мои')));
    });
  });

  group('normalizeAnswer', () {
    test('trims, collapses whitespace and lowercases', () {
      expect(normalizeAnswer('  La Casa '), 'casa');
      expect(normalizeAnswer('la    casa'), 'casa');
      expect(normalizeAnswer('\tEl  Hombre\n'), 'hombre');
    });

    test('strips punctuation at both ends', () {
      // Spanish opens with `¡¿`, so edge punctuation is not only trailing.
      expect(normalizeAnswer('¿Qué?'), 'qué');
      expect(normalizeAnswer('¡Hola!'), 'hola');
      expect(normalizeAnswer('casa.'), 'casa');
      expect(normalizeAnswer('casa;'), 'casa');
    });

    test('keeps accents, because the matcher grades them separately', () {
      // If this folded, `AnswerMatch.accentOnly` could never be reached and a
      // missing accent would silently count as exact.
      expect(normalizeAnswer('Está'), 'está');
      expect(normalizeAnswer('está'), isNot(normalizeAnswer('esta')));
    });

    test('drops a leading article the expected answer does not have', () {
      expect(normalizeAnswer('la casa', expected: 'casa'), 'casa');
      expect(normalizeAnswer('El Hombre', expected: 'hombre'), 'hombre');
      expect(normalizeAnswer('unas casas', expected: 'casas'), 'casas');
    });

    test('keeps the article when the card is teaching it', () {
      const expected = 'el agua';
      expect(normalizeAnswer('El Agua', expected: expected), 'el agua');
      // Both sides normalise with the same `expected`, so the rule applies
      // symmetrically and the comparison stays honest.
      expect(
        normalizeAnswer(expected, expected: expected),
        normalizeAnswer('  el   agua ', expected: expected),
      );
    });

    test('never strips an answer away to nothing', () {
      // `la` is itself a word a card can ask for.
      expect(normalizeAnswer('La'), 'la');
      expect(normalizeAnswer('un'), 'un');
      expect(normalizeAnswer('   '), '');
      expect(normalizeAnswer('...'), '');
    });

    test('only strips an article that is a whole word', () {
      expect(normalizeAnswer('lavar'), 'lavar');
      expect(normalizeAnswer('una vez', expected: 'vez'), 'vez');
      expect(normalizeAnswer('unavez'), 'unavez');
    });
  });
}
