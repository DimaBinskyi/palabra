import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/seed/seed_importer.dart';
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
/// programme while this one learns the words you catch. The shipped hierarchy
/// said the opposite — a `FilledButton` on a textbook wordlist, and the empty
/// start demoted to a left-aligned `TextButton`, which is the visual grammar of
/// «нет, спасибо» rather than of a choice. Nothing about that is visible in a
/// string test, so it is asserted here: same widget, same width, own words
/// first, and no primary button re-answering the question the screen asks.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final l10n = AppLocalizationsRu();

  late BundledDictionary dictionary;
  late AppDatabase db;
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
    final clock = FixedClock(DateTime.utc(2026, 8, 14, 9));
    scratch = await Directory.systemTemp.createTemp('palabra-onboarding');

    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      // Nothing here exports; the path is required because `ArchiveService` is
      // part of the graph.
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: clock,
      // `computeWithDatabase` cannot serialise an in-memory database, which is
      // why `SeedImporter.import` is a separate, pure half.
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

  Finder choice(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byType(OutlinedButton),
  );

  group('the three answers are peers', () {
    testWidgets('all three are the same widget, and none is the primary one', (
      tester,
    ) async {
      await pump(tester);

      // A `FilledButton` anywhere on this screen is the defect: it answers the
      // question «с чего начать» before the user does.
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(TextButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNWidgets(3));

      for (final label in [
        l10n.onboardingSeedNone,
        l10n.onboardingSeed500,
        l10n.onboardingSeedAll(2920),
      ]) {
        expect(choice(label), findsOneWidget, reason: '«$label» is missing');
      }
      await shutdown(tester);
    });

    testWidgets('and they are the same width, at 1x and at 2x', (tester) async {
      // Equal weight has to survive a Russian label three times the length of
      // its neighbours, which is the case that produced the shrink-wrapped
      // «Пока ничего» in the first place.
      for (final scale in const [1.0, 2.0]) {
        await pump(tester, textScale: scale);

        final widths = [
          for (final label in [
            l10n.onboardingSeedNone,
            l10n.onboardingSeed500,
            l10n.onboardingSeedAll(2920),
          ])
            tester.getSize(choice(label)).width,
        ];

        expect(
          widths,
          everyElement(closeTo(widths.first, 0.5)),
          reason:
              'at ${scale}x the three answers are $widths — a narrower button '
              'is a quieter one',
        );
        await shutdown(tester);
      }
    });

    testWidgets('the empty start leads, and the seed stays fully visible', (
      tester,
    ) async {
      await pump(tester);

      final own = tester.getTopLeft(choice(l10n.onboardingSeedNone));
      final slice = tester.getTopLeft(choice(l10n.onboardingSeed500));
      final all = tester.getTopLeft(choice(l10n.onboardingSeedAll(2920)));

      // Your own words first — the product's premise, not its escape hatch.
      expect(own.dy, lessThan(slice.dy));
      expect(slice.dy, lessThan(all.dy));
      // Nothing is left-aligned into the margin: that alignment is what made
      // the third option read as a dismissal of the other two.
      expect(slice.dx, own.dx);
      expect(all.dx, own.dx);

      // «Not hidden» is a claim about the seed too: both slices are on screen,
      // named, and one tap away.
      expect(find.text(l10n.onboardingSeed500), findsOneWidget);
      expect(find.text(l10n.onboardingSeedAll(2920)), findsOneWidget);
      await shutdown(tester);
    });

    testWidgets('the empty start still imports nothing and opens the shell', (
      tester,
    ) async {
      // The rebalance moved a button; it must not have moved the behaviour.
      await pump(tester);
      await tester.tap(find.text(l10n.onboardingSeedNone));
      await tester.pump();
      await tester.pump();

      final settings = await services.settings.read();
      expect(settings.onboardingSeen, isTrue);
      expect(settings.seedImportedRank, 0);
      await shutdown(tester);
    });

    testWidgets('and the textbook slice still imports on tap', (tester) async {
      // The other half of the same guarantee: reordering the column must not
      // have rewired which button imports. Asserted against the database rather
      // than a badge, because the badge is somebody else's widget.
      await pump(tester);
      await tester.tap(find.text(l10n.onboardingSeed500));
      // The import runs on this isolate against an in-memory database, so it
      // finishes inside the first frames' microtask drain.
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      final settings = await services.settings.read();
      expect(settings.seedImportedRank, OnboardingScreen.firstSliceRank);
      // MEASURED against the shipped bundle: ranks 1–500 yield all 500
      // lemmas importable in bundle v3 — `ai_fill_v3.tsv` filled the four
      // that shipped with no usable gloss at all in bundle v2.
      expect(await db.select(db.learningUnits).get(), hasLength(500));
      await shutdown(tester);
    });
  });

  group('what the screen claims', () {
    testWidgets('the seed button carries its own textbook qualifier', (
      tester,
    ) async {
      await pump(tester);

      // `pizza` sits around rank 1500 in this bundle, so «500 самых частых»
      // read off the button alone is a claim about Spanish that the data does
      // not support. The qualifier travels with the label.
      final label = tester.widget<Text>(find.text(l10n.onboardingSeed500));
      expect(label.data, contains('учебник'));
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
      // Three full-width buttons plus a longer offline line is more page than
      // the screen used to hold. An overflowing RenderFlex still paints, so the
      // exception is the only thing that catches it.
      await pump(tester, textScale: 3);
      expect(tester.takeException(), isNull);
      expect(find.byType(Scrollable), findsWidgets);
      await shutdown(tester);
    });
  });
}
