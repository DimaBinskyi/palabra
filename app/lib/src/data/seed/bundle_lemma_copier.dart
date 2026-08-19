import 'package:drift/drift.dart';
import 'package:sqlite3/sqlite3.dart' show Row;
import 'package:uuid/uuid.dart';

import '../../domain/text/text_fold.dart';
import '../db/app_database.dart';
import '../db/tables.dart';
import '../queries.dart';

/// The ONE shape in which bundle reference rows become user-database rows.
///
/// Extracted from `SeedImporter` so the level import cannot drift from the
/// seed import: both copy a lemma, ALL of its senses (unusable ones
/// included — they belong on the reference card), their examples, and the
/// verb's full paradigm as reference rows, and both choose the same sense
/// for the learning unit. What they differ on — Inbox versus introduction
/// queue — stays in the callers.
class BundleCopyBatch {
  final lemmas = <LemmasCompanion>[];
  final senses = <SensesCompanion>[];
  final examples = <ExampleSentencesCompanion>[];
  final forms = <ConjugationFormsCompanion>[];
}

/// What [copyBundleLemma] created for one lemma.
class CopiedLemma {
  const CopiedLemma({required this.lemmaId, required this.unitSenseId});

  /// The fresh user-database id of the copied lemma row.
  final String lemmaId;

  /// The user-database id of the sense the learning unit should point at.
  final String unitSenseId;
}

const _uuid = Uuid();

/// Builds the companions that copy one bundle lemma into [batch].
///
/// [unitSense] must be one of [senses] — callers get it from
/// `SeedSlice.firstUsableSense`, which is the single definition of "which
/// sense becomes the card".
CopiedLemma copyBundleLemma({
  required BundleCopyBatch batch,
  required Row lemma,
  required List<Row> senses,
  required List<Row> conjugations,
  required Map<String, List<Row>> examplesBySense,
  required Row unitSense,
  required int nowMs,
}) {
  final word = lemma['text'] as String;
  final lemmaId = _uuid.v4();

  batch.lemmas.add(
    LemmasCompanion.insert(
      id: lemmaId,
      word: word,
      // Written on EVERY insert path. A row without it is invisible to
      // search, silently and forever, because SQLite's `lower()` is
      // ASCII-only and cannot derive it in a query.
      wordFolded: Value(foldEs(word)),
      language: lemma['language'] as String,
      partOfSpeech: lemma['part_of_speech'] as String? ?? 'unknown',
      gender: Value(nullIfBlank(lemma['gender'] as String?)),
      ipa: Value(nullIfBlank(lemma['ipa'] as String?)),
      frequencyRank: Value(lemma['frequency_rank'] as int?),
      // v4: both level facts travel with every copy — the fresh tier
      // orders by freq_global and the levels screen groups by level.
      level: Value(lemma['level'] as String?),
      freqGlobal: Value(lemma['freq_global'] as int?),
      // Preserved, not flattened: `openData` rows are Wiktionary-derived
      // and carry CC BY-SA obligations the attribution screen states, and
      // `aiFilled` ones are marked as such on the word card.
      dataSource: bundleDataSource(lemma['data_source'] as String?),
      createdAt: nowMs,
      updatedAt: nowMs,
    ),
  );

  String? unitSenseId;
  for (final sense in senses) {
    final senseId = _uuid.v4();
    final gloss = sense['gloss'] as String;
    // Every sense is copied, including the unusable ones: they belong on
    // the word's reference card even though nothing can be asked about
    // them. Only ONE of them becomes a learning unit.
    batch.senses.add(
      SensesCompanion.insert(
        id: senseId,
        lemmaId: lemmaId,
        gloss: gloss,
        glossFolded: Value(foldRu(gloss)),
        orderIndex: Value(sense['order_index'] as int? ?? 0),
        dataSource: bundleDataSource(sense['data_source'] as String?),
        createdAt: nowMs,
        updatedAt: nowMs,
      ),
    );
    if (sense['id'] == unitSense['id']) unitSenseId = senseId;

    for (final example in examplesBySense[sense['id']] ?? const <Row>[]) {
      batch.examples.add(
        ExampleSentencesCompanion.insert(
          id: _uuid.v4(),
          senseId: senseId,
          sentence: example['text'] as String,
          translation: Value(nullIfBlank(example['translation'] as String?)),
          // Copied verbatim: the offsets were computed at build time
          // against this exact string; recomputing them here would be a
          // second definition of "where the blank goes".
          blankStart: Value(example['blank_start'] as int?),
          blankEnd: Value(example['blank_end'] as int?),
          attribution: Value(nullIfBlank(example['ref'] as String?)),
          orderIndex: Value(example['order_index'] as int? ?? 0),
          dataSource: bundleDataSource(example['data_source'] as String?),
          createdAt: nowMs,
          updatedAt: nowMs,
        ),
      );
    }
  }

  for (final form in conjugations) {
    // Reference rows only. Units for a verb's forms are created lazily, on
    // first practice — see `CaptureRepository.ensureUnitForForm` and
    // `PromotionService`.
    batch.forms.add(
      ConjugationFormsCompanion.insert(
        id: _uuid.v4(),
        lemmaId: lemmaId,
        form: form['form'] as String,
        tense: form['tense'] as String,
        mood: form['mood'] as String,
        person: form['person'] as int,
        number: form['number'] as String,
        isIrregular: Value((form['is_irregular'] as int? ?? 0) != 0),
        createdAt: nowMs,
        updatedAt: nowMs,
      ),
    );
  }

  return CopiedLemma(lemmaId: lemmaId, unitSenseId: unitSenseId!);
}

/// The bundle spells provenance `open-data`; the user database stores the
/// Dart enum name, because that is what `textEnum` reads back.
DataSource bundleDataSource(String? raw) => switch (raw) {
  'ai-filled' => DataSource.aiFilled,
  'user' => DataSource.user,
  _ => DataSource.openData,
};

/// The pipeline writes `''` rather than NULL where it found nothing.
String? nullIfBlank(String? s) => (s == null || s.trim().isEmpty) ? null : s;

/// `language|text|part_of_speech` for every lemma already in [db].
///
/// Deliberately NOT filtered through `alive()`: the UNIQUE constraint on
/// `(language, text, part_of_speech)` does not exempt soft-deleted rows,
/// so a "removed" lemma is still a collision.
Future<Set<String>> existingLemmaKeys(AppDatabase db) async {
  final table = db.lemmas;
  final query = db.selectOnly(table)
    ..addColumns([table.language, table.word, table.partOfSpeech]);
  return {
    for (final row in await query.get())
      lemmaKeyOf(
        language: row.read(table.language)!,
        text: row.read(table.word)!,
        partOfSpeech: row.read(table.partOfSpeech)!,
      ),
  };
}

/// The keys behind «Слова, которые я знаю».
///
/// Read straight from [DismissedLemmas] rather than through
/// `VocabularyRepository.dismissedLemmaKeys()` on purpose: the importers
/// run holding nothing but the `AppDatabase` they were handed. The two
/// must agree: `restraint_and_data_consistency_test.dart` asserts this set
/// is exactly the dismissed half of
/// `VocabularyRepository.excludedLemmaKeys()`.
Future<Set<String>> dismissedLemmaKeys(AppDatabase db) async {
  final table = db.dismissedLemmas;
  final query = db.selectOnly(table)..addColumns([table.lemmaKey]);
  return {for (final row in await query.get()) row.read(table.lemmaKey)!};
}
