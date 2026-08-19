import 'package:drift/drift.dart';
import 'package:sqlite3/sqlite3.dart' show Row;
import 'package:uuid/uuid.dart';

import '../../domain/promotion/introduction_scheduler.dart';
import '../../domain/time/clock.dart';
import '../db/app_database.dart';
import '../db/tables.dart';
import '../dictionary/bundled_dictionary.dart';
import '../queries.dart';
import '../settings_repository.dart';
import 'bundle_lemma_copier.dart';

/// Feeds the introduction queue from the CEFR level catalog.
///
/// This is the deliberate exception to «nothing enters SRS without a
/// decision»: the decision is enabling the level, so units are created
/// `active` with a reserved queue position and the Inbox is never
/// involved. Captured words keep the Inbox flow untouched.
///
/// Pacing is not re-implemented: positions come from the existing
/// [IntroductionScheduler.reserve], so `dailyNewUnitLimit`, rebalancing
/// and the lazy conjugation path all keep working unchanged. Pulling one
/// batch inside one transaction makes the import idempotent for free —
/// a crash leaves nothing, exactly like `SeedImporter`.
///
/// Two entry points. [topUpIfNeeded] is the trigger both the Settings
/// toggle and app boot call: it does nothing while the queue still holds
/// [lowWaterDays] of introductions, so calling it often is safe and cheap.
/// [importBatch] is the testable core.
class LevelImportService {
  LevelImportService(
    this._db,
    this.dictionary, {
    this.clock = const SystemClock(),
  });

  final AppDatabase _db;

  /// The read-only bundle to copy out of.
  final BundledDictionary dictionary;

  /// The one source of "now". Never `DateTime.now()` — see `domain/time/`.
  final Clock clock;

  static const _uuid = Uuid();

  /// The queue counts as dry below this many review days of fresh units.
  static const lowWaterDays = 2;

  /// A top-up refills the queue to this many review days of fresh units.
  ///
  /// Small on purpose: ~3 × 10 lemmas builds around a thousand companions,
  /// which the calling isolate absorbs without the jank that forced the
  /// seed import onto `SeedImportRunner`'s isolate at 16,000.
  static const refillDays = 3;

  /// Bundle rows fetched per round while looking for importable lemmas.
  static const _fetchChunk = 64;

  /// Refills the queue if levels are enabled and it has run dry.
  Future<LevelImportResult> topUpIfNeeded({DateTime? now}) async {
    final settings = await SettingsRepository(_db, clock: clock).read();
    if (SettingsRepository.enabledLevelsOf(settings).isEmpty) {
      return LevelImportResult.none;
    }

    final limit =
        settings.dailyNewUnitLimit < 1 ? 1 : settings.dailyNewUnitLimit;
    final queued =
        await IntroductionScheduler(_db, clock: clock).queuedCount();
    if (queued >= limit * lowWaterDays) return LevelImportResult.none;

    return importBatch(limit * refillDays - queued, now: now);
  }

  /// Imports up to [count] catalog words in one transaction.
  ///
  /// «Up to»: lemmas already present, dismissed, or without a usable gloss
  /// are skipped — and still advance the per-level cursor, which is a
  /// high-water mark over CONSIDERED rows exactly as `seedImportedRank`
  /// records "asked for", never "counted". Rows beyond the batch are not
  /// considered and do not move it.
  Future<LevelImportResult> importBatch(int count, {DateTime? now}) async {
    if (count <= 0) return LevelImportResult.none;
    final at = now ?? clock.nowLocal();
    final importedAt = at.millisecondsSinceEpoch;

    return _db.transaction(() async {
      final settings = await SettingsRepository(_db, clock: clock).read();
      final levels = SettingsRepository.enabledLevelsOf(settings);
      if (levels.isEmpty) return LevelImportResult.none;

      final before = await _cursors(levels);
      final working = Map<String, int>.of(before);
      final knownKeys = await existingLemmaKeys(_db);
      final dismissedKeys = await dismissedLemmaKeys(_db);

      final picked = <Row>[];
      var alreadyPresent = 0;
      var dismissed = 0;

      collect:
      while (true) {
        final page = dictionary
            .levelLemmas(cursorByLevel: working, limit: _fetchChunk)
            .toList();
        if (page.isEmpty) break;

        for (final lemma in page) {
          if (picked.length >= count) break collect;
          // Considered: the cursor moves whether or not the word lands.
          working[lemma['level'] as String] = lemma['freq_global'] as int;

          final key = lemmaKeyOf(
            language: lemma['language'] as String,
            text: lemma['text'] as String,
            partOfSpeech: lemma['part_of_speech'] as String? ?? 'unknown',
          );
          if (dismissedKeys.contains(key)) {
            dismissed++;
            continue;
          }
          if (!knownKeys.add(key)) {
            alreadyPresent++;
            continue;
          }
          picked.add(lemma);
        }
      }

      // Gloss-less lemmas fall out here and stay behind the cursor —
      // unimportable forever, not postponed. Same rule as `seedSlice`.
      final slice = dictionary.sliceForLemmas(picked);

      final examplesBySense = <String, List<Row>>{};
      for (final lemma in slice.lemmas) {
        for (final row in dictionary.examplesForLemma(
          lemma['id'] as String,
        )) {
          (examplesBySense[row['sense_id'] as String] ??= <Row>[]).add(row);
        }
      }

      // Reserved INSIDE the transaction, before any unit lands — the same
      // order `PromotionService.promoteIn` uses, and for the same reason:
      // the reservation is derived from a live COUNT of waiting units.
      final slots = await IntroductionScheduler(_db, clock: clock).reserve(
        slice.lemmas.length,
        dailyLimit: settings.dailyNewUnitLimit,
        now: at,
        cutoffHour: settings.dayCutoffHour,
      );

      final copies = BundleCopyBatch();
      final units = <LearningUnitsCompanion>[];
      final sources = <SourcesCompanion>[];

      for (var i = 0; i < slice.lemmas.length; i++) {
        final lemma = slice.lemmas[i];
        final bundleLemmaId = lemma['id'] as String;
        final unitSense = slice.firstUsableSense(bundleLemmaId);
        if (unitSense == null) continue; // belt and braces, as SeedImporter

        final copied = copyBundleLemma(
          batch: copies,
          lemma: lemma,
          senses: slice.sensesByLemma[bundleLemmaId] ?? const <Row>[],
          conjugations:
              slice.conjugationsByLemma[bundleLemmaId] ?? const <Row>[],
          examplesBySense: examplesBySense,
          unitSense: unitSense,
          nowMs: importedAt,
        );

        final unitId = _uuid.v4();
        units.add(
          LearningUnitsCompanion.insert(
            id: unitId,
            kind: UnitKind.sense,
            senseId: Value(copied.unitSenseId),
            // Straight into the introduction queue: `active` and `fresh`
            // with a reserved position. FSRS memory stays untouched until
            // the first real grade, exactly as promotion leaves it.
            status: UnitStatus.active,
            dueAt: Value(slots[i]),
            createdAt: importedAt,
            updatedAt: importedAt,
          ),
        );
        sources.add(
          SourcesCompanion.insert(
            id: _uuid.v4(),
            learningUnitId: unitId,
            kind: SourceKind.catalogLevel,
            capturedAt: importedAt,
            // The level code, verbatim: the UI formats, data states.
            note: Value(lemma['level'] as String),
            createdAt: importedAt,
            updatedAt: importedAt,
          ),
        );
      }

      if (copies.lemmas.isNotEmpty) {
        await _db.batch((batch) {
          batch
            ..insertAll(_db.lemmas, copies.lemmas)
            ..insertAll(_db.senses, copies.senses)
            ..insertAll(_db.exampleSentences, copies.examples)
            ..insertAll(_db.conjugationForms, copies.forms)
            ..insertAll(_db.learningUnits, units)
            ..insertAll(_db.sources, sources);
        });
      }

      await _writeCursors(working, before);

      return LevelImportResult(
        lemmasImported: copies.lemmas.length,
        unitsCreated: units.length,
        alreadyPresent: alreadyPresent,
        dismissed: dismissed,
        importedAtMs: importedAt,
      );
    });
  }

  /// The stored cursor per enabled level, 0 where none exists yet.
  Future<Map<String, int>> _cursors(Set<String> levels) async {
    final rows = await _db.select(_db.levelImportCursors).get();
    final stored = {
      for (final row in rows) row.level: row.importedFreqGlobal,
    };
    return {for (final level in levels) level: stored[level] ?? 0};
  }

  Future<void> _writeCursors(
    Map<String, int> working,
    Map<String, int> before,
  ) async {
    for (final entry in working.entries) {
      if (entry.value == before[entry.key]) continue;
      await _db.into(_db.levelImportCursors).insertOnConflictUpdate(
        LevelImportCursorsCompanion.insert(
          level: entry.key,
          importedFreqGlobal: Value(entry.value),
        ),
      );
    }
  }
}

/// What one [LevelImportService.importBatch] actually wrote.
class LevelImportResult {
  const LevelImportResult({
    required this.lemmasImported,
    required this.unitsCreated,
    required this.alreadyPresent,
    required this.dismissed,
    required this.importedAtMs,
  });

  static const none = LevelImportResult(
    lemmasImported: 0,
    unitsCreated: 0,
    alreadyPresent: 0,
    dismissed: 0,
    importedAtMs: 0,
  );

  /// Lemmas copied into the user database this batch — equal to
  /// [unitsCreated] by construction, one unit per lemma.
  final int lemmasImported;

  /// Active units created: exactly one per imported lemma.
  final int unitsCreated;

  /// Considered words the user already had. Left untouched.
  final int alreadyPresent;

  /// Considered words the user had put away with «я это уже знаю».
  /// Skipped for a different reason than [alreadyPresent] — they are not
  /// in the database at all — and counted apart so the number can never be
  /// read as "you already had these".
  final int dismissed;

  /// The transaction timestamp all rows in this batch were stamped with.
  final int importedAtMs;

  @override
  String toString() =>
      'LevelImportResult(lemmas: $lemmasImported, units: $unitsCreated, '
      'alreadyPresent: $alreadyPresent, dismissed: $dismissed)';
}
