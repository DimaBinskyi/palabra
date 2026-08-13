import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/diagnostics/error_log.dart';
import 'package:palabra/src/domain/time/clock.dart';

/// With no servers there is no crash reporting, so this file is the only route a
/// failure has out of the device. It has to work on the day something breaks —
/// which is precisely the day nobody is going to debug the logger.
void main() {
  late Directory root;
  late FixedClock clock;

  setUp(() {
    root = Directory.systemTemp.createTempSync('palabra_error_log');
    clock = FixedClock(DateTime.utc(2026, 8, 13, 15, 14, 22));
  });

  tearDown(() => root.deleteSync(recursive: true));

  ErrorLog logAt({int maxBytes = 200 * 1024, int maxStackFrames = 24}) =>
      ErrorLog(
        clock: clock,
        directory: () async => root,
        maxBytes: maxBytes,
        maxStackFrames: maxStackFrames,
      );

  File current() => File('${root.path}/${ErrorLog.fileName}');
  File previous() => File('${root.path}/${ErrorLog.previousFileName}');

  test('stamps each entry with the injected clock, not the wall clock', () async {
    final log = logAt();
    log.record(StateError('bundle missing'), null, context: 'boot');
    await log.flush();

    expect(
      current().readAsStringSync(),
      contains('--- 2026-08-13T15:14:22.000Z'),
    );
    expect(current().readAsStringSync(), contains('boot: Bad state: bundle missing'));
  });

  test('keeps the top frames and says how many it dropped', () async {
    final log = logAt(maxStackFrames: 3);
    log.record(
      'boom',
      StackTrace.fromString(List.generate(10, (i) => '#$i frame$i').join('\n')),
    );
    await log.flush();

    final written = current().readAsStringSync();
    expect(written, contains('#0 frame0'));
    expect(written, contains('#2 frame2'));
    // The tail of a Flutter stack is framework plumbing, identical in every
    // report; keeping it would spend the whole 200KB budget on it.
    expect(written, isNot(contains('#3 frame3')));
    expect(written, contains('... 7 more frames'));
  });

  test('entries queued back to back do not interleave', () async {
    final log = logAt();
    for (var i = 0; i < 20; i++) {
      log.record('error $i', null);
    }
    await log.flush();

    final lines = current()
        .readAsLinesSync()
        .where((line) => line.startsWith('error '))
        .toList();
    expect(lines, [for (var i = 0; i < 20; i++) 'error $i']);
  });

  test('rotates at the size cap and never keeps more than two files', () async {
    final log = logAt(maxBytes: 256);
    for (var i = 0; i < 40; i++) {
      log.record('error $i', null);
      clock.advance(const Duration(seconds: 1));
    }
    await log.flush();

    expect(
      root.listSync().map((e) => e.path.split('/').last).toSet(),
      {ErrorLog.fileName, ErrorLog.previousFileName},
    );
    expect(current().lengthSync(), lessThanOrEqualTo(256));
    expect(previous().lengthSync(), lessThanOrEqualTo(256));
    // The newest failure is the one worth having, so it must be in the live
    // file after the rotation, not in the one due to be deleted next.
    expect(current().readAsStringSync(), contains('error 39'));
  });

  test('read() returns the rotated file first, then the live one', () async {
    final log = logAt(maxBytes: 128);
    for (var i = 0; i < 12; i++) {
      log.record('error $i', null);
    }
    await log.flush();

    final all = await log.read();
    expect(all.indexOf('error 0'), lessThan(all.indexOf('error 11')));
    expect(all, contains(previous().readAsStringSync()));

    await log.clear();
    expect(root.listSync(), isEmpty);
    expect(await log.read(), isEmpty);
  });

  test('install() routes FlutterError through the log', () async {
    final previousHandler = FlutterError.onError;
    addTearDown(() {
      FlutterError.onError = previousHandler;
      PlatformDispatcher.instance.onError = null;
    });

    var chained = false;
    FlutterError.onError = (_) => chained = true;

    final log = logAt();
    log.install();
    expect(ErrorLog.installed, same(log));

    FlutterError.onError!(
      FlutterErrorDetails(
        exception: ArgumentError('bad gloss'),
        library: 'palabra',
        context: ErrorDescription('while building the review queue'),
      ),
    );
    await log.flush();

    expect(
      current().readAsStringSync(),
      contains('while building the review queue: Invalid argument(s): bad gloss'),
    );
    // Chained rather than replaced: without this the debug console goes quiet
    // and `flutter test` stops failing on widget errors.
    expect(chained, isTrue);
  });
}
