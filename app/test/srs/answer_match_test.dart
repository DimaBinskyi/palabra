import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/srs/answer_match.dart';
import 'package:palabra/src/domain/text/gloss_text.dart';
import 'package:palabra/src/domain/text/text_fold.dart';

/// Runs against the REAL shipped bundle, not a fixture.
///
/// The known-word guard is only as good as the vocabulary behind it: whether
/// `haber` counts as "a real word you typed instead of `hacer`" is a fact about
/// the 2920 lemmas and 2850 conjugated forms users actually get. A stub would
/// let the guard pass while being wrong on every real device.
void main() {
  late BundledDictionary bundle;
  late AnswerMatcher matcher;

  /// The matcher with both seams unwired — what the tolerance rules do on their
  /// own, with no data behind them.
  const bare = AnswerMatcher();

  setUpAll(() {
    bundle = BundledDictionary.fromFile('assets/dictionary/dictionary.sqlite');

    // Every headword and every conjugated form, folded — the same folding the
    // matcher compares with.
    final known = <String>{
      for (final row in bundle.db.select('SELECT text FROM lemma'))
        foldEs(row['text'] as String),
      for (final row in bundle.db.select('SELECT form FROM conjugation'))
        foldEs(row['form'] as String),
    };

    // The gloss-prefix-key index the synonym tier is specified against: a
    // candidate qualifies when any of its `GlossText.prefixKeys` meets any key
    // of the prompt gloss. Built once here; in the app this lives in the
    // distractor pool, which owns the bundle.
    final byKey = <String, Set<String>>{};
    final senses = bundle.db.select(
      'SELECT l.text AS word, s.gloss AS gloss '
      'FROM sense s JOIN lemma l ON l.id = s.lemma_id',
    );
    for (final row in senses) {
      final word = row['word'] as String;
      for (final key in GlossText.prefixKeys(row['gloss'] as String)) {
        (byKey[key] ??= <String>{}).add(word);
      }
    }

    matcher = AnswerMatcher(
      isKnownWord: known.contains,
      synonymsOfGloss: (gloss) => {
        for (final key in GlossText.prefixKeys(gloss)) ...?byKey[key],
      },
    );
  });

  tearDownAll(() => bundle.dispose());

  group('exact', () {
    test('identical after normalisation', () {
      expect(matcher.match('casa', 'casa'), AnswerMatch.exact);
      expect(matcher.match('  Casa. ', 'casa'), AnswerMatch.exact);
      expect(matcher.match('la casa', 'casa'), AnswerMatch.exact);
      expect(matcher.match('¡Hola!', 'hola'), AnswerMatch.exact);
    });

    test('an article the card is teaching is still required', () {
      // Both sides normalise with the same `expected`, so the rule is
      // symmetric: «el agua» keeps its article on both sides.
      expect(matcher.match('el agua', 'el agua'), AnswerMatch.exact);
      expect(matcher.match('agua', 'el agua'), isNot(AnswerMatch.exact));
    });

    test('an empty answer is wrong, never a match', () {
      expect(matcher.match('', 'casa'), AnswerMatch.wrong);
      expect(matcher.match('   ', 'casa'), AnswerMatch.wrong);
      expect(matcher.match('...', 'casa'), AnswerMatch.wrong);
    });
  });

  group('accentOnly', () {
    test('a missing vowel accent is its own tier', () {
      expect(matcher.match('cafe', 'café'), AnswerMatch.accentOnly);
      expect(matcher.match('CAFE', 'café'), AnswerMatch.accentOnly);
      expect(matcher.match('cancion', 'canción'), AnswerMatch.accentOnly);
      // And the other way round: an accent the answer does not want.
      expect(matcher.match('cásá', 'casa'), AnswerMatch.accentOnly);
    });

    test('a verb form graded on its accent is still only accentOnly', () {
      // `hablo` (I speak) vs `habló` (he spoke) is a real meaning difference,
      // and the tier says so — but the GRADE stays Hard everywhere, including
      // conjugation drills. Hardening it to Again in one exercise type would
      // contradict the locked "typo/accent tolerance counts as Hard" rule; the
      // right fix, if drills ever need precision, is to stop offering accent
      // tolerance there at all.
      expect(matcher.match('hablo', 'habló'), AnswerMatch.accentOnly);
      expect(matcher.match('habló', 'hablo'), AnswerMatch.accentOnly);
    });
  });

  group('typo', () {
    test('one edit in a long enough word that is not itself a word', () {
      expect(matcher.match('desayuner', 'desayunar'), AnswerMatch.typo);
      expect(matcher.match('desayunr', 'desayunar'), AnswerMatch.typo);
      expect(matcher.match('desayunarr', 'desayunar'), AnswerMatch.typo);
    });

    test('a transposition counts as one edit, not two', () {
      // Two thumbs in the wrong order is one slip.
      expect(matcher.match('desaynuar', 'desayunar'), AnswerMatch.typo);
    });

    test('two edits are not a typo', () {
      expect(matcher.match('desayunerr', 'desayunar'), AnswerMatch.wrong);
    });

    test('REFUSED in short words, where one letter is a different word', () {
      // Measured on the SHORTER side. Spanish is dense here and "one character
      // off" stops being a slip of the thumb.
      expect(matcher.match('ser', 'ver'), AnswerMatch.wrong);
      expect(matcher.match('sol', 'sal'), AnswerMatch.wrong);
      expect(matcher.match('sur', 'sal'), AnswerMatch.wrong);
      expect(matcher.match('cosa', 'casa'), AnswerMatch.wrong);
      // `pero` is four letters, so the length rule settles this one before the
      // known-word guard is ever consulted — which is what this case actually
      // proves now: in bundle v3 `pero` is itself a headword (rank 29 by
      // global frequency, appended by `inventory.py` — it was not among
      // bundle v2's 2920), so if the length rule did not fire first, the
      // known-word guard would wave the typo through instead of refusing it.
      expect(bundle.findLemma('pero', language: 'es'), isNotNull);
      expect(matcher.match('pero', 'perro'), AnswerMatch.wrong);
    });

    test('REFUSED when the single edit is n-tilde', () {
      // The most famous trap of this language pair. Forgiving it would teach
      // the mistake rather than catch it.
      expect(matcher.match('ano', 'año'), AnswerMatch.wrong);
      expect(matcher.match('sueno', 'sueño'), AnswerMatch.wrong);
      expect(matcher.match('bano', 'baño'), AnswerMatch.wrong);
      // Length is not what saves the long ones.
      expect('sueno'.length, greaterThanOrEqualTo(AnswerMatcher.minTypoLength));
    });

    test('REFUSED when what you typed is itself a real Spanish word', () {
      // If the string you typed is a word, you recalled the WRONG word; you did
      // not mistype this one. All of these are one edit apart and all of them
      // are in the shipped bundle.
      expect(matcher.match('haber', 'hacer'), AnswerMatch.wrong);
      expect(matcher.match('hacer', 'haber'), AnswerMatch.wrong);
      expect(matcher.match('poner', 'poder'), AnswerMatch.wrong);
      expect(matcher.match('llevar', 'llegar'), AnswerMatch.wrong);
    });

    test('the known-word guard is the callback, not the tolerance rule', () {
      // Same input, no vocabulary behind the matcher: it degrades to a plain
      // edit-distance typo. That is what makes the seam worth having — and what
      // proves the guard above is doing real work.
      expect(bare.match('haber', 'hacer'), AnswerMatch.typo);
      expect(bare.match('desayuner', 'desayunar'), AnswerMatch.typo);
      // The rules that need no data still hold.
      expect(bare.match('ano', 'año'), AnswerMatch.wrong);
      expect(bare.match('ser', 'ver'), AnswerMatch.wrong);
    });

    test('a conjugated form counts as a real word too', () {
      // 2850 forms ship alongside the headwords, and `hablas` is as much a word
      // the user might have meant as `hablar` is.
      expect(matcher.match('hablas', 'hablar'), AnswerMatch.wrong);
    });
  });

  group('synonym', () {
    test('a different word for the same prompt gloss', () {
      // «ветер» is glossed on both `aire` and `viento` in the bundle. Asked for
      // one and given the other, the user is not wrong — they are worth Hard,
      // not Again.
      expect(
        matcher.match('aire', 'viento', promptGloss: 'ветер'),
        AnswerMatch.synonym,
      );
      expect(
        matcher.match('viento', 'aire', promptGloss: 'ветер'),
        AnswerMatch.synonym,
      );
    });

    test('unreachable without the prompt gloss or the index', () {
      expect(matcher.match('aire', 'viento'), AnswerMatch.wrong);
      expect(
        matcher.match('aire', 'viento', promptGloss: ''),
        AnswerMatch.wrong,
      );
      expect(
        bare.match('aire', 'viento', promptGloss: 'ветер'),
        AnswerMatch.wrong,
      );
    });

    test('an unrelated word is still wrong, gloss or no gloss', () {
      expect(
        matcher.match('queso', 'viento', promptGloss: 'ветер'),
        AnswerMatch.wrong,
      );
    });

    test('the tiers stay in order: exact and accent outrank synonym', () {
      // `viento` is its own synonym set member; it must not be demoted.
      expect(
        matcher.match('viento', 'viento', promptGloss: 'ветер'),
        AnswerMatch.exact,
      );
      expect(
        matcher.match('cafe', 'café', promptGloss: 'кофе'),
        AnswerMatch.accentOnly,
      );
    });
  });
}
