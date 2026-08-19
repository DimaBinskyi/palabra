import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart' as zip;
import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/backup/archive_service.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/seed/seed_importer.dart';
import 'package:palabra/src/data/settings_repository.dart';
import 'package:palabra/src/domain/speech/tts_service.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/levels/levels_screen.dart';
import 'package:palabra/src/features/settings/attribution_screen.dart';
import 'package:palabra/src/features/settings/backup_screen.dart';
import 'package:palabra/src/features/settings/settings_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/navigation/palabra_routes.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:path/path.dart' as p;

/// Settings, attribution and backup, driven against the REAL bundled dictionary
/// and an in-memory user database.
///
/// The attribution group is the one set of tests here that guards a LEGAL
/// obligation rather than a behaviour: CC BY-SA 4.0 §3(a) requires six things to
/// travel with the material, and a screen that quietly drops one of them is a
/// licence breach that nothing else in this repo would catch. The "not a
/// tappable link" assertion belongs to the same family — the app's headline
/// claim is that it opens no network connection, and an attribution URI is the
/// single most natural place for somebody to add a launcher.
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

  /// Builds the real service graph over the in-memory database.
  ///
  /// [tts] is injected because every speech affordance on the settings screen is
  /// hidden behind `TtsService.isAvailable`, and the real probe answers "no" in
  /// a test for the wrong reason (no platform channel) — which would make the
  /// "hidden when unavailable" test pass without testing anything.
  Future<PalabraServices> wire({TtsService? tts}) => PalabraServices.wire(
    db: db,
    dictionary: dictionary,
    databasePath: p.join(scratch.path, 'palabra.sqlite'),
    clock: clock,
    tts: tts,
    // `computeWithDatabase` cannot serialise an in-memory database, which is
    // exactly why `SeedImporter.import` is a separate, pure half.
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

  setUp(() async {
    // `rootBundle` caches the FUTURE it returns, not just the bytes. A future
    // completed inside a previous `testWidgets` fake-async zone never delivers
    // its value in the next one, so without this the attribution screen's
    // licence texts load in the first test of a run and hang in every test
    // after it — which looks exactly like a missing asset.
    rootBundle.clear();

    db = AppDatabase.memory();
    clock = FixedClock(DateTime.utc(2026, 8, 14, 9));
    scratch = await Directory.systemTemp.createTemp('palabra-settings');
    // Never the real `TtsService` here: its availability ladder arms a
    // three-second timeout timer against a platform channel that does not exist
    // in a test, and a pending timer fails the run for a reason that has nothing
    // to do with the screen under test.
    services = await wire(tts: _fakeTts(available: false));
  });

  tearDown(() {
    // The database is deliberately not closed. See [shutdown].
    scratch.deleteSync(recursive: true);
  });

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
    // A tall window, because every screen here is one long `ListView` and a
    // `ListView` does not build what it cannot show: on the default 800x600
    // surface, «Источники и лицензии» and the restore button are simply absent
    // from the widget tree, and a `find.text` that misses them would be testing
    // the viewport rather than the screen.
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: PalabraTheme.light,
        home: AppScope(services: services, child: child),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// Pumps a bounded number of frames instead of settling.
  ///
  /// `pumpAndSettle` cannot be used on these screens: the attribution page
  /// renders its URIs in `SelectableText`, and the restore confirmation holds a
  /// text field — both build an `EditableText`, whose caret schedules a frame
  /// forever the moment it takes focus, so "settled" never arrives.
  Future<void> frames(WidgetTester tester, {int count = 10}) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Taps «Восстановить из файла» in the REAL async zone.
  ///
  /// `ArchiveService` reads the picked file with `File.readAsBytes`, and
  /// `testWidgets` runs its body inside a fake-async zone that never delivers a
  /// platform I/O completion — so a plain tap leaves the import suspended on its
  /// first await forever. Running the tap itself through `runAsync` puts the
  /// whole chain on the real event loop; the pumps afterwards render what it
  /// produced.
  Future<void> tapImport(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.tap(
        find.widgetWithText(OutlinedButton, l10n.backupImportAction),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await frames(tester, count: 5);
  }

  /// Tears the tree down.
  ///
  /// The database is NOT closed, here or in `tearDown`: `db.close()` waits on
  /// futures whose continuations were scheduled inside `testWidgets`'s fake
  /// async zone, and from a teardown nothing drains that zone again — the run
  /// then hangs with no failure printed. Every database here is in-memory and
  /// dies with the process.
  Future<void> shutdown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    // One MILLISECOND, not zero: drift defers its stream-store cleanup onto a
    // zero-duration timer when the last subscription is cancelled.
    await tester.pump(const Duration(milliseconds: 1));
  }

  group('attribution', () {
    testWidgets('carries all six CC BY-SA §3(a) elements', (tester) async {
      await pump(tester, const AttributionScreen());
      await frames(tester);

      // (a) the creator, and the extraction step that produced the rows
      expect(find.text(l10n.attributionCreator), findsOneWidget);
      expect(find.text(l10n.attributionExtraction), findsOneWidget);
      // (b) a URI to the source material
      expect(_selectable(tester, l10n.attributionSourceUri), findsOneWidget);
      // (c) the licence name and (d) its URI
      expect(find.text(l10n.attributionLicenseName), findsOneWidget);
      expect(_selectable(tester, l10n.attributionLicenseUri), findsOneWidget);
      // (e) modified, and WHAT was modified
      expect(find.text(l10n.attributionModified), findsOneWidget);
      // (f) the warranty disclaimer and the no-further-restrictions notice
      expect(find.text(l10n.attributionWarranty), findsOneWidget);
      expect(find.text(l10n.attributionNoExtraRestrictions), findsOneWidget);

      // The whole artifact is redistributed under one licence, and the rows
      // written at build time are disclosed rather than passed off as
      // Wiktionary's. Both numbers come from the bundle's own manifest.
      expect(find.text(l10n.attributionRedistribution), findsOneWidget);
      expect(find.text(l10n.attributionAiFilled(2579, 12648)), findsOneWidget);

      await shutdown(tester);
    });

    testWidgets('every URI is selectable text and NOT a tappable link', (
      tester,
    ) async {
      await pump(tester, const AttributionScreen());
      await frames(tester);

      // A `TapGestureRecognizer` on a URI span is one refactor away from a
      // launcher call, and `url_launcher` is a permanently forbidden dependency
      // (see `no_network_test.dart`). Nothing in this app may open a connection.
      final recognisers = <String>[];
      for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
        _collectRecognizers(rich.text, recognisers);
      }
      expect(recognisers, isEmpty, reason: recognisers.join('\n'));

      // Selectable, so the address can still be copied out by hand.
      expect(
        tester
            .widget<SelectableText>(
              _selectable(tester, l10n.attributionSourceUri),
            )
            .data,
        l10n.attributionSourceUri,
      );

      await shutdown(tester);
    });

    testWidgets('the full offline licence text is on the page and scrolls', (
      tester,
    ) async {
      await pump(tester, const AttributionScreen());
      await frames(tester);

      final expander = find.text(l10n.attributionFullLicenseTitle);
      expect(expander, findsOneWidget);
      await tester.ensureVisible(expander);
      await frames(tester);
      await tester.tap(expander);
      await frames(tester);

      // A URI alone discharges nothing on a phone in aeroplane mode, which is
      // the phone this product is designed for — so the whole text ships.
      expect(
        find.textContaining('Creative Commons Corporation'),
        findsOneWidget,
      );

      await shutdown(tester);
    });

    testWidgets('the MIT and OFL notices are present', (tester) async {
      await pump(tester, const AttributionScreen());
      await frames(tester);

      // FSRS is vendored into the app, so the app DISTRIBUTES MIT code and the
      // notice has to ship with it — a header comment in a `.dart` file is not
      // sufficient, because compiled Dart ships no source.
      expect(find.text(l10n.attributionFsrs), findsOneWidget);
      expect(find.text(l10n.attributionFonts), findsOneWidget);

      final expander = find.text(l10n.attributionMitTitle);
      expect(expander, findsOneWidget);
      await tester.ensureVisible(expander);
      await frames(tester);
      await tester.tap(expander);
      await frames(tester);

      // The notice VERBATIM, as upstream wrote it. MIT permits no paraphrase of
      // the copyright line, not even a lowercased one — `platform_config_test`
      // pins the asset against the upstream file byte for byte.
      expect(
        find.textContaining('Copyright (c) 2022 Open Spaced Repetition'),
        findsOneWidget,
      );

      await shutdown(tester);
    });

    testWidgets('the licence page lists the four bundled entries', (
      tester,
    ) async {
      // `main()` registers these four with `LicenseRegistry` because pub cannot
      // see them: two font families committed as assets, the Wiktionary-derived
      // dictionary, and the vendored FSRS algorithm. A test binding starts with
      // an empty registry, so the same four are registered from the same assets
      // here — which also asserts that all four asset files actually ship.
      LicenseRegistry.reset();
      addTearDown(LicenseRegistry.reset);
      LicenseRegistry.addLicense(() async* {
        for (final entry in const {
          'Literata': 'assets/fonts/OFL-Literata.txt',
          'Inter': 'assets/fonts/OFL-Inter.txt',
          'Palabra dictionary': 'assets/legal/CC-BY-SA-4.0.txt',
          'FSRS': 'assets/legal/MIT-fsrs.txt',
        }.entries) {
          yield LicenseEntryWithLineBreaks([
            entry.key,
          ], await rootBundle.loadString(entry.value));
        }
      });

      await pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => PalabraRoutes.licenses(context),
            child: const Text('licences'),
          ),
        ),
      );
      await tester.tap(find.text('licences'));
      await frames(tester, count: 20);

      for (final name in const [
        'Literata',
        'Inter',
        'Palabra dictionary',
        'FSRS',
      ]) {
        // `findsWidgets`, not `findsOneWidget`: the test window is wide enough
        // that `LicensePage` opens its two-pane layout, so a package name shows
        // in the list AND as the title of the pane beside it.
        expect(find.text(name), findsWidgets, reason: name);
      }

      await shutdown(tester);
    });
  });

  group('settings', () {
    testWidgets('opens with the trade-off stated above the export button', (
      tester,
    ) async {
      await pump(tester, const SettingsScreen());
      await frames(tester);

      // The order is the point: the honest truth, then the fix, then the date.
      // Saying it next to the fix is what turns the product's biggest
      // structural weakness into its strongest trust signal.
      expect(find.text(l10n.settingsHonesty), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, l10n.settingsExport),
        findsOneWidget,
      );
      expect(find.text(l10n.settingsNeverExported), findsOneWidget);

      final honesty = tester.getTopLeft(find.text(l10n.settingsHonesty)).dy;
      final button = tester
          .getTopLeft(find.widgetWithText(FilledButton, l10n.settingsExport))
          .dy;
      expect(honesty, lessThan(button));

      await shutdown(tester);
    });

    testWidgets('never exposes desiredRetention or an overdue count', (
      tester,
    ) async {
      await pump(tester, const SettingsScreen());
      await frames(tester);

      // Retention silently doubles or halves the daily workload with no way to
      // present the trade-off honestly in one row; the overdue count is the
      // guilt mechanic the brief forbids and has no API in this app at all.
      expect(find.byType(Slider), findsNothing);
      expect(find.textContaining('0.9'), findsNothing);

      await shutdown(tester);
    });

    testWidgets('changing the daily limit offers a rebalance, and the '
        'histogram follows queuePreview', (tester) async {
      for (final word in const [
        'casa',
        'libro',
        'agua',
        'mesa',
        'perro',
        'ciudad',
      ]) {
        final unit = await capture(word);
        await services.promotion.promote([unit.learningUnitId]);
      }

      await pump(tester, const SettingsScreen());
      await frames(tester);

      // Six words at the default 10/day is one day's worth: one bar.
      expect(_sageBars(tester), 1);
      expect(await _nonEmptyDays(services), 1);

      await tester.tap(find.widgetWithText(ChoiceChip, '5'));
      await frames(tester);

      // Offered, never forced: a rebalance moves dates the user may have
      // planned around. It is legal at all only because a fresh unit's `due_at`
      // is a queue POSITION, not a schedule — nothing has been learned yet.
      expect(find.text(l10n.settingsRebalanceOffer), findsOneWidget);
      expect((await services.settings.read()).dailyNewUnitLimit, 5);

      await tester.tap(find.text(l10n.settingsRebalance));
      await frames(tester);

      // Five on the first day and one on the second: two bars, and the shape on
      // screen is the shape the scheduler would actually serve.
      expect(await _nonEmptyDays(services), 2);
      expect(_sageBars(tester), 2);

      await shutdown(tester);
    });

    testWidgets('the speech row is hidden when no Spanish voice exists', (
      tester,
    ) async {
      services = await wire(tts: _fakeTts(available: false));
      await pump(tester, const SettingsScreen());
      await frames(tester);

      // Hidden entirely, not disabled: a speaker button that does nothing is
      // worse than no button at all.
      expect(find.text(l10n.settingsTts), findsNothing);
      expect(
        find.widgetWithText(ChoiceChip, l10n.reviewModeListening),
        findsNothing,
      );

      services = await wire(tts: _fakeTts(available: true));
      await pump(tester, const SettingsScreen());
      await frames(tester);

      expect(find.text(l10n.settingsTts), findsOneWidget);
      expect(find.text(l10n.settingsTtsTest), findsOneWidget);
      // Listening ships opt-in and reachable ONLY by choosing it: on Android the
      // system voice may fetch data over the network, so it is never in the mix.
      expect(
        find.widgetWithText(ChoiceChip, l10n.reviewModeListening),
        findsOneWidget,
      );

      await shutdown(tester);
    });

    testWidgets('the Levels row exists above the legacy seed, and pushes '
        'LevelsScreen', (tester) async {
      // AppScope has to sit ABOVE MaterialApp here, unlike every other test in
      // this file: `_push` puts LevelsScreen on the ROOT navigator, which
      // makes the pushed screen a SIBLING of `home`, not its descendant — see
      // the note on `PalabraApp._bootGate`. `pump()`'s shape (AppScope inside
      // `home`) is fine for every test that never follows a push back into
      // AppScope-dependent content, which is every test before this one.
      tester.view.physicalSize = const Size(1000, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        AppScope(
          services: services,
          child: MaterialApp(
            locale: const Locale('ru'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: PalabraTheme.light,
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await frames(tester);

      expect(find.text(l10n.settingsLevelsRow), findsOneWidget);
      // The seed is demoted, not removed: its own heading names it as legacy,
      // and the general "Данные" heading still covers the unrelated rows
      // below it (removed words, known words, restore).
      expect(find.text(l10n.settingsSeedLegacy), findsOneWidget);
      expect(find.text(l10n.settingsGroupData), findsOneWidget);

      final levelsRow = tester.getTopLeft(
        find.text(l10n.settingsLevelsRow),
      );
      final legacySeed = tester.getTopLeft(find.text(l10n.settingsSeedLegacy));
      expect(levelsRow.dy, lessThan(legacySeed.dy));

      await tester.tap(find.byKey(const ValueKey('settings-levels')));
      await frames(tester);

      expect(find.byType(LevelsScreen), findsOneWidget);
      await shutdown(tester);
    });

    testWidgets('«добавить ещё 500» imports 501–1000 and moves the mark', (
      tester,
    ) async {
      // A high-water RANK, not a count: the empty-gloss lemmas the importer
      // skips leave gaps in the rank space, so topping up by count would
      // re-offer them forever.
      await services.settings.setSeedImportedRank(500);

      await pump(tester, const SettingsScreen());
      await frames(tester);

      expect(find.text(l10n.settingsSeedProgress(500, 2920)), findsOneWidget);
      await tester.tap(
        find.widgetWithText(OutlinedButton, l10n.settingsSeedAddMore(500)),
      );
      await frames(tester, count: 40);

      expect((await services.settings.read()).seedImportedRank, 1000);
      // `montar` is rank 700 and arrived; `escuela` is rank 300 and was never
      // in this slice, so the top-up really did start where the last one ended.
      expect(await _hasLemma(db, 'montar'), isTrue);
      expect(await _hasLemma(db, 'escuela'), isFalse);

      await shutdown(tester);
    });

    test('enabled levels round-trip as a canonical CSV', () async {
      final settings = SettingsRepository(db, clock: clock);
      await settings.setEnabledLevels({'B1', 'A1'});

      final row = await settings.read();
      // Stored in curriculum order regardless of insertion order.
      expect(row.enabledLevels, 'A1,B1');
      expect(SettingsRepository.enabledLevelsOf(row), {'A1', 'B1'});
    });

    test('no levels enabled is the default and reads as an empty set', () async {
      final settings = SettingsRepository(db, clock: clock);
      final row = await settings.read();
      expect(row.enabledLevels, '');
      expect(SettingsRepository.enabledLevelsOf(row), isEmpty);
    });

    test('unknown level codes are dropped, not thrown on', () async {
      final settings = SettingsRepository(db, clock: clock);
      await settings.setEnabledLevels({'A1'});
      // Simulate a newer build having written a code this one does not know.
      await db.customStatement(
        "UPDATE app_settings SET enabled_levels = 'A1,Z9'",
      );
      final row = await settings.read();
      expect(SettingsRepository.enabledLevelsOf(row), {'A1'});
    });
  });

  group('backup', () {
    testWidgets('restore is blocked until «заменить» is typed', (tester) async {
      final archive = _writeArchive(
        scratch,
        schemaVersion: db.schemaVersion,
        exportedAt: '2026-08-01T10:00:00.000Z',
        unitCount: 812,
      );

      await pump(tester, BackupScreen(pickArchive: () async => archive));
      await frames(tester);

      // The warning is above the button, always: a destructive action explained
      // after the tap is an apology, not a choice.
      expect(find.text(l10n.backupImportWarning), findsOneWidget);

      await tapImport(tester);

      // What is being replaced, stated before the word is typed.
      expect(
        find.text(
          l10n.backupArchiveSummary(
            DateTime.parse('2026-08-01T10:00:00.000Z').toLocal(),
            l10n.wordsCount(812),
          ),
        ),
        findsOneWidget,
      );

      final confirm = find.widgetWithText(
        FilledButton,
        l10n.backupImportConfirmAction,
      );
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'замен');
      await frames(tester, count: 3);
      expect(
        tester.widget<FilledButton>(confirm).onPressed,
        isNull,
        reason: 'a prefix of the word must not arm the replace',
      );

      await tester.enterText(find.byType(TextField), 'заменить');
      await frames(tester, count: 3);
      expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);

      // Backing out leaves everything as it was — nothing before the typed
      // confirmation has written a byte.
      await tester.tap(find.text(l10n.actionCancel));
      await frames(tester);
      expect(find.text(l10n.backupImportDone), findsNothing);

      await shutdown(tester);
    });

    testWidgets('a file that is not an archive is named, not swallowed', (
      tester,
    ) async {
      final junk = File(p.join(scratch.path, 'holiday.jpg'))
        ..writeAsBytesSync(const [1, 2, 3, 4, 5, 6, 7, 8]);

      await pump(tester, BackupScreen(pickArchive: () async => junk));
      await frames(tester);

      await tapImport(tester);

      // Six problems, six sentences: "не удалось" for all of them would throw
      // away the only information the user needs to fix it.
      expect(find.text(l10n.backupProblemUnreadable), findsOneWidget);

      await shutdown(tester);
    });
  });
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/// The `SelectableText` whose content is [text].
Finder _selectable(WidgetTester tester, String text) =>
    find.byWidgetPredicate((w) => w is SelectableText && w.data == text);

/// Every span in [span] that carries a gesture recogniser, described.
void _collectRecognizers(InlineSpan span, List<String> into) {
  if (span is TextSpan) {
    if (span.recognizer != null) {
      into.add('tappable span: "${span.text}"');
    }
    for (final child in span.children ?? const <InlineSpan>[]) {
      _collectRecognizers(child, into);
    }
  }
}

/// How many bars the queue histogram drew for a day that has words in it.
///
/// Sage is the filled bar; an empty day draws a hairline instead of vanishing,
/// so gaps in the queue stay legible.
int _sageBars(WidgetTester tester) => tester
    .widgetList<Container>(find.byType(Container))
    .where((c) => (c.decoration as BoxDecoration?)?.color == PalabraColors.sage)
    .length;

/// The same number, straight from the scheduler.
Future<int> _nonEmptyDays(PalabraServices services) async {
  final preview = await services.introductionScheduler.queuePreview();
  return preview.values.where((count) => count > 0).length;
}

Future<bool> _hasLemma(AppDatabase db, String word) async {
  final rows = await (db.select(
    db.lemmas,
  )..where((l) => l.word.equals(word) & l.deletedAt.isNull())).get();
  return rows.isNotEmpty;
}

/// A `.palabra` archive holding only a manifest.
///
/// Enough for the confirmation path, which reads the manifest and nothing else —
/// and deliberately not a real database, so a test that accidentally ran the
/// replace would fail loudly instead of quietly succeeding.
File _writeArchive(
  Directory dir, {
  required int schemaVersion,
  required String exportedAt,
  required int unitCount,
}) {
  final manifest = ArchiveManifest(
    schemaVersion: schemaVersion,
    bundleVersion: BundledDictionary.bundleVersion,
    appVersion: ArchiveService.currentAppVersion,
    exportedAt: exportedAt,
    unitCount: unitCount,
    attribution: ArchiveAttribution.attribution,
    license: ArchiveAttribution.license,
  );

  final content = zip.Archive()
    ..add(
      zip.ArchiveFile.string(
        ArchiveService.manifestEntry,
        jsonEncode(manifest.toJson()),
      ),
    );

  final file = File(p.join(dir.path, 'palabra-archive-2026-08-01.palabra'));
  file.writeAsBytesSync(zip.ZipEncoder().encodeBytes(content));
  return file;
}

TtsService _fakeTts({required bool available}) =>
    TtsService(engine: _FakeEngine(available: available), androidProbe: false);

/// An engine that either has a Spanish voice or has none at all.
class _FakeEngine implements TtsEngine {
  _FakeEngine({required this.available});

  final bool available;

  @override
  Future<Object?> isLanguageAvailable(String language) async => available;

  @override
  Future<Object?> isLanguageInstalled(String language) async => available;

  @override
  Future<Object?> languages() async => const <String>['es-ES'];

  @override
  Future<Object?> voices() async => const <Object>[];

  @override
  Future<void> setLanguage(String language) async {}

  @override
  Future<void> setVoice(Map<String, String> voice) async {}

  @override
  Future<void> setSpeechRate(double rate) async {}

  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stop() async {}
}
