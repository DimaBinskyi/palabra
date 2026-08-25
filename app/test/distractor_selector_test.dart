import 'dart:math' show Random;

import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/review/distractor_pool.dart';
import 'package:palabra/src/domain/review/distractor_selector.dart';
import 'package:palabra/src/domain/text/gloss_text.dart';

/// The distractor engine, run against the REAL shipped bundle.
///
/// Nothing here is mocked, because the guarantee being tested is about that
/// artifact: 2920 lemmas of which `prep` has 3, `conj` 2 and `particle` 2, and
/// 148 glosses shared by more than one lemma. A synthetic pool would pass every
/// one of these tests while the shipped app offered `pero` three nouns.
void main() {
  late BundledDictionary dictionary;
  late DistractorPool pool;
  late DistractorSelector selector;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
    pool = DistractorPool.fromBundle(dictionary);
    selector = DistractorSelector(pool);
  });

  tearDownAll(() => dictionary.dispose());

  DistractorTarget targetFor(PoolEntry entry) => DistractorTarget.resolve(
    pool: pool,
    word: entry.word,
    language: entry.language,
    partOfSpeech: entry.partOfSpeech,
    gloss: entry.displayGloss,
  );

  group('the pool', () {
    test('is the whole bundle, with the unusable senses marked', () {
      expect(pool.entries, hasLength(9000));
      // Bundle v3: only 1 sense ships unusable (`drama`'s only sense, the
      // Wiktionary artifact `[[]]`) — down from 122 in bundle v2, since
      // `ai_fill_v3.tsv` filled the 121 that were literally empty. That one
      // lemma can never be an OPTION — while remaining a perfectly valid
      // answer whose other senses (it has none) would still be rejected
      // against.
      expect(pool.optionable, hasLength(8999));
      expect(
        pool.entries.where((e) => !e.isOptionable).map((e) => e.lemmaId),
        hasLength(1),
      );
    });

    test('knows a real Spanish word from a slip of the thumb', () {
      expect(pool.isKnownWord('hacer'), isTrue);
      expect(pool.isKnownWord('haber'), isTrue);
      // A conjugated form, which is why the typo tier must not forgive `hablo`
      // typed for `hablas`.
      expect(pool.isKnownWord('hablo'), isTrue);
      expect(pool.isKnownWord('hablsa'), isFalse);
    });

    test('resolves a user lemma to its bundle twin, even without a POS', () {
      // A manual capture is stored with `part_of_speech = 'unknown'`, which
      // matches no bundle key; without the folded-spelling fallback its
      // distractors would be rejected against one sense instead of all of them.
      final target = DistractorTarget.resolve(
        pool: pool,
        word: 'CASA',
        language: 'es',
        partOfSpeech: 'unknown',
        gloss: 'дом',
      );

      expect(target.lemmaId, isNotNull);
      expect(target.posTags, contains('noun'));
      expect(target.rank, isNotNull);
      expect(target.prefixKeys, contains('дом'));
    });

    test(
      'a catalog-only target (no textbook rank) still gets rung-0 '
      'candidates',
      () {
        // The bug this fixes: `target.rank` used to be null for every one of
        // the 6080 bundle lemmas the retired textbook rank never covered, so
        // rung 0 short-circuited to `const []` for all of them. `freq_global`
        // covers the whole bundle, so a catalog-only word now has a real rank
        // and a real narrow band to draw from.
        final row = dictionary.db
            .select(
              "SELECT text, part_of_speech FROM lemma WHERE frequency_rank "
              "IS NULL AND freq_global IS NOT NULL AND part_of_speech LIKE "
              "'%noun%' ORDER BY freq_global LIMIT 1",
            )
            .single;

        final target = DistractorTarget.resolve(
          pool: pool,
          word: row['text'] as String,
          language: 'es',
          partOfSpeech: row['part_of_speech'] as String,
        );

        expect(target.rank, isNotNull);
        final rung0 = pool
            .aroundRank(target.rank!, DistractorSelector.frequencyBands[0])
            .where((e) => e.lemmaId != target.lemmaId)
            .where((e) => e.posTags.any(target.posTags.contains));
        expect(rung0, isNotEmpty);
      },
    );
  });

  group('the widening ladder', () {
    test('finds three distractors for every lemma in the bundle', () {
      // The ladder is not optional and this is the test that says so: `prep`
      // has 3 lemmas in the whole bundle, `conj` 2 and `particle` 2, so the
      // part-of-speech rung physically cannot supply three for any of them.
      final failures = <String>[];

      for (final entry in pool.entries) {
        final target = targetFor(entry);
        for (final mode in DistractorMode.values) {
          final chosen = selector.select(
            target: target,
            mode: mode,
            random: Random(stableSeed(entry.lemmaId, mode.name)),
          );
          if (chosen == null || chosen.length != 3) {
            failures.add('${entry.word} (${entry.partOfSpeech}, ${mode.name})');
          }
        }
      }

      expect(failures, isEmpty);
    });

    test('reaches past the tag rung for the three-lemma parts of speech', () {
      final particle = pool.entries.firstWhere(
        (e) => e.partOfSpeech == 'particle',
      );
      final chosen = selector.select(
        target: targetFor(particle),
        mode: DistractorMode.recognition,
        random: Random(7),
      );

      expect(chosen, isNotNull);
      expect(chosen, hasLength(3));
      // Two particles exist in total, so at least one option had to come from
      // the wider function-word class.
      expect(
        chosen!.where((e) => e.posTags.contains('particle')).length,
        lessThan(3),
      );
    });

    test('canSupply agrees with what select actually does', () {
      for (final entry in pool.entries.take(400)) {
        final target = targetFor(entry);
        for (final mode in DistractorMode.values) {
          expect(
            selector.canSupply(target: target, mode: mode),
            isTrue,
            reason: '${entry.word} (${mode.name})',
          );
        }
      }
    });
  });

  group('the hard filters', () {
    test('no distractor means what any sense of the answer means', () {
      // 148 glosses in the bundle are shared by more than one lemma, and the
      // rejection is against ALL of the answer lemma's senses, not just the one
      // being asked about: a distractor meaning one of the word's OTHER senses
      // is also "correct" to a learner's eye.
      for (final entry in pool.optionable.take(1200)) {
        final target = targetFor(entry);
        for (final mode in DistractorMode.values) {
          final chosen = selector.select(
            target: target,
            mode: mode,
            random: Random(stableSeed(entry.lemmaId, mode.name)),
          )!;
          for (final distractor in chosen) {
            expect(
              distractor.prefixKeys.intersection(target.prefixKeys),
              isEmpty,
              reason:
                  '${entry.word} was offered ${distractor.word}, which shares '
                  'a meaning with it',
            );
            expect(distractor.lemmaId, isNot(entry.lemmaId));
            expect(distractor.displayGloss, isNotNull);
          }
        }
      }
    });

    test('production options are never one edit apart', () {
      // `esta` and `está` as two options is a trick, not a test — and the rule
      // covers the answer as well, because the answer is one of the four.
      for (final entry in pool.optionable.take(1200)) {
        final target = targetFor(entry);
        final chosen = selector.select(
          target: target,
          mode: DistractorMode.production,
          random: Random(stableSeed(entry.lemmaId, 'production')),
        )!;
        final words = [entry.word, for (final d in chosen) d.word];
        for (var i = 0; i < words.length; i++) {
          for (var j = i + 1; j < words.length; j++) {
            expect(
              isConfusableSpelling(words[i], words[j]),
              isFalse,
              reason: '${words[i]} / ${words[j]} are one edit apart',
            );
          }
        }
      }
    });

    test('part of speech matches for well over 95% of distractors', () {
      var matched = 0;
      var total = 0;

      for (final entry in pool.optionable) {
        final target = targetFor(entry);
        final chosen = selector.select(
          target: target,
          mode: DistractorMode.recognition,
          random: Random(stableSeed(entry.lemmaId, 'pos')),
        )!;
        for (final distractor in chosen) {
          total++;
          if (distractor.posTags.any(target.posTags.contains)) matched++;
        }
      }

      expect(matched / total, greaterThanOrEqualTo(0.95));
    });
  });

  group('determinism', () {
    test('the same seed produces the same options, every time', () {
      final target = targetFor(
        pool.entries.firstWhere((e) => e.word == 'casa'),
      );

      List<String> pick(int seed) => [
        for (final entry in selector.select(
          target: target,
          mode: DistractorMode.recognition,
          random: Random(seed),
        )!)
          entry.lemmaId,
      ];

      expect(pick(12345), pick(12345));
      // A different seed must actually change something, or "deterministic"
      // would be indistinguishable from "constant".
      final seen = {for (var seed = 0; seed < 40; seed++) pick(seed).join()};
      expect(seen.length, greaterThan(1));
    });

    test('stableSeed does not collide on a shifted separator', () {
      // The whole reason this is FNV-1a with a separator byte and not
      // `String.hashCode`: the latter is re-seeded per isolate, so an option
      // order derived from it would change between launches.
      expect(stableSeed('ab', 'c'), isNot(stableSeed('a', 'bc')));
      expect(
        stableSeed('unit', 'session', 1),
        stableSeed('unit', 'session', 1),
      );
      expect(
        stableSeed('unit', 'session', 1),
        isNot(stableSeed('unit', 'session', 2)),
      );
      expect(stableSeed('unit'), isNot(stableSeed('unit', '')));
      for (var i = 0; i < 200; i++) {
        final seed = stableSeed('unit-$i', 'session', i);
        expect(seed, greaterThanOrEqualTo(0));
        expect(seed, lessThanOrEqualTo(0xFFFFFFFF));
      }
    });
  });

  group('the user-known boost', () {
    test('gives at least two of three once the deck is big enough', () {
      // In ru→es, if the answer is always a word being learned and the
      // distractors are always words never seen, familiarity alone identifies
      // the answer. The boost is what closes that.
      final owned = {
        for (final entry in pool.entries.take(300)) entry.lemmaKey,
      };
      final boosted = DistractorPool.fromBundle(
        dictionary,
        userKnownKeys: owned,
      );
      final boostedSelector = DistractorSelector(boosted);

      expect(boosted.boostsUserKnown, isTrue);

      var checked = 0;
      for (final entry in boosted.entries.skip(20).take(120)) {
        final chosen = boostedSelector.select(
          target: DistractorTarget.resolve(
            pool: boosted,
            word: entry.word,
            language: entry.language,
            partOfSpeech: entry.partOfSpeech,
            gloss: entry.displayGloss,
          ),
          mode: DistractorMode.production,
          random: Random(stableSeed(entry.lemmaId, 'boost')),
        )!;
        expect(
          chosen.where((e) => e.userKnown).length,
          greaterThanOrEqualTo(2),
          reason: 'only ${chosen.map((e) => e.word)} for ${entry.word}',
        );
        // One slot is deliberately left for a word the user has never met:
        // four familiar options would be a different question again.
        checked++;
      }
      expect(checked, 120);
    });

    test('stays off below the threshold, so a new deck is not repetitive', () {
      final owned = {for (final entry in pool.entries.take(10)) entry.lemmaKey};
      final small = DistractorPool.fromBundle(dictionary, userKnownKeys: owned);

      expect(small.boostsUserKnown, isFalse);
      expect(small.userKnownCount, 10);

      final entry = small.entries.firstWhere((e) => e.word == 'casa');
      final chosen = DistractorSelector(small).select(
        target: DistractorTarget.resolve(
          pool: small,
          word: entry.word,
          language: entry.language,
          partOfSpeech: entry.partOfSpeech,
          gloss: entry.displayGloss,
        ),
        mode: DistractorMode.recognition,
        random: Random(3),
      )!;
      expect(chosen, hasLength(3));
    });
  });

  group('option text', () {
    test('every distractor renders through GlossText.display', () {
      // Not a formatting preference: a raw Wiktionary gloss runs to 187
      // characters, and a 187-character option next to three short ones is
      // answerable without knowing the word.
      final target = targetFor(
        pool.entries.firstWhere((e) => e.word == 'casa'),
      );
      final chosen = selector.select(
        target: target,
        mode: DistractorMode.recognition,
        random: Random(99),
      )!;

      for (final entry in chosen) {
        final display = GlossText.display(entry.displayGloss!);
        expect(display, isNotEmpty);
        expect(display.length, lessThanOrEqualTo(42));
      }
    });

    test('the reject callback is the caller\'s last word', () {
      final target = targetFor(
        pool.entries.firstWhere((e) => e.word == 'casa'),
      );
      final banned = <String>{};
      final chosen = selector.select(
        target: target,
        mode: DistractorMode.recognition,
        random: Random(5),
        reject: (entry) => !banned.add(GlossText.display(entry.displayGloss!)),
      )!;

      final texts = [
        for (final e in chosen) GlossText.display(e.displayGloss!),
      ];
      expect(texts.toSet(), hasLength(texts.length));
    });
  });
}
