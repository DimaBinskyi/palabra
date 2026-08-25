import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart' show FsrsState;
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/seed/level_import_service.dart';
import 'package:palabra/src/data/seed/seed_importer.dart';
import 'package:palabra/src/data/settings_repository.dart';
import 'package:palabra/src/features/capture/capture_screen.dart';
import 'package:palabra/src/features/shell/home_shell.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:path/path.dart' as p;

/// The shell, the first-run gate and the boot failure screen, driven against the
/// REAL bundled dictionary and an in-memory user database.
///
/// The point of every test here is the SPINE: four screens, two nav badges and
/// one first-run choice, held together by nothing but Drift streams and one
/// `InheritedWidget`. There is no state-management package, so "promoting a word
/// in the Инбокс updates the count on the tab" is a claim about wiring that only
/// a widget test can make.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final l10n = AppLocalizationsRu();

  late BundledDictionary dictionary;
  late AppDatabase db;
  late FixedClock clock;
  late Directory scratch;
  late PalabraServices services;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() async {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime.utc(2026, 8, 14, 9));
    scratch = await Directory.systemTemp.createTemp('palabra-navigation');

    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      // Never written to by these tests: nothing here exports. It is required
      // because `ArchiveService` is part of the graph and a path is what it
      // replaces on a restore.
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: clock,
      // The isolate wrapper cannot be used here at all: `computeWithDatabase`
      // is unable to serialise an in-memory database, which is exactly why
      // `SeedImporter.import` is a separate, pure half.
      importSeed:
          ({
            required int fromRankExclusive,
            required int toRankInclusive,
            SeedImportProgress? onProgress,
          }) => SeedImporter(dictionary, clock: clock).import(
            db,
            fromRankExclusive: fromRankExclusive,
            toRankInclusive: toRankInclusive,
            onProgress: onProgress,
          ),
      // Same reason as `importSeed` above: `computeWithDatabase` cannot
      // serialise `AppDatabase.memory()`, so the level import has to run
      // directly against THIS database for the test to see what it wrote.
      importLevel: (level, {onProgress}) => LevelImportService(
        db,
        dictionary,
      ).importLevel(level, onProgress: onProgress),
    );
  });

  tearDown(() {
    // The database is deliberately not closed. See [shutdown].
    scratch.deleteSync(recursive: true);
  });

  /// Captures the first sense of [word] into the Инбокс, through the real
  /// enrichment path.
  Future<CaptureResult> capture(String word) async {
    final enrichment = await services.enrichment.lookup(
      word,
      lang: dictionary.lang,
      glossLang: dictionary.glossLang,
    );
    expect(enrichment, isNotNull, reason: '$word must be in the bundle');
    return services.capture.captureSense(
      enrichment: enrichment!,
      sense: enrichment.senses.first,
    );
  }

  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: PalabraTheme.light,
        home: AppScope(services: services, child: child),
      ),
    );
    // Two frames: one to mount, one for autofocus and the first stream events.
    await tester.pump();
    await tester.pump();
  }

  Future<void> pumpShell(WidgetTester tester) =>
      pump(tester, const HomeShell());

  /// Pumps a bounded number of frames instead of settling.
  ///
  /// `pumpAndSettle` cannot be used just after the shell mounts: the capture
  /// field is autofocused, a blinking text cursor schedules a frame forever,
  /// and "settled" never arrives — the run stalls until pumpAndSettle's own
  /// ten-minute budget runs out. Elsewhere in this file a tab switch has
  /// already dropped focus, so settling is safe there.
  Future<void> pumpFrames(WidgetTester tester, {int frames = 12}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Tears the widget tree down at the end of a test.
  ///
  /// The shell's badges hold two live Drift subscriptions, one of them carrying
  /// a 60-second pulse timer, and disposing the tree is what cancels them
  /// before the binding checks for pending timers.
  ///
  /// The database is deliberately NOT closed, here or in `tearDown`, and the
  /// reason is worth writing down once for every widget test this project will
  /// ever have: `db.close()` waits on futures whose continuations were
  /// scheduled inside `testWidgets`'s fake async zone. From `tearDown` — after
  /// the body has returned and nothing drains that zone again — it can never
  /// complete, and the whole run hangs with no failure printed. Even inside the
  /// body it deadlocks once a stream has been listened to through
  /// `SettingsRepository.watch`'s `asyncMap`. Nothing is lost by skipping it:
  /// every database here is in-memory and dies with the process.
  Future<void> shutdown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    // A ONE MILLISECOND pump, not a zero-duration one: Drift defers its
    // stream-store cleanup onto a zero-duration timer when the last
    // subscription is cancelled, `pump()` with no duration does not fire it,
    // and the binding then fails the test for a timer still pending.
    await tester.pump(const Duration(milliseconds: 1));
  }

  /// A count rendered on the `NavigationBar` itself, not anywhere else on the
  /// page.
  Finder navBadge(String count) => find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(count),
  );

  group('shell', () {
    testWidgets('opens on Слово, and does not open the keyboard', (
      tester,
    ) async {
      await pumpShell(tester);

      expect(find.byType(CaptureScreen), findsOneWidget);
      // The launch destination is the capture field — the product's benchmark is
      // that catching a word beats opening Apple Notes — but it is NOT a focused
      // cursor. Being the destination is what makes capture fast; opening the
      // keyboard over a screen nobody has looked at yet only makes it loud, and
      // half the screen disappears before the user has decided whether they came
      // to catch a word or to check «Сегодня». Focus is taken on the way BACK
      // into the tab, and after a save. See `CaptureScreen._syncWithShell`.
      final field = tester.widget<EditableText>(
        find.byType(EditableText).first,
      );
      expect(field.focusNode.hasFocus, isFalse);

      // Nothing else has been built yet. `captureEmptyTitle` is the Словарь
      // tab's empty state; the capture screen renders its own two-line string.
      expect(find.text(l10n.captureEmptyTitle), findsNothing);
      await shutdown(tester);
    });

    testWidgets('a tab is built on first visit and kept alive after it', (
      tester,
    ) async {
      await pumpShell(tester);

      await tester.enterText(find.byType(TextField).first, 'cas');
      // Past the capture screen's 180ms lookup debounce.
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

      final capture = tester.state(find.byType(CaptureScreen));

      await tester.tap(find.text(l10n.tabDictionary));
      await tester.pumpAndSettle();
      // The Словарь tab's own empty state, not the capture screen's: the
      // placeholder borrowed `captureEmptyTitle` («…запишите его выше»), which
      // named a field that does not exist on this screen. T5.3 replaced it.
      expect(find.text(l10n.dictionaryEmptyTitle), findsOneWidget);

      await tester.tap(find.text(l10n.tabCapture));
      await tester.pumpAndSettle();

      // The SAME State object, and therefore the same controller: a rebuilt tab
      // would come back with an empty field and a lost scroll offset.
      expect(tester.state(find.byType(CaptureScreen)), same(capture));
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'cas',
      );
      await shutdown(tester);
    });

    testWidgets('promoting from the Инбокс drops the row and the badge', (
      tester,
    ) async {
      for (final word in const ['casa', 'libro', 'agua']) {
        await capture(word);
      }

      await pumpShell(tester);
      expect(navBadge('3'), findsOneWidget);

      await tester.tap(find.text(l10n.tabInbox));
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsNWidgets(3));

      // A right swipe, not a per-row button: the placeholder put «В словарь (1)»
      // on every row, and the real Инбокс promotes by gesture or by
      // multi-select — a permanent button per row is a decision the list is not
      // asking for. T5.2 replaced it.
      await tester.drag(find.text('casa'), const Offset(600, 0));
      await tester.pumpAndSettle();

      // One write, two consequences, no explicit refresh anywhere: the row is
      // gone from the list AND the tab count fell. This is the whole reactive
      // spine, end to end.
      expect(find.byType(ListTile), findsNWidgets(2));
      expect(navBadge('2'), findsOneWidget);
      expect(navBadge('3'), findsNothing);
      await shutdown(tester);
    });

    testWidgets('the due badge follows the clock with no write at all', (
      tester,
    ) async {
      final unit = await capture('casa');
      await services.promotion.promote([unit.learningUnitId]);
      // A LEARNED word scheduled for tomorrow — not a fresh one parked on
      // tomorrow's introduction slot. A fresh unit's `due_at` is a queue
      // POSITION and `ReviewQueue.freshAhead` will pull it into today's session
      // whenever the day's introduction budget is unspent, which it is here; a
      // `review` unit is due by day and genuinely belongs to tomorrow, which is
      // what this test needs to hold still while the clock moves.
      //
      // This is the LAST write in the test: everything after it is time passing.
      await (db.update(
        db.learningUnits,
      )..where((u) => u.id.equals(unit.learningUnitId))).write(
        LearningUnitsCompanion(
          fsrsState: const Value(FsrsState.review),
          fsrsStability: const Value(5),
          fsrsDifficulty: const Value(5),
          reps: const Value(1),
          lastReviewedAt: Value(clock.nowMs()),
          dueAt: Value(clock.nowMs() + const Duration(days: 1).inMilliseconds),
        ),
      );

      await pumpShell(tester);
      expect(navBadge('1'), findsNothing);

      // A badge computed at 09:00 still reads 0 at 09:00 tomorrow unless
      // something re-runs the query — no row changed, so no Drift stream fires,
      // and `mergeWithPulse` is the only reason this number is ever right.
      clock.advance(const Duration(days: 1));
      await tester.pump(const Duration(seconds: 61));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }

      expect(navBadge('1'), findsOneWidget);
      await shutdown(tester);
    });

    testWidgets('a deep route covers the NavigationBar', (tester) async {
      final unit = await capture('casa');
      await services.promotion.promote([unit.learningUnitId]);

      await pumpShell(tester);
      await tester.tap(find.text(l10n.tabReview));
      await tester.pumpAndSettle();

      await tester.tap(find.text(l10n.actionStart));
      await tester.pumpAndSettle();

      // A review session with a visible tab bar is an invitation to abandon it,
      // which is why every route is pushed on the ROOT navigator.
      expect(find.byType(NavigationBar), findsNothing);
      await shutdown(tester);
    });
  });

  group('first run', () {
    testWidgets('the gate shows onboarding, then the shell after enabling '
        'a level', (tester) async {
      // Six checkboxes plus two buttons and the loop lines are more page than
      // the default 800x600 test surface holds, and a `ListView` does not
      // build what it cannot show.
      tester.view.physicalSize = const Size(1000, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pump(tester, const FirstRunGate());

      expect(find.text(l10n.onboardingTitle), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      await tester.tap(find.byKey(const ValueKey('onboarding-level-A1')));
      await tester.pump();
      await tester.tap(find.text(l10n.onboardingLevelsStart));
      // The top-up runs on this isolate against an in-memory database, so it
      // finishes inside the first frame's microtask drain; the frames after
      // it are for the badge stream.
      await pumpFrames(tester);

      expect(find.byType(NavigationBar), findsOneWidget);
      // Enabling a level fills the Инбокс — nothing is scheduled, and
      // promotion stays the user's own decision, same as for a captured word.
      expect(await services.triage.inboxIds(), isNotEmpty);
      expect(await db.select(db.learningUnits).get(), isNotEmpty);

      final settings = await services.settings.read();
      expect(settings.onboardingSeen, isTrue);
      expect(SettingsRepository.enabledLevelsOf(settings), {'A1'});
      await shutdown(tester);
    });

    testWidgets('«Пока ничего» reaches the shell and imports nothing', (
      tester,
    ) async {
      await pump(tester, const FirstRunGate());

      await tester.tap(find.text(l10n.onboardingSeedNone));
      await pumpFrames(tester);

      expect(find.byType(NavigationBar), findsOneWidget);
      // Nothing imported means no badge at all, capped or otherwise.
      expect(navBadge('99+'), findsNothing);
      expect(await services.triage.inboxIds(), isEmpty);
      final settings = await services.settings.read();
      expect(settings.onboardingSeen, isTrue);
      expect(settings.seedImportedRank, 0);
      await shutdown(tester);
    });
  });

  group('boot', () {
    testWidgets('a bundle mismatch is readable, and the retry re-runs boot', (
      tester,
    ) async {
      const message =
          'dictionary.sqlite is schema v1, this build needs v2. '
          'Run tools/dictionary-pipeline/build_all.sh.';

      var attempts = 0;
      await tester.pumpWidget(
        PalabraApp(
          bootstrap: () async {
            attempts++;
            if (attempts == 1) throw StateError(message);
            return services;
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(l10n.bootFailureTitle), findsOneWidget);
      // Collapsed by default: a developer-facing instruction is not an
      // explanation, and the user reads the two sentences above it first.
      expect(find.textContaining('schema v1'), findsNothing);

      await tester.tap(find.text(l10n.actionDetails));
      await tester.pumpAndSettle();
      // Verbatim, because this message names the fix and there is no crash
      // reporting anywhere in this product to carry it off the device.
      expect(find.textContaining(message), findsOneWidget);

      await tester.tap(find.text(l10n.actionRetry));
      await pumpFrames(tester);

      expect(attempts, 2);
      expect(find.text(l10n.onboardingTitle), findsOneWidget);
      await shutdown(tester);
    });
  });
}
