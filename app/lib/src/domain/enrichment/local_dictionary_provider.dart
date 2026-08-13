import 'package:sqlite3/sqlite3.dart' show Row;

import '../../data/db/tables.dart' show DataSource;
import '../../data/dictionary/bundled_dictionary.dart';
import 'enrichment_provider.dart';

/// Offline enrichment against the bundled dictionary. Free, no network, no LLM.
///
/// This is the whole of Palabra's "enrichment" story — it replaces the runtime
/// LLM proxy the original concept called for (decision 2026-07-10).
class LocalDictionaryProvider implements EnrichmentProvider {
  LocalDictionaryProvider(this._dictionary);

  final BundledDictionary _dictionary;

  /// The language pair the loaded bundle actually covers.
  String get bundleLang => _dictionary.meta['lang'] ?? 'es';
  String get bundleGlossLang => _dictionary.meta['gloss_lang'] ?? 'ru';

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

  LemmaEnrichment _enrichmentFor(
    Row lemma, {
    ConjugationEnrichment? matchedForm,
  }) {
    final id = lemma['id'] as String;

    return LemmaEnrichment(
      text: lemma['text'] as String,
      language: lemma['language'] as String,
      partOfSpeech: lemma['part_of_speech'] as String? ?? 'unknown',
      // The pipeline writes '' rather than NULL where it found no IPA.
      ipa: _nullIfBlank(lemma['ipa'] as String?),
      frequencyRank: lemma['frequency_rank'] as int?,
      dataSource: _dataSource(lemma['data_source'] as String?),
      senses: [
        for (final row in _dictionary.sensesFor(id))
          SenseEnrichment(
            gloss: row['gloss'] as String,
            orderIndex: row['order_index'] as int? ?? 0,
            dataSource: _dataSource(row['data_source'] as String?),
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

  static String? _nullIfBlank(String? s) =>
      (s == null || s.trim().isEmpty) ? null : s;

  static DataSource _dataSource(String? raw) => switch (raw) {
    'ai-filled' => DataSource.aiFilled,
    'user' => DataSource.user,
    _ => DataSource.openData,
  };
}
