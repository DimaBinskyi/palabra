import 'dart:isolate';

import '../db/app_database.dart';
import '../dictionary/bundled_dictionary.dart';
import 'level_import_service.dart';

/// Runs [LevelImportService.importLevel] on a short-lived background isolate.
///
/// The work that has to move off the UI isolate is not the SQL — drift runs
/// statements off-thread — it is everything around it: `BundledDictionary`
/// reads SYNCHRONOUSLY, and a whole level builds tens of thousands of
/// companion objects. On the isolate that owes the user a frame, that is a
/// visibly frozen screen at the moment the user just made a choice.
///
/// [LevelImportService.importLevel] is the testable half; this is the
/// plumbing.
class LevelImportRunner {
  LevelImportRunner(this._db, {required this.dictionaryPath});

  final AppDatabase _db;

  /// Where the unpacked bundle lives — `BundledDictionary.path`.
  ///
  /// A path rather than a [BundledDictionary]: sqlite3 handles are not
  /// sendable, so the isolate reopens the file itself and a string is the
  /// only thing that can cross.
  final String dictionaryPath;

  /// Imports [level] and reports progress on the calling isolate.
  Future<LevelImportResult> importLevel(
    String level, {
    LevelImportProgress? onProgress,
  }) async {
    final progressPort = ReceivePort();
    final subscription = progressPort.listen((message) {
      final tick = message as List<Object?>;
      onProgress?.call(tick[0]! as int, tick[1]! as int);
    });

    try {
      return await _db.computeWithDatabase(
        connect: (connection) => AppDatabase(executor: connection),
        computation: _isolateBody(
          path: dictionaryPath,
          level: level,
          sendPort: progressPort.sendPort,
        ),
      );
    } finally {
      await subscription.cancel();
      progressPort.close();
    }
  }

  /// Builds the closure that crosses to the isolate, in a body that can see
  /// nothing else.
  ///
  /// This indirection must not be inlined back into [importLevel]: Dart
  /// closures capture a shared CONTEXT, not individual variables, and the
  /// other closure in that body is the progress listener holding the
  /// caller's UI callback. A separate body creates a context holding exactly
  /// the three sendable parameters below — otherwise `Isolate.spawn` refuses
  /// with «object is unsendable».
  static Future<LevelImportResult> Function(AppDatabase) _isolateBody({
    required String path,
    required String level,
    required SendPort sendPort,
  }) {
    return (db) async {
      final dictionary = BundledDictionary.fromFile(path);
      try {
        return await LevelImportService(db, dictionary).importLevel(
          level,
          // Ints over a port, never the caller's callback: a closure that
          // reaches back into UI state cannot cross an isolate boundary.
          onProgress: (done, total) => sendPort.send([done, total]),
        );
      } finally {
        dictionary.dispose();
      }
    };
  }
}
