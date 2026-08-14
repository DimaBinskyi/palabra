/// Finds a real sentence with the target word in it, and blanks it out.
///
/// The whole file rests on one rule: NO SENTENCE IS EVER INVENTED. A synthetic
/// frame would need a runtime LLM (forbidden) or 2920 hand-written sentences
/// (nobody is writing those), so the honest alternative is that cloze is simply
/// ineligible for most words at first, and the user's own captured context
/// phrases raise that over time.
///
/// Resolution order, and the reason for it:
///
/// 1. the user's own `Source.contextPhrase` — theirs, real, and the whole of
///    the product's «emotional return»;
/// 2. a bundled [ExampleSentence], which is attested and carries its citation;
/// 3. null, which means the type is ineligible for this unit.
library;

import 'package:flutter/foundation.dart' show immutable;

import '../../data/db/app_database.dart';
import '../../data/db/tables.dart';
import '../text/text_fold.dart';
import 'exercise.dart' show ClozeOrigin;
import 'review_candidate.dart';

/// The fixed-width blank.
///
/// Fixed width is the point: the answer's length is a free hint, and because
/// this app DERIVES the grade from correctness and speed rather than asking the
/// user to rate themselves, a free hint does not merely flatter — it corrupts
/// the scheduler's input. Length belongs behind the explicit «Подсказка»
/// button, which caps the grade at Hard.
///
/// The user-visible copy is `reviewClozeBlank` in `app_ru.arb`; this default
/// must match it, and [ClozeSource.blankedWith] exists so the UI can pass the
/// localised value rather than have two strings drift apart.
const String clozeBlank = '_____';

/// Half-open `[start, end)` character span of one occurrence of the target.
@immutable
class ClozeSpan {
  const ClozeSpan(this.start, this.end);

  final int start;
  final int end;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClozeSpan && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'ClozeSpan($start, $end)';
}

/// A sentence, the spans to blank in it, and where it came from.
@immutable
class ClozeSource {
  const ClozeSource({
    required this.sentence,
    required this.spans,
    required this.answer,
    required this.origin,
    this.translation,
    this.attribution,
  }) : assert(spans.length > 0, 'a cloze with no blank is not a cloze');

  /// The sentence as it really reads, target intact.
  final String sentence;

  /// EVERY occurrence of the target, in order.
  ///
  /// All of them are blanked. A sentence that repeats the word would otherwise
  /// hand the answer over in its second half — and discarding such sentences
  /// instead would throw away usable material this app has very little of.
  final List<ClozeSpan> spans;

  /// The SURFACE FORM the sentence contains — `hago`, never `hacer`. It is what
  /// the user must produce and what the answer is graded against.
  final String answer;

  final ClozeOrigin origin;

  /// Revealed only AFTER answering. Null for a user's own phrase.
  final String? translation;

  /// The citation CC BY-SA obliges us to carry, verbatim.
  final String? attribution;

  /// The prompt: the sentence with every span replaced by [clozeBlank].
  String get blanked => blankedWith(clozeBlank);

  /// The prompt with a caller-supplied placeholder, for the localised string.
  String blankedWith(String placeholder) {
    final buffer = StringBuffer();
    var cursor = 0;
    for (final span in spans) {
      buffer
        ..write(sentence.substring(cursor, span.start))
        ..write(placeholder);
      cursor = span.end;
    }
    buffer.write(sentence.substring(cursor));
    return buffer.toString();
  }

  @override
  String toString() =>
      'ClozeSource(${origin.name}, "$answer", ${spans.length} span(s))';
}

/// Resolves the best cloze sentence for a unit, or decides there is none.
class ClozeBuilder {
  const ClozeBuilder();

  /// Longest sentence worth reading inside a 3–8 minute session.
  ///
  /// A user's context phrase can be a paragraph they pasted; a cloze the user
  /// has to read a paragraph for stops measuring recall and starts measuring
  /// patience.
  static const int maxSentenceLength = 180;

  /// Words that must remain outside the blanks for the sentence to be context.
  ///
  /// «Hago.» is not a cloze — it is the answer with a full stop. Two surviving
  /// words is the minimum that can carry a hint of meaning.
  static const int minSurroundingWords = 2;

  /// The best sentence for [candidate], or null when the type is ineligible.
  ClozeSource? build(ReviewCandidate candidate) {
    final surfaces = targetSurfaces(candidate);
    if (surfaces.isEmpty) return null;

    // 1. The user's own words first, newest source first as loaded.
    for (final source in candidate.sources) {
      final phrase = source.contextPhrase?.trim();
      if (phrase == null || phrase.isEmpty) continue;
      final found = _search(phrase, surfaces);
      if (found != null) {
        return ClozeSource(
          sentence: phrase,
          spans: found.spans,
          answer: found.answer,
          origin: ClozeOrigin.userContext,
        );
      }
    }

    // 2. A bundled example, best first.
    for (final example in candidate.examples) {
      final built = _fromExample(example, surfaces);
      if (built != null) return built;
    }

    // 3. No sentence. Cloze is ineligible, and nothing is invented to fix that.
    return null;
  }

  /// Every Spanish form that may legitimately fill the blank for this unit.
  ///
  /// A `conjugationForm` unit accepts ONLY its own form: the unit's content is
  /// the grammatical slot, so a sentence containing `hacemos` teaches nothing
  /// about the `yo` card. A sense unit accepts the headword and all six
  /// presente forms, because a sentence using `hago` is a perfectly good cloze
  /// for the verb `hacer`.
  static Set<String> targetSurfaces(ReviewCandidate candidate) {
    switch (candidate.kind) {
      case UnitKind.conjugationForm:
        final form = candidate.form?.form.trim();
        return form == null || form.isEmpty ? const {} : {form};
      case UnitKind.phrase:
        final phrase = candidate.phrase?.phrase.trim();
        return phrase == null || phrase.isEmpty ? const {} : {phrase};
      case UnitKind.sense:
        final word = candidate.lemma?.word.trim();
        return {
          if (word != null && word.isNotEmpty) word,
          for (final sibling in candidate.siblingForms)
            if (sibling.form.trim().isNotEmpty) sibling.form.trim(),
        };
    }
  }

  ClozeSource? _fromExample(ExampleSentence example, Set<String> surfaces) {
    final sentence = example.sentence;
    if (!_isUsableSentence(sentence)) return null;

    // The pipeline's own offsets, verbatim where they exist. They were computed
    // at build time against this exact string; re-deriving them here would be a
    // second definition of "where the blank goes". Bounds are re-checked rather
    // than trusted because they were produced in Python over code points and
    // are consumed in Dart over UTF-16 code units.
    final start = example.blankStart;
    final end = example.blankEnd;
    if (start != null &&
        end != null &&
        start >= 0 &&
        end > start &&
        end <= sentence.length) {
      final answer = sentence.substring(start, end);
      if (_accepts(answer, surfaces)) {
        final spans = _occurrences(sentence, answer);
        if (!spans.any((s) => s.start == start && s.end == end)) {
          spans
            ..add(ClozeSpan(start, end))
            ..sort((a, b) => a.start.compareTo(b.start));
        }
        if (_hasContext(sentence, spans)) {
          return ClozeSource(
            sentence: sentence,
            spans: spans,
            answer: answer,
            origin: ClozeOrigin.bundledExample,
            translation: example.translation,
            attribution: example.attribution,
          );
        }
      }
      // The offsets point at a form this unit does not teach — a `nosotros`
      // sentence under the `yo` card. Fall through to the search rather than
      // discarding a sentence that may still contain the right form.
    }

    final found = _search(sentence, surfaces);
    if (found == null) return null;
    return ClozeSource(
      sentence: sentence,
      spans: found.spans,
      answer: found.answer,
      origin: ClozeOrigin.bundledExample,
      translation: example.translation,
      attribution: example.attribution,
    );
  }

  /// Whether the pipeline's blanked form is one this unit may ask for.
  ///
  /// Accent-folded, because the offsets name a span of real text and the
  /// surfaces come from a different table.
  static bool _accepts(String answer, Set<String> surfaces) {
    final folded = foldEs(answer);
    for (final surface in surfaces) {
      if (foldEs(surface) == folded) return true;
    }
    return false;
  }

  /// Longest surface that actually occurs, with every one of its occurrences.
  ///
  /// Longest wins so that `hago` beats `ha` in «yo hago la cama»: a shorter
  /// accidental substring match would blank the wrong word and grade the user
  /// against it.
  static _Found? _search(String sentence, Set<String> surfaces) {
    if (!_isUsableSentence(sentence)) return null;

    final ordered = surfaces.toList()
      ..sort((a, b) {
        final byLength = b.length.compareTo(a.length);
        // Alphabetical tie-break: two forms of the same length must resolve the
        // same way on every run, or the same sentence would blank differently
        // between launches.
        return byLength != 0 ? byLength : a.compareTo(b);
      });

    for (final surface in ordered) {
      final spans = _occurrences(sentence, surface);
      if (spans.isEmpty) continue;
      if (!_hasContext(sentence, spans)) continue;
      return _Found(
        // The original casing and accents, taken from the sentence itself
        // rather than from the surface: «Hago» at the start of a sentence is
        // what the user reads and what they must type.
        answer: sentence.substring(spans.first.start, spans.first.end),
        spans: spans,
      );
    }
    return null;
  }

  /// Every word-boundary occurrence of [surface] in [sentence], accent-folded.
  static List<ClozeSpan> _occurrences(String sentence, String surface) {
    final haystack = _foldAligned(sentence);
    final needle = _foldAligned(surface);
    final spans = <ClozeSpan>[];
    if (needle.isEmpty) return spans;

    var from = 0;
    while (from <= haystack.length - needle.length) {
      final at = haystack.indexOf(needle, from);
      if (at < 0) break;
      final end = at + needle.length;
      if (!_isWordChar(haystack, at - 1) && !_isWordChar(haystack, end)) {
        spans.add(ClozeSpan(at, end));
        from = end;
      } else {
        from = at + 1;
      }
    }
    return spans;
  }

  static bool _isUsableSentence(String sentence) =>
      sentence.trim().isNotEmpty && sentence.length <= maxSentenceLength;

  /// Whether enough of the sentence survives the blanking to BE context.
  static bool _hasContext(String sentence, List<ClozeSpan> spans) {
    var remaining = 0;
    var cursor = 0;
    final buffer = StringBuffer();
    for (final span in spans) {
      buffer.write(sentence.substring(cursor, span.start));
      buffer.write(' ');
      cursor = span.end;
    }
    buffer.write(sentence.substring(cursor));

    for (final token in buffer.toString().split(_wordSplit)) {
      if (token.trim().isNotEmpty && _letter.hasMatch(token)) remaining++;
    }
    return remaining >= minSurroundingWords;
  }

  static final _wordSplit = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
  static final _letter = RegExp(r'\p{L}', unicode: true);
  static final _wordChar = RegExp(r'[\p{L}\p{N}]', unicode: true);

  static bool _isWordChar(String s, int index) =>
      index >= 0 && index < s.length && _wordChar.hasMatch(s[index]);

  /// [foldEs], but guaranteed to preserve every offset.
  ///
  /// `foldEs` lowercases the whole string, and `String.toLowerCase` is allowed
  /// to change a string's LENGTH for a handful of characters no Spanish text
  /// contains. Folding one code unit at a time and keeping the original
  /// whenever the fold is not one-for-one makes the guarantee unconditional,
  /// which matters because the offsets computed here are used to slice the
  /// UNFOLDED sentence.
  static String _foldAligned(String s) {
    final buffer = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final folded = foldEs(s[i]);
      buffer.write(folded.length == 1 ? folded : s[i]);
    }
    return buffer.toString();
  }
}

class _Found {
  const _Found({required this.answer, required this.spans});
  final String answer;
  final List<ClozeSpan> spans;
}
