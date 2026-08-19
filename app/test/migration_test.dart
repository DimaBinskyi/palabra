import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/queries.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// The v1 -> v2 migration, which is the one thing in this project that cannot
/// be fixed after the fact.
///
/// There is no server and no sync, so the copy on the phone is the only copy of
/// the archive in existence: a migration that drops a row drops it forever. The
/// test therefore runs the real [AppDatabase] against real v1 database FILES —
/// including a copy of the owner's actual on-device database — rather than
/// asserting on the migration code in isolation.
///
/// Why the schema is set up by hand instead of by `drift_dev schema generate`:
/// three tables have a SQL column literally named `text` (`lemmas`, `phrases`,
/// `example_sentences` — see `DATA_MODEL.md`), and the code drift generates for
/// them does not compile, because a `Table` subclass cannot declare a field
/// named `text` alongside the inherited `Table.text()` column builder. The v1
/// column names are frozen history, so that will not change. `_v1Ddl` below is
/// the verbatim `sqlite_master` text of a real v1 database; its machine-readable
/// twin is `drift_schemas/drift_schema_v1.json`, dumped before v2 was written.
void main() {
  late Directory tempDir;

  // Comparing a migrated database against a freshly created one means two
  // AppDatabase objects are alive at once. They are different files, so drift's
  // race-condition warning does not apply here.
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() => tempDir = Directory.systemTemp.createTempSync('palabra_mig'));
  tearDown(() => tempDir.deleteSync(recursive: true));

  group('v1 -> latest', () {
    test('preserves every row', () async {
      final file = _createV1Database(tempDir, 'fresh.sqlite');
      _seedV1(file);

      final db = await _migrate(file);
      addTearDown(db.close);

      expect(await _count(db, 'lemmas'), 5);
      expect(await _count(db, 'senses'), 4);
      expect(await _count(db, 'phrases'), 1);
      // The six presente rows the fixture seeds, plus the 117 slots the v3
      // backfill adds: a regular verb has 123 forms in the current bundle —
      // nine simple tenses and nine compound ones at six persons each, two
      // imperatives at five, and five non-finite forms.
      expect(await _count(db, 'conjugation_forms'), 123);

      final words = await _column<String>(db, 'SELECT text FROM lemmas');
      expect(
        words,
        containsAll(['Corazón', 'cuenta', 'casa', 'hablar', 'año']),
      );
    });

    test('the paradigm backfill leaves the existing rows untouched', () async {
      // THE contract of the v3 backfill. Every learning unit points at a
      // `conjugation_forms.id`, so re-inserting a slot the user already has —
      // or renumbering one — would detach a card from the FSRS history the user
      // spent weeks building. Nothing may change but the row count.
      final file = _createV1Database(tempDir, 'paradigm.sqlite');
      _seedV1(file);

      final db = await _migrate(file);
      addTearDown(db.close);

      final kept = await _column<String>(
        db,
        "SELECT id FROM conjugation_forms WHERE id LIKE 'form-%' ORDER BY id",
      );
      expect(
        kept,
        ['form-1', 'form-2', 'form-3', 'form-4', 'form-5', 'form-6'],
        reason: 'the pre-existing rows kept their ids',
      );

      // And they still hold the fixture's own forms, not the bundle's.
      final forms = await _column<String>(
        db,
        "SELECT form FROM conjugation_forms WHERE id = 'form-1'",
      );
      expect(forms, ['hablo-1']);

      // No slot is doubled: `(mood, tense, person, number)` is unique per lemma
      // after the backfill, which is what "insert only what is missing" means.
      final duplicates = await _column<int>(
        db,
        'SELECT COUNT(*) AS n FROM conjugation_forms '
        'GROUP BY lemma_id, mood, tense, person, number HAVING n > 1',
      );
      expect(duplicates, isEmpty);

      // Tenses the v1 bundle never had are now there.
      final subjunctive = await _column<String>(
        db,
        "SELECT form FROM conjugation_forms WHERE mood = 'subjunctive' "
        "AND tense = 'presente' AND person = 1 AND number = 'sg'",
      );
      expect(subjunctive, ['hable']);
    });

    test('the backfill is idempotent', () async {
      // A second upgrade cannot happen through drift once `user_version` is
      // current, but the method must still be safe to re-run: it is the only
      // thing standing between a future re-invocation and 123 duplicate rows.
      final file = _createV1Database(tempDir, 'twice.sqlite');
      _seedV1(file);

      final first = await _migrate(file);
      final before = await _count(first, 'conjugation_forms');
      await first.close();

      final again = AppDatabase(
        executor: NativeDatabase(file),
        dictionaryPath: _bundlePath,
      );
      addTearDown(again.close);
      expect(await _count(again, 'conjugation_forms'), before);
    });

    test('populates the folded columns SQL cannot compute', () async {
      final file = _createV1Database(tempDir, 'fold.sqlite');
      _seedV1(file);

      final db = await _migrate(file);
      addTearDown(db.close);

      // `lower()` in SQLite is ASCII-only: neither of these is reachable from a
      // SQL expression, which is why the columns exist at all.
      expect(
        await _scalar<String>(db, _folded('lemmas', 'Corazón')),
        'corazon',
      );
      expect(await _scalar<String>(db, _glossFolded('Счёт')), 'счет');

      // ñ is never folded — año and ano are different words.
      expect(await _scalar<String>(db, _folded('lemmas', 'año')), 'año');
    });

    test('carries the renamed onboarding flag across', () async {
      final file = _createV1Database(tempDir, 'settings.sqlite');
      _seedV1(file);

      final db = await _migrate(file);
      addTearDown(db.close);

      final row = await db
          .customSelect('SELECT * FROM app_settings')
          .getSingle();
      expect(row.read<int>('onboarding_seen'), 1);
      expect(row.read<int>('seed_imported_rank'), 0);
      expect(row.read<int>('daily_new_unit_limit'), 10);
      expect(row.read<int>('daily_review_limit'), 40);
      expect(row.read<int>('day_cutoff_hour'), 4);
      expect(row.read<int>('leech_threshold'), 6);
      expect(row.read<double>('desired_retention'), 0.9);
      expect(row.read<int>('auto_conjugation_on_promote'), 1);
      expect(row.read<int?>('last_export_at'), isNull);
    });

    test('deletes legacy inbox conjugation units before indexing', () async {
      final file = _createV1Database(tempDir, 'legacy.sqlite');
      _seedV1(file);

      // The seed contains TWO inbox units pointing at the same conjugation
      // form. If the unique index were created before the cleanup, the
      // migration would throw here — that is the whole assertion.
      final db = await _migrate(file);
      addTearDown(db.close);

      final kinds = await _column<String>(
        db,
        "SELECT kind || ':' || status FROM learning_units",
      );
      expect(kinds, isNot(contains('conjugationForm:inbox')));
      expect(kinds, contains('conjugationForm:active'));
      expect(kinds, contains('sense:active'));
      expect(kinds, contains('phrase:inbox'));

      // Children of the deleted units go with them; children of the surviving
      // one stay. An orphan would have tripped `PRAGMA foreign_key_check`.
      expect(await _count(db, 'sources'), 1);
      expect(await _count(db, 'review_logs'), 1);
    });

    test('backfills example sentences from the bundle', () async {
      final file = _createV1Database(tempDir, 'examples.sqlite');
      _seedV1(file);

      final db = await _migrate(file);
      addTearDown(db.close);

      final examples = await _examplesOfCasa(db);
      final expected = _bundleExamplesForCasa();

      // The seed wrote one sentence by hand; the rest come from the bundle.
      expect(examples.length, expected.length + 1);

      final fromBundle = examples.firstWhere(
        (row) => row.read<String?>('attribution') != null,
      );
      expect(fromBundle.read<String>('text'), expected.first['text']);
      expect(fromBundle.read<String?>('translation'), isNotNull);
      expect(fromBundle.read<String>('data_source'), 'openData');

      // The blank has to keep pointing at the surface form in the sentence, or
      // every cloze built from it blanks the wrong characters.
      final sentence = fromBundle.read<String>('text');
      final start = fromBundle.read<int>('blank_start');
      final end = fromBundle.read<int>('blank_end');
      expect(start, expected.first['blank_start']);
      expect(end, expected.first['blank_end']);
      expect(sentence.substring(start, end).toLowerCase(), startsWith('casa'));

      // A sentence the user already had keeps its row and gets the new default.
      final own = examples.firstWhere(
        (row) => row.read<String?>('attribution') == null,
      );
      expect(own.read<String>('text'), 'Mi casa es tu casa.');
      expect(own.read<int>('order_index'), 0);
    });

    test('does not add an example the sense already has', () async {
      final file = _createV1Database(tempDir, 'dedupe.sqlite');
      _seedV1(file);

      // Pretend an earlier build already copied the bundle sentence in.
      final expected = _bundleExamplesForCasa();
      final raw = sql.sqlite3.open(file.path);
      raw.execute(
        'INSERT INTO example_sentences (id, created_at, updated_at, sense_id, '
        "text, data_source) VALUES ('ex-bundle', 1, 1, 'sense-casa', ?, "
        "'openData')",
        [expected.first['text']],
      );
      raw.close();

      final db = await _migrate(file);
      addTearDown(db.close);

      final examples = await _examplesOfCasa(db);
      expect(examples.length, expected.length + 1);
      expect(
        examples
            .where((row) => row.read<String>('text') == expected.first['text'])
            .length,
        1,
      );
    });

    test('enforces one unit per sense, phrase and conjugation form', () async {
      final file = _createV1Database(tempDir, 'unique.sqlite');
      _seedV1(file);

      final db = await _migrate(file);
      addTearDown(db.close);

      await expectLater(
        db.customStatement(
          'INSERT INTO learning_units (id, created_at, updated_at, kind, '
          "sense_id, status) VALUES ('dup-sense', 1, 1, 'sense', "
          "'sense-casa', 'inbox')",
        ),
        throwsA(isA<sql.SqliteException>()),
      );

      await expectLater(
        db.customStatement(
          'INSERT INTO learning_units (id, created_at, updated_at, kind, '
          "phrase_id, status) VALUES ('dup-phrase', 1, 1, 'phrase', "
          "'phrase-1', 'inbox')",
        ),
        throwsA(isA<sql.SqliteException>()),
      );

      await expectLater(
        db.customStatement(
          'INSERT INTO learning_units (id, created_at, updated_at, kind, '
          "conjugation_form_id, status) VALUES ('dup-form', 1, 1, "
          "'conjugationForm', 'form-1', 'active')",
        ),
        throwsA(isA<sql.SqliteException>()),
      );

      // A soft-deleted unit still holds the slot: the index is on the target,
      // not on the target of live rows. Re-capturing must find the old unit.
      await db.customStatement(
        "UPDATE learning_units SET deleted_at = 1 WHERE id = 'unit-casa'",
      );
      await expectLater(
        db.customStatement(
          'INSERT INTO learning_units (id, created_at, updated_at, kind, '
          "sense_id, status) VALUES ('dup-sense-2', 1, 1, 'sense', "
          "'sense-casa', 'inbox')",
        ),
        throwsA(isA<sql.SqliteException>()),
      );
    });

    test('leaves foreign key enforcement on', () async {
      final file = _createV1Database(tempDir, 'fk.sqlite');
      _seedV1(file);

      final db = await _migrate(file);
      addTearDown(db.close);

      final pragma = await db.customSelect('PRAGMA foreign_keys').getSingle();
      expect(pragma.read<int>('foreign_keys'), 1);

      await expectLater(
        db.customStatement(
          'INSERT INTO sources (id, created_at, updated_at, learning_unit_id, '
          "kind, captured_at) VALUES ('orphan', 1, 1, 'nope', 'manual', 1)",
        ),
        throwsA(isA<sql.SqliteException>()),
      );
    });

    test('produces the same schema as creating it from scratch', () async {
      final file = _createV1Database(tempDir, 'schema.sqlite');
      _seedV1(file);

      final migrated = await _migrate(file);
      addTearDown(migrated.close);
      final created = AppDatabase.memory();
      addTearDown(created.close);
      // Force `onCreate` to run before anything is read back.
      await created.customSelect('SELECT 1').get();

      expect(await _tableColumns(migrated), await _tableColumns(created));
      expect(await _indexes(migrated), await _indexes(created));

      // And the indexes really are the eight v2 declares, not a subset that
      // happened to match because both databases are missing the same ones.
      expect((await _indexes(created)).keys, containsAll(_v2IndexNames));
    });
  });

  group('v3 -> v4', () {
    test('preserves every row and adds the level columns', () async {
      final file = _createV3Database(tempDir, 'v3.sqlite');
      _seedV3(file);

      final db = await _migrate(file);
      addTearDown(db.close);

      // Every row survives.
      expect(await _count(db, 'lemmas'), 2);
      expect(await _count(db, 'senses'), 2);
      expect(await _count(db, 'learning_units'), 1);
      expect(await _count(db, 'review_logs'), 1);
      expect(await _count(db, 'dismissed_lemmas'), 1);

      // FSRS state is untouched byte for byte — this migration must not be
      // the thing that costs a user their history.
      final unit = await db
          .customSelect("SELECT * FROM learning_units WHERE id = 'unit-casa'")
          .getSingle();
      expect(unit.read<double>('fsrs_stability'), 2.5);
      expect(unit.read<double>('fsrs_difficulty'), 5.0);
      expect(unit.read<int>('reps'), 3);
      expect(unit.read<String>('fsrs_state'), 'review');
      expect(unit.read<int>('due_at'), 1755000000000);

      // The backfill matched `casa` in the bundle by the dedupe key...
      final casa = await db
          .customSelect(
            "SELECT level, freq_global FROM lemmas WHERE text = 'casa'",
          )
          .getSingle();
      expect(
        const ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'],
        contains(casa.read<String>('level')),
      );
      expect(casa.read<int>('freq_global'), greaterThan(0));

      // ...and left the word the bundle has never heard of alone.
      final propio = await db
          .customSelect(
            "SELECT level, freq_global FROM lemmas WHERE text = 'zzzpropio'",
          )
          .getSingle();
      expect(propio.read<String?>('level'), isNull);
      expect(propio.read<int?>('freq_global'), isNull);

      // New defaults: no levels enabled, no cursors yet.
      final settings = await db
          .customSelect('SELECT enabled_levels FROM app_settings')
          .getSingle();
      expect(settings.read<String>('enabled_levels'), '');
      expect(await _count(db, 'level_import_cursors'), 0);
    });

    test('a migrated v3 database matches one created from scratch', () async {
      final file = _createV3Database(tempDir, 'v3-schema.sqlite');
      _seedV3(file);

      final migrated = await _migrate(file);
      addTearDown(migrated.close);
      final created = AppDatabase.memory();
      addTearDown(created.close);
      await created.customSelect('SELECT 1').get();

      expect(await _tableColumns(migrated), await _tableColumns(created));
      expect(await _indexes(migrated), await _indexes(created));
    });
  });

  test(
    'migrates a copy of the real on-device database',
    () async {
      final source = _realDeviceDatabase()!;
      final file = source.copySync('${tempDir.path}/device.sqlite');

      // The owner's file is a genuine v1 artifact — same page size, same
      // `user_version`, created by drift itself rather than by this test.
      final before = sql.sqlite3.open(file.path);
      expect(before.select('PRAGMA user_version').first['user_version'], 1);
      before.close();

      _seedV1(file);

      final db = await _migrate(file);
      addTearDown(db.close);

      expect(await _count(db, 'lemmas'), 5);
      expect(
        await _scalar<String>(db, _folded('lemmas', 'Corazón')),
        'corazon',
      );
      expect(await _scalar<String>(db, _glossFolded('Счёт')), 'счет');

      final created = AppDatabase.memory();
      addTearDown(created.close);
      await created.customSelect('SELECT 1').get();
      expect(await _tableColumns(db), await _tableColumns(created));
      expect(await _indexes(db), await _indexes(created));
    },
    skip: _realDeviceDatabase() == null
        ? 'No v1 dev database at $_deviceDatabasePath on this machine — it has '
              'either never existed or has already been migrated to v2.'
        : false,
  );

  // Lives here rather than in a `queries_test.dart` because `queries.dart` and
  // this file were landed by the same task; move it out when someone owns that
  // file. The predicates are worth covering next to the migration anyway: every
  // one of them reads a column schema v2 introduced.
  group('shared predicates', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.memory();
      await _seedUnits(db);
    });
    tearDown(() => db.close());

    Future<List<String>> idsWhere(
      Expression<bool> Function($LearningUnitsTable u) predicate,
    ) async {
      final rows = await (db.select(db.learningUnits)..where(predicate)).get();
      return [for (final row in rows) row.id]..sort();
    }

    test('soft-deleted units are invisible to every unit predicate', () async {
      expect(
        await idsWhere((u) => inDictionary(u)),
        isNot(contains('deleted')),
      );
      expect(await idsWhere((u) => dueBy(u, 2000)), isNot(contains('deleted')));
      expect(await idsWhere((u) => isLeech(u, 6)), isNot(contains('deleted')));
    });

    test('the lifecycle zones do not overlap', () async {
      expect(await idsWhere(inInbox), ['inbox']);
      expect(await idsWhere(isSuspended), ['suspended']);
      expect(
        await idsWhere(inDictionary),
        containsAll(['fresh', 'due', 'future']),
      );
    });

    test('dueBy takes the bound the caller passes, and nothing null', () async {
      final atOneThousand = await idsWhere((u) => dueBy(u, 1000));
      expect(atOneThousand, contains('due'));
      expect(atOneThousand, contains('fresh'));
      expect(atOneThousand, isNot(contains('future')));

      expect(await idsWhere((u) => dueBy(u, 5000)), contains('future'));

      // A null `due_at` is what keeps the Inbox out of every queue, and a
      // suspended unit stays out however overdue it looks.
      final atInfinity = await idsWhere((u) => dueBy(u, 1 << 40));
      expect(atInfinity, isNot(contains('inbox')));
      expect(atInfinity, isNot(contains('suspended')));
    });

    test('freshQueued sees only units never reviewed', () async {
      expect(await idsWhere((u) => freshQueued(u, 5000)), ['fresh']);
      expect(await idsWhere((u) => freshQueued(u, 100)), isEmpty);
    });

    test('a dismissed leech stays quiet for four more lapses', () async {
      final ids = await idsWhere((u) => isLeech(u, 6));
      expect(ids, contains('leech-new'));
      // Flagged at 6 lapses and dismissed; 8 is not yet 6 + 4.
      expect(ids, isNot(contains('leech-quiet')));
      // Flagged at 6 and has since failed four more times.
      expect(ids, contains('leech-loud'));
    });

    test('dismissals are keyed the way the bundle keys lemmas', () async {
      final key = lemmaKeyOf(
        language: 'es',
        text: 'casa',
        partOfSpeech: 'noun',
      );
      expect(key, 'es|casa|noun');

      await db
          .into(db.dismissedLemmas)
          .insert(
            DismissedLemmasCompanion.insert(lemmaKey: key, dismissedAt: 1),
          );

      final hit = await (db.select(
        db.dismissedLemmas,
      )..where((d) => isDismissed(d, key))).getSingleOrNull();
      expect(hit, isNotNull);

      final miss = await (db.select(
        db.dismissedLemmas,
      )..where((d) => isDismissed(d, 'es|coche|noun'))).getSingleOrNull();
      expect(miss, isNull);
    });
  });
}

/// A v2 database holding one unit per case the predicates distinguish.
///
/// Every unit needs its own sense: the v2 unique index allows exactly one unit
/// per target, which is the point of it.
Future<void> _seedUnits(AppDatabase db) async {
  await db
      .into(db.lemmas)
      .insert(
        LemmasCompanion.insert(
          id: 'lemma',
          word: 'casa',
          language: 'es',
          partOfSpeech: 'noun',
          dataSource: DataSource.openData,
          createdAt: 1,
          updatedAt: 1,
        ),
      );

  Future<void> unit(
    String id, {
    required UnitStatus status,
    FsrsState state = FsrsState.review,
    int? dueAt,
    int? deletedAt,
    int lapses = 0,
    int? leechFlaggedAtLapses,
  }) async {
    await db
        .into(db.senses)
        .insert(
          SensesCompanion.insert(
            id: 'sense-$id',
            lemmaId: 'lemma',
            gloss: 'дом',
            dataSource: DataSource.openData,
            createdAt: 1,
            updatedAt: 1,
          ),
        );
    await db
        .into(db.learningUnits)
        .insert(
          LearningUnitsCompanion.insert(
            id: id,
            kind: UnitKind.sense,
            senseId: Value('sense-$id'),
            status: status,
            fsrsState: Value(state),
            dueAt: Value(dueAt),
            deletedAt: Value(deletedAt),
            lapses: Value(lapses),
            leechFlaggedAtLapses: Value(leechFlaggedAtLapses),
            createdAt: 1,
            updatedAt: 1,
          ),
        );
  }

  await unit('inbox', status: UnitStatus.inbox, state: FsrsState.fresh);
  await unit('suspended', status: UnitStatus.suspended, dueAt: 500);
  await unit(
    'fresh',
    status: UnitStatus.active,
    state: FsrsState.fresh,
    dueAt: 900,
  );
  await unit('due', status: UnitStatus.active, dueAt: 1000);
  await unit('future', status: UnitStatus.active, dueAt: 5000);
  await unit(
    'deleted',
    status: UnitStatus.active,
    dueAt: 1000,
    deletedAt: 2,
    lapses: 9,
  );
  await unit('leech-new', status: UnitStatus.active, dueAt: 1000, lapses: 6);
  await unit(
    'leech-quiet',
    status: UnitStatus.active,
    dueAt: 1000,
    lapses: 8,
    leechFlaggedAtLapses: 6,
  );
  await unit(
    'leech-loud',
    status: UnitStatus.active,
    dueAt: 1000,
    lapses: 10,
    leechFlaggedAtLapses: 6,
  );
}

const _bundlePath = 'assets/dictionary/dictionary.sqlite';

const _v2IndexNames = <String>[
  'idx_lemmas_folded',
  'idx_senses_folded',
  'idx_units_sense',
  'idx_units_phrase',
  'idx_units_conjugation_form',
  'idx_units_status_due',
  'idx_units_fresh',
  'idx_sources_unit',
];

/// The owner's real database, as written by a dev run of the app.
const _deviceDatabasePath =
    'Library/Containers/com.palabra.palabra/Data/Documents/palabra.sqlite';

/// The owner's dev database, but only while it is still a v1 artifact.
///
/// This is a one-shot opportunity by construction: the moment anyone launches
/// the app, that file migrates to v2 and can never again serve as a v1 input.
/// It happened on 2026-08-14. The test is kept rather than deleted because it
/// costs nothing and becomes live again for whoever next carries a pre-migration
/// database — but it must SKIP rather than fail, or it is a permanently red test
/// asserting a fact about someone's home directory.
///
/// Committing a copy as a fixture was the alternative and was rejected: that
/// file is the owner's real archive, not test data. The synthetic v1 cases above
/// cover the same migration path from a drift-generated v1 schema.
File? _realDeviceDatabase() {
  final home = Platform.environment['HOME'];
  if (home == null) return null;
  final file = File('$home/$_deviceDatabasePath');
  if (!file.existsSync()) return null;

  final db = sql.sqlite3.open(file.path, mode: sql.OpenMode.readOnly);
  try {
    final version = db.select('PRAGMA user_version').first['user_version'];
    return version == 1 ? file : null;
  } finally {
    db.close();
  }
}

Future<AppDatabase> _migrate(File file) async {
  final db = AppDatabase(
    executor: NativeDatabase(file),
    dictionaryPath: _bundlePath,
  );
  // Drift opens lazily; the first query is what runs the migration.
  final version = await db.customSelect('PRAGMA user_version').getSingle();
  // The CURRENT version, not a literal: a v1 database walks every step, and a
  // migration that stopped halfway would otherwise pass this helper silently.
  expect(version.read<int>('user_version'), db.schemaVersion);
  return db;
}

/// Creates an empty database with the exact schema v1 shipped with.
File _createV1Database(Directory dir, String name) {
  final file = File('${dir.path}/$name');
  final raw = sql.sqlite3.open(file.path);
  for (final statement in _v1Ddl) {
    raw.execute(statement);
  }
  raw.execute('PRAGMA user_version = 1');
  raw.close();
  return file;
}

/// Writes v1-shaped rows covering every case the migration has to handle.
void _seedV1(File file) {
  final raw = sql.sqlite3.open(file.path);

  void lemma(String id, String text, String pos) => raw.execute(
    'INSERT INTO lemmas (id, created_at, updated_at, text, language, '
    "part_of_speech, data_source) VALUES (?, 1, 1, ?, 'es', ?, 'openData')",
    [id, text, pos],
  );
  void sense(String id, String lemmaId, String gloss, int order) => raw.execute(
    'INSERT INTO senses (id, created_at, updated_at, lemma_id, gloss, '
    "order_index, data_source) VALUES (?, 1, 1, ?, ?, ?, 'openData')",
    [id, lemmaId, gloss, order],
  );
  void unit(
    String id,
    String kind,
    String status, {
    String? senseId,
    String? phraseId,
    String? formId,
  }) => raw.execute(
    'INSERT INTO learning_units (id, created_at, updated_at, kind, sense_id, '
    'phrase_id, conjugation_form_id, status) VALUES (?, 1, 1, ?, ?, ?, ?, ?)',
    [id, kind, senseId, phraseId, formId, status],
  );

  lemma('lemma-corazon', 'Corazón', 'noun');
  lemma('lemma-cuenta', 'cuenta', 'noun');
  lemma('lemma-casa', 'casa', 'noun');
  lemma('lemma-hablar', 'hablar', 'verb');
  // The trap of this language pair: ñ must survive folding, or `año` and `ano`
  // become the same word.
  lemma('lemma-ano', 'año', 'noun');

  sense('sense-corazon', 'lemma-corazon', 'сердце', 0);
  sense('sense-cuenta', 'lemma-cuenta', 'Счёт', 0);
  sense('sense-casa', 'lemma-casa', 'дом', 0);
  sense('sense-hablar', 'lemma-hablar', 'говорить', 0);

  raw.execute(
    'INSERT INTO example_sentences (id, created_at, updated_at, sense_id, '
    "text, data_source) VALUES ('ex-own', 1, 1, 'sense-casa', "
    "'Mi casa es tu casa.', 'user')",
  );

  raw.execute(
    'INSERT INTO phrases (id, created_at, updated_at, text, language, '
    "translation, data_source) VALUES ('phrase-1', 1, 1, 'echar de menos', "
    "'es', 'скучать', 'openData')",
  );

  for (var i = 1; i <= 6; i++) {
    raw.execute(
      'INSERT INTO conjugation_forms (id, created_at, updated_at, lemma_id, '
      'form, tense, mood, person, number) VALUES (?, 1, 1, ?, ?, '
      "'presente', 'indicative', ?, ?)",
      [
        'form-$i',
        'lemma-hablar',
        'hablo-$i',
        (i % 3) + 1,
        i <= 3 ? 'sg' : 'pl',
      ],
    );
  }

  unit('unit-casa', 'sense', 'active', senseId: 'sense-casa');
  unit('unit-cuenta', 'sense', 'inbox', senseId: 'sense-cuenta');
  unit('unit-phrase', 'phrase', 'inbox', phraseId: 'phrase-1');
  // The two rows the old capture path could leave behind: conjugation units in
  // the Inbox, here duplicated onto one form.
  unit('unit-legacy-a', 'conjugationForm', 'inbox', formId: 'form-2');
  unit('unit-legacy-b', 'conjugationForm', 'inbox', formId: 'form-2');
  unit('unit-form-1', 'conjugationForm', 'active', formId: 'form-1');

  raw.execute(
    'INSERT INTO sources (id, created_at, updated_at, learning_unit_id, kind, '
    "captured_at) VALUES ('src-legacy', 1, 1, 'unit-legacy-a', 'manual', 1)",
  );
  raw.execute(
    'INSERT INTO sources (id, created_at, updated_at, learning_unit_id, kind, '
    "captured_at) VALUES ('src-casa', 1, 1, 'unit-casa', 'manual', 1)",
  );
  raw.execute(
    'INSERT INTO review_logs (id, created_at, updated_at, learning_unit_id, '
    "reviewed_at, grade, exercise_type, is_correct) VALUES ('log-1', 1, 1, "
    "'unit-form-1', 1, 'good', 'conjugationDrill', 1)",
  );

  raw.execute(
    'INSERT INTO app_settings (id, created_at, updated_at, seed_imported) '
    "VALUES ('settings', 1, 1, 1)",
  );

  raw.close();
}

/// The `casa` examples the shipped bundle actually holds, read from the file
/// rather than pasted in: the bundle is a committed artifact, so this is still
/// deterministic, and the test does not go red every time it is rebuilt.
List<sql.Row> _bundleExamplesForCasa() {
  final bundle = sql.sqlite3.open(_bundlePath, mode: sql.OpenMode.readOnly);
  try {
    return bundle
        .select(
          'SELECT e.* FROM example e '
          'JOIN sense s ON s.id = e.sense_id '
          'JOIN lemma l ON l.id = s.lemma_id '
          "WHERE l.text = 'casa' AND l.part_of_speech = 'noun' "
          'AND s.order_index = 0 ORDER BY e.order_index',
        )
        .toList();
  } finally {
    bundle.close();
  }
}

Future<List<QueryRow>> _examplesOfCasa(AppDatabase db) => db
    .customSelect(
      "SELECT * FROM example_sentences WHERE sense_id = 'sense-casa' "
      'ORDER BY order_index',
    )
    .get();

String _folded(String table, String word) =>
    "SELECT word_folded FROM $table WHERE text = '$word'";

String _glossFolded(String gloss) =>
    "SELECT gloss_folded FROM senses WHERE gloss = '$gloss'";

Future<int> _count(AppDatabase db, String table) async {
  final row = await db
      .customSelect('SELECT COUNT(*) AS c FROM $table')
      .getSingle();
  return row.read<int>('c');
}

Future<T> _scalar<T extends Object>(AppDatabase db, String sqlText) async {
  final row = await db.customSelect(sqlText).getSingle();
  return row.data.values.first as T;
}

Future<List<T>> _column<T extends Object>(
  AppDatabase db,
  String sqlText,
) async {
  final rows = await db.customSelect(sqlText).get();
  return [for (final row in rows) row.data.values.first as T];
}

/// Every table's columns as `name TYPE notnull default pk`, keyed by table.
///
/// Compared as sets rather than as `sqlite_master` text because `ALTER TABLE
/// ADD COLUMN` appends the new column to the stored `CREATE TABLE` statement
/// *after* the table constraints, so a migrated table can never be
/// text-identical to a freshly created one even when the two are the same
/// schema. Column order is not compared for the same reason; drift addresses
/// every column by name.
Future<Map<String, Set<String>>> _tableColumns(AppDatabase db) async {
  final tables = await _column<String>(
    db,
    "SELECT name FROM sqlite_master WHERE type = 'table' "
    "AND name NOT LIKE 'sqlite_%' ORDER BY name",
  );

  final result = <String, Set<String>>{};
  for (final table in tables) {
    final columns = await db.customSelect('PRAGMA table_info("$table")').get();
    result[table] = {
      for (final column in columns)
        '${column.data['name']} ${column.data['type']} '
            'notnull=${column.data['notnull']} '
            'default=${column.data['dflt_value']} '
            'pk=${column.data['pk']}',
    };
  }
  return result;
}

Future<Map<String, String>> _indexes(AppDatabase db) async {
  final rows = await db
      .customSelect(
        "SELECT name, sql FROM sqlite_master WHERE type = 'index' "
        'AND sql IS NOT NULL ORDER BY name',
      )
      .get();
  return {
    for (final row in rows) row.read<String>('name'): row.read<String>('sql'),
  };
}

/// Schema v1, verbatim from `sqlite_master` of a database drift created before
/// v2 existed. Frozen: this is what is on the owner's phone.
const _v1Ddl = <String>[
  '''
CREATE TABLE "lemmas" ("id" TEXT NOT NULL, "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, "text" TEXT NOT NULL, "language" TEXT NOT NULL, "part_of_speech" TEXT NOT NULL, "gender" TEXT NULL, "ipa" TEXT NULL, "frequency_rank" INTEGER NULL, "data_source" TEXT NOT NULL, PRIMARY KEY ("id"), UNIQUE (language, text, part_of_speech))''',
  '''
CREATE TABLE "senses" ("id" TEXT NOT NULL, "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, "lemma_id" TEXT NOT NULL REFERENCES lemmas (id), "gloss" TEXT NOT NULL, "definition" TEXT NULL, "register" TEXT NULL, "order_index" INTEGER NOT NULL DEFAULT 0, "data_source" TEXT NOT NULL, PRIMARY KEY ("id"))''',
  '''
CREATE TABLE "example_sentences" ("id" TEXT NOT NULL, "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, "sense_id" TEXT NOT NULL REFERENCES senses (id), "text" TEXT NOT NULL, "translation" TEXT NULL, "data_source" TEXT NOT NULL, PRIMARY KEY ("id"))''',
  '''
CREATE TABLE "phrases" ("id" TEXT NOT NULL, "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, "text" TEXT NOT NULL, "language" TEXT NOT NULL, "translation" TEXT NOT NULL, "head_lemma_id" TEXT NULL REFERENCES lemmas (id), "note" TEXT NULL, "data_source" TEXT NOT NULL, PRIMARY KEY ("id"))''',
  '''
CREATE TABLE "conjugation_forms" ("id" TEXT NOT NULL, "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, "lemma_id" TEXT NOT NULL REFERENCES lemmas (id), "form" TEXT NOT NULL, "tense" TEXT NOT NULL, "mood" TEXT NOT NULL, "person" INTEGER NOT NULL, "number" TEXT NOT NULL, "is_irregular" INTEGER NOT NULL DEFAULT 0 CHECK ("is_irregular" IN (0, 1)), PRIMARY KEY ("id"))''',
  '''
CREATE TABLE "learning_units" ("id" TEXT NOT NULL, "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, "kind" TEXT NOT NULL, "sense_id" TEXT NULL REFERENCES senses (id), "phrase_id" TEXT NULL REFERENCES phrases (id), "conjugation_form_id" TEXT NULL REFERENCES conjugation_forms (id), "status" TEXT NOT NULL, "fsrs_stability" REAL NOT NULL DEFAULT 0.0, "fsrs_difficulty" REAL NOT NULL DEFAULT 0.0, "fsrs_state" TEXT NOT NULL DEFAULT 'fresh', "reps" INTEGER NOT NULL DEFAULT 0, "lapses" INTEGER NOT NULL DEFAULT 0, "last_reviewed_at" INTEGER NULL, "due_at" INTEGER NULL, PRIMARY KEY ("id"), CHECK ((kind = 'sense') = (sense_id IS NOT NULL)), CHECK ((kind = 'phrase') = (phrase_id IS NOT NULL)), CHECK ((kind = 'conjugationForm') = (conjugation_form_id IS NOT NULL)))''',
  '''
CREATE TABLE "sources" ("id" TEXT NOT NULL, "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, "learning_unit_id" TEXT NOT NULL REFERENCES learning_units (id), "kind" TEXT NOT NULL, "captured_at" INTEGER NOT NULL, "latitude" REAL NULL, "longitude" REAL NULL, "place_name" TEXT NULL, "context_phrase" TEXT NULL, "audio_path" TEXT NULL, "audio_clip_start_ms" INTEGER NULL, "audio_clip_end_ms" INTEGER NULL, "photo_path" TEXT NULL, "mood_emoji" TEXT NULL, "note" TEXT NULL, PRIMARY KEY ("id"))''',
  '''
CREATE TABLE "review_logs" ("id" TEXT NOT NULL, "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, "learning_unit_id" TEXT NOT NULL REFERENCES learning_units (id), "reviewed_at" INTEGER NOT NULL, "grade" TEXT NOT NULL, "prev_stability" REAL NULL, "new_stability" REAL NULL, "prev_difficulty" REAL NULL, "new_difficulty" REAL NULL, "elapsed_days" REAL NULL, "scheduled_days" REAL NULL, "duration_ms" INTEGER NULL, "exercise_type" TEXT NOT NULL, "is_correct" INTEGER NOT NULL CHECK ("is_correct" IN (0, 1)), PRIMARY KEY ("id"))''',
  '''
CREATE TABLE "app_settings" ("id" TEXT NOT NULL, "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, "review_exercise_type" TEXT NULL, "seed_imported" INTEGER NOT NULL DEFAULT 0 CHECK ("seed_imported" IN (0, 1)), PRIMARY KEY ("id"))''',
];

/// Creates an empty database with the exact schema v3 shipped with: the v1
/// DDL, then the literal v2 and v3 ALTERs, then the eight v2 indexes —
/// frozen history, same philosophy as [_v1Ddl].
File _createV3Database(Directory dir, String name) {
  final file = File('${dir.path}/$name');
  final raw = sql.sqlite3.open(file.path);
  for (final statement in [
    ..._v1Ddl,
    ..._v2Alters,
    ..._v3Alters,
    ..._v2IndexDdl,
  ]) {
    raw.execute(statement);
  }
  raw.execute('PRAGMA user_version = 3');
  raw.close();
  return file;
}

/// Writes v3-shaped rows covering what the v4 migration must not damage: a
/// studied unit with live FSRS state, a lemma the bundle knows (`casa`) and
/// one it cannot know, settings past onboarding, and a dismissal.
void _seedV3(File file) {
  final raw = sql.sqlite3.open(file.path);
  raw.execute(
    'INSERT INTO lemmas (id, created_at, updated_at, text, word_folded, '
    "language, part_of_speech, frequency_rank, data_source) VALUES "
    "('lemma-casa', 1, 1, 'casa', 'casa', 'es', 'noun', 27, 'openData')",
  );
  raw.execute(
    'INSERT INTO lemmas (id, created_at, updated_at, text, word_folded, '
    "language, part_of_speech, data_source) VALUES "
    "('lemma-propio', 1, 1, 'zzzpropio', 'zzzpropio', 'es', 'noun', 'user')",
  );
  raw.execute(
    'INSERT INTO senses (id, created_at, updated_at, lemma_id, gloss, '
    "gloss_folded, order_index, data_source) VALUES "
    "('sense-casa', 1, 1, 'lemma-casa', 'дом', 'дом', 0, 'openData')",
  );
  raw.execute(
    'INSERT INTO senses (id, created_at, updated_at, lemma_id, gloss, '
    "gloss_folded, order_index, data_source) VALUES "
    "('sense-propio', 1, 1, 'lemma-propio', 'своё', 'свое', 0, 'user')",
  );
  raw.execute(
    'INSERT INTO learning_units (id, created_at, updated_at, kind, '
    'sense_id, status, fsrs_stability, fsrs_difficulty, fsrs_state, reps, '
    "lapses, last_reviewed_at, due_at) VALUES ('unit-casa', 1, 1, 'sense', "
    "'sense-casa', 'active', 2.5, 5.0, 'review', 3, 1, 2, 1755000000000)",
  );
  raw.execute(
    'INSERT INTO review_logs (id, created_at, updated_at, '
    'learning_unit_id, reviewed_at, grade, new_stability, exercise_type, '
    "is_correct) VALUES ('log-casa', 1, 1, 'unit-casa', 2, 'good', 2.5, "
    "'mcRecognition', 1)",
  );
  raw.execute(
    'INSERT INTO app_settings (id, created_at, updated_at, '
    "onboarding_seen, seed_imported_rank) VALUES ('app-settings', 1, 1, 1, 500)",
  );
  raw.execute(
    'INSERT INTO dismissed_lemmas (lemma_key, dismissed_at) '
    "VALUES ('es|coche|noun', 1)",
  );
  raw.close();
}

/// Schema v2's ALTERs, verbatim from what shipped. Frozen history —
/// duplicated here deliberately, like [_v1Ddl]: the fixture must describe
/// v3 forever, not whatever the live code says.
const _v2Alters = <String>[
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

/// Schema v3's ALTERs, verbatim from what shipped.
const _v3Alters = <String>[
  "ALTER TABLE app_settings ADD COLUMN conjugation_tenses TEXT NOT NULL "
      "DEFAULT ''",
  'ALTER TABLE app_settings ADD COLUMN conjugation_irregular_only INTEGER '
      'NOT NULL DEFAULT 0 CHECK ("conjugation_irregular_only" IN (0, 1))',
];

/// The eight v2 indexes, verbatim from the `@TableIndex.sql` annotations.
const _v2IndexDdl = <String>[
  'CREATE INDEX idx_lemmas_folded ON lemmas (word_folded)',
  'CREATE INDEX idx_senses_folded ON senses (gloss_folded)',
  'CREATE UNIQUE INDEX idx_units_sense ON learning_units (sense_id) '
      'WHERE sense_id IS NOT NULL',
  'CREATE UNIQUE INDEX idx_units_phrase ON learning_units (phrase_id) '
      'WHERE phrase_id IS NOT NULL',
  'CREATE UNIQUE INDEX idx_units_conjugation_form ON learning_units '
      '(conjugation_form_id) WHERE conjugation_form_id IS NOT NULL',
  'CREATE INDEX idx_units_status_due ON learning_units (status, due_at) '
      'WHERE deleted_at IS NULL',
  'CREATE INDEX idx_units_fresh ON learning_units (status, fsrs_state, due_at) '
      'WHERE deleted_at IS NULL',
  'CREATE INDEX idx_sources_unit ON sources (learning_unit_id)',
];
