import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/time/clock.dart';

/// An on-device record of every uncaught error, and the only one there is.
///
/// Palabra has no servers, so it has no crash reporting: when something fails on
/// the owner's phone there is nothing to look at afterwards, and "it crashed
/// sometimes last week" is not a bug report. This file is what turns that
/// sentence into a stack trace.
///
/// It is never transmitted and never read automatically. Settings surfaces it
/// behind an explicit tap, and the user can copy it into a message themselves —
/// which keeps the promise that nothing leaves the device unless the user sends
/// it. Both platform backups exclude it (`backup_rules.xml` on Android,
/// `BackupExclusion` on iOS): crash breadcrumbs are worthless on a new phone.
class ErrorLog {
  ErrorLog({
    Clock? clock,
    Future<Directory> Function()? directory,
    this.maxBytes = 200 * 1024,
    this.maxStackFrames = 24,
  }) : _clock = clock ?? const SystemClock(),
       _directoryOf = directory ?? diagnosticsDirectory;

  /// The live log, once [install] has run. Settings reads it through this.
  static ErrorLog? get installed => _installed;
  static ErrorLog? _installed;

  static const directoryName = 'diagnostics';
  static const fileName = 'errors.log';

  /// The one rotation. Two files means the log costs at most 2×[maxBytes] and
  /// still survives a burst of noise that would otherwise push last week's real
  /// failure out of the only file.
  static const previousFileName = 'errors.1.log';

  final Clock _clock;
  final Future<Directory> Function() _directoryOf;

  /// Rotate once the file would grow past this.
  final int maxBytes;

  /// Frames kept per entry. The tail of a Flutter stack is framework plumbing,
  /// identical in every report, and one runaway trace could eat the budget.
  final int maxStackFrames;

  /// Serialises writes. Two errors a millisecond apart would otherwise
  /// interleave halfway through a stack trace and produce an unreadable file.
  Future<void> _writes = Future<void>.value();

  Future<Directory>? _directory;

  /// `Documents/diagnostics/`, created on first use.
  ///
  /// Documents rather than a cache directory because the OS may reclaim caches
  /// at any time, and the crash worth reading is the one from a week ago.
  static Future<Directory> diagnosticsDirectory() async {
    final documents = await getApplicationDocumentsDirectory();
    return Directory(
      p.join(documents.path, directoryName),
    ).create(recursive: true);
  }

  /// Routes both of Flutter's error channels here.
  ///
  /// Call once, from `main()`, before anything else can fail.
  void install() {
    _installed = this;

    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      record(
        details.exception,
        details.stack,
        context: details.context?.toDescription() ?? details.library,
      );
      // Chain rather than replace, so the debug console still gets its dump and
      // `flutter test` still fails on a widget error.
      previous?.call(details);
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      record(error, stack, context: 'uncaught async error');
      // "Handled" only in release. In debug the developer is watching a console
      // that would otherwise stay silent, and there is no console in release to
      // print to anyway.
      return kReleaseMode;
    };
  }

  /// Appends one entry. Returns immediately; the write is queued.
  void record(Object error, StackTrace? stack, {String? context}) {
    final bytes = utf8.encode(_format(error, stack, context));
    _writes = _writes
        .then((_) => _append(bytes))
        // A failed write must not become a second error: that would re-enter
        // the handler installed above and recurse.
        .catchError((Object _) {});
  }

  /// Everything on disk, oldest entry first.
  Future<String> read() async {
    final dir = await (_directory ??= _directoryOf());
    final buffer = StringBuffer();
    for (final name in const [previousFileName, fileName]) {
      final file = File(p.join(dir.path, name));
      if (file.existsSync()) buffer.write(await file.readAsString());
    }
    return buffer.toString();
  }

  /// The marker [_format] opens every entry with. Also how [splitEntries]
  /// finds the boundaries, which is why it is a constant rather than a literal
  /// in two places.
  static const entryMarker = '--- ';

  /// Splits a log into one string per recorded failure, oldest first.
  ///
  /// A stack trace is many lines and a single failure is what a reader acts on,
  /// so the viewer needs entries and not lines. Anything before the first
  /// marker — a file truncated by rotation halfway through an entry — is kept
  /// as its own entry rather than dropped: a partial trace is still evidence.
  static List<String> splitEntries(String text) {
    final entries = <String>[];
    final buffer = StringBuffer();

    for (final line in const LineSplitter().convert(text)) {
      if (line.startsWith(entryMarker) && buffer.isNotEmpty) {
        entries.add(buffer.toString().trimRight());
        buffer.clear();
      }
      buffer.writeln(line);
    }
    if (buffer.toString().trim().isNotEmpty) {
      entries.add(buffer.toString().trimRight());
    }
    return entries;
  }

  /// Drops both files. Offered next to the log in «Журнал ошибок».
  Future<void> clear() async {
    final dir = await (_directory ??= _directoryOf());
    for (final name in const [previousFileName, fileName]) {
      final file = File(p.join(dir.path, name));
      if (file.existsSync()) await file.delete();
    }
  }

  /// Completes when the writes queued *so far* have landed.
  ///
  /// For tests and for Settings, which would otherwise render a file that is
  /// one entry behind. Anything queued after the call is not covered.
  Future<void> flush() => _writes;

  Future<void> _append(List<int> bytes) async {
    final dir = await (_directory ??= _directoryOf());
    final file = File(p.join(dir.path, fileName));

    if (file.existsSync() && await file.length() + bytes.length > maxBytes) {
      final previous = File(p.join(dir.path, previousFileName));
      if (previous.existsSync()) await previous.delete();
      await file.rename(previous.path);
    }

    await file.writeAsBytes(bytes, mode: FileMode.append, flush: true);
  }

  String _format(Object error, StackTrace? stack, String? context) {
    final buffer = StringBuffer()
      // UTC, because the owner may well be reading a log written in another
      // timezone from the one the phone is in now.
      ..writeln('$entryMarker${_clock.nowUtc().toIso8601String()}')
      ..writeln(context == null ? '$error' : '$context: $error');

    if (stack != null) {
      final frames = stack
          .toString()
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toList();
      for (final frame in frames.take(maxStackFrames)) {
        buffer.writeln('    $frame');
      }
      if (frames.length > maxStackFrames) {
        buffer.writeln('    ... ${frames.length - maxStackFrames} more frames');
      }
    }

    return buffer.toString();
  }
}
