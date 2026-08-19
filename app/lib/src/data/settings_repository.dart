import 'package:drift/drift.dart';

import '../domain/conjugation/conjugation_paradigm.dart';
import '../domain/level/cefr_level.dart';
import '../domain/time/clock.dart';
import 'db/app_database.dart';
import 'db/tables.dart';

/// The single row of [AppSettings], and the only thing that writes it.
///
/// Nothing created that row until this class existed, which meant every default
/// in `tables.dart` was theoretical: `watch()` returned an empty stream and
/// every reader had to invent its own fallback. [ensureRow] is called once at
/// boot, before anything subscribes, so the defaults declared in the schema are
/// the defaults the app actually runs on.
class SettingsRepository {
  SettingsRepository(this._db, {this.clock = const SystemClock()});

  final AppDatabase _db;

  /// The one source of "now". Never `DateTime.now()` — see `domain/time/`.
  final Clock clock;

  /// A fixed primary key rather than a UUID.
  ///
  /// The table inherits [SyncReadyTable] because every table does, but there is
  /// exactly one settings row per device and there always will be. A generated
  /// id would let a bug create a second one, and then "the settings" would
  /// depend on which row a query happened to return first.
  static const rowId = 'app-settings';

  /// Creates the settings row if it is missing. Idempotent; call it at boot.
  Future<AppSetting> ensureRow() async {
    final existing = await _read();
    if (existing != null) return existing;

    final now = clock.nowMs();
    await _db
        .into(_db.appSettings)
        .insert(
          AppSettingsCompanion.insert(
            id: rowId,
            createdAt: now,
            updatedAt: now,
          ),
          // Two boots racing (a hot restart while the first is still opening
          // the database) must not throw on the primary key.
          mode: InsertMode.insertOrIgnore,
        );

    // Re-read rather than construct: the row that exists now is the one with
    // the schema's defaults applied, which is the whole point of not writing
    // them here.
    return (await _read())!;
  }

  /// The live settings. Emits on every change, including from another screen.
  ///
  /// Falls back to a schema-default row if [ensureRow] has somehow not run, so
  /// a subscriber can never be left with no settings at all.
  Stream<AppSetting> watch() =>
      (_db.select(_db.appSettings)..where((s) => s.id.equals(rowId)))
          .watchSingleOrNull()
          .asyncMap((row) async => row ?? await ensureRow());

  /// One read, for code that is not a widget.
  Future<AppSetting> read() async => await _read() ?? await ensureRow();

  Future<AppSetting?> _read() => (_db.select(
    _db.appSettings,
  )..where((s) => s.id.equals(rowId))).getSingleOrNull();

  /// Which exercise type to drill. Null is **mix mode**, the default.
  Future<void> setReviewExerciseType(ExerciseType? value) =>
      _write(AppSettingsCompanion(reviewExerciseType: Value(value)));

  Future<void> setOnboardingSeen({required bool value}) =>
      _write(AppSettingsCompanion(onboardingSeen: Value(value)));

  /// The seed high-water mark. A RANK, not a count — the empty-gloss lemmas the
  /// importer skips leave a gap, and topping up must not re-offer them.
  Future<void> setSeedImportedRank(int value) =>
      _write(AppSettingsCompanion(seedImportedRank: Value(value)));

  /// How many units may be introduced per review day (default 10).
  Future<void> setDailyNewUnitLimit(int value) =>
      _write(AppSettingsCompanion(dailyNewUnitLimit: Value(value)));

  /// How many review-state units one session may hold (default 40).
  Future<void> setDailyReviewLimit(int value) =>
      _write(AppSettingsCompanion(dailyReviewLimit: Value(value)));

  /// Local hour at which one review day becomes the next (default 4).
  Future<void> setDayCutoffHour(int value) =>
      _write(AppSettingsCompanion(dayCutoffHour: Value(value)));

  Future<void> setLeechThreshold(int value) =>
      _write(AppSettingsCompanion(leechThreshold: Value(value)));

  /// Stored, deliberately not exposed in the Settings UI: it is the one knob a
  /// user can quietly wreck their own schedule with. Keeping the setter means
  /// surfacing it later is a UI decision, not a migration.
  Future<void> setDesiredRetention(double value) =>
      _write(AppSettingsCompanion(desiredRetention: Value(value)));

  /// What the conjugation mode drills, as the user last left the picker.
  ///
  /// Stored as the enum NAMES rather than their indices: a `ConjugationTense`
  /// added in the middle of the list would silently re-point every stored index
  /// at a different tense, and the user would open the picker to find they had
  /// apparently chosen the subjunctive.
  Future<void> setConjugationFilter(ConjugationDrillFilter filter) => _write(
    AppSettingsCompanion(
      conjugationTenses: Value(
        filter.tenses.map((tense) => tense.name).join(','),
      ),
      conjugationIrregularOnly: Value(filter.irregularOnly),
    ),
  );

  /// The stored filter, or the defaults when the picker has never been opened.
  ///
  /// An empty column means «never chosen» — see `AppSettings.conjugationTenses`
  /// for why it is not pre-filled. Unknown names are dropped rather than thrown
  /// on: a name written by a newer build and read by an older one is a tense
  /// this build has no entry for, and losing one selection is better than
  /// refusing to open the mode.
  static ConjugationDrillFilter conjugationFilterOf(AppSetting settings) {
    final stored = settings.conjugationTenses.trim();
    if (stored.isEmpty) {
      return ConjugationDrillFilter(
        tenses: ConjugationDrillFilter.defaults().tenses,
        irregularOnly: settings.conjugationIrregularOnly,
      );
    }
    final byName = {
      for (final tense in ConjugationTense.values) tense.name: tense,
    };
    return ConjugationDrillFilter(
      tenses: {
        for (final name in stored.split(',')) ?byName[name.trim()],
      },
      irregularOnly: settings.conjugationIrregularOnly,
    );
  }

  /// Stamped after a successful export. Shown next to the export button: with
  /// no server and no sync, the date of the last copy is the most honest number
  /// the app can display.
  Future<void> setLastExportAt(int? value) =>
      _write(AppSettingsCompanion(lastExportAt: Value(value)));

  /// Which catalog levels feed the introduction queue.
  ///
  /// Stored as a comma-separated list of CEFR codes in curriculum order —
  /// canonical, so two saves of the same set are byte-identical and the
  /// settings stream does not emit for a no-op toggle-and-back.
  Future<void> setEnabledLevels(Set<String> levels) => _write(
    AppSettingsCompanion(
      enabledLevels: Value(
        [
          for (final level in cefrLevels)
            if (levels.contains(level)) level,
        ].join(','),
      ),
    ),
  );

  /// The stored level set. Unknown codes are dropped rather than thrown on —
  /// the same rule as [conjugationFilterOf]: a code written by a newer build
  /// is a level this build has no entry for, and losing one toggle is better
  /// than refusing to boot.
  static Set<String> enabledLevelsOf(AppSetting settings) {
    final stored = settings.enabledLevels.trim();
    if (stored.isEmpty) return const {};
    return {
      for (final code in stored.split(','))
        if (cefrLevels.contains(code.trim())) code.trim(),
    };
  }

  Future<void> _write(AppSettingsCompanion changes) async {
    await ensureRow();
    await (_db.update(_db.appSettings)..where((s) => s.id.equals(rowId))).write(
      changes.copyWith(updatedAt: Value(clock.nowMs())),
    );
  }
}
