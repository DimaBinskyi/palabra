import '../text/text_fold.dart';

/// How close a typed answer came. Ordered from best to worst.
///
/// This is a *match* verdict, not a grade: `grade_derivation.dart` decides what
/// each tier is worth, so the tolerance rules and the scheduling consequences
/// can be tuned independently.
enum AnswerMatch {
  /// Character-for-character, after normalisation.
  exact,

  /// Right word, missing or wrong vowel accent — `cafe` for `café`.
  accentOnly,

  /// One insertion, deletion, substitution or transposition away, and the
  /// result is not itself a word.
  typo,

  /// A different word that means the same thing as the prompt.
  synonym,

  wrong,
}

/// Whether [foldedWord] is a real Spanish word in its own right.
///
/// Folded (lowercased, vowel accents stripped, `ñ` intact) because that is the
/// only form the matcher has to hand. Backed by the bundle's 2920 lemmas plus
/// its conjugated forms.
typedef IsKnownWord = bool Function(String foldedWord);

/// Spanish surface forms that are acceptable answers for [gloss].
///
/// The overlap rule lives in the implementation, not here, because it needs a
/// Russian-side index the matcher must not own: a candidate qualifies when any
/// of its `GlossText.prefixKeys` meets any key of [gloss]. Returning folded or
/// unfolded forms is both fine — the matcher folds before comparing.
typedef SynonymsOfGloss = Set<String> Function(String gloss);

/// Decides how close a typed Spanish answer is to the expected one.
///
/// Pure by construction: both data-backed judgements arrive as injected
/// callbacks, so the tolerance rules can be tested against fixtures and wired
/// to the real bundle without either half knowing about the other.
///
/// The tiers are tried in order — exact, accent, typo, synonym — and the first
/// that fires wins.
class AnswerMatcher {
  const AnswerMatcher({this.isKnownWord, this.synonymsOfGloss});

  /// Guards the typo tier. Absent ⇒ the guard is simply not applied.
  final IsKnownWord? isKnownWord;

  /// Feeds the synonym tier. Absent ⇒ the tier is unreachable.
  final SynonymsOfGloss? synonymsOfGloss;

  /// Below this folded length, one edit is too much of the word to forgive.
  ///
  /// Spanish is dense at three and four letters — `sal`/`sol`/`sur`,
  /// `casa`/`cosa`, `ver`/`ser` — and there, "one character off" is not a slip
  /// of the thumb, it is a different word. Measured on the SHORTER side, so a
  /// four-letter answer is never excused against a five-letter target either.
  static const minTypoLength = 5;

  /// [promptGloss] is the Russian gloss the user was shown, when there was one.
  /// Without it the synonym tier cannot fire — there is nothing to be a synonym
  /// *of*.
  AnswerMatch match(String typed, String expected, {String? promptGloss}) {
    // Both sides go through `normalizeAnswer` with the SAME `expected`, so the
    // leading-article rule applies symmetrically: «la casa» typed against
    // «casa» drops the article on both sides, while a card teaching «el agua»
    // keeps it on both.
    final want = normalizeAnswer(expected, expected: expected);
    final got = normalizeAnswer(typed, expected: expected);
    if (got.isEmpty || want.isEmpty) return AnswerMatch.wrong;

    if (got == want) return AnswerMatch.exact;

    final foldedGot = foldEs(got);
    final foldedWant = foldEs(want);
    if (foldedGot == foldedWant) return AnswerMatch.accentOnly;

    if (_isTypo(foldedGot, foldedWant)) return AnswerMatch.typo;

    if (_isSynonym(got, promptGloss)) return AnswerMatch.synonym;

    return AnswerMatch.wrong;
  }

  bool _isTypo(String foldedGot, String foldedWant) {
    final got = foldedGot.runes.toList(growable: false);
    final want = foldedWant.runes.toList(growable: false);

    if (got.length < minTypoLength || want.length < minTypoLength) return false;
    if (_damerauLevenshtein(got, want) != 1) return false;

    // The one edit was `ñ` <-> `n`. That is never a typo: `año` and `ano` are
    // different words and the confusion is the single most famous trap of this
    // language pair, so forgiving it would teach the mistake.
    if (_foldTilde(foldedGot) == _foldTilde(foldedWant)) return false;

    // What you typed is itself a real word, so you recalled the wrong word —
    // you did not mistype this one. `haber` for `hacer` is one edit apart and
    // is emphatically not a slip.
    if (isKnownWord?.call(foldedGot) ?? false) return false;

    return true;
  }

  bool _isSynonym(String got, String? promptGloss) {
    final lookup = synonymsOfGloss;
    if (lookup == null || promptGloss == null || promptGloss.isEmpty) {
      return false;
    }

    final folded = foldEs(got);
    for (final synonym in lookup(promptGloss)) {
      if (foldEs(normalizeAnswer(synonym)) == folded) return true;
    }
    return false;
  }

  static String _foldTilde(String s) => s.replaceAll('ñ', 'n');

  /// Damerau-Levenshtein with adjacent transpositions (optimal string
  /// alignment).
  ///
  /// Transpositions are counted as one edit, not two, because on a phone
  /// keyboard `desayunar` -> `desaynuar` is a single mis-ordered pair of
  /// thumbs. Bails out early: only a distance of exactly 1 is ever interesting
  /// here.
  static int _damerauLevenshtein(List<int> a, List<int> b) {
    if ((a.length - b.length).abs() > 1) return 2;

    final rows = List.generate(
      a.length + 1,
      (i) => List<int>.filled(b.length + 1, 0),
      growable: false,
    );
    for (var i = 0; i <= a.length; i++) {
      rows[i][0] = i;
    }
    for (var j = 0; j <= b.length; j++) {
      rows[0][j] = j;
    }

    for (var i = 1; i <= a.length; i++) {
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        var best = rows[i - 1][j] + 1;
        if (rows[i][j - 1] + 1 < best) best = rows[i][j - 1] + 1;
        if (rows[i - 1][j - 1] + cost < best) best = rows[i - 1][j - 1] + cost;
        if (i > 1 &&
            j > 1 &&
            a[i - 1] == b[j - 2] &&
            a[i - 2] == b[j - 1] &&
            rows[i - 2][j - 2] + 1 < best) {
          best = rows[i - 2][j - 2] + 1;
        }
        rows[i][j] = best;
      }
    }

    return rows[a.length][b.length];
  }
}
