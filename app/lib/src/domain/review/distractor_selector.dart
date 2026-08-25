/// Picks the wrong answers.
///
/// Three hard filters and a widening ladder. The filters are what make a
/// multiple-choice question a test rather than a puzzle; the ladder is what
/// makes it work for `pero` as well as for `casa`, and it is not optional —
/// `prep` has 3 lemmas in the whole bundle, `conj` 2 and `particle` 2, so an
/// exact part-of-speech match physically cannot supply three distractors for
/// any of them.
///
/// Everything here is pure and takes its [Random] from the caller: the same
/// seed must always produce the same option list, or a widget rebuild would
/// reshuffle the options under the user's finger mid-question.
library;

import 'dart:math' show Random;

import 'package:flutter/foundation.dart' show immutable;

import '../../data/queries.dart' show lemmaKeyOf;
import '../text/gloss_text.dart';
import '../text/text_fold.dart';
import 'distractor_pool.dart';

/// Which side of the card the options are on.
enum DistractorMode {
  /// Options are Russian glosses — es→ru multiple choice, and listening.
  recognition,

  /// Options are Spanish words — ru→es multiple choice, and a cloze at the
  /// stages where it is still a choice.
  production,
}

/// The answer a distractor must not be confusable with.
///
/// Deliberately not a `ReviewCandidate`: the answer may be a word the user
/// typed in themselves that the bundle has never heard of, and the selector's
/// rules are about strings and tags, not about learning units.
@immutable
class DistractorTarget {
  const DistractorTarget({
    required this.word,
    required this.foldedWord,
    required this.posTags,
    required this.prefixKeys,
    this.lemmaId,
    this.rank,
  });

  /// The Spanish surface being taught.
  final String word;

  final String foldedWord;

  /// The bundle lemma id, when the answer has a twin in the bundle.
  final String? lemmaId;

  final Set<String> posTags;

  /// Coarse identity keys for EVERY sense of the answer's lemma, not only the
  /// one being asked about.
  ///
  /// A distractor is rejected when any of its keys meets any of these. 148
  /// glosses in the bundle are shared by more than one lemma, so this is not
  /// theoretical — and a distractor that means one of the word's OTHER senses
  /// is also "correct" to a learner's eye, which makes it the cruellest kind of
  /// wrong option.
  final Set<String> prefixKeys;

  /// Subtitle-corpus rank (`freq_global`). Drives the two narrow rungs of the
  /// ladder. Null for a user-only word.
  final int? rank;

  String get posClass => posClassOf(posTags);

  /// Builds the target for one card, pulling in whatever the bundle knows.
  ///
  /// The bundle twin matters even when the word was captured by hand: the user
  /// database holds only the sense being learned, and the rejection rule needs
  /// ALL of the lemma's senses. Resolution is by the shared
  /// `language|text|part_of_speech` key first and by folded spelling second,
  /// because a manual capture is stored with `part_of_speech = 'unknown'` and
  /// would otherwise never find its twin.
  factory DistractorTarget.resolve({
    required DistractorPool pool,
    required String word,
    required String language,
    required String partOfSpeech,
    String? gloss,
  }) {
    final tags = partOfSpeech
        .split('|')
        .where((t) => t.isNotEmpty && t != 'unknown')
        .toSet();

    final twin =
        pool.entryByKey(
          lemmaKeyOf(
            language: language,
            text: word,
            partOfSpeech: partOfSpeech,
          ),
        ) ??
        _spelledLike(pool, word, tags);

    final keys = <String>{
      if (gloss != null) ...GlossText.prefixKeys(gloss),
      ...?twin?.prefixKeys,
    };

    return DistractorTarget(
      word: word,
      foldedWord: foldEs(word),
      lemmaId: twin?.lemmaId,
      posTags: tags.isEmpty ? (twin?.posTags ?? const {}) : tags,
      prefixKeys: keys,
      rank: twin?.rank,
    );
  }

  static PoolEntry? _spelledLike(
    DistractorPool pool,
    String word,
    Set<String> tags,
  ) {
    final spelled = pool.entriesSpelled(word);
    if (spelled.isEmpty) return null;
    if (tags.isEmpty) return spelled.first;
    for (final entry in spelled) {
      if (entry.posTags.any(tags.contains)) return entry;
    }
    return spelled.first;
  }

  @override
  String toString() => 'DistractorTarget($word, $posTags, rank $rank)';
}

/// Chooses distractors from the pool, widening until it has enough.
class DistractorSelector {
  const DistractorSelector(this.pool);

  final DistractorPool pool;

  /// Three wrong answers plus the right one: four options.
  static const int defaultCount = 3;

  /// Half-widths of the two narrow rungs, in frequency ranks.
  ///
  /// Words of similar frequency are words a learner meets in the same lesson,
  /// which is what makes a distractor plausible rather than absurd. `azúcar`
  /// against `casa` is not a test of anything.
  ///
  /// Bands are absolute rank windows. They were sized for the 2920-slot
  /// textbook space; the subtitle space is ~9000 slots, so the same RELATIVE
  /// window is three times the absolute width.
  static const List<int> frequencyBands = [180, 600];

  /// Rungs of the widening ladder, narrowest first:
  ///
  /// 0. frequency band ±180, part-of-speech tags intersect;
  /// 1. frequency band ±600, tags intersect;
  /// 2. the whole pool, tags intersect;
  /// 3. the whole pool, same coarse part-of-speech class;
  /// 4. the whole pool.
  static const int rungCount = 5;

  /// Picks [count] distractors, or null when even the widest rung cannot.
  ///
  /// Null is a real answer, not an error: it means the multiple-choice type is
  /// INELIGIBLE for this unit and the selector must offer something else.
  ///
  /// [reject] is the caller's last word — the builder uses it to refuse a
  /// distractor whose gloss renders identically to one already chosen, which is
  /// a collision only the display caps can see.
  List<PoolEntry>? select({
    required DistractorTarget target,
    required DistractorMode mode,
    required Random random,
    int count = defaultCount,
    bool Function(PoolEntry)? reject,
  }) {
    final chosen = <PoolEntry>[];
    final seen = <String>{};

    // The user-known quota. One slot is deliberately left for a word the user
    // has never met: filling all three from the deck would make every option
    // familiar and turn the question into a different one.
    final knownQuota = pool.boostsUserKnown && count > 1 ? count - 1 : 0;

    for (var rung = 0; rung < rungCount && chosen.length < count; rung++) {
      final known = <PoolEntry>[];
      final unknown = <PoolEntry>[];

      for (final entry in _rung(rung, target)) {
        if (!seen.add(entry.lemmaId)) continue;
        if (!_passes(entry, target, mode)) continue;
        (entry.userKnown ? known : unknown).add(entry);
      }

      final knownStillWanted =
          knownQuota - chosen.where((e) => e.userKnown).length;
      if (knownStillWanted > 0) {
        _drawInto(chosen, known, knownStillWanted, random, mode, reject);
      }
      _drawInto(chosen, unknown, count - chosen.length, random, mode, reject);
      // Whatever is left of the quota's own bucket, once the fresh words at
      // this rung are exhausted.
      _drawInto(chosen, known, count - chosen.length, random, mode, reject);
    }

    return chosen.length < count ? null : chosen;
  }

  /// Whether [select] would succeed, without committing to an option order.
  ///
  /// Eligibility asks this before a type is even considered, so it runs the
  /// real selection rather than an approximation: the pairwise confusability
  /// rule in [DistractorMode.production] is order-dependent, and a cheaper
  /// "count the candidates" answer would say yes to questions the builder then
  /// could not build. The probe seed is derived from the target, so the answer
  /// is stable for a given word.
  bool canSupply({
    required DistractorTarget target,
    required DistractorMode mode,
    int count = defaultCount,
  }) =>
      select(
        target: target,
        mode: mode,
        random: Random(stableSeed(target.word, mode.name)),
        count: count,
      ) !=
      null;

  /// The candidates a given rung offers, before the hard filters.
  Iterable<PoolEntry> _rung(int rung, DistractorTarget target) {
    final rank = target.rank;
    switch (rung) {
      case 0:
      case 1:
        if (rank == null) return const [];
        return pool
            .aroundRank(rank, frequencyBands[rung])
            .where((e) => _tagsIntersect(e, target));
      case 2:
        return pool.optionable.where((e) => _tagsIntersect(e, target));
      case 3:
        return pool.optionable.where((e) => e.posClass == target.posClass);
      default:
        return pool.optionable;
    }
  }

  /// The filters that do not depend on what has already been chosen.
  bool _passes(PoolEntry entry, DistractorTarget target, DistractorMode mode) {
    if (entry.lemmaId == target.lemmaId) return false;
    if (!entry.isOptionable) return false;
    // Folded, so `esta` never appears as a distractor for `está`: they are the
    // same word to a learner reading four options at speed. In production mode
    // the whole option IS the spelling, so the bar is a full edit higher — the
    // answer is one of the four, and a distractor one edit from it is exactly
    // as unfair as two distractors one edit apart.
    if (mode == DistractorMode.production) {
      if (_withinOneEdit(entry.foldedWord, target.foldedWord)) return false;
    } else if (entry.foldedWord == target.foldedWord) {
      return false;
    }
    if (entry.prefixKeys.any(target.prefixKeys.contains)) return false;
    return true;
  }

  /// Takes up to [want] entries from [source] into [chosen], at random.
  ///
  /// A partial Fisher-Yates with rejection: it shuffles only as far as it has
  /// to, which matters because the widest rung is 2798 entries and this runs
  /// inside the answer→next-card transition. Everything it looks at is consumed
  /// from [source], so a second pass over the same list can never offer the
  /// same word twice.
  void _drawInto(
    List<PoolEntry> chosen,
    List<PoolEntry> source,
    int want,
    Random random,
    DistractorMode mode,
    bool Function(PoolEntry)? reject,
  ) {
    if (want <= 0 || source.isEmpty) return;
    var taken = 0;
    var scanned = 0;
    while (scanned < source.length && taken < want) {
      final pick = scanned + random.nextInt(source.length - scanned);
      final entry = source[pick];
      source[pick] = source[scanned];
      source[scanned] = entry;
      scanned++;

      if (reject != null && reject(entry)) continue;
      if (mode == DistractorMode.production && _clashes(entry, chosen)) {
        continue;
      }
      chosen.add(entry);
      taken++;
    }
    source.removeRange(0, scanned);
  }

  /// Whether [entry]'s spelling is within one edit of any option already on the
  /// card.
  ///
  /// Only in [DistractorMode.production], where the options ARE the spellings:
  /// offering `esta` and `está` side by side is a trick question, not a test of
  /// whether the user knows the word.
  bool _clashes(PoolEntry entry, List<PoolEntry> chosen) {
    for (final other in chosen) {
      if (_withinOneEdit(entry.foldedWord, other.foldedWord)) return true;
    }
    return false;
  }

  static bool _tagsIntersect(PoolEntry entry, DistractorTarget target) =>
      target.posTags.isEmpty || entry.posTags.any(target.posTags.contains);

  /// Levenshtein distance ≤ 1, computed without a matrix.
  ///
  /// Deliberately NOT `AnswerMatcher`'s Damerau-Levenshtein: that one answers
  /// «did the user mistype this word», which is why it forgives transpositions
  /// and refuses to forgive `ñ`. This one answers «would these two options look
  /// alike in a list», where a shared prefix is the whole risk and the tilde is
  /// exactly the difference a test should be able to ask about.
  static bool _withinOneEdit(String a, String b) {
    if (a == b) return true;
    final lengthGap = a.length - b.length;
    if (lengthGap > 1 || lengthGap < -1) return false;

    if (a.length == b.length) {
      var differences = 0;
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i] && ++differences > 1) return false;
      }
      return true;
    }

    final longer = a.length > b.length ? a : b;
    final shorter = a.length > b.length ? b : a;
    var i = 0;
    var j = 0;
    var skipped = false;
    while (i < longer.length && j < shorter.length) {
      if (longer[i] == shorter[j]) {
        i++;
        j++;
        continue;
      }
      if (skipped) return false;
      skipped = true;
      i++;
    }
    return true;
  }
}

/// The answer's own option, so the builder and the tests agree on what a
/// distractor is being compared against.
///
/// Exposed from this file rather than the builder because the confusability
/// rule is symmetric: the answer is one of the four options, and a distractor
/// one edit from IT is exactly as unfair as two distractors one edit apart.
bool isConfusableSpelling(String a, String b) =>
    DistractorSelector._withinOneEdit(foldEs(a), foldEs(b));
