import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/seed/level_import_service.dart';
import 'package:palabra/src/data/settings_repository.dart';
import 'package:palabra/src/domain/level/cefr_level.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/levels/levels_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:path/path.dart' as p;

/// «Уровни» — the catalog channel's control panel: six checkboxes and two
/// honest sentences.
///
/// Fixture copied from `onboarding_screen_test.dart`: the real shipped
/// bundle, a real `PalabraServices.wire` graph (not a fake), Russian l10n.
/// Totals are asserted against `dictionary.levelCounts` rather than a typed
/// number, because the screen reads `meta` at runtime and a rebuilt bundle
/// must not silently desync this test from the number actually on screen.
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
    scratch = await Directory.systemTemp.createTemp('palabra-levels');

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
    // Deliberately not `db.close()`: see `onboarding_screen_test.dart` for why
    // closing here can hang the run without printing a failure.
    scratch.deleteSync(recursive: true);
  });

  Future<void> pumpLevels(WidgetTester tester, {PalabraServices? scope}) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: PalabraTheme.light,
        home: AppScope(
          services: scope ?? services,
          child: const LevelsScreen(),
        ),
      ),
    );
    // One frame to mount, one for the first stream/future events.
    await tester.pump();
    await tester.pump();
  }

  /// Pushes [LevelsScreen] onto a real route, for the two tests that pop it
  /// mid-import: `home:` alone gives them nothing to pop.
  ///
  /// `AppScope` sits ABOVE `MaterialApp`, exactly as production's boot gate
  /// does — see `app.dart`'s `AppScope must sit ABOVE MaterialApp` note. A
  /// pushed route is a SIBLING of `home`, not a descendant of it, so an
  /// `AppScope` inside `home` would be invisible to the pushed screen.
  Future<void> pumpPushedLevels(
    WidgetTester tester, {
    required PalabraServices scope,
  }) async {
    await tester.pumpWidget(
      AppScope(
        services: scope,
        child: MaterialApp(
          locale: const Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: PalabraTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const LevelsScreen()),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump();
  }

  /// Pumps a bounded number of frames instead of settling. The import runs
  /// on this isolate against an in-memory database, and `pumpAndSettle`
  /// never converges while the busy row's `LinearProgressIndicator` is still
  /// animating — same reason `onboarding_screen_test.dart` pumps bounded
  /// frames for its own level import.
  Future<void> frames(WidgetTester tester, {int count = 20}) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Tears the tree down. See `onboarding_screen_test.dart`'s copy for why
  /// the one-millisecond pump is not decoration.
  Future<void> shutdown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  Future<int> unitCountWithStatus(UnitStatus status) async {
    final rows = await (db.select(
      db.learningUnits,
    )..where((u) => u.status.equalsValue(status))).get();
    return rows.length;
  }

  testWidgets('shows six level cards with bundle totals', (tester) async {
    await pumpLevels(tester);
    for (final level in cefrLevels) {
      expect(find.textContaining('$level: '), findsOneWidget);
    }
    // Totals come from meta, not from copy.
    final a1 = services.dictionary.levelCounts['A1']!;
    expect(find.textContaining('A1: $a1'), findsOneWidget);
    // Before any toggle, every level's Инбокс receipt reads zero.
    expect(
      find.textContaining(l10n.levelsInbox(0)),
      findsNWidgets(cefrLevels.length),
    );
    await shutdown(tester);
  });

  testWidgets('toggling a level fills the Инбокс and reports it', (
    tester,
  ) async {
    await pumpLevels(tester);
    await tester.tap(find.byKey(const ValueKey('level-A1')));
    await frames(tester);

    final settings = await services.settings.read();
    expect(SettingsRepository.enabledLevelsOf(settings), {'A1'});
    final inboxCount = await unitCountWithStatus(UnitStatus.inbox);
    expect(inboxCount, greaterThan(0));
    expect(
      await unitCountWithStatus(UnitStatus.active),
      0,
      reason: 'nothing enters SRS without a decision — no exceptions left',
    );
    expect(
      find.text(l10n.levelsImported('A1', l10n.wordsCount(inboxCount))),
      findsOneWidget,
    );
    await shutdown(tester);
  });

  testWidgets('disabling a level empties its untriaged words', (tester) async {
    await pumpLevels(tester);
    await tester.tap(find.byKey(const ValueKey('level-A1')));
    await frames(tester);
    final imported = await unitCountWithStatus(UnitStatus.inbox);
    expect(imported, greaterThan(0));

    await tester.tap(find.byKey(const ValueKey('level-A1')));
    await frames(tester);

    expect(await unitCountWithStatus(UnitStatus.inbox), 0);
    expect(
      find.text(l10n.levelsRemoved('A1', l10n.wordsCount(imported))),
      findsOneWidget,
    );
    await shutdown(tester);
  });

  testWidgets(
    'popping the route mid-import does not throw, and the import finishes',
    (tester) async {
      // Parked on `gate`: the import is still in flight when the route
      // holding this screen is popped underneath it.
      final gate = Completer<void>();
      final gated = await PalabraServices.wire(
        db: db,
        dictionary: dictionary,
        databasePath: p.join(scratch.path, 'palabra-gated.sqlite'),
        clock: FixedClock(DateTime.utc(2026, 8, 14, 9)),
        importLevel: (level, {onProgress}) async {
          await gate.future;
          return LevelImportService(
            db,
            dictionary,
          ).importLevel(level, onProgress: onProgress);
        },
      );
      await pumpPushedLevels(tester, scope: gated);
      final levelsElement = tester.element(find.byType(LevelsScreen));

      await tester.tap(find.byKey(const ValueKey('level-A1')));
      await tester.pump();
      Navigator.of(levelsElement).pop();
      // Let the pop's route transition finish disposing the popped screen —
      // `mounted` must already be false before the import resumes.
      await frames(tester, count: 5);
      gate.complete();
      await frames(tester);

      expect(tester.takeException(), isNull);
      final settings = await gated.settings.read();
      expect(SettingsRepository.enabledLevelsOf(settings), contains('A1'));
      expect(await unitCountWithStatus(UnitStatus.inbox), greaterThan(0));
      await shutdown(tester);
    },
  );

  testWidgets(
    'a failing import rolls back the checkbox and settings, mounted',
    (tester) async {
      final failing = await PalabraServices.wire(
        db: db,
        dictionary: dictionary,
        databasePath: p.join(scratch.path, 'palabra-failing.sqlite'),
        clock: FixedClock(DateTime.utc(2026, 8, 14, 9)),
        importLevel: (level, {onProgress}) async =>
            throw Exception('import failed'),
      );
      await pumpLevels(tester, scope: failing);

      await tester.tap(find.byKey(const ValueKey('level-A1')));
      await frames(tester);

      final checkbox = tester.widget<CheckboxListTile>(
        find.byKey(const ValueKey('level-A1')),
      );
      expect(checkbox.value, isFalse);
      final settings = await failing.settings.read();
      expect(SettingsRepository.enabledLevelsOf(settings), isEmpty);
      expect(find.text(l10n.errorTitle), findsOneWidget);
      await shutdown(tester);
    },
  );

  testWidgets('a failing import rolls back settings when the screen is gone', (
    tester,
  ) async {
    final gate = Completer<void>();
    final failingLate = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      databasePath: p.join(scratch.path, 'palabra-failing-late.sqlite'),
      clock: FixedClock(DateTime.utc(2026, 8, 14, 9)),
      importLevel: (level, {onProgress}) async {
        await gate.future;
        return LevelImportService(
          db,
          dictionary,
        ).importLevel(level, onProgress: onProgress);
      },
    );
    await pumpPushedLevels(tester, scope: failingLate);
    final levelsElement = tester.element(find.byType(LevelsScreen));

    await tester.tap(find.byKey(const ValueKey('level-A1')));
    await tester.pump();
    Navigator.of(levelsElement).pop();
    await frames(tester, count: 5);
    gate.completeError(Exception('import failed'));
    await frames(tester);

    expect(tester.takeException(), isNull);
    final settings = await failingLate.settings.read();
    expect(
      SettingsRepository.enabledLevelsOf(settings),
      isEmpty,
      reason: 'the rollback ran without a mounted widget to guard it',
    );
    await shutdown(tester);
  });

  testWidgets('the provenance line is on screen', (tester) async {
    await pumpLevels(tester);
    // Six checkboxes plus the hint and progress lines overflow the default
    // test viewport, so the ListView never builds the final line until
    // scrolled — it is a real `ListView`, not a fixed-height list, and this
    // is exactly the lazy-build behaviour production users see if they
    // scroll for it.
    await tester.scrollUntilVisible(find.text(l10n.levelsProvenance), 300);
    expect(find.text(l10n.levelsProvenance), findsOneWidget);
    await shutdown(tester);
  });
}
