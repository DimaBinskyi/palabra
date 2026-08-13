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
    this.ipa,
    this.frequencyRank,
    this.conjugations = const [],
    this.matchedForm,
  });

  final String text;
  final String language;

  /// Free text, and possibly multi-valued (`adj|noun`) — see [Lemmas].
  final String partOfSpeech;

  final String? ipa;

  /// 1 = most frequent in the source corpus.
  final int? frequencyRank;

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
  });

  final String gloss;
  final int orderIndex;
  final DataSource dataSource;
  final String? definition;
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
