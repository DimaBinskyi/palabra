import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/queries.dart';
import 'package:palabra/src/data/seed/level_import_service.dart';
import 'package:palabra/src/data/settings_repository.dart';
import 'package:palabra/src/domain/text/gloss_text.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// The catalog channel: words from enabled CEFR levels flow straight into
/// the FSRS introduction queue — no Inbox — paced by dailyNewUnitLimit and
/// ordered by freq_global across every enabled level.
///
/// Driven against the REAL shipped bundle, per project convention.
/// Expectations about WHICH words arrive are read from the bundle itself
/// rather than pasted in, like `migration_test._bundleExamplesForCasa`.
void main() {
  late BundledDictionary dictionary;
  late AppDatabase db;
  late FixedClock clock;
  late LevelImportService service;
  late SettingsRepository settings;

  /// Local start of the review day the fixed clock sits in.
  final dayStart = DateTime(2026, 8, 14, 4).millisecondsSinceEpoch;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
  });
  tearDownAll(() => dictionary.dispose());

  setUp(() {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime(2026, 8, 14, 9));
    service = LevelImportService(db, dictionary, clock: clock);
    settings = SettingsRepository(db, clock: clock);
  });
  tearDown(() => db.close());

  /// The next [n] importable lemmas the feed should hand out, read from
  /// the bundle: level ∈ [levels], freq_global past each level's cursor,
  /// ascending, minus the gloss-less.
  List<sql.Row> nextImportable(
    Map<String, int> cursors,
    int n,
  ) {
    final out = <sql.Row>[];
    var working = Map<String, int>.of(cursors);
    while (out.length < n) {
      final page = dictionary
          .levelLemmas(cursorByLevel: working, limit: 64)
          .toList();
      if (page.isEmpty) break;
      for (final lemma in page) {
        if (out.length >= n) break;
        working = {...working, lemma['level'] as String: lemma['freq_global'] as int};
        final usable = dictionary
            .sensesFor(lemma['id'] as String)
            .any((s) => !GlossText.isEmpty(s['gloss'] as String));
        if (usable) out.add(lemma);
      }
    }
    return out;
  }

  Future<List<LearningUnit>> units() =>
      db.select(db.learningUnits).get();

  test('imports nothing while no level is enabled', () async {
    final result = await service.topUpIfNeeded();
    expect(result.unitsCreated, 0);
    expect(await units(), isEmpty);
    expect(await db.select(db.lemmas).get(), isEmpty);
  });

  test('pulls the most frequent enabled-level words straight into the '
      'introduction queue', () async {
    await settings.setEnabledLevels({'A1'});
    final expected = nextImportable({'A1': 0}, 10);

    final result = await service.importBatch(10);

    expect(result.unitsCreated, 10);
    final created = await units();
    expect(created, hasLength(10));
    for (final unit in created) {
      // Active and fresh with a queue position: no Inbox stop. Enabling
      // the level IS the decision.
      expect(unit.status, UnitStatus.active);
      expect(unit.fsrsState, FsrsState.fresh);
      expect(unit.reps, 0);
      expect(unit.dueAt, isNotNull);
    }

    final words = {
      for (final lemma in await db.select(db.lemmas).get()) lemma.word,
    };
    expect(words, {for (final row in expected) row['text'] as String});

    // Provenance: the catalog kind, the level code as the note.
    final sources = await db.select(db.sources).get();
    expect(sources, hasLength(10));
    expect(
      {for (final s in sources) s.kind},
      {SourceKind.catalogLevel},
    );
    expect({for (final s in sources) s.note}, {'A1'});

    // Reference rows came along: every lemma has its senses.
    for (final lemma in await db.select(db.lemmas).get()) {
      expect(lemma.level, 'A1');
      expect(lemma.freqGlobal, isNotNull);
      final senses = await (db.select(
        db.senses,
      )..where((s) => s.lemmaId.equals(lemma.id))).get();
      expect(senses, isNotEmpty, reason: '${lemma.word} lost its senses');
    }
  });

  test('paces introductions through the daily-new-unit limit', () async {
    await settings.setEnabledLevels({'A1'});
    await settings.setDailyNewUnitLimit(5);

    await service.importBatch(12);

    final dueAts = [for (final unit in await units()) unit.dueAt!]..sort();
    expect(dueAts.sublist(0, 5), everyElement(dayStart));
    expect(dueAts.sublist(5, 10), everyElement(dayStart + kMsPerDay));
    expect(dueAts.sublist(10, 12), everyElement(dayStart + 2 * kMsPerDay));
  });

  test('interleaves enabled levels by global frequency', () async {
    await settings.setEnabledLevels({'A1', 'B1'});
    final expected = nextImportable({'A1': 0, 'B1': 0}, 15);

    await service.importBatch(15);

    final words = {
      for (final lemma in await db.select(db.lemmas).get()) lemma.word,
    };
    expect(words, {for (final row in expected) row['text'] as String});
  });

  test('skips words the user already has, without duplicating and without '
      're-offering them later', () async {
    await settings.setEnabledLevels({'A1'});
    final head = nextImportable({'A1': 0}, 1).single;

    // The user captured the feed's very first word yesterday.
    await db.into(db.lemmas).insert(
      LemmasCompanion.insert(
        id: 'mine',
        word: head['text'] as String,
        language: head['language'] as String,
        partOfSpeech: head['part_of_speech'] as String? ?? 'unknown',
        dataSource: DataSource.openData,
        createdAt: 1,
        updatedAt: 1,
      ),
    );

    final result = await service.importBatch(5);

    expect(result.alreadyPresent, 1);
    expect(result.unitsCreated, 5);
    final copies = await (db.select(
      db.lemmas,
    )..where((l) => l.word.equals(head['text'] as String))).get();
    expect(copies, hasLength(1), reason: 'the user’s row was not forked');

    // The cursor advanced PAST the skipped word: a second batch may not
    // offer it again.
    final again = await service.importBatch(5);
    expect(again.alreadyPresent, 0);
  });

  test('skips dismissed words and counts them apart', () async {
    await settings.setEnabledLevels({'A1'});
    final head = nextImportable({'A1': 0}, 1).single;
    await db.into(db.dismissedLemmas).insert(
      DismissedLemmasCompanion.insert(
        lemmaKey: lemmaKeyOf(
          language: head['language'] as String,
          text: head['text'] as String,
          partOfSpeech: head['part_of_speech'] as String? ?? 'unknown',
        ),
        dismissedAt: 1,
      ),
    );

    final result = await service.importBatch(5);

    expect(result.dismissed, 1);
    expect(result.unitsCreated, 5);
    expect(
      await (db.select(
        db.lemmas,
      )..where((l) => l.word.equals(head['text'] as String))).get(),
      isEmpty,
    );
  });

  test('consecutive batches continue where the last one stopped', () async {
    await settings.setEnabledLevels({'A1'});
    final expected = nextImportable({'A1': 0}, 10);

    await service.importBatch(5);
    await service.importBatch(5);

    final words = {
      for (final lemma in await db.select(db.lemmas).get()) lemma.word,
    };
    expect(words, hasLength(10));
    expect(words, {for (final row in expected) row['text'] as String});

    final cursor = await (db.select(
      db.levelImportCursors,
    )..where((c) => c.level.equals('A1'))).getSingle();
    expect(
      cursor.importedFreqGlobal,
      expected.last['freq_global'] as int,
      reason: 'the cursor is the high-water mark over considered rows',
    );
  });

  test('disabling a level stops future imports and touches nothing',
      () async {
    await settings.setEnabledLevels({'A1'});
    await service.importBatch(5);

    await settings.setEnabledLevels({});
    final result = await service.topUpIfNeeded();

    expect(result.unitsCreated, 0);
    final kept = await units();
    expect(kept, hasLength(5));
    expect({for (final unit in kept) unit.status}, {UnitStatus.active});
  });

  test('topUpIfNeeded refills a dry queue and leaves a fed one alone',
      () async {
    await settings.setEnabledLevels({'A1'});
    // Default dailyNewUnitLimit is 10: low water 20, refill target 30.
    final first = await service.topUpIfNeeded();
    expect(first.unitsCreated, 30);

    final second = await service.topUpIfNeeded();
    expect(second.unitsCreated, 0,
        reason: '30 queued ≥ the 20-unit low-water mark');
  });
}
