import 'text_fold.dart';

/// The one place that understands the shape of a bundled Russian gloss.
///
/// The bundle's glosses are Wiktionary prose, not labels: verified against the
/// shipped artifact they run up to 187 characters (mean 18.6), 2168 of 5272
/// carry a comma, 499 a semicolon, ~852 a parenthetical and ~577 a domain label
/// («юр. », «перен. »). Nothing may render or compare a gloss by hand — a raw
/// gloss used as a multiple-choice option is unanswerable at 2x text scale, and
/// a distractor compared without stripping that prose is accepted as "different"
/// when it is the same word.
abstract final class GlossText {
  /// A leading domain or register label: «юр. », «перен., разг. ».
  ///
  /// Allowed to end the string so that a variant which is *only* a label
  /// («истор.», split off a comma-separated label list) disappears instead of
  /// keying on debris.
  static final _label = RegExp(r'^[а-яё]{2,7}\.,?(\s+|$)');

  static final _parenthetical = RegExp(r'\([^)]*\)');

  /// «что-либо», «кому-либо», «какой-либо» — grammatical scaffolding that says
  /// nothing about which word this is.
  static final _filler = RegExp('[а-я]+-либо');

  static final _letter = RegExp('[а-яa-z]');

  static final _whitespace = RegExp(r'\s+');

  /// Splits a gloss into its separate translations, `;` first then `,`.
  ///
  /// «делать, производить; создавать, творить» is four words a user could
  /// legitimately answer with, not one. Separators inside parentheses are left
  /// alone: «число пи (приблизительно 3,1415; иррациональное число)» is one
  /// translation with a comment, and splitting it produces nonsense.
  static List<String> variants(String gloss) {
    final out = <String>[];
    final buffer = StringBuffer();
    var depth = 0;

    void flush() {
      final variant = buffer.toString().trim();
      buffer.clear();
      if (variant.isNotEmpty) out.add(variant);
    }

    for (final rune in gloss.runes) {
      final char = String.fromCharCode(rune);
      if (char == '(') {
        depth++;
      } else if (char == ')') {
        depth = depth > 0 ? depth - 1 : 0;
      } else if (depth == 0 && (char == ';' || char == ',')) {
        flush();
        continue;
      }
      buffer.write(char);
    }
    flush();

    return out;
  }

  /// The gloss as it is shown on a card or a multiple-choice option.
  ///
  /// EVERY option goes through this with identical caps, the correct one
  /// included: option length is otherwise a free tell, and a 187-character
  /// correct answer next to three short distractors is answerable without
  /// knowing the word.
  static String display(
    String gloss, {
    int maxVariants = 2,
    int maxChars = 42,
  }) {
    final parts = variants(gloss);
    if (parts.isEmpty || maxVariants <= 0) return '';
    return _ellipsize(parts.take(maxVariants).join(', '), maxChars);
  }

  /// Coarse identity keys for a gloss, one per translation variant.
  ///
  /// A distractor is rejected when any of its keys meets any key of the answer
  /// lemma's senses. 148 glosses in the bundle are shared by more than one
  /// lemma, so this is not theoretical — and keying on the first five
  /// characters also catches the aspect pairs Russian is full of, where
  /// «устранять» and «устранить» would otherwise be offered as two different
  /// answers to the same question.
  static Set<String> prefixKeys(String gloss) {
    final keys = <String>{};
    for (final variant in variants(_stripParentheticals(gloss))) {
      final cleaned = _clean(variant);
      if (cleaned.isEmpty) continue;
      keys.add(cleaned.length <= 5 ? cleaned : cleaned.substring(0, 5));
    }
    return keys;
  }

  /// True when nothing usable is left once prose scaffolding is removed.
  ///
  /// 121 senses ship with a literally empty gloss and one more is the Wiktionary
  /// artifact `[[]]`; each is its lemma's only sense. Such a unit cannot be
  /// asked about, so it is skipped rather than graded — grading it `Again`
  /// would train the scheduler to resurface a word the app has no question for.
  static bool isEmpty(String gloss) {
    final stripped = _stripLabels(foldRu(_stripParentheticals(gloss)).trim());
    return !_letter.hasMatch(stripped);
  }

  /// Lowercases, folds `ё`, drops labels and fillers — everything that is not
  /// the translation itself.
  static String _clean(String variant) {
    var s = _stripLabels(foldRu(variant).trim());
    s = s.replaceAll(_filler, ' ').replaceAll(_whitespace, ' ').trim();
    return _letter.hasMatch(s) ? s : '';
  }

  /// Replaces each parenthetical with a space, so removing «(материал)» never
  /// welds its neighbours together.
  static String _stripParentheticals(String s) =>
      s.replaceAll(_parenthetical, ' ');

  static String _stripLabels(String s) {
    var out = s;
    // Repeated, because label lists stack: «перен., разг. доживать».
    while (true) {
      final match = _label.firstMatch(out);
      if (match == null) return out;
      out = out.substring(match.end).trimLeft();
    }
  }

  static String _ellipsize(String s, int maxChars) {
    if (s.length <= maxChars) return s;
    if (maxChars <= 1) return '…';

    var cut = maxChars - 1;
    final lastSpace = s.lastIndexOf(' ', cut);
    // Prefer a word boundary, but only a near one: losing more than a quarter
    // of the budget would make option lengths differ enough to be a tell again.
    if (lastSpace >= (maxChars * 3) ~/ 4) cut = lastSpace;

    final head = _trimTrailingJunk(s.substring(0, cut));
    return head.isEmpty ? '…' : '$head…';
  }

  static String _trimTrailingJunk(String s) {
    var end = s.length;
    while (end > 0 && ' ,;.'.contains(s[end - 1])) {
      end--;
    }
    return s.substring(0, end);
  }
}
