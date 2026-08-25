import 'package:sqlite3/sqlite3.dart' show Row;

import '../../data/db/tables.dart' show DataSource;
import '../../data/dictionary/bundled_dictionary.dart';
import '../text/gloss_text.dart';
import '../text/text_fold.dart';
import 'enrichment_provider.dart';

/// Offline enrichment against the bundled dictionary. Free, no network, no LLM.
///
/// This is the whole of Palabra's "enrichment" story — it replaces the runtime
/// LLM proxy the original concept called for (decision 2026-07-10).
class LocalDictionaryProvider implements EnrichmentProvider {
  LocalDictionaryProvider(this._dictionary);

  final BundledDictionary _dictionary;

  /// The language pair the loaded bundle actually covers.
  String get bundleLang => _dictionary.lang;
  String get bundleGlossLang => _dictionary.glossLang;

  @override
  Future<LemmaEnrichment?> lookup(
    String word, {
    required String lang,
    required String glossLang,
  }) async {
    // One bundle ships at a time; asking it for a pair it does not hold is a
    // miss, not a silent answer in the wrong language.
    if (lang != bundleLang || glossLang != bundleGlossLang) return null;

    final direct = _dictionary.findLemma(word, language: lang);
    if (direct != null) return _enrichmentFor(direct);

    // Not a headword — try reading it as an inflected verb form ("hablo").
    final form = _dictionary.findByForm(word);
    if (form == null) return null;

    final lemma = _dictionary.lemmaById(form['lemma_id'] as String);
    if (lemma == null) return null;

    return _enrichmentFor(lemma, matchedForm: _conjugationFrom(form));
  }

  /// Spanish words whose Russian gloss matches [query], best match first.
  ///
  /// A Russian speaker's phone sits in the Cyrillic layout, so «дом» is a thing
  /// people type into the capture field constantly. Before this it produced
  /// «НЕТ В СЛОВАРЕ», which is both wrong and slightly insulting — the word is
  /// right there in the bundle.
  ///
  /// Ranking happens here rather than in SQL because "does this gloss mean the
  /// typed word" is a question about Russian prose: «делать, производить;
  /// создавать» contains three separate answers, and a lemma that translates
  /// exactly as «дом» must beat one that merely mentions домино.
  Future<List<ReverseHit>> reverseLookup(String query, {int limit = 20}) async {
    final needle = foldRu(query.trim());
    if (needle.isEmpty) return const [];

    // Keyed by the same `(text, part_of_speech)` identity the bundle and the
    // capture path use, so a word matching through three of its senses is one
    // row in the results, at its best sense.
    final best = <String, _ScoredHit>{};

    for (final row in _dictionary.searchGlosses(query)) {
      final gloss = row['gloss'] as String;
      final tier = _matchTier(gloss, needle);
      if (tier == null) continue;

      final word = row['text'] as String;
      final pos = row['part_of_speech'] as String? ?? 'unknown';
      final candidate = _ScoredHit(
        tier: tier,
        hit: ReverseHit(
          word: word,
          partOfSpeech: pos,
          gender: _nullIfBlank(row['gender'] as String?),
          ipa: _nullIfBlank(row['ipa'] as String?),
          frequencyRank: row['frequency_rank'] as int?,
          freqGlobal: row['freq_global'] as int?,
          gloss: gloss,
          senseOrderIndex: row['order_index'] as int? ?? 0,
        ),
      );

      final key = '$word|$pos';
      final existing = best[key];
      if (existing == null || candidate.tier < existing.tier) {
        best[key] = candidate;
      }
    }

    final ranked = best.values.toList()
      ..sort((a, b) {
        final byTier = a.tier.compareTo(b.tier);
        if (byTier != 0) return byTier;
        // Unranked words sort last rather than first, which is what a null
        // would do in a plain numeric compare. `freqGlobal`, not the retired
        // `frequencyRank`: it is the rank every bundle lemma actually carries.
        final byRank = (a.hit.freqGlobal ?? _unranked).compareTo(
          b.hit.freqGlobal ?? _unranked,
        );
        return byRank != 0 ? byRank : a.hit.word.compareTo(b.hit.word);
      });

    return [for (final scored in ranked.take(limit)) scored.hit];
  }

  /// The [n] most frequent headwords, fully enriched.
  ///
  /// Costs three queries per lemma, so it is meant for small [n] — a handful of
  /// suggestions, not a browsable list. `BundledDictionary.browse` is the
  /// paginated path.
  Future<List<LemmaEnrichment>> topByFrequency(int n) async => [
    for (final row in _dictionary.topByFrequency(n)) _enrichmentFor(row),
  ];

  LemmaEnrichment _enrichmentFor(
    Row lemma, {
    ConjugationEnrichment? matchedForm,
  }) {
    final id = lemma['id'] as String;

    // One query for every example of every sense, grouped here. A six-sense verb
    // would otherwise cost six round trips to fill a card that shows all of
    // them.
    final examples = <String, List<ExampleEnrichment>>{};
    for (final row in _dictionary.examplesForLemma(id)) {
      (examples[row['sense_id'] as String] ??= []).add(_exampleFrom(row));
    }

    return LemmaEnrichment(
      text: lemma['text'] as String,
      language: lemma['language'] as String,
      partOfSpeech: lemma['part_of_speech'] as String? ?? 'unknown',
      gender: _nullIfBlank(lemma['gender'] as String?),
      // The pipeline writes '' rather than NULL where it found no IPA.
      ipa: _nullIfBlank(lemma['ipa'] as String?),
      frequencyRank: lemma['frequency_rank'] as int?,
      level: lemma['level'] as String?,
      freqGlobal: lemma['freq_global'] as int?,
      dataSource: _dataSource(lemma['data_source'] as String?),
      senses: [
        for (final row in _dictionary.sensesFor(id))
          SenseEnrichment(
            gloss: row['gloss'] as String,
            orderIndex: row['order_index'] as int? ?? 0,
            dataSource: _dataSource(row['data_source'] as String?),
            examples: _bestFirst(examples[row['id'] as String]),
          ),
      ],
      conjugations: [
        for (final row in _dictionary.conjugationsFor(id))
          _conjugationFrom(row),
      ],
      matchedForm: matchedForm,
    );
  }

  ConjugationEnrichment _conjugationFrom(Row row) => ConjugationEnrichment(
    form: row['form'] as String,
    tense: row['tense'] as String,
    mood: row['mood'] as String,
    person: row['person'] as int,
    number: row['number'] as String,
    isIrregular: (row['is_irregular'] as int? ?? 0) != 0,
  );

  static ExampleEnrichment _exampleFrom(Row row) => ExampleEnrichment(
    text: row['text'] as String,
    translation: _nullIfBlank(row['translation'] as String?),
    blankStart: row['blank_start'] as int?,
    blankEnd: row['blank_end'] as int?,
    // The bundle column is `ref`; it carries the verbatim CC BY-SA citation,
    // which is what the rest of the app calls attribution.
    attribution: _nullIfBlank(row['ref'] as String?),
    orderIndex: row['order_index'] as int? ?? 0,
    dataSource: _dataSource(row['data_source'] as String?),
  );

  /// Puts the most useful example first: cloze-ready before merely readable,
  /// translated before untranslated, `order_index` breaking the tie.
  ///
  /// Two thirds of the bundle's multi-example senses have their blank on the
  /// second sentence, so bundle order alone would hand the cloze builder a
  /// sentence it cannot use and silently drop the exercise. `order_index` still
  /// decides between equally usable examples, which is all it was ever for.
  static List<ExampleEnrichment> _bestFirst(List<ExampleEnrichment>? examples) {
    if (examples == null || examples.isEmpty) return const [];
    return examples..sort((a, b) {
      final byUse = _usefulness(b).compareTo(_usefulness(a));
      return byUse != 0 ? byUse : a.orderIndex.compareTo(b.orderIndex);
    });
  }

  static int _usefulness(ExampleEnrichment e) =>
      (e.isClozeEligible ? 2 : 0) + (e.translation != null ? 1 : 0);

  /// How well [gloss] answers [needle], lower is better, null if not at all.
  ///
  /// [needle] is already folded with [foldRu]; both sides must be, or «счёт»
  /// typed with the ё the keyboard hides never matches «счет».
  static int? _matchTier(String gloss, String needle) {
    for (final variant in GlossText.variants(gloss)) {
      final folded = foldRu(variant).trim();
      if (folded == needle) return 0;
      if (folded.startsWith(needle)) return 1;
    }

    final whole = foldRu(gloss);
    final at = whole.indexOf(needle);
    if (at < 0) return null;
    // A match that starts a word («домашнее задание» for «дом») is a plausible
    // answer; one buried inside another word («домино») almost never is, but it
    // is kept last rather than dropped because Russian compounds are real.
    return at == 0 || !_letter.hasMatch(whole[at - 1]) ? 2 : 3;
  }

  static final _letter = RegExp('[а-яa-z]');

  /// Sorts after every real rank, so unranked words fall to the bottom.
  static const _unranked = 1 << 30;

  static String? _nullIfBlank(String? s) =>
      (s == null || s.trim().isEmpty) ? null : s;

  static DataSource _dataSource(String? raw) => switch (raw) {
    'ai-filled' => DataSource.aiFilled,
    'user' => DataSource.user,
    _ => DataSource.openData,
  };
}

class _ScoredHit {
  const _ScoredHit({required this.tier, required this.hit});
  final int tier;
  final ReverseHit hit;
}
