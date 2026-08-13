import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:sqlite3/sqlite3.dart' as sql;
import 'package:uuid/uuid.dart';

import '../../domain/text/text_fold.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// The user database — local-first, offline, and the only thing Palabra writes.
///
/// There is deliberately no sync, no account and no server (decisions
/// 2026-06-26 / 2026-07-10). The schema is nonetheless built to allow sync to be
/// added later: see the conventions on [SyncReadyTable].
///
/// Because there is no server, a botched migration is not a support ticket —
/// it is the permanent loss of the only copy of the archive in existence. Every
/// schema change from v2 on must therefore land with a dumped snapshot in
/// `drift_schemas/`, a step in [_upgradeV1ToV2]'s successor, and a case in
/// `test/migration_test.dart`.
@DriftDatabase(
  tables: [
    Lemmas,
    Senses,
    ExampleSentences,
    Phrases,
    ConjugationForms,
    LearningUnits,
    Sources,
    ReviewLogs,
    AppSettings,
    DismissedLemmas,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// [dictionaryPath] is the on-disk copy of the read-only bundle, if one has
  /// been unpacked yet. It is used for exactly one thing — backfilling example
  /// sentences into senses that were captured before the bundle had any (see
  /// [_backfillExamples]) — and a null path simply means that backfill is
  /// skipped, which is the right behaviour for tests and for a first run where
  /// nothing has been captured.
  AppDatabase({QueryExecutor? executor, this.dictionaryPath})
    : super(executor ?? driftDatabase(name: 'palabra'));

  /// Throwaway in-memory database for tests.
  AppDatabase.memory() : dictionaryPath = null, super(NativeDatabase.memory());

  final String? dictionaryPath;

  static const _uuid = Uuid();

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    // `createAll` also issues every `@TableIndex` declared in `tables.dart`, so
    // a database created here and one migrated below end up with the same
    // indexes — which `migration_test.dart` asserts column by column.
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      // `PRAGMA foreign_keys` is a silent no-op inside a transaction, so it has
      // to be toggled around one. Enforcement stays off while columns are added
      // and legacy rows are dropped; `PRAGMA foreign_key_check` below is what
      // proves nothing was orphaned, and it runs *inside* the transaction so a
      // violation rolls the whole migration back instead of committing damage.
      await customStatement('PRAGMA foreign_keys = OFF');
      await transaction(() async {
        if (from == 1) await _upgradeV1ToV2(m);

        final violations = await customSelect('PRAGMA foreign_key_check').get();
        if (violations.isNotEmpty) {
          throw StateError(
            'Migration $from -> $to left ${violations.length} dangling '
            'foreign key(s): ${violations.map((row) => row.data).toList()}',
          );
        }
      });
      await customStatement('PRAGMA foreign_keys = ON');
    },
    beforeOpen: (details) async {
      // Off by default in SQLite; without it the LearningUnit FKs are unenforced.
      // Re-asserted here rather than only after a migration because the pragma
      // is per-connection, not stored in the file.
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// v1 -> v2. The first migration this project has ever had.
  ///
  /// Order is load-bearing and `migration_test.dart` asserts it: schema first,
  /// then the folded backfill, then the legacy cleanup, then the examples, and
  /// the indexes last. The three unique indexes on the polymorphic target
  /// cannot be created while the duplicate rows the old capture path left
  /// behind are still in the table.
  Future<void> _upgradeV1ToV2(Migrator m) async {
    for (final statement in _v2Schema) {
      await m.database.customStatement(statement);
    }

    await _backfillFolded(m);
    await _deleteLegacyConjugationInbox(m);
    await _backfillExamples(m);

    for (final index in allSchemaEntities.whereType<Index>()) {
      // Pinned by name: when v3 declares another index, this step must still
      // produce exactly schema v2, or the v2 -> v3 step will try to create an
      // index that already exists and the upgrade dies halfway.
      if (_v2Indexes.contains(index.entityName)) await m.create(index);
    }
  }

  /// Everything schema v2 adds, as the literal DDL that shipped with it.
  ///
  /// Deliberately not `Migrator.addColumn(liveTable, liveColumn)`: a migration
  /// step has to keep describing the version it produced forever, and a live
  /// table object describes whatever the current version happens to be. The day
  /// v3 changes one of these columns, this list must still say what v2 did.
  /// `migration_test.dart` compares the migrated database against a freshly
  /// created one column by column, which is what keeps the two in step.
  static const _v2Schema = <String>[
    "ALTER TABLE lemmas ADD COLUMN word_folded TEXT NOT NULL DEFAULT ''",
    "ALTER TABLE senses ADD COLUMN gloss_folded TEXT NOT NULL DEFAULT ''",
    'ALTER TABLE senses ADD COLUMN original_gloss TEXT NULL',
    'ALTER TABLE example_sentences ADD COLUMN blank_start INTEGER NULL',
    'ALTER TABLE example_sentences ADD COLUMN blank_end INTEGER NULL',
    'ALTER TABLE example_sentences ADD COLUMN attribution TEXT NULL',
    'ALTER TABLE example_sentences ADD COLUMN order_index INTEGER NOT NULL '
        'DEFAULT 0',
    'ALTER TABLE learning_units ADD COLUMN fsrs_step INTEGER NULL',
    'ALTER TABLE learning_units ADD COLUMN leech_flagged_at_lapses INTEGER NULL',
    // A rename, not a drop-and-add: the value is the same boolean, and dropping
    // it would re-show the first-run screen to everyone already past it.
    'ALTER TABLE app_settings RENAME COLUMN seed_imported TO onboarding_seen',
    'ALTER TABLE app_settings ADD COLUMN seed_imported_rank INTEGER NOT NULL '
        'DEFAULT 0',
    'ALTER TABLE app_settings ADD COLUMN daily_new_unit_limit INTEGER NOT NULL '
        'DEFAULT 10',
    'ALTER TABLE app_settings ADD COLUMN daily_review_limit INTEGER NOT NULL '
        'DEFAULT 40',
    'ALTER TABLE app_settings ADD COLUMN day_cutoff_hour INTEGER NOT NULL '
        'DEFAULT 4',
    'ALTER TABLE app_settings ADD COLUMN leech_threshold INTEGER NOT NULL '
        'DEFAULT 6',
    'ALTER TABLE app_settings ADD COLUMN desired_retention REAL NOT NULL '
        'DEFAULT 0.9',
    'ALTER TABLE app_settings ADD COLUMN auto_conjugation_on_promote INTEGER '
        'NOT NULL DEFAULT 1 CHECK ("auto_conjugation_on_promote" IN (0, 1))',
    'ALTER TABLE app_settings ADD COLUMN last_export_at INTEGER NULL',
    'CREATE TABLE IF NOT EXISTS "dismissed_lemmas" ('
        '"lemma_key" TEXT NOT NULL, "dismissed_at" INTEGER NOT NULL, '
        'PRIMARY KEY ("lemma_key"))',
  ];

  /// The indexes schema v2 introduces, by name. See [_upgradeV1ToV2].
  static const _v2Indexes = <String>{
    'idx_lemmas_folded',
    'idx_senses_folded',
    'idx_units_sense',
    'idx_units_phrase',
    'idx_units_conjugation_form',
    'idx_units_status_due',
    'idx_units_fresh',
    'idx_sources_unit',
  };

  /// Fills `word_folded` / `gloss_folded` for every row that predates them.
  ///
  /// Has to happen in Dart: SQLite's `lower()` is ASCII-only, so no SQL
  /// expression can turn `Está` into `esta` or `Счёт` into `счет`. Row-at-a-time
  /// is fine — this runs once, inside the migration transaction, over a database
  /// whose realistic ceiling is a few thousand rows.
  Future<void> _backfillFolded(Migrator m) async {
    final db = m.database;

    final lemmas = await db.customSelect('SELECT id, text FROM lemmas').get();
    for (final row in lemmas) {
      await db.customStatement(
        'UPDATE lemmas SET word_folded = ? WHERE id = ?',
        [foldEs(row.read<String>('text')), row.read<String>('id')],
      );
    }

    final senses = await db.customSelect('SELECT id, gloss FROM senses').get();
    for (final row in senses) {
      await db.customStatement(
        'UPDATE senses SET gloss_folded = ? WHERE id = ?',
        [foldRu(row.read<String>('gloss')), row.read<String>('id')],
      );
    }
  }

  /// Hard-deletes conjugation units that the old capture path put in the Inbox.
  ///
  /// Conjugation units are created at promotion now, directly as `active`, so
  /// these rows are not merely stale — they are six untriageable rows per verb
  /// in a queue whose entire purpose is decisions. Hard, not soft, because
  /// `deleted_at` does not exempt a row from a unique index, and because this is
  /// dev-only data that never left the owner's phone.
  ///
  /// Children go first: foreign keys are disabled for the migration, and leaving
  /// orphans would trip the `foreign_key_check` that guards the commit.
  Future<void> _deleteLegacyConjugationInbox(Migrator m) async {
    const targets =
        "SELECT id FROM learning_units "
        "WHERE status = 'inbox' AND kind = 'conjugationForm'";

    await m.database.customStatement(
      'DELETE FROM sources WHERE learning_unit_id IN ($targets)',
    );
    await m.database.customStatement(
      'DELETE FROM review_logs WHERE learning_unit_id IN ($targets)',
    );
    await m.database.customStatement(
      "DELETE FROM learning_units "
      "WHERE status = 'inbox' AND kind = 'conjugationForm'",
    );
  }

  /// Copies bundle example sentences onto senses captured before v2.
  ///
  /// The v1 bundle shipped no examples at all, so every sense captured so far
  /// has none and cloze is impossible for all of them. A new bundle only ever
  /// arrives with a new app version, and a new app version always carries a
  /// migration — which is why this lives here and there is no sync service and
  /// no `bundleDataVersion` column to keep in step.
  ///
  /// Matching is on the bundle's own dedupe key plus the sense's order index,
  /// because the copies in the user database carry fresh UUIDs and cannot be
  /// joined on id.
  Future<void> _backfillExamples(Migrator m) async {
    final examples = _bundleExamplesBySense();
    if (examples.isEmpty) return;

    final db = m.database;
    final senses = await db
        .customSelect(
          'SELECT s.id, s.order_index, l.language, l.text, l.part_of_speech '
          'FROM senses s JOIN lemmas l ON l.id = s.lemma_id',
        )
        .get();

    final now = DateTime.now().millisecondsSinceEpoch;
    for (final sense in senses) {
      final matches =
          examples[_senseKey(
            language: sense.read<String>('language'),
            text: sense.read<String>('text'),
            partOfSpeech: sense.read<String>('part_of_speech'),
            orderIndex: sense.read<int>('order_index'),
          )];
      if (matches == null) continue;

      final senseId = sense.read<String>('id');
      final existing = await db
          .customSelect(
            'SELECT text FROM example_sentences WHERE sense_id = ?',
            variables: [Variable<String>(senseId)],
          )
          .get();
      final already = {for (final row in existing) row.read<String>('text')};

      for (final example in matches) {
        final sentence = example['sentence'] as String;
        if (already.contains(sentence)) continue;

        await db.customStatement(
          'INSERT INTO example_sentences (id, created_at, updated_at, '
          'sense_id, text, translation, blank_start, blank_end, attribution, '
          'order_index, data_source) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            _uuid.v4(),
            now,
            now,
            senseId,
            sentence,
            example['translation'],
            example['blank_start'],
            example['blank_end'],
            example['ref'],
            example['order_index'] ?? 0,
            _dataSourceName(example['data_source'] as String?),
          ],
        );
      }
    }
  }

  /// Every bundle example, grouped by the key its sense will match on.
  ///
  /// 512 rows in bundle v2, so reading the lot is cheaper than one query per
  /// captured sense. An unreadable or older bundle yields nothing rather than
  /// throwing: examples are regenerable reference data that the next capture or
  /// the next release can copy again, while the rows this migration is carrying
  /// are the only copy of the user's archive in existence. Losing the archive to
  /// protect a sample sentence would be exactly the wrong trade.
  Map<String, List<sql.Row>> _bundleExamplesBySense() {
    final path = dictionaryPath;
    if (path == null || !File(path).existsSync()) return const {};

    final examples = <String, List<sql.Row>>{};
    sql.Database? bundle;
    try {
      bundle = sql.sqlite3.open(path, mode: sql.OpenMode.readOnly);
      final hasExamples = bundle
          .select(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name = 'example'",
          )
          .isNotEmpty;
      if (!hasExamples) return const {};

      final rows = bundle.select(
        'SELECT l.language, l.text AS lemma_text, l.part_of_speech, '
        's.order_index AS sense_order, e.text AS sentence, e.translation, '
        'e.blank_start, e.blank_end, e.ref, e.order_index, e.data_source '
        'FROM example e '
        'JOIN sense s ON s.id = e.sense_id '
        'JOIN lemma l ON l.id = s.lemma_id '
        'ORDER BY e.order_index',
      );
      for (final row in rows) {
        final key = _senseKey(
          language: row['language'] as String,
          text: row['lemma_text'] as String,
          partOfSpeech: row['part_of_speech'] as String? ?? 'unknown',
          orderIndex: row['sense_order'] as int? ?? 0,
        );
        (examples[key] ??= <sql.Row>[]).add(row);
      }
    } on sql.SqliteException {
      return const {};
    } finally {
      bundle?.close();
    }
    return examples;
  }

  static String _senseKey({
    required String language,
    required String text,
    required String partOfSpeech,
    required int orderIndex,
  }) => '$language|$text|$partOfSpeech|$orderIndex';

  /// The bundle spells provenance `open-data`; the user database stores the Dart
  /// enum name, because that is what `textEnum` reads back.
  static String _dataSourceName(String? raw) => switch (raw) {
    'ai-filled' => DataSource.aiFilled.name,
    'user' => DataSource.user.name,
    _ => DataSource.openData.name,
  };
}
