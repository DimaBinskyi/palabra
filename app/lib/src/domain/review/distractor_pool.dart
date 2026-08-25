/// The bundle, in memory, shaped for picking wrong answers.
///
/// Built ONCE per session and LAZILY — on the first review, not at app start,
/// because a user who opens the app to capture a word should not pay for a
/// review they are not having. It is three queries over 2920 lemmas, 5272
/// senses and 2850 conjugated forms: a handful of milliseconds and well under a
/// megabyte.
///
/// Distractors come from the BUNDLE rather than from the user's own deck for
/// three reasons that all point the same way: the bundle is always populated,
/// so multiple choice works on the very first review of a three-word deck; it
/// is byte-identical on every install, so a test can assert an exact option set
/// against the real shipped artifact; and a user-DB-only source simply cannot
/// supply three distractors early on. What the user's deck DOES contribute is a
/// scoring boost — see [userKnownKeys].
library;

import 'dart:math' show Random;

import 'package:flutter/foundation.dart' show immutable;

import '../../data/dictionary/bundled_dictionary.dart';
import '../../data/queries.dart' show lemmaKeyOf;
import '../srs/answer_match.dart';
import '../text/gloss_text.dart';
import '../text/text_fold.dart';

/// One bundle headword, with everything a distractor decision needs.
@immutable
class PoolEntry {
  const PoolEntry({
    required this.lemmaId,
    required this.word,
    required this.foldedWord,
    required this.language,
    required this.partOfSpeech,
    required this.posTags,
    required this.prefixKeys,
    required this.userKnown,
    this.gender,
    this.rank,
    this.displayGloss,
    this.displaySenseId,
  });

  final String lemmaId;

  /// The headword as written, accents intact.
  final String word;

  /// [word] through `foldEs`. Precomputed because the confusability check runs
  /// it against every candidate at every rung of the widening ladder.
  final String foldedWord;

  final String language;

  /// Raw, and possibly multi-valued (`adj|noun`) — the bundle inherits
  /// Wiktionary's open-ended tagging and forcing a closed enum would discard
  /// real data.
  final String partOfSpeech;

  /// [partOfSpeech] split on `|`.
  final Set<String> posTags;

  /// `m`, `f`, `c` or null.
  final String? gender;

  /// Subtitle-corpus rank — the one every bundle lemma carries, which is what
  /// makes [aroundRank] answerable for catalog words at all.
  final int? rank;

  /// The first gloss that survives `GlossText.isEmpty`, unshortened.
  ///
  /// Null for the 122 senses that ship unusable, each of which is its lemma's
  /// only sense. Such an entry can still be an ANSWER's twin (its prefix keys
  /// and POS still matter) but is never offered as an option.
  final String? displayGloss;

  /// The bundle sense id [displayGloss] came from — an [McOption] key.
  final String? displaySenseId;

  /// Coarse identity keys over ALL of this lemma's senses.
  ///
  /// The union, not just the displayed sense: 148 glosses in the bundle are
  /// shared by more than one lemma, and a distractor that means one of the
  /// answer word's OTHER senses is also "correct" to a learner's eye.
  final Set<String> prefixKeys;

  /// The user has a live learning unit on this lemma.
  final bool userKnown;

  /// `language|text|part_of_speech` — the dedupe key the bundle, the `lemmas`
  /// unique constraint and `DismissedLemmas` all share.
  String get lemmaKey =>
      lemmaKeyOf(language: language, text: word, partOfSpeech: partOfSpeech);

  /// Whether this entry may be shown as an option at all.
  bool get isOptionable => displayGloss != null;

  /// Content word or function word. See [posClassOf].
  String get posClass => posClassOf(posTags);

  @override
  String toString() => 'PoolEntry($lemmaId, $word, $partOfSpeech)';
}

/// Function words, for the coarse [posClassOf] bucket.
const _functionPosTags = {'prep', 'conj', 'particle', 'pron', 'det', 'article'};

/// Collapses Wiktionary's open-ended tagging into two buckets.
///
/// The next-to-last rung of the distractor ladder. It exists because `prep` has
/// 3 lemmas in the whole bundle, `conj` 2 and `particle` 2: an exact-tag match
/// cannot supply three distractors for any of them, and offering a noun against
/// `pero` is a worse question than offering `pues`.
String posClassOf(Set<String> posTags) =>
    posTags.any(_functionPosTags.contains) ? 'function' : 'content';

/// Every bundle lemma, indexed the four ways the exercise engine reads them.
class DistractorPool {
  /// Builds every index from [entries] in one pass.
  ///
  /// In the body rather than the initialiser list because both factories would
  /// otherwise repeat the same six lines, and two copies of an index build is
  /// how a test pool and a real pool come to disagree about which word a
  /// spelling resolves to.
  DistractorPool._({
    required this.entries,
    required this.userKnownKeys,
    Set<String> knownForms = const {},
  }) {
    _knownForms.addAll(knownForms);
    for (final entry in entries) {
      if (entry.isOptionable) optionable.add(entry);
      // First writer wins on the shared indexes: entries arrive most-frequent
      // first, so a collision resolves to the word a learner more likely meant.
      _byLemmaKey.putIfAbsent(entry.lemmaKey, () => entry);
      (_byFoldedWord[entry.foldedWord] ??= []).add(entry);
      final rank = entry.rank;
      if (rank != null) _byRank.putIfAbsent(rank, () => entry);
      _knownForms.add(entry.foldedWord);
    }
  }

  /// Live user lemmas at which the user-known boost switches on.
  ///
  /// Below it there are not enough owned words to fill a quota without the
  /// distractors becoming repetitive; above it, the boost fixes a real ru->es
  /// flaw — if the answer is always a word being learned and the distractors
  /// are always words never seen, familiarity alone identifies the answer.
  static const int userKnownBoostThreshold = 40;

  /// Every lemma in the bundle, ordered by frequency rank.
  final List<PoolEntry> entries;

  /// The subset that can be shown as an option: 2798 of the 2920.
  final List<PoolEntry> optionable = [];

  /// `language|text|part_of_speech` for every lemma the user has a live unit
  /// on, from `VocabularyRepository.capturedLemmaKeys()`.
  final Set<String> userKnownKeys;

  final Map<String, PoolEntry> _byLemmaKey = {};
  final Map<String, List<PoolEntry>> _byFoldedWord = {};
  final Map<int, PoolEntry> _byRank = {};

  /// Folded headwords AND folded conjugated forms.
  ///
  /// Backs `AnswerMatcher`'s typo guard: `haber` typed for `hacer` is one edit
  /// away and is emphatically not a slip of the thumb, and neither is `hablo`
  /// typed for `hablas`.
  final Set<String> _knownForms = {};

  /// Prefix key -> the Spanish words that carry it. Built on first use.
  Map<String, Set<String>>? _byPrefixKey;

  /// Reads the whole bundle into memory.
  ///
  /// Three queries, deliberately: 2920 per-lemma round trips to fetch senses
  /// would be the slow way to spend the same milliseconds.
  factory DistractorPool.fromBundle(
    BundledDictionary dictionary, {
    Set<String> userKnownKeys = const {},
  }) {
    final sensesByLemma = <String, List<_BundleSense>>{};
    for (final row in dictionary.db.select(
      'SELECT id, lemma_id, gloss FROM sense ORDER BY lemma_id, order_index',
    )) {
      (sensesByLemma[row['lemma_id'] as String] ??= []).add(
        _BundleSense(row['id'] as String, row['gloss'] as String),
      );
    }

    final entries = <PoolEntry>[];
    for (final row in dictionary.db.select(
      'SELECT id, text, language, part_of_speech, gender, freq_global '
      'FROM lemma ORDER BY freq_global IS NULL, freq_global, id',
    )) {
      final lemmaId = row['id'] as String;
      final word = row['text'] as String;
      final partOfSpeech = row['part_of_speech'] as String;
      final language = row['language'] as String;

      final prefixKeys = <String>{};
      String? displayGloss;
      String? displaySenseId;
      for (final sense in sensesByLemma[lemmaId] ?? const <_BundleSense>[]) {
        prefixKeys.addAll(GlossText.prefixKeys(sense.gloss));
        if (displayGloss == null && !GlossText.isEmpty(sense.gloss)) {
          displayGloss = sense.gloss;
          displaySenseId = sense.id;
        }
      }

      entries.add(
        PoolEntry(
          lemmaId: lemmaId,
          word: word,
          foldedWord: foldEs(word),
          language: language,
          partOfSpeech: partOfSpeech,
          posTags: partOfSpeech.split('|').where((t) => t.isNotEmpty).toSet(),
          prefixKeys: prefixKeys,
          gender: row['gender'] as String?,
          rank: row['freq_global'] as int?,
          displayGloss: displayGloss,
          displaySenseId: displaySenseId,
          userKnown: userKnownKeys.contains(
            lemmaKeyOf(
              language: language,
              text: word,
              partOfSpeech: partOfSpeech,
            ),
          ),
        ),
      );
    }

    return DistractorPool._(
      entries: entries,
      userKnownKeys: userKnownKeys,
      // Conjugated forms are known words too: `hablo` typed for `hablas` is a
      // different form of the same verb, not a slip of the thumb.
      knownForms: {
        for (final row in dictionary.db.select('SELECT form FROM conjugation'))
          foldEs(row['form'] as String),
      },
    );
  }

  /// A pool with no bundle behind it, for tests.
  factory DistractorPool.of(
    List<PoolEntry> entries, {
    Set<String> userKnownKeys = const {},
    Set<String> extraKnownForms = const {},
  }) => DistractorPool._(
    entries: entries,
    userKnownKeys: userKnownKeys,
    knownForms: extraKnownForms,
  );

  /// How many bundle lemmas the user has a live unit on.
  int get userKnownCount => entries.where((e) => e.userKnown).length;

  /// Whether the deck is big enough for the user-known quota to apply.
  bool get boostsUserKnown => userKnownKeys.length >= userKnownBoostThreshold;

  /// The bundle twin of a user lemma, by `language|text|part_of_speech`.
  PoolEntry? entryByKey(String key) => _byLemmaKey[key];

  /// Every bundle lemma spelled like [word] once accents are folded.
  ///
  /// The fallback path when the exact key misses — a manually captured word is
  /// stored with `part_of_speech = 'unknown'`, which matches nothing.
  List<PoolEntry> entriesSpelled(String word) =>
      _byFoldedWord[foldEs(word)] ?? const [];

  /// Optionable entries whose frequency rank is within [halfWidth] of [rank].
  ///
  /// Walks the rank index rather than scanning 2920 entries: the two narrow
  /// rungs of the widening ladder run on every question.
  Iterable<PoolEntry> aroundRank(int rank, int halfWidth) sync* {
    final from = rank - halfWidth < 1 ? 1 : rank - halfWidth;
    final to = rank + halfWidth;
    for (var r = from; r <= to; r++) {
      final entry = _byRank[r];
      if (entry != null && entry.isOptionable) yield entry;
    }
  }

  /// Whether [foldedWord] is a real Spanish word — headword or conjugated form.
  bool isKnownWord(String foldedWord) => _knownForms.contains(foldedWord);

  /// Spanish words that mean roughly what [gloss] means.
  ///
  /// Feeds `AnswerMatcher`'s synonym tier: a user who answers «pintor» to a
  /// card teaching «artista» has recalled a real word for the prompt, which is
  /// Hard rather than wrong. Keyed on `GlossText.prefixKeys`, so the aspect
  /// pairs Russian is full of («устранять»/«устранить») collapse together.
  ///
  /// The index is built on first use because typed answers are a minority of a
  /// session and most sessions never ask for it.
  Set<String> synonymsOfGloss(String gloss) {
    final index = _byPrefixKey ??= _buildPrefixIndex();
    final out = <String>{};
    for (final key in GlossText.prefixKeys(gloss)) {
      final words = index[key];
      if (words != null) out.addAll(words);
    }
    return out;
  }

  /// The matcher wired to this pool. Pass it wherever a typed answer is judged.
  AnswerMatcher get matcher =>
      AnswerMatcher(isKnownWord: isKnownWord, synonymsOfGloss: synonymsOfGloss);

  Map<String, Set<String>> _buildPrefixIndex() {
    final index = <String, Set<String>>{};
    for (final entry in optionable) {
      for (final key in entry.prefixKeys) {
        (index[key] ??= <String>{}).add(entry.word);
      }
    }
    return index;
  }
}

class _BundleSense {
  const _BundleSense(this.id, this.gloss);
  final String id;
  final String gloss;
}

/// A 32-bit FNV-1a hash of up to three inputs, for seeding a [Random].
///
/// `String.hashCode` is only stable within a single Dart run — Dart randomises
/// its string hash seed per isolate — so an option order derived from it would
/// change between launches and, worse, between a widget's first build and its
/// rebuild. This is the whole reason the exercise engine can promise that the
/// same (unit, session, question index) always yields the same screen.
///
/// 32 bits on purpose: `Random`'s seed only uses the low 32 anyway, and staying
/// inside them keeps the multiply exact on every platform.
int stableSeed(String a, [String? b, int? c]) {
  const offsetBasis = 0x811C9DC5;
  const prime = 0x01000193;
  const mask = 0xFFFFFFFF;

  var hash = offsetBasis;

  void mixByte(int byte) {
    hash = ((hash ^ byte) * prime) & mask;
  }

  void mixString(String s) {
    for (final unit in s.codeUnits) {
      mixByte(unit & 0xFF);
      mixByte((unit >> 8) & 0xFF);
    }
    // A separator, so that seed('ab', 'c') and seed('a', 'bc') differ. Without
    // it, two units whose ids run together would share a shuffle.
    mixByte(0x1F);
  }

  mixString(a);
  if (b != null) mixString(b);
  if (c != null) {
    for (var shift = 0; shift < 32; shift += 8) {
      mixByte((c >> shift) & 0xFF);
    }
  }
  return hash;
}
