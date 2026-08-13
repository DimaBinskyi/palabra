import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

/// The user database — local-first, offline, and the only thing Palabra writes.
///
/// There is deliberately no sync, no account and no server (decisions
/// 2026-06-26 / 2026-07-10). The schema is nonetheless built to allow sync to be
/// added later: see the conventions on [SyncReadyTable].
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
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'palabra'));

  /// Throwaway in-memory database for tests.
  AppDatabase.memory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      // Off by default in SQLite; without it the LearningUnit FKs are unenforced.
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
