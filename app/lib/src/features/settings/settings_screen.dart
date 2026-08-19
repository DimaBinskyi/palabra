import 'dart:async';

import 'package:drift/drift.dart' hide Column, Table;
import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/backup/archive_service.dart';
import '../../data/db/app_database.dart';
import '../../data/db/tables.dart' show ExerciseType;
import '../../data/dictionary/bundled_dictionary.dart';
import '../../diagnostics/error_log.dart';
import '../../domain/text/gloss_text.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../navigation/palabra_routes.dart';
import '../../theme/palabra_colors.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_async.dart';
import '../../ui/palabra_empty_state.dart';
import '../../ui/palabra_messenger.dart';
import '../../ui/palabra_scaffold.dart';
import '../../ui/spanish_text.dart';
import '../levels/levels_screen.dart';
import 'backup_screen.dart';
import 'error_log_screen.dart';

/// Settings, opening with the trade-off said out loud.
///
/// The first thing on this screen is not a control. It is the sentence «Все ваши
/// слова хранятся только на этом устройстве. Ни один байт не уходит в сеть.
/// Резервная копия — на вас.», and directly under it the export button and the
/// date of the last copy. The product's promise is a quiet archive; the honest
/// truth is that the archive dies with the phone. Stating that plainly NEXT TO
/// THE FIX is what turns the biggest structural weakness into the strongest
/// trust signal — a one-time scary modal alarms and is then dismissed forever,
/// and saying nothing leaves a total, silent failure mode.
///
/// **What is deliberately absent, and why, so nobody adds it back:**
///
/// `desiredRetention` — stored at 0.9, no slider. It silently doubles or halves
/// the daily workload and there is no way to present that trade-off honestly in
/// one row; a user who drags it to 0.97 has tripled their reviews and will read
/// that as the app breaking.
///
/// A dark-mode toggle, notifications, and any statistics dashboard. The first
/// has no dark theme behind it by design; the second is the interruption the
/// brief forbids; the third is the scoreboard this product is not.
///
/// The overdue count appears NOWHERE — not here, not on a badge, not in a
/// summary. It has no API in this app and never will.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  /// Introductions per review day. The default is 10.
  ///
  /// Discrete choices rather than a slider: the difference between 12 and 13 is
  /// meaningless and a slider invites the user to hunt for it, while the
  /// difference between 5 and 20 is a month of pace.
  static const newPerDayChoices = <int>[5, 10, 15, 20, 30, 50];

  /// Review-state units admitted to one session. The default is 40.
  ///
  /// The other, independent knob: without it three weeks away produces a session
  /// nobody starts. Fresh introductions are additive and bounded separately, so
  /// the largest session this pair can produce is about fifty cards.
  static const perSessionChoices = <int>[20, 30, 40, 60, 100];

  /// The modes offered, `null` first for the default mix.
  ///
  /// `mcProduction` is absent on purpose and is not an omission: it is the
  /// easier sibling of `typedProduction` that the selector falls back to inside
  /// the mix and after a wrong answer, and offering "ru→es, but multiple choice"
  /// as a mode the user picks would be asking them to choose a difficulty they
  /// have no way to judge. Every type still reachable in the default mix.
  static const modes = <ExerciseType?>[
    null,
    ExerciseType.mcRecognition,
    ExerciseType.typedProduction,
    ExerciseType.cloze,
    // `conjugationDrill` is deliberately absent. It could serve nothing here:
    // `ReviewQueue` filters conjugation units out of every ordinary session, so
    // pinning this mode produced an empty screen and a «пропущено» count.
    // Conjugation has its own mode, with its own tense picker.
    ExerciseType.listening,
  ];

  /// How many words a top-up adds. Matches the first-run slice.
  static const seedStep = 500;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  PalabraServices? _services;
  Stream<AppSetting>? _settings;

  /// `dayOffset -> units queued`, from `IntroductionScheduler.queuePreview`.
  Map<int, int> _queue = const {};
  int _queued = 0;

  /// False until the probe answers, and false forever if it answers no.
  ///
  /// Starting pessimistic is the point: a speaker button that does nothing is
  /// worse than no button, so the row appears only once a Spanish voice is known
  /// to exist rather than appearing and then vanishing.
  bool _ttsAvailable = false;

  bool _busy = false;
  int _seedDone = 0;
  int _seedTotal = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (identical(services, _services)) return;
    _services = services;
    _settings = services.settings.watch();
    unawaited(_loadQueue());
    unawaited(_probeTts(services));
  }

  /// The day cutoff, read once.
  ///
  /// It is a boot-time constant everywhere else in the graph — `PalabraScheduler`
  /// takes it at construction — and moving it under a running app would make
  /// «сегодня» mean two different things inside one launch. Settings does not
  /// expose it, so the boot value is the only value.
  int get _cutoffHour => _services!.initialSettings.dayCutoffHour;

  Future<void> _probeTts(PalabraServices services) async {
    final available = await services.tts.isAvailable;
    if (!mounted) return;
    setState(() => _ttsAvailable = available);
  }

  /// Refreshes the introduction histogram.
  ///
  /// Imperative rather than a watched stream because `queuePreview` buckets in
  /// Dart over every queued unit: it is a read worth doing when the screen opens
  /// and when something moves the queue, and not one worth re-running on every
  /// unrelated write to `learning_units`.
  Future<void> _loadQueue() async {
    final services = _services;
    if (services == null) return;
    try {
      final histogram = await services.introductionScheduler.queuePreview(
        cutoffHour: _cutoffHour,
      );
      final queued = await services.introductionScheduler.queuedCount();
      if (!mounted) return;
      setState(() {
        _queue = histogram;
        _queued = queued;
      });
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'queue preview');
    }
  }

  /// The one-tap fix, directly under the sentence that admits the problem.
  ///
  /// Guarded by [_busy] rather than fired per tap: `VACUUM INTO` plus a zip of
  /// the whole database is the slowest thing this screen does, and two overlapping
  /// exports would write the same file from two places at once.
  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await BackupActions.export(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // --- pacing ---------------------------------------------------------------

  /// Writes the new introduction budget and offers to re-lay the queue.
  ///
  /// Offered, never forced. Someone who drops 20/day to 5 has just asked for a
  /// queue four times as long, and leaving the old positions in place would
  /// ignore the request they made — but a rebalance also moves dates the user
  /// may have planned around, so it is their call. It is legal at all only
  /// because a fresh unit's `due_at` is a queue POSITION and not a schedule:
  /// nothing has been learned yet, so there is no memory to corrupt.
  Future<void> _setNewPerDay(int value) async {
    final services = _services;
    if (services == null || _busy) return;
    await services.settings.setDailyNewUnitLimit(value);
    await _loadQueue();
    if (!mounted || _queued == 0) return;

    final l10n = AppLocalizations.of(context);
    final rebalance = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        // One sentence, deliberately NOT `scrollable` the way [_showHowItWorks]
        // had to become: measured at 3x on a 375pt screen it is four lines and
        // both answers stay on the phone, and T8 fails if that ever stops being
        // true.
        content: Text(l10n.settingsRebalanceOffer),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.settingsRebalance),
          ),
        ],
      ),
    );
    if (rebalance != true || !mounted) return;

    await services.introductionScheduler.rebalance(
      dailyLimit: value,
      cutoffHour: _cutoffHour,
    );
    await _loadQueue();
    if (!mounted) return;
    PalabraMessenger.show(context, l10n.settingsRebalanceDone);
  }

  // --- the textbook seed ----------------------------------------------------

  /// Imports `(alreadyImported, toRank]` — a top-up, never a re-import.
  ///
  /// `seedImportedRank` is a RANK high-water mark rather than a count, which is
  /// what makes this exact: the empty-gloss lemmas the importer skips leave gaps
  /// in the rank space, and counting words instead would re-offer them forever.
  /// The importer moves the mark itself, inside the same transaction as the
  /// rows, so an import that half-committed cannot exist.
  Future<void> _importSeed(int fromRank, int toRank) async {
    final services = _services;
    if (services == null || _busy) return;
    setState(() {
      _busy = true;
      _seedDone = 0;
      _seedTotal = 0;
    });

    try {
      await services.importSeed(
        fromRankExclusive: fromRank,
        toRankInclusive: toRank,
        onProgress: (done, total) {
          if (!mounted) return;
          setState(() {
            _seedDone = done;
            _seedTotal = total;
          });
        },
      );
      await _loadQueue();
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'seed top-up');
      if (!mounted) return;
      PalabraMessenger.show(context, AppLocalizations.of(context).errorTitle);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _seedTotal = 0;
        });
      }
    }
  }

  // --- diagnostics ----------------------------------------------------------

  /// The loop, restated. Same four lines the first-run screen shows.
  ///
  /// Deliberately the SAME strings rather than a second explanation: a product
  /// that describes itself two different ways in two places has no description
  /// at all, and this is the one users come back to after a month away.
  Future<void> _showHowItWorks() {
    final l10n = AppLocalizations.of(context);
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        // Scrollable, because this dialog holds four full sentences and an
        // `AlertDialog` does NOT scroll its content by default. Measured on an
        // iPhone SE at the largest accessibility text size iOS offers: the
        // `Column` overflowed its box by 643 and then by 1882 pixels, and the
        // last line — the one that states the offline promise — ended 1697pt
        // below the bottom of a 667pt screen with no scrollable anywhere to
        // bring it back. The user could still close the dialog and could never
        // read it. Same fix, same reason, as `_ReplaceConfirmation` in
        // `backup_screen.dart`; T8 in `settings_flow_test.dart` measures it.
        scrollable: true,
        title: Text(l10n.settingsHowItWorks),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final line in [
              l10n.onboardingLoopCatch,
              l10n.onboardingLoopTriage,
              l10n.onboardingLoopReturn,
              l10n.onboardingLoopOffline,
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: PalabraSpacing.sm),
                child: Text(line, style: PalabraTypography.gloss),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.actionClose),
          ),
        ],
      ),
    );
  }

  // --- build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final services = AppScope.of(context);

    return PalabraScreen(
      title: l10n.settingsTitle,
      gutter: false,
      child: PalabraAsync<AppSetting>(
        stream: _settings!,
        // The row was already read at boot, so this screen never renders a
        // frame without its own values in it.
        initialData: services.initialSettings,
        builder: (context, settings) => ListView(
          padding: const EdgeInsets.only(bottom: PalabraSpacing.xxl),
          children: [
            _honesty(context, l10n, settings),
            _review(l10n, services, settings),
            _levels(context, l10n),
            _data(context, l10n, services, settings),
            _about(context, l10n, services),
          ],
        ),
      ),
    );
  }

  /// The trade-off, the fix, and the date. In that order, above everything.
  Widget _honesty(
    BuildContext context,
    AppLocalizations l10n,
    AppSetting settings,
  ) {
    final lastExport = settings.lastExportAt;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PalabraSpacing.gutter,
        PalabraSpacing.lg,
        PalabraSpacing.gutter,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.settingsHonesty, style: PalabraTypography.gloss),
          const SizedBox(height: PalabraSpacing.lg),
          FilledButton(
            onPressed: _busy ? null : () => unawaited(_export()),
            child: Text(l10n.settingsExport),
          ),
          const SizedBox(height: PalabraSpacing.sm),
          Text(
            lastExport == null
                ? l10n.settingsNeverExported
                : l10n.settingsLastExport(
                    DateTime.fromMillisecondsSinceEpoch(lastExport),
                  ),
            style: PalabraTypography.label,
          ),
        ],
      ),
    );
  }

  Widget _review(
    AppLocalizations l10n,
    PalabraServices services,
    AppSetting settings,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _group(l10n.settingsGroupReview),

        _Choices<int>(
          label: l10n.settingsNewPerDay,
          values: SettingsScreen.newPerDayChoices,
          selected: settings.dailyNewUnitLimit,
          labelOf: (value) => '$value',
          onSelected: _setNewPerDay,
        ),
        if (_queued > 0) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PalabraSpacing.gutter,
              PalabraSpacing.md,
              PalabraSpacing.gutter,
              0,
            ),
            child: PalabraSectionLabel(
              l10n.settingsQueuePreviewTitle,
              trailing: Text(
                l10n.wordsCount(_queued),
                style: PalabraTypography.numeric,
              ),
            ),
          ),
          _QueueHistogram(days: _queue),
        ],

        _Choices<int>(
          label: l10n.settingsPerSession,
          values: SettingsScreen.perSessionChoices,
          selected: settings.dailyReviewLimit,
          labelOf: (value) => '$value',
          onSelected: services.settings.setDailyReviewLimit,
        ),

        // «Учить формы presente при добавлении» used to sit here. It went with
        // the promotion cascade: conjugation units are created lazily by the
        // conjugation mode now, so there is no longer a moment for this switch
        // to be about. The `auto_conjugation_on_promote` column stays in the
        // schema, unread — dropping a column is a table rewrite, and this one
        // costs a byte.

        _Choices<ExerciseType?>(
          label: l10n.settingsDefaultMode,
          // Listening is the one type that can reach the network — through the
          // system voice, on some Android engines — so it is offered ONLY when
          // a voice is actually installed, and never as part of the mix.
          values: [
            for (final mode in SettingsScreen.modes)
              if (mode != ExerciseType.listening || _ttsAvailable) mode,
          ],
          selected: settings.reviewExerciseType,
          labelOf: (mode) => _modeLabel(l10n, mode),
          onSelected: services.settings.setReviewExerciseType,
        ),

        // Hidden entirely — not disabled — when the phone has no Spanish voice.
        //
        // A stacked Column and NOT a `ListTile` with a `trailing` button.
        // `ListTile` lays its title and its trailing out side by side on one
        // line whatever the text scale is, and at the accessibility sizes iOS
        // actually offers, «Проверить голос» alone is wider than the phone —
        // at which point `_RenderListTile` leaves the tile unsized and the
        // WHOLE settings screen fails to lay out, paint and build semantics,
        // on every frame. Measured at 3x on a 375pt screen: 22 exceptions and
        // a page the user cannot read. The same rule holds for every row on
        // this screen: the label sits above its control, never beside it.
        if (_ttsAvailable)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PalabraSpacing.gutter,
              PalabraSpacing.md,
              PalabraSpacing.gutter,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.settingsTts,
                  style: PalabraTypography.textTheme.titleMedium,
                ),
                // The resolved tag, verbatim: "es-MX" is the difference between
                // thinking the feature is broken and knowing which voice the
                // phone chose. Not a translated string — a language tag.
                if (services.tts.language != null)
                  Text(
                    services.tts.language!,
                    style: PalabraTypography.numeric,
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () =>
                        unawaited(services.tts.speak(l10n.settingsTtsSample)),
                    child: Text(l10n.settingsTtsTest),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// The catalog channel's entry point, ABOVE the legacy textbook seed: this
  /// is where the app now sends someone who wants more words, and it has to
  /// outrank the demoted flow rather than sit below it.
  Widget _levels(BuildContext context, AppLocalizations l10n) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _group(l10n.levelsTitle),
      ListTile(
        key: const ValueKey('settings-levels'),
        title: Text(l10n.settingsLevelsRow),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _push(context, const LevelsScreen()),
      ),
    ],
  );

  Widget _data(
    BuildContext context,
    AppLocalizations l10n,
    PalabraServices services,
    AppSetting settings,
  ) {
    // From the bundle's own manifest, never a constant: a rebuilt bundle must
    // change every number this screen states without anybody remembering to.
    // `seed_lemmas`, NOT `lemmas`: since bundle v3, `lemmas` counts the whole
    // CEFR catalog, while this progress bar is over the frozen textbook seed
    // `seedImportedRank` actually walks.
    final total =
        int.tryParse(services.dictionary.meta['seed_lemmas'] ?? '') ?? 0;
    final imported = settings.seedImportedRank;
    final remaining = total - imported;
    final step = remaining < SettingsScreen.seedStep
        ? remaining
        : SettingsScreen.seedStep;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Demoted to legacy, not removed: `_levels` above is where new words
        // come from now, and this heading says so rather than pretending the
        // seed is still the answer to "Данные".
        _group(l10n.settingsSeedLegacy),

        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: PalabraSpacing.gutter,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                // A rank, read as a count. They agree except for the handful of
                // lemmas with no usable gloss that the importer skips, and the
                // rank is what «добавить ещё 500» actually operates on — so this
                // line describes the button under it rather than a second
                // number that would drift away from it.
                l10n.settingsSeedProgress(imported, total),
                style: PalabraTypography.gloss,
              ),
              const SizedBox(height: PalabraSpacing.sm),
              if (remaining <= 0)
                Text(
                  l10n.settingsSeedAllImported,
                  style: PalabraTypography.label,
                )
              else
                Wrap(
                  spacing: PalabraSpacing.sm,
                  children: [
                    OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => _importSeed(imported, imported + step),
                      child: Text(l10n.settingsSeedAddMore(step)),
                    ),
                    OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => _importSeed(imported, total),
                      child: Text(l10n.settingsSeedAddAll),
                    ),
                  ],
                ),
              if (_busy && _seedTotal > 0) ...[
                const SizedBox(height: PalabraSpacing.sm),
                // Determinate, always: «импортируем…» over a spinner is the same
                // screen for two seconds and for twenty, and «добавить все» from
                // a standing start really is an order of magnitude longer.
                Text(
                  l10n.onboardingImporting(_seedDone, _seedTotal),
                  style: PalabraTypography.label,
                ),
                const SizedBox(height: PalabraSpacing.xs),
                LinearProgressIndicator(value: _seedDone / _seedTotal),
              ],
            ],
          ),
        ),

        // The rows below are general data management, not about the seed:
        // "Данные" is their own heading now that the seed has its own above.
        _group(l10n.settingsGroupData),
        ListTile(
          title: Text(l10n.settingsRemovedWords),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const _RemovedWordsScreen()),
        ),
        ListTile(
          title: Text(l10n.settingsKnownWords),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const _KnownWordsScreen()),
        ),
        ListTile(
          title: Text(l10n.settingsRestore),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => PalabraRoutes.backup(context),
        ),
      ],
    );
  }

  Widget _about(
    BuildContext context,
    AppLocalizations l10n,
    PalabraServices services,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _group(l10n.settingsGroupAbout),
        ListTile(
          title: Text(l10n.settingsAttribution),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => PalabraRoutes.attribution(context),
        ),
        ListTile(
          title: Text(l10n.settingsPackageLicenses),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => PalabraRoutes.licenses(context),
        ),
        ListTile(
          title: Text(l10n.settingsHowItWorks),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => unawaited(_showHowItWorks()),
        ),
        // A screen, not a bare «Отправить отчёт» button. The log is the only
        // file this app will ever ask the user to send anywhere, and asking
        // them to send it unread — from the product whose loudest promise is
        // that nothing leaves the device — is the wrong order. It also puts
        // «Очистить журнал» somewhere: `ErrorLog.clear` existed and nothing
        // called it.
        ListTile(
          title: Text(l10n.settingsErrorLog),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const ErrorLogScreen()),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            PalabraSpacing.gutter,
            PalabraSpacing.md,
            PalabraSpacing.gutter,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.settingsAppVersion(ArchiveService.currentAppVersion),
                style: PalabraTypography.label,
              ),
              Text(
                l10n.settingsDictionaryVersion(
                  '${BundledDictionary.bundleVersion}',
                ),
                style: PalabraTypography.label,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _group(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(
      PalabraSpacing.gutter,
      PalabraSpacing.xxl,
      PalabraSpacing.gutter,
      0,
    ),
    child: PalabraSectionLabel(label),
  );

  /// Sub-screens of Settings, pushed on the root navigator like every other
  /// deep route: they must cover the tab bar for the same reason the rest do.
  static Future<void> _push(BuildContext context, Widget screen) =>
      Navigator.of(
        context,
        rootNavigator: true,
      ).push<void>(MaterialPageRoute<void>(builder: (context) => screen));

  static String _modeLabel(AppLocalizations l10n, ExerciseType? mode) =>
      switch (mode) {
        null => l10n.reviewModeMix,
        ExerciseType.mcRecognition => l10n.reviewModeRecognition,
        ExerciseType.mcProduction ||
        ExerciseType.typedProduction => l10n.reviewModeProduction,
        ExerciseType.cloze => l10n.reviewModeCloze,
        ExerciseType.conjugationDrill => l10n.reviewModeConjugation,
        ExerciseType.listening => l10n.reviewModeListening,
      };
}

/// A labelled row of mutually exclusive choices.
///
/// Chips rather than a dropdown or a slider: every option is on screen, so the
/// user compares them instead of discovering them one at a time, and the current
/// value is readable without opening anything.
class _Choices<T> extends StatelessWidget {
  const _Choices({
    required this.label,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });

  final String label;
  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final void Function(T value) onSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      PalabraSpacing.gutter,
      PalabraSpacing.md,
      PalabraSpacing.gutter,
      0,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: PalabraTypography.textTheme.titleMedium),
        const SizedBox(height: PalabraSpacing.sm),
        Wrap(
          spacing: PalabraSpacing.sm,
          runSpacing: PalabraSpacing.sm,
          children: [
            for (final value in values)
              ChoiceChip(
                label: Text(labelOf(value)),
                selected: value == selected,
                // Re-tapping the current choice does nothing: `onSelected`
                // fires with `false` on deselect, and a settings row with no
                // value chosen is not a state this app has.
                onSelected: (chosen) {
                  if (chosen) onSelected(value);
                },
              ),
          ],
        ),
      ],
    ),
  );
}

/// The introduction queue, as a shape.
///
/// Bars, no axis, no numbers, no legend: this exists to answer «what does
/// changing the daily limit do to my pace», which is a question about the
/// silhouette. It is emphatically NOT a progress bar — nothing here fills up,
/// and a day with nothing queued draws a hairline rather than disappearing, so
/// gaps in the queue read as gaps.
class _QueueHistogram extends StatelessWidget {
  const _QueueHistogram({required this.days});

  /// How many days the bars cover. Two weeks: far enough to see the pace, near
  /// enough that each bar is still a day the user can picture.
  static const span = 14;

  /// `dayOffset -> units`, sparse, from `IntroductionScheduler.queuePreview`.
  final Map<int, int> days;

  @override
  Widget build(BuildContext context) {
    var peak = 1;
    for (var day = 0; day < span; day++) {
      final count = days[day] ?? 0;
      if (count > peak) peak = count;
    }

    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          PalabraSpacing.gutter,
          PalabraSpacing.sm,
          PalabraSpacing.gutter,
          0,
        ),
        child: SizedBox(
          height: 44,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var day = 0; day < span; day++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: PalabraSpacing.xs / 2,
                    ),
                    child: _bar(days[day] ?? 0, peak),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bar(int count, int peak) => Container(
    height: count == 0 ? PalabraSpacing.hairlineWidth : 44 * count / peak,
    decoration: BoxDecoration(
      color: count == 0 ? PalabraColors.hairline : PalabraColors.sage,
      borderRadius: PalabraSpacing.cardRadius,
    ),
  );
}

/// «Убранные слова» — everything soft-deleted, newest first, restorable.
///
/// «Убрать» is a soft delete that leaves `status` alone, which is what makes
/// «Вернуть» exact with no extra column: a removed active word comes back to the
/// Словарь and a removed inbox word comes back to the Инбокс. Without this list
/// that promise is unreachable, and «Убрать» becomes a delete the user cannot
/// take back once the snackbar has gone.
class _RemovedWordsScreen extends StatefulWidget {
  const _RemovedWordsScreen();

  @override
  State<_RemovedWordsScreen> createState() => _RemovedWordsScreenState();
}

class _RemovedWordsScreenState extends State<_RemovedWordsScreen> {
  /// Bounded: this is a restore list, not an audit log. Somebody looking for
  /// the word they removed a moment ago finds it at the top.
  static const _limit = 200;

  PalabraServices? _services;
  List<_RemovedWord> _words = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (identical(services, _services)) return;
    _services = services;
    unawaited(_load());
  }

  Future<void> _load() async {
    final services = _services;
    if (services == null) return;
    try {
      final words = await _readRemoved(services.db);
      if (!mounted) return;
      setState(() => _words = words);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'removed words');
    }
  }

  /// Every soft-deleted unit, with whatever it points at.
  ///
  /// The one query in the app that deliberately does NOT compose `alive` on
  /// `learning_units` — `deleted_at IS NOT NULL` is the whole point of the
  /// screen. The four joins carry no liveness predicate either: a unit whose
  /// sense was removed in the same gesture must still render as its word rather
  /// than as «?», which is exactly the row a user comes here to rescue.
  static Future<List<_RemovedWord>> _readRemoved(AppDatabase db) async {
    final units = db.learningUnits;
    final senses = db.senses;
    final lemmas = db.lemmas;
    final forms = db.conjugationForms;
    final phrases = db.phrases;

    final query =
        db.select(units).join([
            leftOuterJoin(senses, senses.id.equalsExp(units.senseId)),
            leftOuterJoin(lemmas, lemmas.id.equalsExp(senses.lemmaId)),
            leftOuterJoin(forms, forms.id.equalsExp(units.conjugationFormId)),
            leftOuterJoin(phrases, phrases.id.equalsExp(units.phraseId)),
          ])
          ..where(units.deletedAt.isNotNull())
          ..orderBy([OrderingTerm.desc(units.deletedAt)])
          ..limit(_limit);

    return [
      for (final row in await query.get())
        () {
          final sense = row.readTableOrNull(senses);
          final lemma = row.readTableOrNull(lemmas);
          final phrase = row.readTableOrNull(phrases);
          final form = row.readTableOrNull(forms);
          return _RemovedWord(
            unitId: row.readTable(units).id,
            headword: lemma?.word ?? phrase?.phrase ?? form?.form ?? '',
            gloss: sense?.gloss ?? phrase?.translation ?? '',
          );
        }(),
    ];
  }

  Future<void> _restore(_RemovedWord word) async {
    final services = _services;
    if (services == null) return;
    final l10n = AppLocalizations.of(context);
    await services.promotion.restore([word.unitId]);
    await _load();
    if (!mounted) return;
    PalabraMessenger.show(context, l10n.settingsRestoredWord(word.headword));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PalabraScreen(
      title: l10n.settingsRemovedWords,
      gutter: false,
      child: _words.isEmpty
          ? PalabraEmptyState(title: l10n.settingsRemovedEmpty)
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: PalabraSpacing.xxl),
              itemCount: _words.length,
              itemBuilder: (context, index) {
                final word = _words[index];
                return _RestorableRow(
                  headword: word.headword,
                  gloss: word.gloss,
                  onRestore: () => unawaited(_restore(word)),
                );
              },
            ),
    );
  }
}

/// One word with the control that brings it back, in both restore lists.
///
/// Deliberately a `Row` of BOUNDED children rather than a `ListTile` with a
/// `trailing` button. `ListTile` gives its trailing widget its natural width and
/// the title whatever is left — which goes negative at the text sizes iOS
/// actually offers, and a `ListTile` that cannot fit does not clip: it leaves
/// itself unsized and every ancestor up to the `Scaffold` then throws
/// `RenderBox was not laid out` on layout, on paint and again while building
/// semantics, every frame. Two `Expanded`s cannot produce that state at any
/// scale: the word wraps, the button's label wraps, and the row grows taller.
class _RestorableRow extends StatelessWidget {
  const _RestorableRow({
    required this.headword,
    required this.onRestore,
    this.gloss,
  });

  final String headword;

  /// Absent on «Слова, которые я знаю»: those rows name a bundle lemma that was
  /// never copied into this database, so there is no gloss to join against.
  final String? gloss;

  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final gloss = this.gloss;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: PalabraSpacing.gutter,
        vertical: PalabraSpacing.xs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SpanishText(headword, size: SpanishTextSize.inline),
                if (gloss != null && gloss.isNotEmpty)
                  Text(
                    GlossText.display(gloss),
                    style: PalabraTypography.gloss,
                  ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onRestore,
                child: Text(l10n.settingsRestoreWord),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One row of «Убранные слова».
class _RemovedWord {
  const _RemovedWord({
    required this.unitId,
    required this.headword,
    required this.gloss,
  });

  final String unitId;
  final String headword;
  final String gloss;
}

/// «Слова, которые я знаю» — the bundle lemmas put away in the browser.
///
/// Dismissing is not deleting: the browser hides the word, capture still finds
/// it, and this screen puts it back. The rows live only as
/// `language|text|part_of_speech` keys, because the lemma they name is in the
/// read-only bundle and was never copied into this database — so there is no
/// gloss to show and nothing to join against.
class _KnownWordsScreen extends StatefulWidget {
  const _KnownWordsScreen();

  @override
  State<_KnownWordsScreen> createState() => _KnownWordsScreenState();
}

class _KnownWordsScreenState extends State<_KnownWordsScreen> {
  PalabraServices? _services;
  List<String> _keys = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (identical(services, _services)) return;
    _services = services;
    unawaited(_load());
  }

  Future<void> _load() async {
    final services = _services;
    if (services == null) return;
    try {
      // Newest dismissal first — the repository orders it, and that order is
      // the one that matters: «я это уже знаю» is most often taken back within
      // a minute of being tapped by mistake.
      final keys = await services.vocabulary.dismissedLemmaKeys();
      if (!mounted) return;
      setState(() => _keys = keys.toList());
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'known words');
    }
  }

  Future<void> _restore(String key) async {
    final services = _services;
    if (services == null) return;
    final l10n = AppLocalizations.of(context);

    // `language|text|part_of_speech`, and the part of speech can itself be
    // multi-valued (`adj|noun`), so the split is bounded at the first two
    // separators rather than done blindly.
    final parts = key.split('|');
    if (parts.length < 3) return;
    final text = parts[1];

    await services.vocabulary.undismiss(
      language: parts.first,
      text: text,
      partOfSpeech: parts.sublist(2).join('|'),
    );
    await _load();
    if (!mounted) return;
    PalabraMessenger.show(context, l10n.settingsRestoredWord(text));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PalabraScreen(
      title: l10n.settingsKnownWords,
      gutter: false,
      child: _keys.isEmpty
          ? PalabraEmptyState(title: l10n.settingsKnownEmpty)
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: PalabraSpacing.xxl),
              itemCount: _keys.length,
              itemBuilder: (context, index) {
                final key = _keys[index];
                final parts = key.split('|');
                return _RestorableRow(
                  headword: parts.length > 1 ? parts[1] : key,
                  onRestore: () => unawaited(_restore(key)),
                );
              },
            ),
    );
  }
}
