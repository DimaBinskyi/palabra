import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/seed/seed_import_runner.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// Covers the ISOLATE half of the seed import — the half a comment in
/// `seed_importer_test.dart` used to claim could not be tested at all.
///
/// It could, and not testing it cost the first real-device run: tapping «500
/// самых частых» on an iPhone produced «Что-то пошло не так» and this in the
/// on-device error log:
///
///     Illegal argument in isolate message: object is unsendable
///     - Class: _BroadcastStream
///     <- StreamBuilder<AppSetting> ... <- AppDatabase <- PalabraServices
///     <- _OnboardingScreenState._import.<anonymous closure>
///     <- SeedImportRunner.run.<anonymous closure>
///
/// The isolate closure referenced four sendable values and nothing else, but
/// Dart closures share a CONTEXT per function body: the progress listener in the
/// same body captured the caller's `onProgress`, so the isolate closure
/// transitively reached the whole widget tree.
///
/// What makes this file work where the other one could not is a file-backed
/// database. `computeWithDatabase` cannot serialise `NativeDatabase.memory()` —
/// that part of the old comment was true — but a temp file is fine, and a temp
/// file was always available.
void main() {
  late Directory tempDir;
  late File dbFile;
  late AppDatabase db;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('palabra_seed_isolate');
    dbFile = File('${tempDir.path}/palabra.sqlite');
    db = AppDatabase(executor: NativeDatabase(dbFile));
    // Drift opens lazily; this is what actually creates the schema, and the
    // isolate must find a migrated database rather than an empty file.
    await db.customSelect('SELECT 1').get();
  });

  tearDown(() async {
    await db.close();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  SeedImportRunner runner() =>
      SeedImportRunner(db, dictionaryPath: 'assets/dictionary/dictionary.sqlite');

  test('imports across an isolate and reports progress back', () async {
    final ticks = <List<int>>[];

    final result = await runner().run(
      fromRankExclusive: 0,
      toRankInclusive: 20,
      onProgress: (done, total) => ticks.add([done, total]),
    );

    expect(result.lemmasImported, greaterThan(0));
    expect(await db.select(db.lemmas).get(), hasLength(result.lemmasImported));

    // Progress crossed the port and was delivered on THIS isolate.
    expect(ticks, isNotEmpty);
    expect(ticks.last.first, ticks.last.last);

    final units = await db.select(db.learningUnits).get();
    expect(units, isNotEmpty);
    // Imported words wait for triage; nothing is scheduled by an import.
    expect(units.every((u) => u.status == UnitStatus.inbox), isTrue);
    expect(units.every((u) => u.dueAt == null), isTrue);
  });

  test('survives a progress callback that reaches into unsendable state', () async {
    // The regression, reproduced as closely as a unit test can: on the device
    // the callback was a State method, so it held the element tree and through
    // it drift's broadcast streams. Any object Dart refuses to send does the
    // job — a StreamController is unsendable for the same reason a
    // _BroadcastStream is.
    final unsendable = StreamController<int>.broadcast();
    addTearDown(unsendable.close);

    // A second unsendable capture through a different route: the live database
    // handle itself, which is what `PalabraServices` held on the phone.
    final live = db;

    var calls = 0;
    Future<void> onTick(int done, int total) async {
      calls++;
      unsendable.add(done);
      await live.customSelect('SELECT 1').get();
    }

    // Before the fix this threw before importing a single row.
    final result = await runner().run(
      fromRankExclusive: 0,
      toRankInclusive: 20,
      onProgress: (done, total) => unawaited(onTick(done, total)),
    );

    expect(result.lemmasImported, greaterThan(0));
    expect(calls, greaterThan(0));
  });

  test('the imported rows are really in the file, not just in memory', () async {
    await runner().run(fromRankExclusive: 0, toRankInclusive: 20);
    await db.close();

    // Reopened with a plain sqlite3 handle: proves the isolate's transaction
    // committed to the same file the UI isolate opened, which is the one thing
    // an in-memory test could never have shown.
    final raw = sql.sqlite3.open(dbFile.path, mode: sql.OpenMode.readOnly);
    addTearDown(raw.close);
    final count = raw.select('SELECT count(*) AS n FROM lemmas').first['n'];
    expect(count, greaterThan(0));
  });
}
