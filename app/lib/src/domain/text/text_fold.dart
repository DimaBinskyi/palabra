/// The one definition of accent, case and answer folding in the app.
///
/// `BundledDictionary.foldAccents`, the folded columns in the user DB, the
/// dictionary search and the typed-answer matcher all delegate here. Letting
/// "accent-insensitive" mean two slightly different things is how a word the
/// dictionary matched leniently ends up graded strictly — the user is told they
/// are wrong when they are not, and nobody can reproduce it.
library;

/// Spanish vowel diacritics and what they fold to.
///
/// `ñ` is deliberately absent and must stay absent: `año` and `ano` are
/// different words, and it is the most famous trap of this language pair.
/// Folding it would quietly teach the mistake instead of catching it.
const _esFolds = <String, String>{
  'á': 'a',
  'é': 'e',
  'í': 'i',
  'ó': 'o',
  'ú': 'u',
  'ü': 'u',
  // Grave and circumflex are not Spanish, but they arrive from Catalan and
  // French loanwords the user meets in the same city, and folding them costs
  // nothing.
  'à': 'a',
  'è': 'e',
  'ì': 'i',
  'ò': 'o',
  'ù': 'u',
  'â': 'a',
  'ê': 'e',
  'î': 'i',
  'ô': 'o',
  'û': 'u',
  'ä': 'a',
  'ë': 'e',
  'ï': 'i',
  'ö': 'o',
};

/// Articles that may be dropped from a typed answer.
///
/// A Spanish learner who types «casa» when the card says «la casa» knows the
/// word; the article is a separate lesson and is only graded when the expected
/// answer carries one.
const _articles = <String>{
  'el',
  'la',
  'los',
  'las',
  'un',
  'una',
  'unos',
  'unas',
};

/// Punctuation that carries no meaning at the edge of an answer.
///
/// `¡¿` are in the set because Spanish opens with them, so they show up at the
/// *start* of what a user types.
const _edgePunctuation = '.,!?¡¿;:';

final _whitespace = RegExp(r'\s+');

/// Lowercases [s] and strips Spanish vowel diacritics — `Está` -> `esta`.
///
/// `ñ` is never folded. See [_esFolds].
String foldEs(String s) {
  final buffer = StringBuffer();
  for (final rune in s.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    buffer.write(_esFolds[char] ?? char);
  }
  return buffer.toString();
}

/// Lowercases [s] and folds `ё` to `е` — `Счёт` -> `счет`.
///
/// Russian keyboards and Russian text both treat `ё` as optional, so glosses
/// typed with and without it must key the same. `й` is a different letter and
/// is left alone.
String foldRu(String s) => s.toLowerCase().replaceAll('ё', 'е');

/// Puts a typed answer into the shape the matcher compares.
///
/// Trims, collapses internal whitespace, lowercases, strips edge punctuation
/// and drops a leading article — the last only when [expected] does not carry
/// one itself, so «el agua» is still required when the card is teaching the
/// article.
///
/// Accents are deliberately **not** folded here: `AnswerMatch` distinguishes an
/// exact answer from an accent-only miss, and folding at this stage would make
/// that tier unreachable. Callers fold with [foldEs] afterwards when they want
/// the lenient comparison.
///
/// Both sides of a comparison must be normalised with the *same* [expected], so
/// that the article rule applies symmetrically:
///
/// ```dart
/// final want = normalizeAnswer(expected, expected: expected);
/// final got = normalizeAnswer(typed, expected: expected);
/// ```
String normalizeAnswer(String input, {String? expected}) {
  var s = _trimEdgePunctuation(_collapse(input).toLowerCase());
  if (s.isEmpty) return s;

  final keepArticle = expected != null && _hasLeadingArticle(expected);
  if (!keepArticle) s = _stripLeadingArticle(s);
  return s;
}

String _collapse(String s) => s.trim().replaceAll(_whitespace, ' ');

String _trimEdgePunctuation(String s) {
  var start = 0;
  var end = s.length;
  while (start < end && _edgePunctuation.contains(s[start])) {
    start++;
  }
  while (end > start && _edgePunctuation.contains(s[end - 1])) {
    end--;
  }
  return s.substring(start, end).trim();
}

bool _hasLeadingArticle(String s) {
  final normalised = _trimEdgePunctuation(_collapse(s).toLowerCase());
  final space = normalised.indexOf(' ');
  if (space <= 0) return false;
  return _articles.contains(normalised.substring(0, space));
}

String _stripLeadingArticle(String s) {
  final space = s.indexOf(' ');
  if (space <= 0) return s;
  final head = s.substring(0, space);
  final rest = s.substring(space + 1).trim();
  // «la» on its own is an answer in its own right, so never strip everything.
  if (rest.isEmpty || !_articles.contains(head)) return s;
  return rest;
}
