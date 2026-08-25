import 'dart:async';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'data/backup/archive_service.dart';
import 'data/capture_repository.dart';
import 'data/db/app_database.dart';
import 'data/dictionary/bundled_dictionary.dart';
import 'data/editing_repository.dart';
import 'data/review_repository.dart';
import 'data/seed/level_import_runner.dart';
import 'data/seed/level_import_service.dart';
import 'data/seed/seed_import_runner.dart';
import 'data/seed/seed_importer.dart';
import 'data/settings_repository.dart';
import 'data/triage_repository.dart';
import 'data/vocabulary_repository.dart';
import 'diagnostics/error_log.dart';
import 'domain/enrichment/enrichment_provider.dart';
import 'domain/enrichment/local_dictionary_provider.dart';
import 'domain/promotion/introduction_scheduler.dart';
import 'domain/promotion/promotion_service.dart';
import 'domain/speech/tts_service.dart';
import 'domain/srs/palabra_scheduler.dart';
import 'domain/time/clock.dart';
import 'features/boot/boot_failure_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/shell/home_shell.dart';
import 'l10n/generated/app_localizations.dart';
import 'platform/backup_exclusion.dart';
import 'theme/palabra_theme.dart';

/// One seed import, however it is executed.
///
/// The signature is `SeedImportRunner.run`'s, and it exists as a type so the
/// isolate hop can be swapped for a direct [SeedImporter] call. That is not a
/// test convenience bolted on: `computeWithDatabase` cannot serialise an
/// in-memory database, so anything that goes through the runner is untestable
/// against `AppDatabase.memory()`, and the onboarding screen is the one screen
/// whose whole job is to run an import.
typedef SeedImportCall = Future<SeedImportResult> Function({
  required int fromRankExclusive,
  required int toRankInclusive,
  SeedImportProgress? onProgress,
});

/// One level import, however it is executed.
///
/// A typedef for the same reason [SeedImportCall] is one: the isolate hop
/// cannot run against `AppDatabase.memory()`, so tests swap in
/// [LevelImportService.importLevel] directly.
typedef LevelImportCall = Future<LevelImportResult> Function(
  String level, {
  LevelImportProgress? onProgress,
});

/// Everything the app needs, wired once at startup.
///
/// This is the ONLY place the service graph is constructed, and the graph is
/// deliberately explicit rather than a service locator: with one developer and
/// no DI framework, a list of fields is the shortest path from "what does the
/// Inbox use" to the answer.
///
/// Three things are worth knowing before adding to it.
///
/// **One [Clock], injected everywhere.** Every repository takes it, and
/// [PalabraScheduler] is the only thing that reads a day cutoff, so a test can
/// move time and the whole graph moves with it. Nothing below may call
/// `DateTime.now()`.
///
/// **The exercise stack is absent on purpose.** `DistractorPool` and
/// `ExerciseBuilder` are built lazily by `ReviewSessionController.start()` —
/// they cost ~30ms of sqlite reads that the capture screen does not need at
/// launch, and keeping them out is what stops this file from needing a second
/// edit for the review feature.
///
/// **`BundleSyncService` is absent too**, and that is a decision rather than an
/// omission: the example backfill it would have done is folded into the v1→v2
/// migration (correction B6). A new bundle only ever arrives with a new app
/// version, and a new app version always carries a migration.
class PalabraServices {
  PalabraServices._({
    required this.db,
    required this.dictionary,
    required this.clock,
    required this.settings,
    required this.initialSettings,
    required this.enrichment,
    required this.capture,
    required this.triage,
    required this.vocabulary,
    required this.editing,
    required this.promotion,
    required this.introductionScheduler,
    required this.scheduler,
    required this.review,
    required this.archive,
    required this.tts,
    required this.importSeed,
    required this.levelImport,
    required this.importLevel,
  });

  final AppDatabase db;

  /// The read-only bundle. Never written to; captured words are copied out of
  /// it into [db].
  final BundledDictionary dictionary;

  /// The one source of "now" for the whole graph.
  final Clock clock;

  final SettingsRepository settings;

  /// The settings row as it was at boot.
  ///
  /// Held so the first-run gate can hand it to its `StreamBuilder` as
  /// `initialData`: without it the gate renders an empty frame before the first
  /// event, which is a blank flash on top of every cold start.
  final AppSetting initialSettings;

  final EnrichmentProvider enrichment;
  final CaptureRepository capture;
  final TriageRepository triage;
  final VocabularyRepository vocabulary;
  final EditingRepository editing;
  final PromotionService promotion;
  final IntroductionScheduler introductionScheduler;

  /// The only scheduler, and through it the only day cutoff.
  final PalabraScheduler scheduler;

  final ReviewRepository review;
  final ArchiveService archive;
  final TtsService tts;

  /// Runs a seed slice. See [SeedImportCall].
  final SeedImportCall importSeed;

  /// Imports one CEFR level into the Инбокс. See [LevelImportCall].
  final LevelImportCall importLevel;

  /// Removes an untriaged level's units. Screens call
  /// [LevelImportService.removeLevel] on this directly — there is no
  /// isolate hop for it, since deleting rows already found by id is cheap
  /// enough for the calling isolate.
  final LevelImportService levelImport;

  /// Opens the bundle and the database and wires everything to them.
  ///
  /// Ordered so that the failure a user can actually hit comes first and comes
  /// loudly: [BundledDictionary.open] throws a `StateError` naming the fix when
  /// the shipped bundle is not the shape this build reads, and `BootFailure`
  /// surfaces that message verbatim. Everything after it assumes a readable
  /// bundle.
  static Future<PalabraServices> boot({
    Clock clock = const SystemClock(),
  }) async {
    final dictionary = await BundledDictionary.open();

    // `dictionaryPath` is used for exactly one thing — the v1→v2 migration's
    // example backfill — which is why the bundle has to be open before the
    // database is constructed.
    final db = AppDatabase(dictionaryPath: dictionary.path);

    // `main()` already flagged the Application Support directory, but on a
    // first launch it ran before this copy existed. Re-flagging the two real
    // paths costs one method channel call and makes a fresh install converge on
    // its first launch rather than its second. Fire-and-forget: the cost of
    // failing is wasted iCloud quota, and nothing on screen may wait for it.
    unawaited(
      BackupExclusion.exclude([
        dictionary.path,
        p.join(p.dirname(dictionary.path), 'dictionary.stamp'),
      ]),
    );

    final services = await wire(
      db: db,
      dictionary: dictionary,
      databasePath: await ArchiveService.liveDatabasePath(),
      clock: clock,
    );

    return services;
  }

  /// Builds the graph over an already-open [db] and [dictionary].
  ///
  /// Split out of [boot] because the two halves fail differently: everything
  /// here is pure wiring over handles it is given, so a widget test can drive
  /// the real graph against `AppDatabase.memory()` without `path_provider`, an
  /// asset bundle or a share sheet.
  ///
  /// It is async for one reason: [SettingsRepository.ensureRow]. The settings
  /// row must exist before anything watches it — until it did, every default in
  /// `tables.dart` was theoretical and every reader invented its own fallback —
  /// and [PalabraScheduler] needs two of its values at construction.
  static Future<PalabraServices> wire({
    required AppDatabase db,
    required BundledDictionary dictionary,
    required String databasePath,
    Clock clock = const SystemClock(),
    SeedImportCall? importSeed,
    LevelImportCall? importLevel,
    TtsService? tts,
    ArchiveSharer sharer = const SystemShareSheet(),
  }) async {
    final settings = SettingsRepository(db, clock: clock);
    final row = await settings.ensureRow();

    // `desiredRetention` and `dayCutoffHour` are read once, here. Both are
    // boot-time constants by design: retention is deliberately not exposed in
    // Settings, and moving the day boundary under a running session would make
    // «сегодня» mean two different things inside one app launch.
    final scheduler = PalabraScheduler(
      clock: clock,
      desiredRetention: row.desiredRetention,
      dayCutoffHour: row.dayCutoffHour,
    );

    return PalabraServices._(
      db: db,
      dictionary: dictionary,
      clock: clock,
      settings: settings,
      initialSettings: row,
      enrichment: LocalDictionaryProvider(dictionary),
      capture: CaptureRepository(db, clock: clock),
      triage: TriageRepository(db),
      vocabulary: VocabularyRepository(
        db,
        clock: clock,
        dayCutoffHour: row.dayCutoffHour,
      ),
      editing: EditingRepository(db, clock: clock),
      promotion: PromotionService(db, clock: clock, settings: settings),
      introductionScheduler: IntroductionScheduler(db, clock: clock),
      scheduler: scheduler,
      review: ReviewRepository(db, scheduler: scheduler),
      archive: ArchiveService(
        database: db,
        databasePath: databasePath,
        dictionaryPath: dictionary.path,
        clock: clock,
        sharer: sharer,
      ),
      tts: tts ?? TtsService(),
      importSeed:
          importSeed ??
          SeedImportRunner(db, dictionaryPath: dictionary.path).run,
      levelImport: LevelImportService(db, dictionary, clock: clock),
      importLevel:
          importLevel ??
          LevelImportRunner(db, dictionaryPath: dictionary.path).importLevel,
    );
  }

  /// Folds the write-ahead log back into the database file.
  ///
  /// Called when the app is backgrounded, because that is when a platform
  /// backup runs: a copy taken with a half-written WAL beside it is a database
  /// missing the last session — silently, and only for the user who needed the
  /// backup.
  ///
  /// Never throws. A failed checkpoint costs a slightly stale backup; letting it
  /// propagate out of a lifecycle callback would cost the app.
  Future<void> checkpoint() async {
    try {
      await db.customSelect('PRAGMA wal_checkpoint(TRUNCATE)').get();
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'wal checkpoint');
    }
  }

  /// Closes both databases. For tests and for the backup-restore rebuild.
  Future<void> dispose() async {
    dictionary.dispose();
    await db.close();
  }
}

/// The service graph, in the widget tree.
class AppScope extends InheritedWidget {
  const AppScope({required this.services, required super.child, super.key});

  final PalabraServices services;

  static PalabraServices of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.services;

  @override
  bool updateShouldNotify(AppScope oldWidget) => oldWidget.services != services;
}

/// Rebuilds the service graph from disk, and every screen standing on it.
///
/// Exactly one caller: the backup screen, after a restore. `ArchiveService`
/// closes the live `AppDatabase` before it swaps the file, so from that moment
/// every repository in [PalabraServices] is dead — and so is every pushed route,
/// because `PalabraRoutes._carryScope` captured the graph at push time and hands
/// each route its own copy. Until this existed the only way out was for the user
/// to force-quit the app: on iOS a swipe up and a second swipe up in the app
/// switcher, which is not a gesture the person restoring their only backup can
/// be assumed to know.
///
/// Calling [restart] puts a pending future back under the `FutureBuilder` below,
/// which drops `AppScope` for a frame — and dropping it unmounts the whole
/// `MaterialApp`, including every route holding a dead graph. That is the point,
/// not a side effect: a new scope alone would not reach those routes.
class AppRestart extends InheritedWidget {
  const AppRestart({required this.restart, required super.child, super.key});

  final VoidCallback restart;

  /// Null only when the tree was mounted without [PalabraApp] — a widget test
  /// that pumped one screen. Callers show a fallback rather than a dead button.
  static VoidCallback? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppRestart>()?.restart;

  @override
  bool updateShouldNotify(AppRestart oldWidget) => oldWidget.restart != restart;
}

class PalabraApp extends StatefulWidget {
  const PalabraApp({this.bootstrap, super.key});

  /// Overrides [PalabraServices.boot].
  ///
  /// The real boot reads a Flutter asset and two platform directories, none of
  /// which exist in a widget test — and the boot-failure retry is a path that
  /// has to be tested, because it is the only screen a broken install shows.
  final Future<PalabraServices> Function()? bootstrap;

  @override
  State<PalabraApp> createState() => _PalabraAppState();
}

class _PalabraAppState extends State<PalabraApp> {
  late Future<PalabraServices> _boot = _start();

  Future<PalabraServices> _start() =>
      (widget.bootstrap ?? PalabraServices.boot)();

  /// Re-runs boot. «Попробовать снова» on the failure screen, and [AppRestart].
  ///
  /// A retry is worth having because the two realistic failures here — a
  /// half-written dictionary copy from a launch that was killed mid-write, and
  /// a transient filesystem error — both clear themselves on a second attempt.
  /// The second caller is a finished restore, where the database on disk has
  /// been replaced underneath a service graph that is already closed.
  void _retry() {
    // A block body, not an arrow: an arrow would make the closure RETURN the
    // future it assigns, and `setState` asserts against exactly that (a
    // callback that returns a Future is almost always work that should have
    // been awaited before the state changed).
    setState(() {
      _boot = _start();
    });
  }

  @override
  Widget build(BuildContext context) {
    // Above the `FutureBuilder`, so a restart survives the frame in which
    // `AppScope` and the whole `MaterialApp` under it are gone.
    return AppRestart(restart: _retry, child: _bootGate());
  }

  Widget _bootGate() {
    return FutureBuilder<PalabraServices>(
      future: _boot,
      builder: (context, snapshot) {
        final app = _buildApp(snapshot);
        final services = snapshot.data;

        // AppScope must sit ABOVE MaterialApp, not inside its `home`.
        //
        // MaterialApp builds the root Navigator, and a pushed route is a SIBLING
        // of `home`, not a descendant of it. A scope under `home` is therefore
        // invisible to every route pushed on the root navigator — which is all
        // of them: the word card, the bundle browser, settings, backup,
        // attribution and the review session. `AppScope.of` would return null
        // and each of those screens would crash the moment it opened.
        return services == null
            ? app
            : AppScope(services: services, child: app);
      },
    );
  }

  Widget _buildApp(AsyncSnapshot<PalabraServices> snapshot) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,

      // Without the delegates, Material's OWN strings — the Copy/Paste
      // selection menu on the capture field, dialog buttons, the licence page —
      // render in English inside a Russian UI.
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ru'),

      theme: PalabraTheme.light,
      themeMode: ThemeMode.light,
      // There is no dark theme and this is not an omission: without a
      // `darkTheme` at all, a phone in dark mode gets Material's default dark
      // dialogs, menus and selection toolbars floating over a cream page. See
      // `PalabraTheme.dark`.
      darkTheme: PalabraTheme.light,

      home: Builder(
        builder: (context) {
          final error = snapshot.error;
          if (error != null) {
            return BootFailureScreen(error: error, onRetry: _retry);
          }
          if (snapshot.data == null) {
            // A bare cream page, never a spinner. Boot is well under 100ms, and
            // a loader that flashes for 60ms is worse than nothing — the brief
            // forbids endless loaders and this is where they start.
            return const Scaffold();
          }
          return const FirstRunGate();
        },
      ),
    );
  }
}

/// Chooses between the onboarding screen and the shell, live.
///
/// A stream rather than a one-time read, because the thing it watches changes
/// underneath it: the seed import sets `onboardingSeen` inside its own
/// transaction, so the gate is what turns a finished import into the shell with
/// nothing in between having to know about navigation.
///
/// Public only so the widget test can mount it over an in-memory database
/// without going through [PalabraServices.boot].
class FirstRunGate extends StatelessWidget {
  const FirstRunGate({super.key});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);

    // The one sanctioned `StreamBuilder` outside `PalabraAsync`: the kit's
    // wrapper exists to decide what a LIST shows before its first event, and
    // what this gate must show is nothing at all. `initialData` means there is
    // no such frame anyway — the row was already read at boot.
    return StreamBuilder<AppSetting>(
      stream: services.settings.watch(),
      initialData: services.initialSettings,
      builder: (context, snapshot) {
        final settings = snapshot.data;
        if (settings == null) return const Scaffold();
        return settings.onboardingSeen
            ? const HomeShell()
            : const OnboardingScreen();
      },
    );
  }
}
