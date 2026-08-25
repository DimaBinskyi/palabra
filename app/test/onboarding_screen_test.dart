import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/seed/level_import_service.dart';
import 'package:palabra/src/data/settings_repository.dart';
import 'package:palabra/src/domain/level/cefr_level.dart';
import 'package:palabra/src/domain/promotion/introduction_scheduler.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/onboarding/onboarding_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:path/path.dart' as p;

/// The first-run screen, tested for the one thing a screenshot review kept
/// getting wrong: **which answer the layout is arguing for.**
///
/// The brief's whole differentiation is that other apps impose someone else's
/// programme while this one learns the words you catch. Own words has to lead
/// the column and stay a real peer of the level choice below it — same widget,
/// same width — never a `FilledButton` on somebody else's wordlist with the
/// empty start demoted to a dismissal. Nothing about that is visible in a
/// string test, so it is asserted here.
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
    scratch = await Directory.systemTemp.createTemp('palabra-onboarding');

    // No `importSeed` override: the rewritten screen never calls
    // `services.importSeed` at all, so nothing here needs the isolate-safe
    // stand-in `settings_test.dart` still wires for the legacy seed flow.
    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: clock,
      // Off the isolate: `computeWithDatabase` cannot serialise
      // `AppDatabase.memory()`, so the screen's import has to run directly
      // against THIS database for the test to see what it wrote.
      importLevel: (level, {onProgress}) => LevelImportService(
        db,
        dictionary,
      ).importLevel(level, onProgress: onProgress),
    );
  });

  tearDown(() {
    // The database is deliberately NOT closed: `db.close()` waits on futures
    // whose continuations were scheduled inside `testWidgets`'s fake async
    // zone, and from `tearDown` nothing drains that zone again — the run hangs
    // with no failure printed. Every database here is in-memory and dies with
    // the process.
    scratch.deleteSync(recursive: true);
  });

  Future<void> pump(WidgetTester tester, {double textScale = 1}) async {
    // A tall window: six checkboxes plus two buttons and the loop lines is
    // more page than the default 800x600 test surface holds, and a `ListView`
    // does not build what it cannot show — the reassurance line and the loop
    // lines would simply be absent from the tree rather than off-screen.
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: MaterialApp(
          locale: const Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: PalabraTheme.light,
          home: AppScope(services: services, child: const OnboardingScreen()),
        ),
      ),
    );
    // One frame to mount, one for the first stream events.
    await tester.pump();
    await tester.pump();
  }

  /// Tears the tree down. The one-millisecond pump is not decoration: drift
  /// defers its stream-store cleanup onto a zero-duration timer when the last
  /// subscription is cancelled, and `pump()` with no duration never fires it.
  Future<void> shutdown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  /// Pumps a bounded number of frames instead of settling. The level top-up
  /// runs on this isolate against an in-memory database, so it finishes
  /// inside the first frames' microtask drain — same reason the old seed
  /// import needed bounded pumps rather than `pumpAndSettle`.
  Future<void> frames(WidgetTester tester, {int count = 12}) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder choice(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byType(OutlinedButton),
  );

  Finder checkbox(String level) =>
      find.byKey(ValueKey('onboarding-level-$level'));

  group('own words and levels are peers', () {
    testWidgets('own words leads, both buttons are outlined, neither is '
        'primary', (tester) async {
      await pump(tester);

      // A `FilledButton` anywhere on this screen is the defect: it answers the
      // question «с чего начать» before the user does.
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(TextButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNWidgets(2));

      expect(choice(l10n.onboardingSeedNone), findsOneWidget);
      expect(choice(l10n.onboardingLevelsStart), findsOneWidget);

      final own = tester.getTopLeft(choice(l10n.onboardingSeedNone));
      final start = tester.getTopLeft(choice(l10n.onboardingLevelsStart));
      // Own words first — the product's premise, not its escape hatch. The
      // levels button sits below the six checkboxes, so it trails by a wide
      // margin, but it must still trail.
      expect(own.dy, lessThan(start.dy));
      // Nothing is left-aligned into the margin: that alignment is what made
      // a demoted option read as a dismissal of the real choice.
      expect(start.dx, own.dx);

      await shutdown(tester);
    });

    testWidgets('the levels button starts disabled, with nothing checked', (
      tester,
    ) async {
      await pump(tester);

      final button = tester.widget<OutlinedButton>(
        choice(l10n.onboardingLevelsStart),
      );
      expect(button.onPressed, isNull);
      await shutdown(tester);
    });

    testWidgets('all six CEFR levels are offered as checkboxes', (
      tester,
    ) async {
      await pump(tester);

      for (final level in cefrLevels) {
        expect(checkbox(level), findsOneWidget, reason: '$level is missing');
      }
      await shutdown(tester);
    });

    testWidgets('checking a level enables the start button, unchecking it '
        'again disables it', (tester) async {
      await pump(tester);

      await tester.tap(checkbox('A1'));
      await tester.pump();
      expect(
        tester
            .widget<OutlinedButton>(choice(l10n.onboardingLevelsStart))
            .onPressed,
        isNotNull,
      );

      await tester.tap(checkbox('A1'));
      await tester.pump();
      expect(
        tester
            .widget<OutlinedButton>(choice(l10n.onboardingLevelsStart))
            .onPressed,
        isNull,
      );
      await shutdown(tester);
    });

    testWidgets('own words and the levels button are the same width, at 1x '
        'and 2x', (tester) async {
      // Equal weight has to survive a Russian label three times the length of
      // its neighbour, which is the case that produced the shrink-wrapped
      // «Пока ничего» in the first place.
      for (final scale in const [1.0, 2.0]) {
        await pump(tester, textScale: scale);
        await tester.tap(checkbox('A1'));
        await tester.pump();

        final own = tester.getSize(choice(l10n.onboardingSeedNone)).width;
        final start = tester.getSize(choice(l10n.onboardingLevelsStart)).width;
        expect(
          start,
          closeTo(own, 0.5),
          reason: 'at ${scale}x own=$own start=$start',
        );
        await shutdown(tester);
      }
    });

    testWidgets('the empty start flips onboardingSeen and imports nothing', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text(l10n.onboardingSeedNone));
      await tester.pump();
      await tester.pump();

      final settings = await services.settings.read();
      expect(settings.onboardingSeen, isTrue);
      expect(SettingsRepository.enabledLevelsOf(settings), isEmpty);
      expect(await db.select(db.learningUnits).get(), isEmpty);
      await shutdown(tester);
    });

    testWidgets('checking A1 and starting enables exactly A1 and fills the '
        'Инбокс', (tester) async {
      await pump(tester);
      await tester.tap(checkbox('A1'));
      await tester.pump();
      await tester.tap(find.text(l10n.onboardingLevelsStart));
      await frames(tester);

      final settings = await services.settings.read();
      expect(SettingsRepository.enabledLevelsOf(settings), {'A1'});
      expect(settings.onboardingSeen, isTrue);
      final units = await db.select(db.learningUnits).get();
      expect(
        units.length,
        greaterThan(400),
        reason: 'A1 carries ~522 lemmas, minus gloss-less and unusable',
      );
      // The one claim this whole plan exists for.
      expect(
        await IntroductionScheduler(db, clock: clock).queuedCount(),
        0,
        reason: 'nothing enters SRS without a decision — no exceptions left',
      );
      await shutdown(tester);
    });
  });

  group('what the screen claims', () {
    testWidgets('the levels body credits the AI assignment and the subtitle '
        'corpus', (tester) async {
      await pump(tester);

      final body = tester.widget<Text>(find.text(l10n.onboardingLevelsBody));
      expect(body.data, contains('ИИ'));
      expect(body.data, contains('субтитр'));
      await shutdown(tester);
    });

    testWidgets('the reassurance line is on screen', (tester) async {
      await pump(tester);
      expect(find.text(l10n.onboardingReassurance), findsOneWidget);
      await shutdown(tester);
    });

    testWidgets('the offline line names the app, not every byte on the phone', (
      tester,
    ) async {
      await pump(tester);

      // Platform backup uploads the database, the export leaves through the
      // share sheet, and Android's TTS may fetch a voice. The claim we can make
      // is about our own code.
      final line = l10n.onboardingLoopOffline;
      expect(find.text(line), findsOneWidget);
      expect(line, contains('приложение'));
      expect(line, isNot(contains('ни один байт')));
      await shutdown(tester);
    });

    testWidgets('no screen overflows at 3x, and it still scrolls', (
      tester,
    ) async {
      // Two buttons, six checkboxes and the loop lines is more page than the
      // screen used to hold. An overflowing RenderFlex still paints, so the
      // exception is the only thing that catches it.
      await pump(tester, textScale: 3);
      expect(tester.takeException(), isNull);
      expect(find.byType(Scrollable), findsWidgets);
      await shutdown(tester);
    });
  });
}
