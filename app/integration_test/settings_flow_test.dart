import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/backup/archive_service.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart' show ExerciseType;
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/diagnostics/error_log.dart';
import 'package:palabra/src/domain/review/review_candidate.dart'
    show AnswerOutcome;
import 'package:palabra/src/features/settings/backup_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';

/// Everything behind the gear, driven on a real device by real taps.
///
/// The unit and widget suite mounts these screens one at a time at one text
/// size with an in-memory database, and every one of the failures below came
/// back green there. What is different here is only that the app is the real
/// app: one process, one sqlite file on disk that survives between tests, the
/// real `ArchiveService` writing real zips, and a text size a person can
/// actually set on their phone.
///
/// **The tests share device state and run in order.** T1 imports A1, T2
/// exports it, T4 restores that export, T6 checks the undo. Each `testWidgets`
/// body pumps a fresh `PalabraApp`, which is a genuine restart: the previous
/// service graph is disposed and the database is opened again from the file.
/// Run it against a clean install to reproduce a first run:
///
///     xcrun simctl uninstall <device> com.koolzone.palabra
///     flutter test integration_test/settings_flow_test.dart -d <device>
///
/// **Only two things are not the shipping code**, and both are the operating
/// system rather than the app: the share sheet (a real `UIActivityViewController`
/// never returns in a test, and the file it is handed is the thing worth
/// asserting on) and, in T4 alone, the document picker. Everything else —
/// `VACUUM INTO`, the zip, the manifest, the typed confirmation, the pre-restore
/// copy, the atomic replace — is what ships.
class _RecordingSharer extends ArchiveSharer {
  /// The archive the app last handed over. Written to a temp directory that the
  /// next export wipes, so a test that needs it later copies it aside.
  File? last;

  @override
  Future<bool> share(File archive) async {
    last = archive;
    return true;
  }
}

final _sharer = _RecordingSharer();

/// The live graph, so the next boot can dispose it first.
PalabraServices? _live;

/// `PalabraServices.boot()`, with the share sheet replaced.
///
/// Disposing the previous graph is what makes each `boot` a real restart rather
/// than a second connection to the same file: without it, the old drift isolate
/// keeps a WAL open on a database a restore is about to replace underneath it.
Future<PalabraServices> _bootstrap() async {
  try {
    await _live?.dispose();
  } catch (_) {
    // A restore has already closed it. That is the state under test.
  }
  _live = null;

  final dictionary = await BundledDictionary.open();
  final db = AppDatabase(dictionaryPath: dictionary.path);
  final services = await PalabraServices.wire(
    db: db,
    dictionary: dictionary,
    databasePath: await ArchiveService.liveDatabasePath(),
    sharer: _sharer,
  );
  _live = services;
  return services;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // `main()` does not run under `flutter test`, so the log that Settings shows
  // has to be installed here or `ErrorLog.installed` is null and T7 would be
  // testing an empty screen.
  ErrorLog().install();

  /// Pumps in bounded steps rather than settling: `pumpAndSettle` never returns
  /// while a caret is blinking, and the capture field is the home screen.
  Future<void> settle(WidgetTester tester, {int frames = 40}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// A cold launch. A fresh key on every call, so this is a real remount even
  /// when it is the second one inside a single test: without it Flutter matches
  /// the new `PalabraApp` to the old element, keeps its `State`, and the boot
  /// future — with the pushed route still on top of it — is never re-run.
  Future<void> boot(WidgetTester tester) async {
    await tester.pumpWidget(
      PalabraApp(key: UniqueKey(), bootstrap: _bootstrap),
    );
    await settle(tester, frames: 80);
  }

  /// Every `Text` and `SelectableText` currently in the tree.
  List<String> visibleText() {
    final texts = <String>[];
    for (final element in find.byType(Text).evaluate()) {
      final widget = element.widget as Text;
      final data = widget.data ?? widget.textSpan?.toPlainText();
      if (data != null && data.trim().isNotEmpty) texts.add(data.trim());
    }
    for (final element in find.byType(SelectableText).evaluate()) {
      final widget = element.widget as SelectableText;
      final data = widget.data ?? widget.textSpan?.toPlainText();
      if (data != null && data.trim().isNotEmpty) texts.add(data.trim());
    }
    return texts;
  }

  String? textMatching(String needle) {
    for (final text in visibleText()) {
      if (text.contains(needle)) return text;
    }
    return null;
  }

  /// Drags the first scrollable until [finder] materialises.
  ///
  /// The settings list builds lazily, so a row below the fold is not in the
  /// tree at all — `find` returning nothing there means "not scrolled to yet",
  /// not "absent", and a test that skipped on it would prove nothing.
  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    final scrollable = find.byType(Scrollable);
    if (scrollable.evaluate().isEmpty) return;
    for (var i = 0; i < 30 && finder.evaluate().isEmpty; i++) {
      await tester.drag(scrollable.first, const Offset(0, -220));
      await settle(tester, frames: 6);
    }
  }

  /// Back to the top, so a search that only scrolls down can start over.
  Future<void> scrollToTop(WidgetTester tester) async {
    final scrollable = find.byType(Scrollable);
    if (scrollable.evaluate().isEmpty) return;
    for (var i = 0; i < 30; i++) {
      await tester.drag(scrollable.first, const Offset(0, 400));
      await settle(tester, frames: 3);
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder, String what) async {
    await scrollTo(tester, finder);
    expect(finder, findsWidgets, reason: 'cannot find $what');
    await tester.ensureVisible(finder.first);
    await settle(tester, frames: 5);
    await tester.tap(finder.first, warnIfMissed: false);
    await settle(tester);
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tap(tester, find.text('Словарь'), 'the Словарь tab');
    await tap(
      tester,
      find.byIcon(Icons.settings_outlined),
      'the settings gear',
    );
    expect(find.text('Настройки'), findsWidgets);
  }

  /// Drains every exception the last frames produced.
  List<String> drainErrors(WidgetTester tester) {
    final errors = <String>[];
    for (var i = 0; i < 64; i++) {
      final error = tester.takeException();
      if (error == null) break;
      errors.add('$error');
    }
    return errors;
  }

  /// The failures that mean a screen did not lay out AT ALL.
  ///
  /// Deliberately not "any exception": at 3x the shell underneath these routes
  /// draws overflow stripes from files this test does not own, and a blanket
  /// assertion would fail for somebody else's pixel. `RenderBox was not laid
  /// out` is a different animal — the render object has no size, so it is not
  /// clipped, it is missing, and every ancestor up to the `Scaffold` throws
  /// again on paint and once more while building semantics.
  List<String> unlaidOut(List<String> errors) => [
    for (final error in errors)
      if (error.contains('was not laid out') ||
          error.contains('hasSize') ||
          error.contains('_needsLayout'))
        error.split('\n').first,
  ];

  /// Leaves the app in the shell, importing A1 if this is a first run.
  ///
  /// T1–T7 run in order and hand each other their state; T8–T10 would otherwise
  /// be unrunnable on their own, which is exactly when a test is needed most —
  /// checking that a fix went red before it went green. So they CREATE what
  /// they need instead of skipping: an empty install gets the same A1 import a
  /// first-time user takes, and a device that already has one carries straight
  /// on.
  Future<void> enterShell(WidgetTester tester, {required bool words}) async {
    final gate = find.byKey(const ValueKey('onboarding-level-A1'));
    if (gate.evaluate().isNotEmpty) {
      if (words) {
        await tap(tester, gate, 'the A1 checkbox');
        await tap(
          tester,
          find.text('Включить выбранные уровни'),
          'the levels start button',
        );
        await settle(tester, frames: 250);
      } else {
        await tap(tester, find.text('Начну со своих слов'), '«Начну со своих»');
        await settle(tester, frames: 40);
      }
    }
    expect(
      find.byType(NavigationBar),
      findsOneWidget,
      reason: 'the app never reached the shell',
    );
  }

  /// iPhone SE at the largest accessibility text size iOS offers.
  void useLargeText(WidgetTester tester) {
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    tester.view.physicalSize = const Size(750, 1334);
    tester.view.devicePixelRatio = 2;
    addTearDown(() {
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  // ---------------------------------------------------------------------------

  testWidgets('T1 Настройки открываются и читаются при крупном тексте', (
    tester,
  ) async {
    await boot(tester);

    final gate = find.byKey(const ValueKey('onboarding-level-A1'));
    expect(
      gate,
      findsOneWidget,
      reason: 'T1 must run against a clean install — uninstall the app first',
    );
    await tap(tester, gate, 'the A1 checkbox');
    await tap(
      tester,
      find.text('Включить выбранные уровни'),
      'the levels start button',
    );
    await settle(tester, frames: 250);
    expect(find.byType(NavigationBar), findsOneWidget);

    // A removed word, so «Убранные слова» below has a real row with a real
    // «Вернуть» button in it rather than an empty state that proves nothing.
    await tap(tester, find.text('Инбокс'), 'the Инбокс tab');
    final firstRow = find.byType(Dismissible).first;
    expect(firstRow, findsOneWidget, reason: 'the inbox is empty');
    await tester.drag(firstRow, const Offset(-600, 0));
    await settle(tester, frames: 40);
    drainErrors(tester);

    // The speech row is the one that used to take the whole screen down with
    // it, so it has to be on screen for this test to mean anything — and it is
    // built only once a Spanish voice has actually answered. On a cold install
    // the very first probe can exceed its three-second timeout, and the answer
    // is cached for the life of the service graph, so Settings is opened once
    // to warm the platform engine and the app is then relaunched.
    await openSettings(tester);
    await settle(tester, frames: 60);

    await boot(tester);
    useLargeText(tester);
    await settle(tester, frames: 20);
    drainErrors(tester);

    await openSettings(tester);
    await settle(tester, frames: 60);

    // Walking the list top to bottom lays every row out at 3x, and every group
    // has to be READABLE there rather than merely non-throwing. The rows are
    // named in document order, so one downward pass reaches all of them.
    for (final row in [
      'Озвучивание',
      'Уровни словаря (A1–C2)',
      'Убранные слова',
      'Источники и лицензии',
      'Журнал ошибок',
    ]) {
      await scrollTo(tester, find.textContaining(row));
      expect(
        find.textContaining(row),
        findsWidgets,
        reason: row == 'Озвучивание'
            ? 'no Spanish voice answered, so the row this test is about was '
                  'never built — run it on a device that has one'
            : '«$row» is unreachable at 3x text',
      );
    }

    final settingsErrors = unlaidOut(drainErrors(tester));
    expect(
      settingsErrors,
      isEmpty,
      reason: 'Настройки did not lay out at 3x text: $settingsErrors',
    );

    await tap(tester, find.text('Убранные слова'), '«Убранные слова»');
    expect(
      find.text('Вернуть'),
      findsWidgets,
      reason: 'the removed word did not render at 3x text',
    );
    final removedErrors = unlaidOut(drainErrors(tester));
    expect(
      removedErrors,
      isEmpty,
      reason: '«Убранные слова» did not lay out at 3x: $removedErrors',
    );
  });

  testWidgets('T2 экспорт пишет настоящий файл и отмечает дату', (
    tester,
  ) async {
    await boot(tester);
    await openSettings(tester);
    expect(
      textMatching('копии ещё не было'),
      isNotNull,
      reason: 'nothing has been exported yet, and the screen should say so',
    );

    _sharer.last = null;
    await tap(tester, find.text('Экспорт данных'), 'the export button');
    for (var i = 0; i < 600 && _sharer.last == null; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final archive = _sharer.last;
    expect(archive, isNotNull, reason: 'export produced no file at all');
    expect(archive!.existsSync(), isTrue);
    expect(
      archive.lengthSync(),
      greaterThan(50000),
      reason: 'an A1-sized archive cannot be this small',
    );
    // The signature every zip starts with. The `.palabra` extension is ours;
    // the format has to be one any tool on any desktop can open.
    final head = archive.openSync().readSync(2);
    expect([head[0], head[1]], [0x50, 0x4B]);

    await settle(tester, frames: 30);
    expect(
      textMatching('последняя копия'),
      isNotNull,
      reason: 'the export happened but the date under the button did not move',
    );

    // Kept out of the staging directory, which the next export wipes.
    _levelArchive = await archive.copy(
      '${archive.parent.parent.path}/t2-archive.palabra',
    );
    // The word count this archive carries, so a later restore can be checked
    // against what was actually exported rather than a number written down
    // by hand.
    _levelArchiveWords = await AppScope.of(
      tester.element(find.text('Настройки').first),
    ).vocabulary.wordCount();
  });

  testWidgets('T3 экспорт не морозит экран', (tester) async {
    await boot(tester);
    await openSettings(tester);

    // A2 on top of A1, so the archive is the biggest one this run has made.
    await tap(tester, find.text('Уровни словаря (A1–C2)'), 'the Levels row');
    final services = AppScope.of(tester.element(find.byType(Navigator).first));
    await tap(
      tester,
      find.byKey(const ValueKey('level-A2')),
      'the A2 checkbox',
    );

    // The subtitle already says «в инбоксе 0» on the frame the checkbox is
    // drawn, before any import has run — waiting for that TEXT to exist
    // proves nothing about whether the import finished. Poll the Инбокс
    // itself instead.
    final a1 = services.dictionary.levelCounts['A1'] ?? 0;
    final a2 = services.dictionary.levelCounts['A2'] ?? 0;
    final expected = ((a1 + a2) * 0.9).floor();
    var total = 0;
    for (var i = 0; i < 900; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      total = (await services.triage.inboxIds()).length;
      if (total >= expected) break;
    }
    expect(
      total,
      greaterThanOrEqualTo(expected),
      reason:
          'enabling A2 never finished — the Инбокс holds $total of A1 '
          '($a1) + A2 ($a2)',
    );
    await tap(tester, find.byType(BackButton), 'back out of «Уровни»');

    // «Экспорт данных» is the first thing on the screen; the import button is
    // most of the way down it.
    await scrollToTop(tester);
    final button = find.text('Экспорт данных');
    await scrollTo(tester, button);
    await tester.ensureVisible(button.first);
    await settle(tester, frames: 5);

    // Tapped WITHOUT the usual settle afterwards: the measurement has to start
    // on the frame after the tap, and four seconds of pumping first is exactly
    // long enough to hide the freeze this test exists to catch.
    _sharer.last = null;
    await tester.tap(button.first, warnIfMissed: false);

    // The whole point: how long the UI isolate is unavailable in one go.
    // `pump` cannot return while Dart is inside a synchronous deflate, so the
    // longest single frame IS the length of the freeze the user sees.
    var longestFrame = Duration.zero;
    for (var i = 0; i < 900 && _sharer.last == null; i++) {
      final started = DateTime.now();
      await tester.pump(const Duration(milliseconds: 16));
      final took = DateTime.now().difference(started);
      if (took > longestFrame) longestFrame = took;
    }

    expect(_sharer.last, isNotNull, reason: 'the big export never finished');
    expect(
      _sharer.last!.lengthSync(),
      greaterThan(500000),
      reason: 'the A1+A2 archive should be far bigger than the A1-only one',
    );
    expect(
      longestFrame,
      lessThan(const Duration(milliseconds: 1200)),
      reason:
          'the app stopped painting for $longestFrame during an export — '
          'the zip is being deflated on the UI isolate',
    );
  });

  testWidgets('T4 восстановление требует напечатать «заменить»', (
    tester,
  ) async {
    // The export from T2: A1 alone, against A1+A2 that T3 left behind.
    // Restoring it is therefore visible in the word count.
    final archive = _levelArchive;
    expect(archive.existsSync(), isTrue, reason: 'T2 left no archive');

    await boot(tester);
    await openSettings(tester);
    final services = AppScope.of(tester.element(find.text('Настройки').first));
    final beforeRestore = await services.vocabulary.wordCount();
    final a1 = services.dictionary.levelCounts['A1'] ?? 0;
    expect(
      beforeRestore,
      greaterThan(a1),
      reason:
          'T3 should have left A2 imported on top of A1 '
          '($beforeRestore words, A1 alone is $a1)',
    );
    // T6 checks that a later "undo" brings back exactly this number.
    _beforeT4RestoreWords = beforeRestore;

    // The one place the operating system is faked: `openFile()` opens the
    // system document browser, which no test can drive. The screen, the
    // manifest read, the dialog and the replace are all the shipping code.
    final navigator = Navigator.of(
      tester.element(find.text('Настройки').first),
      rootNavigator: true,
    );
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (context) => BackupScreen(pickArchive: () async => archive),
        ),
      ),
    );
    await settle(tester, frames: 30);

    await tap(tester, find.text('Восстановить из файла'), 'the import button');
    await settle(tester, frames: 60);

    final confirm = find.widgetWithText(FilledButton, 'Заменить');
    expect(confirm, findsOneWidget, reason: 'no confirmation was asked for');
    expect(
      tester.widget<FilledButton>(confirm).onPressed,
      isNull,
      reason: '«Заменить» is live before the word has been typed',
    );
    await tester.tap(confirm, warnIfMissed: false);
    await settle(tester, frames: 20);
    expect(
      find.byType(AlertDialog),
      findsOneWidget,
      reason: 'tapping the disabled confirm closed the dialog anyway',
    );

    await tester.enterText(find.byType(TextField).first, 'заменить');
    await settle(tester, frames: 20);
    expect(
      tester.widget<FilledButton>(confirm).onPressed,
      isNotNull,
      reason: 'the word was typed and «Заменить» stayed disabled',
    );
    await tester.tap(confirm, warnIfMissed: false);
    await settle(tester, frames: 250);

    expect(
      find.text('Данные восстановлены'),
      findsOneWidget,
      reason: 'the restore did not report success',
    );
  });

  testWidgets('T5 копия перед заменой действительно есть и возвращает данные', (
    tester,
  ) async {
    await boot(tester);
    await openSettings(tester);
    final services = AppScope.of(tester.element(find.text('Настройки').first));
    expect(
      await services.vocabulary.wordCount(),
      _levelArchiveWords,
      reason: 'the restart did not come up on the archive T4 restored',
    );

    // No injected picker anywhere below: this is the whole shipping path.
    await tap(tester, find.text('Восстановить из файла'), '«Восстановить»');
    await scrollTo(tester, find.text('ЕСЛИ ВОССТАНОВИЛИ НЕ ТО'));
    expect(
      find.text('ЕСЛИ ВОССТАНОВИЛИ НЕ ТО'),
      findsOneWidget,
      reason: 'the automatic pre-restore copy is nowhere on this screen',
    );
    expect(
      find.text('Вернуться к ней'),
      findsWidgets,
      reason:
          'T4 replaced the whole database and the copy it promised to take '
          'first cannot be reached from inside the app',
    );

    await tap(tester, find.text('Вернуться к ней'), 'the safety copy');
    await settle(tester, frames: 60);
    expect(
      find.widgetWithText(FilledButton, 'Заменить'),
      findsOneWidget,
      reason: 'restoring a safety copy skipped the typed confirmation',
    );
    await tester.enterText(find.byType(TextField).first, 'заменить');
    await settle(tester, frames: 20);
    await tester.tap(
      find.widgetWithText(FilledButton, 'Заменить'),
      warnIfMissed: false,
    );
    await settle(tester, frames: 250);
    expect(find.text('Данные восстановлены'), findsOneWidget);
  });

  testWidgets('T6 копия вернула ровно то, что было до замены', (tester) async {
    await boot(tester);
    await openSettings(tester);
    final services = AppScope.of(tester.element(find.text('Настройки').first));
    expect(
      await services.vocabulary.wordCount(),
      _beforeT4RestoreWords,
      reason:
          'the pre-restore copy did not bring back the state T4 replaced — '
          'the undo the backup screen offers does not undo',
    );
  });

  testWidgets('T7 журнал ошибок можно прочитать и очистить', (tester) async {
    ErrorLog.installed!.record(
      StateError('чтение вслух не удалось'),
      StackTrace.current,
      context: 'settings integration probe',
    );
    await ErrorLog.installed!.flush();

    await boot(tester);
    await openSettings(tester);
    await tap(tester, find.text('Журнал ошибок'), '«Журнал ошибок»');
    await settle(tester, frames: 30);

    expect(
      textMatching('чтение вслух не удалось'),
      isNotNull,
      reason: 'the log holds an entry and the screen does not show it',
    );

    await tap(tester, find.text('Очистить журнал'), '«Очистить журнал»');
    await settle(tester, frames: 30);
    expect(
      find.text('Пока ничего не сломалось.'),
      findsOneWidget,
      reason: 'the log was cleared and the screen still shows the old entry',
    );
    expect(
      (await ErrorLog.installed!.read()).trim(),
      isEmpty,
      reason: 'the file on disk still holds the entry',
    );
  });

  testWidgets('T8 диалоги Настроек читаются целиком при крупном тексте', (
    tester,
  ) async {
    await boot(tester);
    // Before the text size changes: an onboarding screen at 3x is a different
    // test, and this one is about dialogs.
    await enterShell(tester, words: true);

    // The rebalance offer below only appears when something is queued, so the
    // queue is CREATED rather than hoped for. A dozen units is a queue.
    final services = AppScope.of(tester.element(find.byType(Navigator).first));
    if (await services.introductionScheduler.queuedCount() == 0) {
      final promotable = [
        for (final row
            in await services.db
                .customSelect(
                  "SELECT id FROM learning_units WHERE deleted_at IS NULL "
                  "AND status = 'inbox' LIMIT 12",
                )
                .get())
          row.read<String>('id'),
      ];
      expect(promotable, isNotEmpty, reason: 'nothing to promote');
      await services.promotion.promote(promotable);
      await settle(tester, frames: 20);
    }

    useLargeText(tester);
    await settle(tester, frames: 20);
    drainErrors(tester);

    await openSettings(tester);
    await tap(tester, find.text('Как это работает'), '«Как это работает»');
    await settle(tester, frames: 20);
    expect(
      find.byType(AlertDialog),
      findsOneWidget,
      reason: 'no dialog opened',
    );

    // Logical pixels of the screen this dialog has to fit inside.
    final screen =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;

    // «Закрыть» first: an unclosable dialog is worse than an unreadable one.
    // Without a scrollable content the four paragraphs push the actions bar
    // clean off the bottom of the phone and the only way out is the barrier —
    // which a user has no reason to believe is there.
    final close = find.text('Закрыть');
    expect(close, findsOneWidget);
    expect(
      tester.getRect(close).bottom,
      lessThanOrEqualTo(screen),
      reason:
          '«Закрыть» is painted ${tester.getRect(close).bottom - screen}pt '
          'below the bottom of the screen at 3x text',
    );

    // Then the last of the four sentences — the one that states the offline
    // promise. It is taller than the dialog by itself at this text size, so
    // what is asserted is that its END can be reached by scrolling.
    final lastLine = find.textContaining('Офлайн —');
    expect(lastLine, findsOneWidget);
    for (var i = 0; i < 12; i++) {
      await tester.drag(find.byType(AlertDialog), const Offset(0, -260));
      await settle(tester, frames: 4);
    }
    expect(
      tester.getRect(lastLine).bottom,
      lessThanOrEqualTo(screen),
      reason:
          'the last line of «Как это работает» ends '
          '${tester.getRect(lastLine).bottom - screen}pt past the bottom of '
          'the screen and no amount of scrolling brings it back',
    );

    await tester.tap(close, warnIfMissed: false);
    await settle(tester, frames: 20);
    expect(
      find.byType(AlertDialog),
      findsNothing,
      reason: '«Закрыть» did not close the dialog',
    );
    drainErrors(tester);

    // The other dialog on this screen, and the one with consequences: changing
    // the pace offers to re-lay the queue, and at 3x its two answers are wide
    // enough to stack. Both have to be answerable.
    await scrollToTop(tester);
    await tap(tester, find.text('15'), 'the 15 new-per-day chip');
    await settle(tester, frames: 30);
    expect(
      find.byType(AlertDialog),
      findsOneWidget,
      reason: 'changing the pace offered no rebalance for a queue that exists',
    );
    for (final answer in const ['Отмена', 'Пересчитать']) {
      expect(
        tester.getRect(find.text(answer)).bottom,
        lessThanOrEqualTo(screen),
        reason:
            '«$answer» sits '
            '${tester.getRect(find.text(answer)).bottom - screen}pt below the '
            'bottom of the screen at 3x text, so the rebalance offer cannot be '
            'answered at all',
      );
    }
    await tester.tap(find.text('Отмена'), warnIfMissed: false);
    await settle(tester, frames: 20);
    expect(find.byType(AlertDialog), findsNothing);
    drainErrors(tester);
  });

  testWidgets('T9 экспорт и восстановление возвращают настройки и историю', (
    tester,
  ) async {
    await boot(tester);
    await enterShell(tester, words: true);
    final services = AppScope.of(tester.element(find.byType(Navigator).first));

    // The precondition this test needs and the suite does not have: units in
    // the rotation, and one graded answer in the history. Promotion and
    // `recordAnswer` are the app's own write paths — what is under test here is
    // the archive, and driving a whole review session through the pixels would
    // make this test fail for somebody else's screen.
    final promotable = [
      for (final row
          in await services.db
              .customSelect(
                "SELECT id FROM learning_units WHERE deleted_at IS NULL "
                "AND status = 'inbox' LIMIT 120",
              )
              .get())
        row.read<String>('id'),
    ];
    expect(
      promotable.length,
      greaterThan(60),
      reason: 'the level import should have left a full inbox to promote from',
    );
    await services.promotion.promote(promotable);
    await services.review.recordAnswer(
      unitId: promotable.first,
      outcome: AnswerOutcome.choice(
        exerciseType: ExerciseType.mcRecognition,
        isCorrect: true,
        durationMs: 4000,
      ),
    );
    final answered = await _reviewLogCount(services.db);
    expect(answered, 1, reason: 'the answer was not written at all');

    // Two settings the user can see, set by tapping the chips they are set by.
    await openSettings(tester);
    await tap(tester, find.text('15'), 'the 15 new-per-day chip');
    await settle(tester, frames: 30);
    if (find.text('Отмена').evaluate().isNotEmpty) {
      await tap(tester, find.text('Отмена'), 'decline the rebalance');
    }
    await scrollTo(tester, find.text('Слов за подход'));
    await tap(tester, find.text('60'), 'the 60 per-session chip');
    await settle(tester, frames: 30);

    await scrollToTop(tester);
    _sharer.last = null;
    await tap(tester, find.text('Экспорт данных'), 'the export button');
    for (var i = 0; i < 900 && _sharer.last == null; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(_sharer.last, isNotNull, reason: 'the export produced no file');
    final archive = await _sharer.last!.copy(
      '${_sharer.last!.parent.parent.path}/t9-archive.palabra',
    );

    // Everything the archive is supposed to carry is now changed underneath it:
    // both settings by hand, and the history by deletion. A restore that
    // brought back only the words would leave every one of these as they are.
    await tap(tester, find.text('5'), 'the 5 new-per-day chip');
    await settle(tester, frames: 30);
    if (find.text('Отмена').evaluate().isNotEmpty) {
      await tap(tester, find.text('Отмена'), 'decline the rebalance');
    }
    // 100 rather than 20: «20» is also a «Новых слов в день» chip, and the
    // finder would take whichever of the two the lazy list happened to build
    // first. Every value tapped in this test appears in exactly one row.
    await scrollTo(tester, find.text('Слов за подход'));
    await tap(tester, find.text('100'), 'the 100 per-session chip');
    await settle(tester, frames: 30);
    await services.db.customStatement('DELETE FROM review_logs');
    expect(await _reviewLogCount(services.db), 0);

    final navigator = Navigator.of(
      tester.element(find.text('Настройки').first),
      rootNavigator: true,
    );
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (context) => BackupScreen(pickArchive: () async => archive),
        ),
      ),
    );
    await settle(tester, frames: 30);
    await tap(tester, find.text('Восстановить из файла'), 'the import button');
    await settle(tester, frames: 60);
    await tester.enterText(find.byType(TextField).first, 'заменить');
    await settle(tester, frames: 20);
    await tester.tap(
      find.widgetWithText(FilledButton, 'Заменить'),
      warnIfMissed: false,
    );
    await settle(tester, frames: 250);
    expect(find.text('Данные восстановлены'), findsOneWidget);

    await boot(tester);
    final restored = AppScope.of(tester.element(find.byType(Navigator).first));
    final row = await restored.settings.read();
    expect(
      row.dailyNewUnitLimit,
      15,
      reason: 'the restore brought back the words but not «Новых слов в день»',
    );
    expect(
      row.dailyReviewLimit,
      60,
      reason: 'the restore brought back the words but not «Слов за подход»',
    );
    expect(
      await _reviewLogCount(restored.db),
      1,
      reason:
          'the archive was written after an answer and restoring it did not '
          'bring that answer back — the review history does not survive a '
          'round trip through export',
    );
  });

  testWidgets('T10 «Сегодня» сразу считает по новому дневному лимиту', (
    tester,
  ) async {
    await boot(tester);
    await enterShell(tester, words: true);
    final services = AppScope.of(tester.element(find.byType(Navigator).first));
    final l10n = AppLocalizations.of(
      tester.element(find.byType(Navigator).first),
    );

    // Created, never skipped: without units in the rotation this test would
    // pass on an empty screen and prove nothing. Promotion is the app's own
    // write path and it lays the queue positions out at the CURRENT limit, so
    // ten of these land on today.
    if ((await services.review.overview()).sessionSize <= 5) {
      final promotable = [
        for (final row
            in await services.db
                .customSelect(
                  "SELECT id FROM learning_units WHERE deleted_at IS NULL "
                  "AND status = 'inbox' LIMIT 120",
                )
                .get())
          row.read<String>('id'),
      ];
      expect(promotable, isNotEmpty, reason: 'nothing to promote');
      await services.promotion.promote(promotable);
      await settle(tester, frames: 20);
    }

    await tap(tester, find.text('Сегодня'), 'the Сегодня tab');
    await settle(tester, frames: 30);
    final before = await services.review.overview();
    expect(
      before.sessionSize,
      greaterThan(5),
      reason:
          'promoted units at ten a day should already serve more than five '
          'cards today',
    );
    expect(
      find.text(l10n.reviewDueLine(before.sessionSize)),
      findsOneWidget,
      reason: '«Сегодня» is not showing the session it would serve',
    );

    // Halve the pace and DECLINE the re-lay: the limit is written either way,
    // and nothing else in the database moves — which is the whole point. The
    // only thing that has changed is a settings row.
    await openSettings(tester);
    await tap(tester, find.text('5'), 'the 5 new-per-day chip');
    await settle(tester, frames: 30);
    if (find.text('Отмена').evaluate().isNotEmpty) {
      await tap(tester, find.text('Отмена'), 'decline the rebalance');
    }
    await tap(tester, find.byType(BackButton), 'back out of Настройки');
    await settle(tester, frames: 20);
    await tap(tester, find.text('Сегодня'), 'the Сегодня tab');
    await settle(tester, frames: 40);

    final after = await services.review.overview();
    expect(
      after.sessionSize,
      lessThan(before.sessionSize),
      reason: 'the new limit did not shrink the session the app would serve',
    );
    expect(
      find.text(l10n.reviewDueLine(after.sessionSize)),
      findsOneWidget,
      reason:
          '«Сегодня» still promises ${before.sessionSize} cards after the '
          'daily limit was changed to serve ${after.sessionSize} — the screen '
          'is showing a number the app will not honour',
    );
  });

  testWidgets('T11 лицензия читается на устройстве и без сети', (tester) async {
    await boot(tester);
    await enterShell(tester, words: false);
    await openSettings(tester);
    await tap(tester, find.text('Источники и лицензии'), 'attribution');
    await settle(tester, frames: 40);

    // CC BY-SA 4.0 §3(a), element by element, on the device that ships them.
    // The widget suite asserts this against a test asset bundle; what is
    // different here is that the licence text is being read out of the real
    // installed app, which is the only place the obligation is discharged.
    for (final element in const [
      'Русский Викисловарь (ru.wiktionary.org) и его участники',
      'Извлечение: kaikki.org / Wiktextract',
      'CC BY-SA 3.0/4.0',
      'Данные изменены:',
      'Материал предоставляется «как есть»',
      'Никаких дополнительных ограничений',
    ]) {
      await scrollTo(tester, find.textContaining(element));
      expect(
        find.textContaining(element),
        findsWidgets,
        reason: '«$element» is missing from the attribution screen',
      );
    }

    // Both URIs are text a finger can select and copy, and NOT links: this app
    // may not open a browser, and a tappable link is one refactor away from
    // being able to.
    for (final uri in const [
      'https://kaikki.org/dictionary/Russian/',
      'https://creativecommons.org/licenses/by-sa/4.0/',
    ]) {
      await scrollTo(tester, find.text(uri));
      expect(
        find.widgetWithText(SelectableText, uri),
        findsOneWidget,
        reason: '$uri is not selectable text on the device',
      );
    }

    // And the licence itself, offline, in full. A URI alone discharges nothing
    // on a phone in aeroplane mode — which is the phone this product is for.
    await scrollToTop(tester);
    await tap(tester, find.text('Полный текст лицензии'), 'the licence');
    await settle(tester, frames: 40);
    final longest = [
      for (final element in find.byType(Text).evaluate())
        (element.widget as Text).data?.length ?? 0,
    ]..sort();
    expect(
      longest.last,
      greaterThan(10000),
      reason:
          'the full CC BY-SA text is not on the screen — the asset did not '
          'load on the device, so the licence is satisfied only by a URI the '
          'app cannot open',
    );
  });
}

/// Rows in `review_logs`, read straight off the database under test.
Future<int> _reviewLogCount(AppDatabase db) async {
  final row = await db
      .customSelect('SELECT COUNT(*) AS n FROM review_logs')
      .getSingle();
  return row.read<int>('n');
}

/// The A1-only archive T2 exported, kept where T3's export cannot wipe it.
late File _levelArchive;

/// The word count `_levelArchive` carries, read at export time.
late int _levelArchiveWords;

/// The word count on the device right before T4 restores `_levelArchive` —
/// the state T5's safety copy is supposed to bring back in T6.
late int _beforeT4RestoreWords;
