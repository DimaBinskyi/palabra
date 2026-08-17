import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart' as zip;
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/backup/archive_service.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/domain/speech/tts_service.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sql;
import 'package:yaml/yaml.dart';

/// The backup path, which is the only recovery this product has.
///
/// There is no server and no sync, so a lost phone is a lost archive unless
/// this code is right. Two failures are unrecoverable and therefore get most of
/// the assertions here: an export that quietly omits the last session (which a
/// plain file copy of a WAL database does), and an import that destroys the
/// live database on the way to failing.
///
/// Everything runs against REAL database files rather than in-memory ones,
/// because half of what is being tested — `VACUUM INTO`, the WAL sidecars, the
/// atomic replace — does not exist without a file.
void main() {
  // Every round trip has a source database and a destination database alive at
  // once. They are different files, so drift's shared-executor warning does not
  // apply; see `_replaceLiveDatabase`.
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late Directory tmp;
  late Directory staging;
  late Directory safety;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('palabra_archive');
    staging = Directory(p.join(tmp.path, 'staging'));
    // Deliberately NOT created here: a rejected import must never reach the
    // point of taking a safety copy, and "this directory does not exist" is the
    // cleanest possible proof of that.
    safety = Directory(p.join(tmp.path, 'safety'));
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  /// A live database at [name], seeded with one row in every user table.
  Future<AppDatabase> liveDatabase(String name, {String word = 'hablar'}) async {
    final db = AppDatabase(
      executor: NativeDatabase(File(p.join(tmp.path, name))),
    );
    await _seed(db, word: word);
    return db;
  }

  ArchiveService serviceFor(
    AppDatabase db,
    String name, {
    Clock? clock,
    ArchiveSharer? sharer,
  }) => ArchiveService(
    database: db,
    databasePath: p.join(tmp.path, name),
    clock: clock ?? FixedClock(DateTime.utc(2026, 8, 13, 9, 30)),
    sharer: sharer ?? _RecordingSharer(),
    stagingDirectory: () async => staging,
    safetyDirectory: () async => safety,
  );

  group('export', () {
    test('writes a real sqlite file, not a copy of a live WAL database', () async {
      final db = await liveDatabase('live.sqlite');
      addTearDown(db.close);

      // A write that has not been checkpointed is exactly what a `File.copy`
      // backup loses, so the last thing that happens before the export is one.
      await db
          .into(db.lemmas)
          .insert(
            LemmasCompanion.insert(
              id: 'lemma-late',
              word: 'tarde',
              language: 'es',
              partOfSpeech: 'adv',
              dataSource: DataSource.openData,
              createdAt: 900,
              updatedAt: 900,
            ),
          );

      final export = await serviceFor(db, 'live.sqlite').export();
      final unpacked = _extractDatabase(export.file, tmp);

      final raw = sql.sqlite3.open(unpacked.path, mode: sql.OpenMode.readOnly);
      addTearDown(raw.close);
      expect(
        raw.select('SELECT text FROM lemmas ORDER BY text').map((r) => r['text']),
        containsAll(<String>['hablar', 'tarde']),
      );
      // No sidecar travelled with it: `VACUUM INTO` produces one self-contained
      // file, which is the whole reason it is used instead of a copy.
      expect(File('${unpacked.path}-wal').existsSync(), isFalse);
    });

    test('holds a manifest, the database and an empty media directory', () async {
      final db = await liveDatabase('live.sqlite');
      addTearDown(db.close);

      final export = await serviceFor(db, 'live.sqlite').export();
      final content = zip.ZipDecoder().decodeBytes(
        export.file.readAsBytesSync(),
      );

      expect(
        content.files.map((f) => f.name),
        containsAll(<String>['manifest.json', 'palabra.sqlite']),
      );
      // The zip encoder appends the separator to a directory entry itself.
      final media = content.files.firstWhere((f) => f.name.startsWith('media'));
      expect(media.isFile, isFalse);
    });

    test('names the archive after the local day it was made', () async {
      final db = await liveDatabase('live.sqlite');
      addTearDown(db.close);

      final export = await serviceFor(
        db,
        'live.sqlite',
        // Local, not UTC: the user's idea of "today" is the one on the phone.
        clock: FixedClock(DateTime(2026, 3, 9, 22, 15)),
      ).export();

      expect(p.basename(export.file.path), 'palabra-archive-2026-03-09.palabra');
    });

    test('counts live units only', () async {
      final db = await liveDatabase('live.sqlite');
      addTearDown(db.close);

      final before = await serviceFor(db, 'live.sqlite').export();
      expect(before.manifest.unitCount, 2);

      await (db.update(
        db.learningUnits,
      )..where((u) => u.id.equals('unit-1'))).write(
        const LearningUnitsCompanion(deletedAt: Value(500)),
      );

      final after = await serviceFor(db, 'live.sqlite').export();
      expect(after.manifest.unitCount, 1);
    });

    test('hands the finished archive to the share sheet', () async {
      final db = await liveDatabase('live.sqlite');
      addTearDown(db.close);
      final sharer = _RecordingSharer();

      final export = await serviceFor(db, 'live.sqlite', sharer: sharer).export();

      expect(sharer.shared, [export.file.path]);
      expect(export.shared, isTrue);
    });

    test('reports a dismissed share sheet', () async {
      final db = await liveDatabase('live.sqlite');
      addTearDown(db.close);

      final export = await serviceFor(
        db,
        'live.sqlite',
        sharer: _RecordingSharer(result: false),
      ).export();

      expect(export.shared, isFalse);
    });
  });

  group('round trip', () {
    test('restores every user table row for row', () async {
      final source = await liveDatabase('source.sqlite');
      addTearDown(source.close);
      final export = await serviceFor(source, 'source.sqlite').export();

      final target = await liveDatabase('target.sqlite', word: 'diferente');
      await serviceFor(target, 'target.sqlite').import(export.file);

      final restored = AppDatabase(
        executor: NativeDatabase(File(p.join(tmp.path, 'target.sqlite'))),
      );
      addTearDown(restored.close);

      // Driven off the schema itself, so a table added in a later version is
      // covered by this test the day it is declared rather than the day
      // somebody remembers to add it here.
      for (final table in source.allTables) {
        final name = table.actualTableName;
        expect(
          await _dump(restored, name),
          await _dump(source, name),
          reason: '$name did not survive the round trip',
        );
      }
    });

    test('carries FSRS state across exactly', () async {
      final source = await liveDatabase('source.sqlite');
      addTearDown(source.close);
      final export = await serviceFor(source, 'source.sqlite').export();

      final target = await liveDatabase('target.sqlite', word: 'diferente');
      await serviceFor(target, 'target.sqlite').import(export.file);

      final restored = AppDatabase(
        executor: NativeDatabase(File(p.join(tmp.path, 'target.sqlite'))),
      );
      addTearDown(restored.close);

      final unit = await (restored.select(
        restored.learningUnits,
      )..where((u) => u.id.equals('unit-1'))).getSingle();

      // The scheduler's whole input. A backup that restored the words but
      // rounded the memory state would silently reschedule the entire deck.
      expect(unit.fsrsStability, 12.5);
      expect(unit.fsrsDifficulty, 6.25);
      expect(unit.fsrsState, FsrsState.review);
      expect(unit.fsrsStep, 2);
      expect(unit.dueAt, 1786000000000);
      expect(unit.reps, 7);
      expect(unit.lapses, 3);
      expect(unit.lastReviewedAt, 1785000000000);
    });

    test('replaces the live archive rather than merging into it', () async {
      final source = await liveDatabase('source.sqlite');
      addTearDown(source.close);
      final export = await serviceFor(source, 'source.sqlite').export();

      final target = await liveDatabase('target.sqlite', word: 'diferente');
      await serviceFor(target, 'target.sqlite').import(export.file);

      final restored = AppDatabase(
        executor: NativeDatabase(File(p.join(tmp.path, 'target.sqlite'))),
      );
      addTearDown(restored.close);

      final words = await _column(restored, 'SELECT text FROM lemmas');
      expect(words, ['hablar']);
      expect(words, isNot(contains('diferente')));
    });

    test('reports what it restored and needs no migration', () async {
      final source = await liveDatabase('source.sqlite');
      addTearDown(source.close);
      final export = await serviceFor(source, 'source.sqlite').export();

      final target = await liveDatabase('target.sqlite', word: 'diferente');
      final report = await serviceFor(target, 'target.sqlite').import(export.file);

      expect(report.migratedFrom, isNull);
      expect(report.manifest.unitCount, 2);
      expect(report.manifest.schemaVersion, source.schemaVersion);
    });
  });

  group('the pre-import safety copy', () {
    test('is taken from the live database before it is replaced', () async {
      final source = await liveDatabase('source.sqlite');
      addTearDown(source.close);
      final export = await serviceFor(source, 'source.sqlite').export();

      final target = await liveDatabase('target.sqlite', word: 'diferente');
      final report = await serviceFor(target, 'target.sqlite').import(export.file);

      // Content, not existence, is the proof of ordering: the copy holds the
      // word that was there BEFORE the import, so it cannot have been taken
      // after the replace.
      expect(report.safetyCopy.existsSync(), isTrue);
      final copy = sql.sqlite3.open(
        report.safetyCopy.path,
        mode: sql.OpenMode.readOnly,
      );
      addTearDown(copy.close);
      expect(
        copy.select('SELECT text FROM lemmas').map((r) => r['text']),
        ['diferente'],
      );
    });

    test('keeps only the newest few', () async {
      final source = await liveDatabase('source.sqlite');
      addTearDown(source.close);
      final export = await serviceFor(source, 'source.sqlite').export();

      safety.createSync(recursive: true);
      for (final stamp in ['20200101-000001', '20200101-000002', '20200101-000003']) {
        File(
          p.join(safety.path, 'palabra-before-restore-$stamp.sqlite'),
        ).writeAsStringSync('old');
      }

      final target = await liveDatabase('target.sqlite', word: 'diferente');
      await serviceFor(target, 'target.sqlite').import(export.file);

      final kept =
          safety.listSync().map((e) => p.basename(e.path)).toList()..sort();
      expect(kept.length, ArchiveService.safetyCopiesKept);
      // The one just written survives; the oldest of the three is gone.
      expect(kept.last, startsWith('palabra-before-restore-2026'));
      expect(kept, isNot(contains('palabra-before-restore-20200101-000001.sqlite')));
    });
  });

  group('import refuses', () {
    /// Asserts nothing was applied: the live file is byte-identical, the
    /// database is still open and answering, and no safety copy exists.
    Future<void> expectUntouched(AppDatabase db, File live, List<int> before) async {
      expect(live.readAsBytesSync(), before);
      expect(await _column(db, 'SELECT text FROM lemmas'), ['diferente']);
      expect(safety.existsSync(), isFalse);
    }

    test('an archive written by a newer schema, with a message that says so', () async {
      final db = await liveDatabase('live.sqlite', word: 'diferente');
      addTearDown(db.close);
      final live = File(p.join(tmp.path, 'live.sqlite'));
      final before = live.readAsBytesSync();

      final export = await serviceFor(db, 'live.sqlite').export();
      final tampered = _rewriteManifest(export.file, tmp, {
        'schemaVersion': db.schemaVersion + 1,
      });

      await expectLater(
        serviceFor(db, 'live.sqlite').import(tampered),
        throwsA(
          isA<ArchiveException>()
              .having((e) => e.problem, 'problem', ArchiveProblem.fromNewerVersion)
              .having((e) => e.message, 'message', contains('update the app')),
        ),
      );
      await expectUntouched(db, live, before);
    });

    test('a zip with no manifest, applying nothing', () async {
      final db = await liveDatabase('live.sqlite', word: 'diferente');
      addTearDown(db.close);
      final live = File(p.join(tmp.path, 'live.sqlite'));
      final before = live.readAsBytesSync();

      final source = await liveDatabase('source.sqlite');
      addTearDown(source.close);
      final export = await serviceFor(source, 'source.sqlite').export();
      final stripped = _stripEntry(export.file, tmp, 'manifest.json');

      await expectLater(
        serviceFor(db, 'live.sqlite').import(stripped),
        throwsA(
          isA<ArchiveException>().having(
            (e) => e.problem,
            'problem',
            ArchiveProblem.manifestMissing,
          ),
        ),
      );
      await expectUntouched(db, live, before);
    });

    test('a zip with no database', () async {
      final db = await liveDatabase('live.sqlite', word: 'diferente');
      addTearDown(db.close);
      final live = File(p.join(tmp.path, 'live.sqlite'));
      final before = live.readAsBytesSync();

      final archive = _writeArchive(
        tmp,
        'headless.palabra',
        manifest: {'schemaVersion': db.schemaVersion},
      );

      await expectLater(
        serviceFor(db, 'live.sqlite').import(archive),
        throwsA(
          isA<ArchiveException>().having(
            (e) => e.problem,
            'problem',
            ArchiveProblem.databaseMissing,
          ),
        ),
      );
      await expectUntouched(db, live, before);
    });

    test('a file that is not an archive at all', () async {
      final db = await liveDatabase('live.sqlite', word: 'diferente');
      addTearDown(db.close);
      final live = File(p.join(tmp.path, 'live.sqlite'));
      final before = live.readAsBytesSync();

      final junk = File(p.join(tmp.path, 'holiday.jpg'))
        ..writeAsBytesSync(List<int>.filled(4096, 0x42));

      await expectLater(
        serviceFor(db, 'live.sqlite').import(junk),
        throwsA(
          isA<ArchiveException>().having(
            (e) => e.problem,
            'problem',
            ArchiveProblem.unreadableArchive,
          ),
        ),
      );
      await expectUntouched(db, live, before);
    });

    test('an archive whose database is somebody else\'s', () async {
      final db = await liveDatabase('live.sqlite', word: 'diferente');
      addTearDown(db.close);
      final live = File(p.join(tmp.path, 'live.sqlite'));
      final before = live.readAsBytesSync();

      // A perfectly valid sqlite file with none of Palabra's tables. Without
      // the shape check this is the worst case in the whole class: drift would
      // run `onCreate`, build an empty database, and report a successful
      // restore having deleted everything.
      final foreign = File(p.join(tmp.path, 'other.sqlite'));
      final raw = sql.sqlite3.open(foreign.path);
      raw
        ..execute('CREATE TABLE notes (id TEXT)')
        ..close();

      final archive = _writeArchive(
        tmp,
        'foreign.palabra',
        manifest: {'schemaVersion': db.schemaVersion},
        database: foreign,
      );

      await expectLater(
        serviceFor(db, 'live.sqlite').import(archive),
        throwsA(
          isA<ArchiveException>().having(
            (e) => e.problem,
            'problem',
            ArchiveProblem.databaseUnreadable,
          ),
        ),
      );
      await expectUntouched(db, live, before);
    });
  });

  group('import migrates', () {
    test('an archive from schema v1 forward before installing it', () async {
      final db = await liveDatabase('live.sqlite', word: 'diferente');
      final archive = _writeArchive(
        tmp,
        'old.palabra',
        manifest: {'schemaVersion': 1, 'unitCount': 1},
        database: _createV1Database(tmp, 'v1.sqlite'),
      );

      final report = await serviceFor(db, 'live.sqlite').import(archive);
      expect(report.migratedFrom, 1);

      final restored = AppDatabase(
        executor: NativeDatabase(File(p.join(tmp.path, 'live.sqlite'))),
      );
      addTearDown(restored.close);

      final version = await restored.customSelect('PRAGMA user_version').getSingle();
      expect(version.read<int>('user_version'), restored.schemaVersion);
      expect(await _column(restored, 'SELECT text FROM lemmas'), ['antiguo']);
      // The folded column the migration has to compute in Dart, because SQLite's
      // `lower()` cannot.
      expect(
        await _column(restored, 'SELECT word_folded FROM lemmas'),
        ['antiguo'],
      );
    });
  });

  group('the manifest', () {
    test('carries the same attribution the attribution screen shows', () async {
      final db = await liveDatabase('live.sqlite');
      addTearDown(db.close);

      final export = await serviceFor(db, 'live.sqlite').export();

      // The archive is the one realistic path by which CC BY-SA material leaves
      // this device, so the credit has to travel inside it.
      for (final piece in [
        ArchiveAttribution.creator,
        ArchiveAttribution.extraction,
        ArchiveAttribution.sourceUri,
        ArchiveAttribution.modified,
      ]) {
        expect(export.manifest.attribution, contains(piece));
      }
      for (final piece in [
        ArchiveAttribution.licenseName,
        ArchiveAttribution.licenseUri,
        ArchiveAttribution.redistribution,
        ArchiveAttribution.noExtraRestrictions,
      ]) {
        expect(export.manifest.license, contains(piece));
      }
    });

    test('quotes the attribution screen verbatim', () {
      // If this fails, somebody reworded the screen. Copy the new wording into
      // `ArchiveAttribution`; do not change the ARB to match the constant.
      final arb =
          jsonDecode(File('lib/src/l10n/app_ru.arb').readAsStringSync())
              as Map<String, Object?>;

      expect(arb['attributionCreator'], ArchiveAttribution.creator);
      expect(arb['attributionExtraction'], ArchiveAttribution.extraction);
      expect(arb['attributionSourceUri'], ArchiveAttribution.sourceUri);
      expect(arb['attributionModified'], ArchiveAttribution.modified);
      expect(arb['attributionLicenseName'], ArchiveAttribution.licenseName);
      expect(arb['attributionLicenseUri'], ArchiveAttribution.licenseUri);
      expect(
        arb['attributionRedistribution'],
        ArchiveAttribution.redistribution,
      );
      expect(
        arb['attributionNoExtraRestrictions'],
        ArchiveAttribution.noExtraRestrictions,
      );
    });

    test('states the version the app actually is', () {
      // `package_info_plus` is not a dependency and the pubspec is frozen, so
      // the version is a constant. This is what stops it going stale.
      final pubspec = loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
      final declared = (pubspec['version'] as String).split('+').first;
      expect(ArchiveService.currentAppVersion, declared);
    });

    test('rejects a manifest with no schema version', () async {
      final db = await liveDatabase('live.sqlite');
      addTearDown(db.close);

      final archive = _writeArchive(
        tmp,
        'vague.palabra',
        manifest: {'appVersion': '1.0.0'},
      );

      await expectLater(
        serviceFor(db, 'live.sqlite').inspect(archive),
        throwsA(
          isA<ArchiveException>().having(
            (e) => e.problem,
            'problem',
            ArchiveProblem.manifestMalformed,
          ),
        ),
      );
    });

    test('is readable before the destructive step', () async {
      final source = await liveDatabase('source.sqlite');
      addTearDown(source.close);
      final export = await serviceFor(source, 'source.sqlite').export();

      final db = await liveDatabase('live.sqlite', word: 'diferente');
      addTearDown(db.close);

      final manifest = await serviceFor(db, 'live.sqlite').inspect(export.file);
      expect(manifest.unitCount, 2);
      expect(manifest.exportedAt, '2026-08-13T09:30:00.000Z');
      expect(manifest.appVersion, ArchiveService.currentAppVersion);
      // Reading is not replacing.
      expect(await _column(db, 'SELECT text FROM lemmas'), ['diferente']);
    });
  });

  test('the live path matches the database AppDatabase actually opens', () {
    // `liveDatabasePath()` hard-codes what `driftDatabase(name: 'palabra')`
    // resolves to. If the name ever changes, import would replace a file
    // nothing reads and the user would lose everything.
    final source = File('lib/src/data/db/app_database.dart').readAsStringSync();
    expect(source, contains("driftDatabase(name: 'palabra')"));
  });

  group('TtsService', () {
    test('probes with isLanguageInstalled on Android', () async {
      // `isLanguageAvailable` answers true on Android for languages whose voice
      // data has never been downloaded, which is a voice that cannot speak.
      final engine = _FakeTtsEngine(installed: {'es-ES'}, available: {'es-ES'});
      final tts = TtsService(engine: engine, androidProbe: true);

      expect(await tts.isAvailable, isTrue);
      expect(tts.language, 'es-ES');
      expect(engine.calls, contains('isLanguageInstalled:es-ES'));
      expect(engine.calls, isNot(contains('isLanguageAvailable:es-ES')));
    });

    test('probes with isLanguageAvailable everywhere else', () async {
      // Correction B9: `isLanguageInstalled` does not exist off Android, and
      // calling it would make TTS permanently invisible on every iPhone.
      final engine = _FakeTtsEngine(available: {'es-ES'}, installedRaises: true);
      final tts = TtsService(engine: engine, androidProbe: false);

      expect(await tts.isAvailable, isTrue);
      expect(engine.calls, isNot(contains('isLanguageInstalled:es-ES')));
    });

    test('is unavailable when the Android probe raises', () async {
      final engine = _FakeTtsEngine(available: {'es-ES'}, installedRaises: true);
      final tts = TtsService(engine: engine, androidProbe: true);

      expect(await tts.isAvailable, isFalse);
      expect(tts.language, isNull);
    });

    test('falls back through es-MX and es-US', () async {
      final engine = _FakeTtsEngine(available: {'es-US'});
      final tts = TtsService(engine: engine, androidProbe: false);

      expect(await tts.isAvailable, isTrue);
      expect(tts.language, 'es-US');
      expect(engine.calls, [
        'isLanguageAvailable:es-ES',
        'isLanguageAvailable:es-MX',
        'isLanguageAvailable:es-US',
      ]);
    });

    test('falls back to any Spanish the engine lists', () async {
      final engine = _FakeTtsEngine(
        available: {'es_AR'},
        languageList: ['en-GB', 'ru-RU', 'es_AR'],
      );
      final tts = TtsService(engine: engine, androidProbe: false);

      expect(await tts.isAvailable, isTrue);
      expect(tts.language, 'es_AR');
    });

    test('is unavailable when nothing Spanish exists, and hides the button', () async {
      final engine = _FakeTtsEngine(languageList: ['en-GB', 'ru-RU', 'et-EE']);
      final tts = TtsService(engine: engine, androidProbe: false);

      expect(await tts.isAvailable, isFalse);
      // The gate is re-checked inside `speak`, so one call site that forgot to
      // hide its speaker button still cannot make a sound.
      await tts.speak('hablar');
      expect(engine.spoken, isEmpty);
    });

    test('answers false after the timeout when the engine hangs', () async {
      final engine = _FakeTtsEngine(hangsOnLanguages: true);
      final tts = TtsService(
        engine: engine,
        androidProbe: true,
        probeTimeout: const Duration(milliseconds: 40),
      );

      final watch = Stopwatch()..start();
      // No throw, and bounded: this runs lazily rather than at boot precisely
      // because `getLanguages` on a misconfigured engine never comes back.
      expect(await tts.isAvailable, isFalse);
      watch.stop();
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));

      await tts.speak('hablar');
      expect(engine.spoken, isEmpty);
    });

    test('probes once and caches the answer', () async {
      final engine = _FakeTtsEngine(available: {'es-ES'});
      final tts = TtsService(engine: engine, androidProbe: false);

      await Future.wait([tts.isAvailable, tts.isAvailable]);
      await tts.isAvailable;

      expect(engine.calls.where((c) => c.startsWith('isLanguage')).length, 1);
    });

    test('speaks the resolved language slowly enough to imitate', () async {
      final engine = _FakeTtsEngine(available: {'es-MX'});
      final tts = TtsService(engine: engine, androidProbe: false);

      await tts.speak('  hablar  ');
      await tts.speak('cantar');

      expect(engine.spoken, ['hablar', 'cantar']);
      expect(engine.language, 'es-MX');
      // `androidProbe: false`, so this is the iOS scale: 0.5 is
      // `AVSpeechUtteranceDefaultSpeechRate` and this is ~76% of it.
      expect(engine.rate, TtsService.iosSpeechRate);
      expect(engine.rate, lessThan(0.5));
      // Configured once, not once per tap.
      expect(engine.calls.where((c) => c.startsWith('setLanguage')).length, 1);
    });

    test('the slow rate is expressed on the platform\'s own scale', () async {
      // THE TRAP THIS EXISTS FOR. flutter_tts passes the rate straight through,
      // and the platforms disagree about what it means: 1.0 is the fastest
      // speech iOS will produce and 1.0 is NORMAL on Android. A single shared
      // constant is therefore either barely slower than default or a drawl,
      // depending on which phone it was tuned on — and the symptom is only ever
      // heard, never seen in a test.
      // `installed`, not `available`: the Android probe asks
      // `isLanguageInstalled`, which is the only one of the two that means the
      // voice data is actually on the device.
      final android = _FakeTtsEngine(installed: {'es-ES'});
      await TtsService(engine: android, androidProbe: true).speak('hablar');
      expect(android.rate, TtsService.androidSpeechRate);

      // Slower than the platform's normal on BOTH, which is the actual
      // requirement: a learner needs the syllables, not the sentence.
      expect(TtsService.iosSpeechRate, lessThan(0.5));
      expect(TtsService.androidSpeechRate, lessThan(1.0));
      // And not so slow it stops being one word. Android's normal is twice
      // iOS's number, so the two constants must not be interchangeable.
      expect(TtsService.androidSpeechRate, greaterThan(0.5));
    });

    test('says nothing at all for empty text', () async {
      final engine = _FakeTtsEngine(available: {'es-ES'});
      final tts = TtsService(engine: engine, androidProbe: false);

      await tts.speak('   ');

      expect(engine.spoken, isEmpty);
      expect(engine.calls, isEmpty);
    });

    test('prefers a voice that is not synthesised remotely', () async {
      final engine = _FakeTtsEngine(
        available: {'es-ES'},
        voiceList: [
          {'name': 'es-es-x-remote', 'locale': 'es-ES', 'features': ['networkTts']},
          {'name': 'es-es-x-local', 'locale': 'es-ES', 'features': <String>[]},
        ],
      );
      final tts = TtsService(engine: engine, androidProbe: false);

      await tts.speak('hablar');

      expect(engine.voice, {'name': 'es-es-x-local', 'locale': 'es-ES'});
    });

    test('speaks anyway when the platform exposes no voice list', () async {
      final engine = _FakeTtsEngine(available: {'es-ES'}, voicesRaise: true);
      final tts = TtsService(engine: engine, androidProbe: false);

      await tts.speak('hablar');

      expect(engine.spoken, ['hablar']);
      expect(engine.voice, isNull);
    });
  });
}

// --- fixtures ---------------------------------------------------------------

/// One row in every user table, including a unit with real FSRS state.
Future<void> _seed(AppDatabase db, {required String word}) async {
  await db.into(db.lemmas).insert(
    LemmasCompanion.insert(
      id: 'lemma-1',
      word: word,
      wordFolded: Value(word),
      language: 'es',
      partOfSpeech: 'verb',
      gender: const Value('m'),
      ipa: const Value('aˈβlaɾ'),
      frequencyRank: const Value(12),
      dataSource: DataSource.openData,
      createdAt: 100,
      updatedAt: 100,
    ),
  );
  await db.into(db.senses).insert(
    SensesCompanion.insert(
      id: 'sense-1',
      lemmaId: 'lemma-1',
      gloss: 'говорить',
      glossFolded: const Value('говорить'),
      orderIndex: const Value(0),
      dataSource: DataSource.openData,
      createdAt: 100,
      updatedAt: 100,
    ),
  );
  await db.into(db.exampleSentences).insert(
    ExampleSentencesCompanion.insert(
      id: 'example-1',
      senseId: 'sense-1',
      sentence: 'Yo hablo español.',
      translation: const Value('Я говорю по-испански.'),
      blankStart: const Value(3),
      blankEnd: const Value(8),
      attribution: const Value('ru.wiktionary.org'),
      dataSource: DataSource.openData,
      createdAt: 100,
      updatedAt: 100,
    ),
  );
  await db.into(db.phrases).insert(
    PhrasesCompanion.insert(
      id: 'phrase-1',
      phrase: 'por favor',
      language: 'es',
      translation: 'пожалуйста',
      headLemmaId: const Value('lemma-1'),
      dataSource: DataSource.openData,
      createdAt: 100,
      updatedAt: 100,
    ),
  );
  await db.into(db.conjugationForms).insert(
    ConjugationFormsCompanion.insert(
      id: 'form-1',
      lemmaId: 'lemma-1',
      form: 'hablo',
      tense: 'presente',
      mood: 'indicativo',
      person: 1,
      number: 'sg',
      createdAt: 100,
      updatedAt: 100,
    ),
  );

  await db.into(db.learningUnits).insert(
    LearningUnitsCompanion.insert(
      id: 'unit-1',
      kind: UnitKind.sense,
      senseId: const Value('sense-1'),
      status: UnitStatus.active,
      // Distinctive on purpose: every one of these is an input to the next
      // interval, so a round trip that rounds any of them is a wrong schedule.
      fsrsStability: const Value(12.5),
      fsrsDifficulty: const Value(6.25),
      fsrsState: const Value(FsrsState.review),
      fsrsStep: const Value(2),
      reps: const Value(7),
      lapses: const Value(3),
      leechFlaggedAtLapses: const Value(3),
      lastReviewedAt: const Value(1785000000000),
      dueAt: const Value(1786000000000),
      createdAt: 100,
      updatedAt: 200,
    ),
  );
  await db.into(db.learningUnits).insert(
    LearningUnitsCompanion.insert(
      id: 'unit-2',
      kind: UnitKind.conjugationForm,
      conjugationFormId: const Value('form-1'),
      status: UnitStatus.inbox,
      createdAt: 100,
      updatedAt: 100,
    ),
  );

  await db.into(db.sources).insert(
    SourcesCompanion.insert(
      id: 'source-1',
      learningUnitId: 'unit-1',
      kind: SourceKind.conversation,
      capturedAt: 150,
      placeName: const Value('Malasaña'),
      contextPhrase: const Value('¿hablas español?'),
      createdAt: 150,
      updatedAt: 150,
    ),
  );
  await db.into(db.reviewLogs).insert(
    ReviewLogsCompanion.insert(
      id: 'log-1',
      learningUnitId: 'unit-1',
      reviewedAt: 1785000000000,
      grade: ReviewGrade.good,
      prevStability: const Value(9.0),
      newStability: const Value(12.5),
      durationMs: const Value(4200),
      exerciseType: ExerciseType.mcRecognition,
      isCorrect: true,
      createdAt: 1785000000000,
      updatedAt: 1785000000000,
    ),
  );
  await db.into(db.appSettings).insert(
    AppSettingsCompanion.insert(
      id: 'app-settings',
      seedImportedRank: const Value(500),
      lastExportAt: const Value(1784000000000),
      createdAt: 100,
      updatedAt: 100,
    ),
  );
  await db.into(db.dismissedLemmas).insert(
    DismissedLemmasCompanion.insert(
      lemmaKey: 'es|pizza|noun',
      dismissedAt: 300,
    ),
  );
}

Future<List<Map<String, Object?>>> _dump(AppDatabase db, String table) async {
  final rows = await db.customSelect('SELECT * FROM $table ORDER BY 1').get();
  return rows.map((row) => row.data).toList();
}

Future<List<Object?>> _column(AppDatabase db, String sql) async {
  final rows = await db.customSelect(sql).get();
  return rows.map((row) => row.data.values.first).toList();
}

/// Unpacks `palabra.sqlite` out of [archive].
File _extractDatabase(File archive, Directory into) {
  final content = zip.ZipDecoder().decodeBytes(archive.readAsBytesSync());
  final entry = content.findFile('palabra.sqlite')!;
  return File(p.join(into.path, 'unpacked.sqlite'))
    ..writeAsBytesSync(entry.readBytes()!);
}

File _writeArchive(
  Directory into,
  String name, {
  Map<String, Object?>? manifest,
  File? database,
}) {
  final content = zip.Archive();
  if (manifest != null) {
    content.add(zip.ArchiveFile.string('manifest.json', jsonEncode(manifest)));
  }
  if (database != null) {
    content.add(
      zip.ArchiveFile.bytes('palabra.sqlite', database.readAsBytesSync()),
    );
  }
  content.add(zip.ArchiveFile.directory('media'));
  return File(p.join(into.path, name))
    ..writeAsBytesSync(zip.ZipEncoder().encodeBytes(content));
}

/// Copies [archive] with [changes] merged into its manifest.
File _rewriteManifest(File archive, Directory into, Map<String, Object?> changes) {
  final content = zip.ZipDecoder().decodeBytes(archive.readAsBytesSync());
  final manifest =
      jsonDecode(utf8.decode(content.findFile('manifest.json')!.readBytes()!))
          as Map<String, Object?>;

  final rebuilt = zip.Archive();
  for (final entry in content.files) {
    if (entry.name == 'manifest.json') continue;
    rebuilt.add(entry);
  }
  rebuilt.add(
    zip.ArchiveFile.string('manifest.json', jsonEncode({...manifest, ...changes})),
  );

  return File(p.join(into.path, 'rewritten.palabra'))
    ..writeAsBytesSync(zip.ZipEncoder().encodeBytes(rebuilt));
}

/// Copies [archive] without the entry named [drop].
File _stripEntry(File archive, Directory into, String drop) {
  final content = zip.ZipDecoder().decodeBytes(archive.readAsBytesSync());
  final rebuilt = zip.Archive();
  for (final entry in content.files) {
    if (entry.name != drop) rebuilt.add(entry);
  }
  return File(p.join(into.path, 'stripped.palabra'))
    ..writeAsBytesSync(zip.ZipEncoder().encodeBytes(rebuilt));
}

/// A schema v1 database with one word in it.
///
/// `migration_test.dart` owns the real proof that v1 -> v2 preserves every row;
/// what this file needs is only that an OLD archive is routed through drift's
/// migration instead of being installed as-is. The DDL is frozen history — it
/// is what is on the owner's phone — so a second copy of it cannot rot.
File _createV1Database(Directory into, String name) {
  final file = File(p.join(into.path, name));
  final raw = sql.sqlite3.open(file.path);
  for (final statement in _v1Ddl) {
    raw.execute(statement);
  }
  raw
    ..execute(
      'INSERT INTO lemmas (id, created_at, updated_at, text, language, '
      "part_of_speech, data_source) VALUES ('l1', 1, 1, 'antiguo', 'es', "
      "'adj', 'openData')",
    )
    ..execute(
      'INSERT INTO senses (id, created_at, updated_at, lemma_id, gloss, '
      "order_index, data_source) VALUES ('s1', 1, 1, 'l1', 'старый', 0, "
      "'openData')",
    )
    ..execute(
      'INSERT INTO learning_units (id, created_at, updated_at, kind, '
      "sense_id, status) VALUES ('u1', 1, 1, 'sense', 's1', 'inbox')",
    )
    ..execute(
      'INSERT INTO app_settings (id, created_at, updated_at, seed_imported) '
      "VALUES ('app-settings', 1, 1, 0)",
    )
    ..execute('PRAGMA user_version = 1')
    ..close();
  return file;
}

/// Schema v1, verbatim from `sqlite_master` of a database drift created before
/// v2 existed. The canonical copy is in `migration_test.dart`.
const _v1Ddl = <String>[
  'CREATE TABLE "lemmas" ("id" TEXT NOT NULL, "created_at" INTEGER NOT NULL, '
      '"updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, "text" TEXT '
      'NOT NULL, "language" TEXT NOT NULL, "part_of_speech" TEXT NOT NULL, '
      '"gender" TEXT NULL, "ipa" TEXT NULL, "frequency_rank" INTEGER NULL, '
      '"data_source" TEXT NOT NULL, PRIMARY KEY ("id"), '
      'UNIQUE (language, text, part_of_speech))',
  'CREATE TABLE "senses" ("id" TEXT NOT NULL, "created_at" INTEGER NOT NULL, '
      '"updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, "lemma_id" '
      'TEXT NOT NULL REFERENCES lemmas (id), "gloss" TEXT NOT NULL, '
      '"definition" TEXT NULL, "register" TEXT NULL, "order_index" INTEGER '
      'NOT NULL DEFAULT 0, "data_source" TEXT NOT NULL, PRIMARY KEY ("id"))',
  'CREATE TABLE "example_sentences" ("id" TEXT NOT NULL, "created_at" INTEGER '
      'NOT NULL, "updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, '
      '"sense_id" TEXT NOT NULL REFERENCES senses (id), "text" TEXT NOT NULL, '
      '"translation" TEXT NULL, "data_source" TEXT NOT NULL, '
      'PRIMARY KEY ("id"))',
  'CREATE TABLE "phrases" ("id" TEXT NOT NULL, "created_at" INTEGER NOT NULL, '
      '"updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, "text" TEXT '
      'NOT NULL, "language" TEXT NOT NULL, "translation" TEXT NOT NULL, '
      '"head_lemma_id" TEXT NULL REFERENCES lemmas (id), "note" TEXT NULL, '
      '"data_source" TEXT NOT NULL, PRIMARY KEY ("id"))',
  'CREATE TABLE "conjugation_forms" ("id" TEXT NOT NULL, "created_at" INTEGER '
      'NOT NULL, "updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, '
      '"lemma_id" TEXT NOT NULL REFERENCES lemmas (id), "form" TEXT NOT NULL, '
      '"tense" TEXT NOT NULL, "mood" TEXT NOT NULL, "person" INTEGER NOT NULL, '
      '"number" TEXT NOT NULL, "is_irregular" INTEGER NOT NULL DEFAULT 0 '
      'CHECK ("is_irregular" IN (0, 1)), PRIMARY KEY ("id"))',
  'CREATE TABLE "learning_units" ("id" TEXT NOT NULL, "created_at" INTEGER NOT '
      'NULL, "updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, "kind" '
      'TEXT NOT NULL, "sense_id" TEXT NULL REFERENCES senses (id), '
      '"phrase_id" TEXT NULL REFERENCES phrases (id), "conjugation_form_id" '
      'TEXT NULL REFERENCES conjugation_forms (id), "status" TEXT NOT NULL, '
      '"fsrs_stability" REAL NOT NULL DEFAULT 0.0, "fsrs_difficulty" REAL NOT '
      'NULL DEFAULT 0.0, "fsrs_state" TEXT NOT NULL DEFAULT \'fresh\', "reps" '
      'INTEGER NOT NULL DEFAULT 0, "lapses" INTEGER NOT NULL DEFAULT 0, '
      '"last_reviewed_at" INTEGER NULL, "due_at" INTEGER NULL, '
      'PRIMARY KEY ("id"), '
      'CHECK ((kind = \'sense\') = (sense_id IS NOT NULL)), '
      'CHECK ((kind = \'phrase\') = (phrase_id IS NOT NULL)), '
      'CHECK ((kind = \'conjugationForm\') = (conjugation_form_id IS NOT NULL)))',
  'CREATE TABLE "sources" ("id" TEXT NOT NULL, "created_at" INTEGER NOT NULL, '
      '"updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, '
      '"learning_unit_id" TEXT NOT NULL REFERENCES learning_units (id), '
      '"kind" TEXT NOT NULL, "captured_at" INTEGER NOT NULL, "latitude" REAL '
      'NULL, "longitude" REAL NULL, "place_name" TEXT NULL, "context_phrase" '
      'TEXT NULL, "audio_path" TEXT NULL, "audio_clip_start_ms" INTEGER NULL, '
      '"audio_clip_end_ms" INTEGER NULL, "photo_path" TEXT NULL, "mood_emoji" '
      'TEXT NULL, "note" TEXT NULL, PRIMARY KEY ("id"))',
  'CREATE TABLE "review_logs" ("id" TEXT NOT NULL, "created_at" INTEGER NOT '
      'NULL, "updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, '
      '"learning_unit_id" TEXT NOT NULL REFERENCES learning_units (id), '
      '"reviewed_at" INTEGER NOT NULL, "grade" TEXT NOT NULL, '
      '"prev_stability" REAL NULL, "new_stability" REAL NULL, '
      '"prev_difficulty" REAL NULL, "new_difficulty" REAL NULL, "elapsed_days" '
      'REAL NULL, "scheduled_days" REAL NULL, "duration_ms" INTEGER NULL, '
      '"exercise_type" TEXT NOT NULL, "is_correct" INTEGER NOT NULL '
      'CHECK ("is_correct" IN (0, 1)), PRIMARY KEY ("id"))',
  'CREATE TABLE "app_settings" ("id" TEXT NOT NULL, "created_at" INTEGER NOT '
      'NULL, "updated_at" INTEGER NOT NULL, "deleted_at" INTEGER NULL, '
      '"review_exercise_type" TEXT NULL, "seed_imported" INTEGER NOT NULL '
      'DEFAULT 0 CHECK ("seed_imported" IN (0, 1)), PRIMARY KEY ("id"))',
];

class _RecordingSharer extends ArchiveSharer {
  _RecordingSharer({this.result = true});

  final bool result;
  final shared = <String>[];

  @override
  Future<bool> share(File archive) async {
    shared.add(archive.path);
    return result;
  }
}

/// A speech engine that can be told to lie, throw or hang.
///
/// The three behaviours real Android TTS engines exhibit and the three no
/// integration test can produce on demand.
class _FakeTtsEngine implements TtsEngine {
  _FakeTtsEngine({
    this.installed = const <String>{},
    this.available = const <String>{},
    this.languageList,
    this.voiceList,
    this.installedRaises = false,
    this.voicesRaise = false,
    this.hangsOnLanguages = false,
  });

  final Set<String> installed;
  final Set<String> available;
  final List<Object?>? languageList;
  final List<Object?>? voiceList;
  final bool installedRaises;
  final bool voicesRaise;
  final bool hangsOnLanguages;

  final calls = <String>[];
  final spoken = <String>[];
  String? language;
  double? rate;
  Map<String, String>? voice;

  @override
  Future<Object?> isLanguageAvailable(String language) async {
    calls.add('isLanguageAvailable:$language');
    return available.contains(language);
  }

  @override
  Future<Object?> isLanguageInstalled(String language) async {
    calls.add('isLanguageInstalled:$language');
    if (installedRaises) {
      throw MissingPluginException('isLanguageInstalled is Android-only');
    }
    return installed.contains(language);
  }

  @override
  Future<Object?> languages() {
    calls.add('languages');
    if (hangsOnLanguages) return Completer<Object?>().future;
    return Future.value(languageList);
  }

  @override
  Future<Object?> voices() async {
    calls.add('voices');
    if (voicesRaise) {
      throw MissingPluginException('getVoices is not implemented here');
    }
    return voiceList;
  }

  @override
  Future<void> setLanguage(String language) async {
    calls.add('setLanguage:$language');
    this.language = language;
  }

  @override
  Future<void> setVoice(Map<String, String> voice) async {
    calls.add('setVoice:${voice['name']}');
    this.voice = voice;
  }

  @override
  Future<void> setSpeechRate(double rate) async {
    calls.add('setSpeechRate:$rate');
    this.rate = rate;
  }

  @override
  Future<void> speak(String text) async {
    calls.add('speak');
    spoken.add(text);
  }

  @override
  Future<void> stop() async => calls.add('stop');
}
