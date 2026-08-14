import 'package:drift/drift.dart';
import 'package:sqlite3/sqlite3.dart' show Row;
import 'package:uuid/uuid.dart';

import '../../domain/text/text_fold.dart';
import '../../domain/time/clock.dart';
import '../db/app_database.dart';
import '../db/tables.dart';
import '../dictionary/bundled_dictionary.dart';
import '../queries.dart';
import '../settings_repository.dart';

/// Progress of a running import: how many seed lemmas of [total] are done.
///
/// Determinate on purpose. «Импортируем…» with an indeterminate spinner is the
/// same screen for two seconds and for twenty, and the 2920-word choice really
/// does take an order of magnitude longer than the 500-word one.
typedef SeedImportProgress = void Function(int done, int total);

/// Copies a rank slice of the bundled dictionary into the user database.
///
/// The source is the BUNDLE, never `seed_inbox.tsv`. All 2920 bundle lemmas
/// carry `in_seed = 1` with ranks 1..2920, so the TSV is a strict duplicate —
/// and a lossier one, because its gloss column is a `;`-join: `ir` reads
/// «идти; ехать» there while the bundle holds three separate senses (идти /
/// ехать / собираться). Importing the TSV would collapse meanings on day one,
/// which is precisely what a sense-level model exists to prevent.
///
/// Everything happens inside ONE transaction, and that is what makes the import
/// idempotent for free: a crash halfway through leaves nothing behind, so there
/// is no resumability machinery, no progress checkpoint, and no half-imported
/// state for the dedupe path to reason about.
///
/// **Pure on purpose.** [import] takes the [AppDatabase] it writes to rather
/// than opening one, so tests can drive it against `AppDatabase.memory()`.
/// `SeedImportRunner` is the half that knows about isolates — drift's
/// `computeWithDatabase` cannot serialise an in-memory database, so collapsing
/// the two would leave an on-device integration test as the only way to test any
/// of this.
class SeedImporter {
  SeedImporter(this.dictionary, {this.clock = const SystemClock()});

  /// The read-only bundle to copy out of.
  final BundledDictionary dictionary;

  /// The one source of "now". Never `DateTime.now()` — see `domain/time/`.
  final Clock clock;

  static const _uuid = Uuid();

  /// Provenance stamped on every unit the import creates.
  ///
  /// This is what the «Из учебника» filter reads, and it is also what keeps the
  /// frequency claim honest: `frequency_rank` is derived from the owner's
  /// *Nuevo español en marcha* A1–A2 textbooks, not from Spanish at large.
  static const sourceNote = 'Nuevo español en marcha A1–A2';

  /// Roughly how many times [SeedImportProgress] fires across one import.
  ///
  /// Twenty is enough to animate a bar smoothly and few enough that the port
  /// hop per tick is invisible; a message per lemma would be 2798 hops to move
  /// a progress bar 2798 pixels it does not have.
  static const _progressTicks = 20;

  /// Copies `(fromRankExclusive, toRankInclusive]` of the seed into [db].
  ///
  /// Bounds are exclusive at the bottom so a user who took the 500-word slice
  /// and later wants everything asks for `(500, 2920]` and gets exactly the
  /// words they do not have yet.
  ///
  /// [now] pins the batch timestamp; it defaults to [clock]. Every row the
  /// import writes — lemma, sense, example, form, unit and source — carries that
  /// ONE value, which is what makes the Inbox's default `createdAt` ordering
  /// stable rather than a scramble of whatever order 10,000 inserts happened to
  /// land in.
  Future<SeedImportResult> import(
    AppDatabase db, {
    required int fromRankExclusive,
    required int toRankInclusive,
    SeedImportProgress? onProgress,
    DateTime? now,
  }) async {
    final importedAt = (now ?? clock.nowUtc()).millisecondsSinceEpoch;

    // Assigned inside the transaction, reported after it commits: a progress bar
    // that reaches 100% while the write is still open would let the caller close
    // the sheet on an import that can still roll back.
    var considered = 0;

    final result = await db.transaction(() async {
      // Every dedupe key already in the table, read once. The alternative is a
      // SELECT per lemma, i.e. 2798 extra round trips to import 2798 words.
      //
      // Deliberately NOT filtered through `alive()`: the UNIQUE constraint on
      // `(language, text, part_of_speech)` does not exempt soft-deleted rows, so
      // a "removed" lemma is still a collision, and inserting past it would
      // abort the whole import rather than quietly duplicate.
      final knownKeys = await _existingLemmaKeys(db);

      // «Я это уже знаю» is an answer about the WORD, not about the browser it
      // was given in. The bundle browser filters on captured ∪ dismissed
      // (`VocabularyRepository.excludedLemmaKeys`); without the same set here, a
      // later top-up import would hand every dismissed word straight back into
      // the Inbox — as a decision the user has already taken, and taken against.
      final dismissedKeys = await _dismissedLemmaKeys(db);

      final slice = dictionary.seedSlice(
        fromRankExclusive: fromRankExclusive,
        toRankInclusive: toRankInclusive,
      );
      final examplesBySense = _examplesBySense();

      final lemmas = <LemmasCompanion>[];
      final senses = <SensesCompanion>[];
      final examples = <ExampleSentencesCompanion>[];
      final forms = <ConjugationFormsCompanion>[];
      final units = <LearningUnitsCompanion>[];
      final sources = <SourcesCompanion>[];
      var alreadyPresent = 0;
      var dismissed = 0;

      final total = slice.lemmas.length;
      considered = total;
      final tick = total < _progressTicks ? 1 : (total / _progressTicks).ceil();
      onProgress?.call(0, total);

      for (var i = 0; i < total; i++) {
        final lemma = slice.lemmas[i];
        final bundleLemmaId = lemma['id'] as String;
        final word = lemma['text'] as String;
        final language = lemma['language'] as String;
        final partOfSpeech = lemma['part_of_speech'] as String? ?? 'unknown';

        final key = lemmaKeyOf(
          language: language,
          text: word,
          partOfSpeech: partOfSpeech,
        );

        // Counted apart from `alreadyPresent`: these words are NOT in the user's
        // database, so «уже было» would be a lie, and lumping them together
        // would make the two states indistinguishable in the result — the
        // difference between "you have this" and "you said no to this".
        if (dismissedKeys.contains(key)) {
          dismissed++;
          continue;
        }

        // `add` returns false when the key was already there, which covers both
        // "the user caught this word last week" and "this range was imported
        // before" in one lookup.
        if (!knownKeys.add(key)) {
          alreadyPresent++;
          continue;
        }

        // `seedSlice` has already dropped the lemmas whose every gloss is
        // unusable, so this is belt and braces — but it is the belt that stops a
        // future bundle from putting a word no exercise can ask about into the
        // Inbox, where it would sit forever collecting a decision the user
        // cannot make.
        final unitSense = slice.firstUsableSense(bundleLemmaId);
        if (unitSense == null) continue;

        final lemmaId = _uuid.v4();
        lemmas.add(
          LemmasCompanion.insert(
            id: lemmaId,
            word: word,
            // Written on EVERY insert path. A row without it is invisible to
            // search, silently and forever, because SQLite's `lower()` is
            // ASCII-only and cannot derive it in a query.
            wordFolded: Value(foldEs(word)),
            language: language,
            partOfSpeech: partOfSpeech,
            gender: Value(_nullIfBlank(lemma['gender'] as String?)),
            ipa: Value(_nullIfBlank(lemma['ipa'] as String?)),
            frequencyRank: Value(lemma['frequency_rank'] as int?),
            // Preserved, not flattened: `openData` rows are Wiktionary-derived
            // and carry CC BY-SA obligations the attribution screen states, and
            // `aiFilled` ones are marked as such on the word card.
            dataSource: _dataSource(lemma['data_source'] as String?),
            createdAt: importedAt,
            updatedAt: importedAt,
          ),
        );

        String? unitSenseId;
        for (final sense
            in slice.sensesByLemma[bundleLemmaId] ?? const <Row>[]) {
          final senseId = _uuid.v4();
          final gloss = sense['gloss'] as String;
          // Every sense is copied, including the unusable ones: they belong on
          // the word's reference card even though nothing can be asked about
          // them. Only ONE of them becomes a learning unit.
          senses.add(
            SensesCompanion.insert(
              id: senseId,
              lemmaId: lemmaId,
              gloss: gloss,
              glossFolded: Value(foldRu(gloss)),
              orderIndex: Value(sense['order_index'] as int? ?? 0),
              dataSource: _dataSource(sense['data_source'] as String?),
              createdAt: importedAt,
              updatedAt: importedAt,
            ),
          );
          if (sense['id'] == unitSense['id']) unitSenseId = senseId;

          for (final example in examplesBySense[sense['id']] ?? const <Row>[]) {
            examples.add(
              ExampleSentencesCompanion.insert(
                id: _uuid.v4(),
                senseId: senseId,
                sentence: example['text'] as String,
                translation: Value(
                  _nullIfBlank(example['translation'] as String?),
                ),
                // Copied verbatim. The offsets were computed at build time
                // against this exact string; recomputing them here would be a
                // second definition of "where the blank goes".
                blankStart: Value(example['blank_start'] as int?),
                blankEnd: Value(example['blank_end'] as int?),
                attribution: Value(_nullIfBlank(example['ref'] as String?)),
                orderIndex: Value(example['order_index'] as int? ?? 0),
                dataSource: _dataSource(example['data_source'] as String?),
                createdAt: importedAt,
                updatedAt: importedAt,
              ),
            );
          }
        }

        for (final form
            in slice.conjugationsByLemma[bundleLemmaId] ?? const <Row>[]) {
          // Reference rows only. Units for the six presente forms are created at
          // PROMOTION, by `PromotionService`: 115 verbs sit in ranks 1–500 alone,
          // and 690 extra Inbox rows — over half of them `hablo`/`hablas`/
          // `habla` — would each demand a decision no human should make.
          forms.add(
            ConjugationFormsCompanion.insert(
              id: _uuid.v4(),
              lemmaId: lemmaId,
              form: form['form'] as String,
              tense: form['tense'] as String,
              mood: form['mood'] as String,
              person: form['person'] as int,
              number: form['number'] as String,
              isIrregular: Value((form['is_irregular'] as int? ?? 0) != 0),
              createdAt: importedAt,
              updatedAt: importedAt,
            ),
          );
        }

        final unitId = _uuid.v4();
        units.add(
          LearningUnitsCompanion.insert(
            id: unitId,
            kind: UnitKind.sense,
            senseId: Value(unitSenseId),
            // Inbox with a null `dueAt`: an import is not a decision. Nothing
            // the seed brings in enters the review rotation until the user
            // promotes it, which is what stops «вот вам 500 карточек» on the
            // first morning.
            status: UnitStatus.inbox,
            createdAt: importedAt,
            updatedAt: importedAt,
          ),
        );
        sources.add(
          SourcesCompanion.insert(
            id: _uuid.v4(),
            learningUnitId: unitId,
            kind: SourceKind.lesson,
            capturedAt: importedAt,
            note: const Value(sourceNote),
            createdAt: importedAt,
            updatedAt: importedAt,
          ),
        );

        // `i > 0` because the zero tick was already sent before the loop: a
        // progress bar that reports 0 twice looks stuck at the one moment the
        // user is deciding whether the app has hung.
        if (i > 0 && i % tick == 0) onProgress?.call(i, total);
      }

      // One batch, in foreign-key order — drift runs batched statements in the
      // order they were added, and `PRAGMA foreign_keys` is ON, so a sense
      // inserted before its lemma is an error rather than a warning. Nested in
      // the surrounding transaction, so this commits with everything else or not
      // at all.
      //
      // Every companion of a table carries the same set of columns, so each
      // table costs exactly one prepared statement rather than one per shape.
      if (lemmas.isNotEmpty) {
        await db.batch((batch) {
          batch
            ..insertAll(db.lemmas, lemmas)
            ..insertAll(db.senses, senses)
            ..insertAll(db.exampleSentences, examples)
            ..insertAll(db.conjugationForms, forms)
            ..insertAll(db.learningUnits, units)
            ..insertAll(db.sources, sources);
        });
      }

      final settings = SettingsRepository(db, clock: clock);
      final before = await settings.ensureRow();
      // A high-water MARK, not the last range imported: someone who took all
      // 2920 and then re-runs the 500 slice from Settings must not have the mark
      // walked backwards, or the Inbox would offer to import words it already
      // holds. The empty-gloss skips leave a gap in the ranks actually present,
      // and that gap is fine — the mark says "asked for", not "counted".
      final highWaterRank = before.seedImportedRank > toRankInclusive
          ? before.seedImportedRank
          : toRankInclusive;
      if (highWaterRank != before.seedImportedRank) {
        await settings.setSeedImportedRank(highWaterRank);
      }
      // In the same transaction as the rows themselves: a first run that
      // imported but did not record it would show the onboarding screen again
      // and offer to import the whole thing a second time.
      if (!before.onboardingSeen) {
        await settings.setOnboardingSeen(value: true);
      }

      return SeedImportResult(
        lemmasImported: lemmas.length,
        sensesCopied: senses.length,
        examplesCopied: examples.length,
        conjugationFormsCopied: forms.length,
        unitsCreated: units.length,
        alreadyPresent: alreadyPresent,
        dismissed: dismissed,
        highWaterRank: highWaterRank,
        importedAtMs: importedAt,
      );
    });

    onProgress?.call(considered, considered);
    return result;
  }

  /// The keys behind «Слова, которые я знаю».
  ///
  /// Read straight from [DismissedLemmas] rather than through
  /// `VocabularyRepository.dismissedLemmaKeys()` on purpose: this class is the
  /// half of the import that runs inside drift's isolate, where it holds nothing
  /// but the `AppDatabase` it was handed, and pulling a repository in would drag
  /// a `Clock` and the whole vocabulary query surface across the port with it.
  /// The two must agree: `restraint_and_data_consistency_test.dart` asserts this
  /// set is exactly the dismissed half of
  /// `VocabularyRepository.excludedLemmaKeys()`.
  Future<Set<String>> _dismissedLemmaKeys(AppDatabase db) async {
    final table = db.dismissedLemmas;
    final query = db.selectOnly(table)..addColumns([table.lemmaKey]);
    return {for (final row in await query.get()) row.read(table.lemmaKey)!};
  }

  /// `language|text|part_of_speech` for every lemma already in [db].
  Future<Set<String>> _existingLemmaKeys(AppDatabase db) async {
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

  /// Every example sentence in the bundle, grouped by the sense it belongs to.
  ///
  /// Examples are copied along with the seed even though the import is usually
  /// described in terms of lemmas, senses, forms and units. Without them cloze
  /// is impossible for every imported word — 196 of the bundle's 512 sentences
  /// (132 of them cloze-ready) hang off ranks 1–500 — and nothing else would
  /// ever bring them in: the v1→v2 example backfill only runs on an UPGRADE, and
  /// a fresh install is created at v2. Copy-on-capture already copies examples
  /// one word at a time; this is the same copy, in bulk.
  ///
  /// One scan of a 512-row table rather than `examplesForLemma` per lemma, which
  /// would be 2798 round trips for a full import.
  Map<String, List<Row>> _examplesBySense() {
    final grouped = <String, List<Row>>{};
    for (final row in dictionary.db.select(
      'SELECT * FROM example ORDER BY sense_id, order_index',
    )) {
      (grouped[row['sense_id'] as String] ??= <Row>[]).add(row);
    }
    return grouped;
  }

  /// The bundle spells provenance `open-data`; the user database stores the Dart
  /// enum name, because that is what `textEnum` reads back.
  static DataSource _dataSource(String? raw) => switch (raw) {
    'ai-filled' => DataSource.aiFilled,
    'user' => DataSource.user,
    _ => DataSource.openData,
  };

  /// The pipeline writes `''` rather than NULL where it found nothing.
  static String? _nullIfBlank(String? s) =>
      (s == null || s.trim().isEmpty) ? null : s;
}

/// What one [SeedImporter.import] actually wrote.
///
/// Plain integers so the whole object survives the hop back from the import
/// isolate, and so the caller can say «добавлено 496 слов» without counting rows
/// itself.
class SeedImportResult {
  const SeedImportResult({
    required this.lemmasImported,
    required this.sensesCopied,
    required this.examplesCopied,
    required this.conjugationFormsCopied,
    required this.unitsCreated,
    required this.alreadyPresent,
    required this.dismissed,
    required this.highWaterRank,
    required this.importedAtMs,
  });

  /// New headwords written. Fewer than the range asked for: 122 of the 2920
  /// bundled lemmas have no usable gloss and are never imported.
  final int lemmasImported;

  /// Senses copied — ALL of them, including the ones nothing can ask about.
  final int sensesCopied;

  final int examplesCopied;

  /// Presente forms copied as reference rows. None of them became a unit.
  final int conjugationFormsCopied;

  /// Inbox units created: exactly one per imported lemma.
  final int unitsCreated;

  /// Lemmas in the range the user already had, and which were left untouched.
  final int alreadyPresent;

  /// Lemmas in the range the user had put away with «я это уже знаю».
  ///
  /// Skipped, and skipped for a different reason than [alreadyPresent]: they are
  /// not in the database at all. Kept separate so the number can never be read
  /// as "you already had these".
  final int dismissed;

  /// `AppSettings.seedImportedRank` after the import.
  final int highWaterRank;

  /// The single `createdAt` every imported row carries.
  final int importedAtMs;

  @override
  String toString() =>
      'SeedImportResult(lemmas: $lemmasImported, units: $unitsCreated, '
      'senses: $sensesCopied, examples: $examplesCopied, '
      'forms: $conjugationFormsCopied, alreadyPresent: $alreadyPresent, '
      'dismissed: $dismissed, rank: $highWaterRank)';
}
