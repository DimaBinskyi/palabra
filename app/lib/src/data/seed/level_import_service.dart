import 'package:drift/drift.dart';
import 'package:sqlite3/sqlite3.dart' show Row;
import 'package:uuid/uuid.dart';

import '../../domain/text/gloss_text.dart';
import '../../domain/time/clock.dart';
import '../db/app_database.dart';
import '../db/tables.dart';
import '../dictionary/bundled_dictionary.dart';
import '../queries.dart';
import 'bundle_lemma_copier.dart';

/// Reports import progress: [done] of [total] level words considered.
typedef LevelImportProgress = void Function(int done, int total);

/// Fills the Инбокс from the CEFR level catalog — and empties it back.
///
/// Enabling a level imports the WHOLE level as untriaged Инбокс rows: status
/// `inbox`, `dueAt` null, nothing scheduled. «Nothing enters SRS without a
/// decision» has no exceptions left — the decision happens in the Инбокс,
/// with the same swipes, bulk promote and pace slider every other word gets.
///
/// [importLevel] is the testable core; `LevelImportRunner` is the isolate
/// plumbing the UI calls, because a whole level builds tens of thousands of
/// companions — over a hundred thousand rows for B1 — and the calling
/// isolate owes the user a frame.
///
/// `level_import_cursors` is deliberately no longer read or written: a
/// whole-level import has no position to remember, and the dedupe below
/// answers every question the cursor used to. The table stays in the schema
/// because dropping a table is a migration this change does not need.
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

  /// Bundle rows fetched per round while walking the level.
  static const _fetchChunk = 256;

  /// Progress is reported roughly this many times, plus the closing tick.
  static const _progressEvery = 64;

  /// Imports every usable word of [level] into the Инбокс, one transaction.
  ///
  /// Per candidate, in global-frequency order:
  /// - dismissed with «я это уже знаю» → skipped, counted apart;
  /// - lemma already local WITH any unit row, alive or dead → skipped as
  ///   [LevelImportResult.alreadyPresent]. Dead units count on purpose:
  ///   «Убрать» was a decision, and re-enabling a level must not overturn it;
  /// - lemma already local with NO unit rows (what [removeLevel] leaves
  ///   behind) → a fresh inbox unit on its first usable sense, no re-copy;
  /// - unknown → copied via [copyBundleLemma] plus an inbox unit.
  ///
  /// Gloss-less words are dropped by `sliceForLemmas` (fresh copies) and by
  /// the same [GlossText.isEmpty] rule (revives): a card no exercise can ask
  /// about must not sit in a queue of decisions.
  Future<LevelImportResult> importLevel(
    String level, {
    LevelImportProgress? onProgress,
    DateTime? now,
  }) async {
    final at = now ?? clock.nowLocal();
    final importedAt = at.millisecondsSinceEpoch;
    final total = dictionary.levelCounts[level] ?? 0;

    // Assigned inside the transaction, read after it commits: the closing
    // tick below must not fire while the write can still roll back.
    var considered = 0;

    final result = await _db.transaction(() async {
      final localIdByKey = await _localLemmaIdsByKey();
      // Same table, same answer as a separate keys-only scan would give — the
      // id this map already carries makes that second scan pointless.
      final knownKeys = Set<String>.of(localIdByKey.keys);
      final dismissedKeys = await dismissedLemmaKeys(_db);

      final fresh = <Row>[];
      final knownLemmaIds = <String>{};
      var dismissed = 0;

      // The cursor map is in-memory paging state, nothing more: it starts at
      // zero and walks the whole level.
      final working = <String, int>{level: 0};
      while (true) {
        final page = dictionary
            .levelLemmas(cursorByLevel: working, limit: _fetchChunk)
            .toList();
        if (page.isEmpty) break;
        for (final lemma in page) {
          working[level] = lemma['freq_global'] as int;
          considered++;
          if (considered % _progressEvery == 0) {
            // The manifest and the walk agree today; when they stop
            // agreeing the bar must stretch, never regress.
            onProgress?.call(
              considered,
              considered > total ? considered : total,
            );
          }

          final key = lemmaKeyOf(
            language: lemma['language'] as String,
            text: lemma['text'] as String,
            partOfSpeech: lemma['part_of_speech'] as String? ?? 'unknown',
          );
          if (dismissedKeys.contains(key)) {
            dismissed++;
            continue;
          }
          if (knownKeys.contains(key)) {
            final localId = localIdByKey[key];
            if (localId != null) knownLemmaIds.add(localId);
            continue;
          }
          knownKeys.add(key);
          fresh.add(lemma);
        }
      }

      // Which known lemmas actually need a unit: none of their senses has any
      // unit row, alive or dead. A dead unit is a triage decision.
      final withUnits = await _lemmaIdsWithAnyUnit(knownLemmaIds);
      final reviveIds = knownLemmaIds.difference(withUnits);
      final reviveSense = await _firstUsableSenseFor(reviveIds);
      // A known lemma with no unit and no usable gloss is neither present
      // nor revivable — dropped exactly as a gloss-less fresh word is.
      final alreadyPresent = knownLemmaIds.length - reviveIds.length;

      // Fresh copies, gloss-less dropped exactly as the bundle drops them.
      final slice = dictionary.sliceForLemmas(fresh);
      final examplesBySense = _examplesForLemmas([
        for (final lemma in slice.lemmas) lemma['id'] as String,
      ]);

      final copies = BundleCopyBatch();
      final units = <LearningUnitsCompanion>[];
      final sources = <SourcesCompanion>[];

      void addUnit(String senseId) {
        final unitId = _uuid.v4();
        units.add(
          LearningUnitsCompanion.insert(
            id: unitId,
            kind: UnitKind.sense,
            senseId: Value(senseId),
            // Инбокс, and `dueAt` stays null: that is what keeps untriaged
            // words out of every queue. Promotion is the user's move.
            status: UnitStatus.inbox,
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
            // The level code, verbatim: the UI formats, data states — and
            // [removeLevel] selects on exactly this note.
            note: Value(level),
            createdAt: importedAt,
            updatedAt: importedAt,
          ),
        );
      }

      for (final lemma in slice.lemmas) {
        final bundleLemmaId = lemma['id'] as String;
        final unitSense = slice.firstUsableSense(bundleLemmaId);
        if (unitSense == null) continue;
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
        addUnit(copied.unitSenseId);
      }
      for (final senseId in reviveSense.values) {
        addUnit(senseId);
      }

      if (units.isNotEmpty || copies.lemmas.isNotEmpty) {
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

      return LevelImportResult(
        lemmasCopied: copies.lemmas.length,
        unitsCreated: units.length,
        alreadyPresent: alreadyPresent,
        dismissed: dismissed,
        importedAtMs: importedAt,
      );
    });

    // After the commit, never inside it: a bar at 100% is a promise the
    // transaction has actually been kept.
    onProgress?.call(considered, considered);
    return result;
  }

  /// Takes back [level]'s untriaged words: alive Инбокс units carrying this
  /// level's `catalogLevel` source, hard-deleted with their sources.
  ///
  /// Hard, not soft: these rows were never reviewed and never chosen, and a
  /// tombstone for a row the user never saw is noise every query steps over
  /// forever — the same rule undo applies to units it created. What survives
  /// is anything the user's own decision moved OUT of `inInbox`: promoted
  /// (`active`), suspended, or dismissed (soft-deleted). Reference rows
  /// (lemma, senses, examples, forms) stay; [importLevel]'s revive path is
  /// what makes re-enabling cheap.
  ///
  /// A unit whose ONLY claim on existing is the level toggle is not made
  /// safe by anything short of one of those three decisions. In particular,
  /// a user capture that DEDUPES onto a still-untriaged catalog unit — the
  /// normal outcome of typing a word this level already imported — adds a
  /// `Source`, not a new unit: the unit stays `inbox`, still carries the
  /// `catalogLevel` source this query selects on, and every source on it
  /// goes with it, including a hand-added «встреча» (`SourceKind.manual`)
  /// logged from the word card. That loss is accepted, not an oversight —
  /// promoting the word is what actually protects it.
  ///
  /// Returns how many units were removed.
  Future<int> removeLevel(String level) {
    return _db.transaction(() async {
      final u = _db.learningUnits;
      final src = _db.sources;
      final query = _db.selectOnly(u, distinct: true)
        ..join([innerJoin(src, src.learningUnitId.equalsExp(u.id))])
        ..addColumns([u.id])
        ..where(
          inInbox(u) &
              src.kind.equalsValue(SourceKind.catalogLevel) &
              src.note.equals(level),
        );
      final ids = [for (final row in await query.get()) row.read(u.id)!];
      if (ids.isEmpty) return 0;

      await (_db.delete(src)..where((s) => s.learningUnitId.isIn(ids))).go();
      await (_db.delete(u)..where((unit) => unit.id.isIn(ids))).go();
      return ids.length;
    });
  }

  /// Examples for exactly [lemmaIds], grouped by sense.
  ///
  /// One query with an IN clause rather than one round trip per lemma: a
  /// level's fresh slice runs to hundreds or thousands of lemmas, and
  /// `examplesForLemma` in a loop over it is that many extra statements
  /// against the read-only bundle handle for no reason the single scan
  /// doesn't already answer.
  Map<String, List<Row>> _examplesForLemmas(List<String> lemmaIds) {
    final grouped = <String, List<Row>>{};
    if (lemmaIds.isEmpty) return grouped;
    final marks = List.filled(lemmaIds.length, '?').join(', ');
    for (final row in dictionary.db.select(
      'SELECT * FROM example WHERE lemma_id IN ($marks) '
      'ORDER BY sense_id, order_index',
      lemmaIds,
    )) {
      (grouped[row['sense_id'] as String] ??= <Row>[]).add(row);
    }
    return grouped;
  }

  /// `language|text|part_of_speech` → local lemma id, for the revive path.
  Future<Map<String, String>> _localLemmaIdsByKey() async {
    final l = _db.lemmas;
    final query = _db.selectOnly(l)
      ..addColumns([l.id, l.language, l.word, l.partOfSpeech]);
    return {
      for (final row in await query.get())
        lemmaKeyOf(
          language: row.read(l.language)!,
          text: row.read(l.word)!,
          partOfSpeech: row.read(l.partOfSpeech)!,
        ): row.read(
          l.id,
        )!,
    };
  }

  /// Local lemmas that have ANY unit row on any of their senses.
  ///
  /// The join is deliberately not filtered through `alive()`: a soft-deleted
  /// unit is a triage decision («Убрать»), and reviving it here would
  /// overturn the user — see [importLevel].
  Future<Set<String>> _lemmaIdsWithAnyUnit(Set<String> lemmaIds) async {
    if (lemmaIds.isEmpty) return const {};
    final s = _db.senses;
    final u = _db.learningUnits;
    final query = _db.selectOnly(s, distinct: true)
      ..join([innerJoin(u, u.senseId.equalsExp(s.id))])
      ..addColumns([s.lemmaId])
      ..where(s.lemmaId.isIn(lemmaIds));
    return {for (final row in await query.get()) row.read(s.lemmaId)!};
  }

  /// Lemma id → the sense its revived unit should point at: the first live
  /// sense, in `orderIndex` order, whose gloss something can be asked about.
  Future<Map<String, String>> _firstUsableSenseFor(Set<String> lemmaIds) async {
    if (lemmaIds.isEmpty) return const {};
    final s = _db.senses;
    final rows =
        await (_db.select(s)
              ..where((row) => alive(row) & row.lemmaId.isIn(lemmaIds))
              ..orderBy([(row) => OrderingTerm.asc(row.orderIndex)]))
            .get();
    final out = <String, String>{};
    for (final row in rows) {
      if (out.containsKey(row.lemmaId)) continue;
      if (GlossText.isEmpty(row.gloss)) continue;
      out[row.lemmaId] = row.id;
    }
    return out;
  }
}

/// What one [LevelImportService.importLevel] actually wrote.
class LevelImportResult {
  const LevelImportResult({
    required this.lemmasCopied,
    required this.unitsCreated,
    required this.alreadyPresent,
    required this.dismissed,
    required this.importedAtMs,
  });

  /// Lemmas copied out of the bundle this run. Smaller than [unitsCreated]
  /// when the revive path recreated units on lemmas already local.
  final int lemmasCopied;

  /// Инбокс units created — fresh copies plus revives.
  final int unitsCreated;

  /// Considered words the user already owns a decision on. Left untouched.
  /// A known lemma with no unit and no usable gloss is neither present nor
  /// revivable — it is dropped exactly as a gloss-less fresh word is, and
  /// counted nowhere.
  final int alreadyPresent;

  /// Considered words put away with «я это уже знаю». Counted apart so the
  /// number can never be read as "you already had these".
  final int dismissed;

  /// The transaction timestamp all rows in this run were stamped with.
  final int importedAtMs;

  @override
  String toString() =>
      'LevelImportResult(copied: $lemmasCopied, units: $unitsCreated, '
      'alreadyPresent: $alreadyPresent, dismissed: $dismissed)';
}
