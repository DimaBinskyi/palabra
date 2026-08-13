import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/domain/text/gloss_text.dart';

/// Every gloss below is a real row shape from the shipped bundle, so these are
/// the cases the MC builder and the word card actually meet.
void main() {
  group('variants', () {
    test('splits on semicolons and then commas', () {
      expect(GlossText.variants('делать, производить; создавать, творить'), [
        'делать',
        'производить',
        'создавать',
        'творить',
      ]);
    });

    test('leaves separators inside a parenthetical alone', () {
      // Splitting here would produce «число пи (приблизительно 3» — nonsense
      // offered as an answer.
      expect(
        GlossText.variants(
          'матем. число пи (приблизительно 3,1415; иррациональное число)',
        ),
        ['матем. число пи (приблизительно 3,1415; иррациональное число)'],
      );
    });

    test('drops empty fragments instead of returning blanks', () {
      expect(GlossText.variants(''), isEmpty);
      expect(GlossText.variants('  ; , '), isEmpty);
      expect(GlossText.variants('дом,'), ['дом']);
    });
  });

  group('display', () {
    test('shows at most two variants', () {
      expect(
        GlossText.display('делать, производить; создавать, творить'),
        'делать, производить',
      );
      expect(GlossText.display('дом'), 'дом');
    });

    test('caps length on a word boundary and marks the cut', () {
      const long =
          'вспомогательный глагол для образования сложных времен '
          '(He visto - сложное прошедшее время Pretérito Perfecto).';

      final shown = GlossText.display(long);

      expect(shown.length, lessThanOrEqualTo(42));
      expect(shown, endsWith('…'));
      expect(shown, 'вспомогательный глагол для образования…');
    });

    test('applies identical caps to the correct option and its distractors', () {
      // The anti-tell contract: every option in a multiple-choice question goes
      // through this call with these defaults, the correct one included. A raw
      // 187-character gloss beside three short distractors is answerable
      // without knowing the word at all.
      const correct =
          'истор., юр. консенсуальный договор, по которому кто-либо передает '
          'другому лицу, обычно на три поколения, полезное право собственности '
          'на что-либо посредством определенной платы или пенсии';
      const distractors = [
        'дом',
        'кожа (материал)',
        'иметь (что-либо); владеть, обладать, располагать (чем-либо)',
      ];

      expect(correct.length, greaterThan(42), reason: 'the raw gloss is huge');

      for (final option in [correct, ...distractors]) {
        final shown = GlossText.display(option);
        expect(shown.length, lessThanOrEqualTo(42));
        expect(GlossText.variants(shown).length, lessThanOrEqualTo(2));
      }
    });

    test('honours custom caps', () {
      const gloss = 'делать, производить; создавать, творить';

      expect(GlossText.display(gloss, maxVariants: 1), 'делать');
      expect(
        GlossText.display(gloss, maxVariants: 4, maxChars: 12).length,
        lessThanOrEqualTo(12),
      );
      expect(GlossText.display('', maxChars: 10), '');
    });
  });

  group('prefixKeys', () {
    test('strips a leading domain label', () {
      expect(GlossText.prefixKeys('юр. расследование'), {'рассл'});
      expect(GlossText.prefixKeys('перен. значение'), {'значе'});
    });

    test('strips a parenthetical', () {
      expect(GlossText.prefixKeys('кожа (материал)'), {'кожа'});
      expect(GlossText.prefixKeys('иметь (что-либо)'), {'иметь'});
    });

    test('drops a label list without keying on its debris', () {
      // Splitting «перен., разг. доживать» on the comma leaves a bare «перен.»
      // that must not become a key of its own.
      expect(GlossText.prefixKeys('перен., разг. доживать; достигать'), {
        'дожив',
        'дости',
      });
    });

    test('drops "что-либо" fillers', () {
      expect(GlossText.prefixKeys('чью-либо вещь'), {'вещь'});
      expect(GlossText.prefixKeys('какой-либо дом'), {'дом'});
    });

    test('aspect pairs share a key', () {
      // The reason keys are five characters: offering «устранять» as a
      // distractor for «устранить» is a question with two right answers.
      expect(
        GlossText.prefixKeys('устранять')
            .intersection(GlossText.prefixKeys('устранить')),
        isNotEmpty,
      );
      expect(
        GlossText.prefixKeys('дом')
            .intersection(GlossText.prefixKeys('домашний')),
        isEmpty,
      );
    });

    test('yo and ye key the same', () {
      expect(GlossText.prefixKeys('Счёты'), GlossText.prefixKeys('счеты'));
    });

    test('keys every variant, not only the first', () {
      expect(GlossText.prefixKeys('делать, производить; создавать'), {
        'делат',
        'произ',
        'созда',
      });
    });

    test('an unusable gloss has no keys', () {
      expect(GlossText.prefixKeys(''), isEmpty);
      expect(GlossText.prefixKeys('[[]]'), isEmpty);
    });
  });

  group('isEmpty', () {
    test('catches the glosses that cannot be asked about', () {
      // 121 senses ship literally empty and one is this Wiktionary artifact.
      expect(GlossText.isEmpty(''), isTrue);
      expect(GlossText.isEmpty('   '), isTrue);
      expect(GlossText.isEmpty('[[]]'), isTrue);
      expect(GlossText.isEmpty('(что-либо)'), isTrue);
      expect(GlossText.isEmpty('юр.'), isTrue);
    });

    test('a real gloss is never empty, however short', () {
      expect(GlossText.isEmpty('дом'), isFalse);
      expect(GlossText.isEmpty('юр. расследование'), isFalse);
      expect(GlossText.isEmpty('делать, производить'), isFalse);
    });
  });
}
