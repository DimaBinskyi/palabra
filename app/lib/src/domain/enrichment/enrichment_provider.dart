import '../../data/db/tables.dart' show DataSource;

/// The seam between Palabra and "where word data comes from".
///
/// Only [LocalDictionaryProvider] is built: it reads the bundled dictionary, so
/// the app is free, offline and serverless. The interface exists so a future
/// paid `RemoteLlmProvider` could slot in without touching callers — that is a
/// seam, not a plan; there is no server and nothing calls the network today.
abstract class EnrichmentProvider {
  /// Returns reference data for [word], or null if it is not known.
  ///
  /// A miss is a normal outcome, not an error: the user simply types their own
  /// translation, which is stored with [DataSource.user].
  Future<LemmaEnrichment?> lookup(
    String word, {
    required String lang,
    required String glossLang,
  });
}

/// Everything the app knows about one headword, before any of it is copied into
/// the user database.
class LemmaEnrichment {
  const LemmaEnrichment({
    required this.text,
    required this.language,
    required this.partOfSpeech,
    required this.dataSource,
    required this.senses,
    this.gender,
    this.ipa,
    this.frequencyRank,
    this.level,
    this.freqGlobal,
    this.conjugations = const [],
    this.matchedForm,
  });

  final String text;
  final String language;

  /// Free text, and possibly multi-valued (`adj|noun`) — see [Lemmas].
  final String partOfSpeech;

  /// `m`, `f`, `c` (common gender) or null when unknown or not a noun.
  ///
  /// Deliberately a raw string rather than an enum: it lands verbatim in
  /// `Lemmas.gender`, which is a nullable TEXT column, so an enum here would buy
  /// nothing but a mapping the capture path has to invert. The bundle carries
  /// gender for 1695 of its 1924 nouns.
  final String? gender;

  final String? ipa;

  /// 1 = most frequent in the source corpus.
  final int? frequencyRank;

  /// CEFR level code (`A1`..`C2`), null when the source has none.
  final String? level;

  /// 1 = most frequent in the global subtitle corpus.
  final int? freqGlobal;

  final DataSource dataSource;
  final List<SenseEnrichment> senses;
  final List<ConjugationEnrichment> conjugations;

  /// Set when the query matched an inflected form rather than the headword —
  /// e.g. looking up `hablo` resolves to the lemma `hablar`. The UI should say
  /// so, otherwise the user sees an unexplained different word.
  final ConjugationEnrichment? matchedForm;

  bool get isVerb => partOfSpeech.split('|').contains('verb');
}

/// One meaning, in the user's gloss language.
class SenseEnrichment {
  const SenseEnrichment({
    required this.gloss,
    required this.orderIndex,
    required this.dataSource,
    this.definition,
    this.examples = const [],
  });

  final String gloss;
  final int orderIndex;
  final DataSource dataSource;
  final String? definition;

  /// Real sentences this sense appears in, best first.
  ///
  /// Empty for most senses and that is the honest state of the data: the bundle
  /// ships 512 examples over 494 of its 5272 senses. No sentence is ever
  /// invented, so cloze is simply ineligible for the rest until the user's own
  /// captured context phrases fill the gap.
  final List<ExampleEnrichment> examples;

  /// The best cloze source for this sense, or null when there is none.
  ExampleEnrichment? get clozeExample {
    for (final example in examples) {
      if (example.isClozeEligible) return example;
    }
    return null;
  }
}

/// One attested sentence, with the span the pipeline located the target in.
class ExampleEnrichment {
  const ExampleEnrichment({
    required this.text,
    required this.orderIndex,
    required this.dataSource,
    this.translation,
    this.blankStart,
    this.blankEnd,
    this.attribution,
  });

  final String text;

  /// Revealed only after the user answers — before that it is the answer.
  final String? translation;

  /// Character offset of the target form inside [text], inclusive.
  ///
  /// Null when the pipeline could not locate the form. Such a sentence still
  /// reads fine on the word card; it just cannot become a cloze. 352 of the
  /// bundle's 512 examples carry a blank.
  final int? blankStart;

  /// Character offset one past the target form, exclusive.
  final int? blankEnd;

  /// The citation the CC BY-SA licence obliges us to carry, verbatim.
  final String? attribution;

  /// Which example a cloze picks when a sense has several.
  final int orderIndex;

  final DataSource dataSource;

  /// True when [blankStart]/[blankEnd] describe a real span of [text].
  ///
  /// The bounds are re-checked rather than trusted because the offsets were
  /// computed in Python over code points and are consumed in Dart over UTF-16
  /// code units. They agree for every character in this language pair, but an
  /// out-of-range `substring` inside a review session is a crash on the one
  /// screen that must never crash.
  bool get isClozeEligible {
    final start = blankStart;
    final end = blankEnd;
    return start != null &&
        end != null &&
        start >= 0 &&
        end > start &&
        end <= text.length;
  }

  /// The surface form the user must produce — `hago`, not `hacer`.
  ///
  /// Only call this when [isClozeEligible]; the grader has nothing to compare
  /// against otherwise.
  String get answer {
    if (!isClozeEligible) {
      throw StateError('example "$text" has no usable blank');
    }
    return text.substring(blankStart!, blankEnd!);
  }
}

/// One ru->es hit: the user typed a Russian word and we found Spanish ones.
///
/// Deliberately flat rather than a [LemmaEnrichment]: a result list of 20 hits
/// would otherwise cost 60 extra queries to fill senses, conjugations and
/// examples nobody has looked at yet. Tapping a hit calls
/// [EnrichmentProvider.lookup] with [word] for the full record.
class ReverseHit {
  const ReverseHit({
    required this.word,
    required this.partOfSpeech,
    required this.gloss,
    required this.senseOrderIndex,
    this.gender,
    this.ipa,
    this.frequencyRank,
    this.freqGlobal,
  });

  final String word;
  final String partOfSpeech;
  final String? gender;
  final String? ipa;
  final int? frequencyRank;

  /// 1 = most frequent in the global subtitle corpus.
  final int? freqGlobal;

  /// The whole gloss that matched, unshortened — the caller decides how to
  /// render it, through `GlossText.display`.
  final String gloss;

  /// Which sense of [word] matched, so the capture screen can preselect it.
  final int senseOrderIndex;
}

/// One inflected verb form.
class ConjugationEnrichment {
  const ConjugationEnrichment({
    required this.form,
    required this.tense,
    required this.mood,
    required this.person,
    required this.number,
    required this.isIrregular,
  });

  final String form;
  final String tense;
  final String mood;

  /// 1, 2 or 3.
  final int person;

  /// `sg` or `pl`.
  final String number;

  final bool isIrregular;

  /// The pronoun this form belongs to, for display: `yo`, `tú`, ...
  String get pronoun => switch ((person, number)) {
    (1, 'sg') => 'yo',
    (2, 'sg') => 'tú',
    (3, 'sg') => 'él/ella',
    (1, 'pl') => 'nosotros',
    (2, 'pl') => 'vosotros',
    (3, 'pl') => 'ellos/ellas',
    _ => '',
  };
}
