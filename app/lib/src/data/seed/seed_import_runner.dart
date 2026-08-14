import 'dart:isolate';

import '../db/app_database.dart';
import '../dictionary/bundled_dictionary.dart';
import 'seed_importer.dart';

/// Runs [SeedImporter] on a short-lived background isolate.
///
/// The work that has to move off the UI isolate is not the SQL — `drift_flutter`
/// already runs statements on a background isolate — it is everything around it:
/// `BundledDictionary` reads SYNCHRONOUSLY, and a full import then builds some
/// 16,000 companion objects from those rows. On the isolate that owes the user a
/// frame, that is a visibly frozen onboarding screen at exactly the moment the
/// app is making its first promise.
///
/// This class exists as a separate half because `computeWithDatabase` cannot
/// serialise an in-memory database, so nothing that goes through it can be
/// tested against `AppDatabase.memory()`. [SeedImporter.import] is the testable
/// half; this one is the plumbing, and it is deliberately thin enough to read in
/// one sitting.
class SeedImportRunner {
  SeedImportRunner(this._db, {required this.dictionaryPath});

  final AppDatabase _db;

  /// Where the unpacked bundle lives — `BundledDictionary.path`.
  ///
  /// A path rather than a [BundledDictionary]: sqlite3 handles are not sendable,
  /// and neither `rootBundle` nor `getApplicationSupportDirectory` exists inside
  /// a spawned isolate, so the isolate has to reopen the file itself and a
  /// string is the only thing that can cross.
  final String dictionaryPath;

  /// Imports `(fromRankExclusive, toRankInclusive]` and reports progress.
  ///
  /// [onProgress] is invoked on the calling isolate, roughly twenty times, and
  /// once more with `done == total` after the transaction has committed.
  Future<SeedImportResult> run({
    required int fromRankExclusive,
    required int toRankInclusive,
    SeedImportProgress? onProgress,
  }) async {
    final progressPort = ReceivePort();
    // Locals, not fields. Reading `this.dictionaryPath` inside the closure below
    // would capture `this` — and `this` holds an AppDatabase, which is not
    // sendable, so the isolate spawn would fail at runtime with a message about
    // a closure that looks perfectly innocent.
    final path = dictionaryPath;
    final sendPort = progressPort.sendPort;

    final subscription = progressPort.listen((message) {
      final tick = message as List<Object?>;
      onProgress?.call(tick[0]! as int, tick[1]! as int);
    });

    try {
      return await _db.computeWithDatabase(
        // Not `AppDatabase.new`: our constructor takes its executor by name, and
        // `dictionaryPath` stays null here on purpose — it only feeds the v1→v2
        // example backfill, and migrations do not run on this second connection.
        connect: (connection) => AppDatabase(executor: connection),
        computation: (db) async {
          final dictionary = BundledDictionary.fromFile(path);
          try {
            return await SeedImporter(dictionary).import(
              db,
              fromRankExclusive: fromRankExclusive,
              toRankInclusive: toRankInclusive,
              // Ints over a port, never the caller's callback: a closure that
              // reaches back into UI state cannot cross an isolate boundary.
              onProgress: (done, total) => sendPort.send([done, total]),
            );
          } finally {
            // The isolate dies either way, but an open sqlite3 handle held by a
            // dying isolate is exactly the kind of thing that turns into a
            // locked file on Windows and a leaked fd everywhere else.
            dictionary.dispose();
          }
        },
      );
    } finally {
      await subscription.cancel();
      progressPort.close();
    }
  }
}
