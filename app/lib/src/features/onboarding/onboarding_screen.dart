import 'package:flutter/material.dart';

import '../../app.dart';
import '../../diagnostics/error_log.dart';
import '../../domain/level/cefr_level.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_messenger.dart';
import '../../ui/palabra_scaffold.dart';

/// The first-run screen, shown once while `AppSettings.onboardingSeen` is false.
///
/// One editorial page: no carousel, no illustration, no permission prompt, no
/// account, no splash — the brief forbids all of them, and every one of them
/// would delay the only thing this screen is for, which is a single question
/// with two honest paths.
///
/// **The copy says «оценены ИИ» and «в субтитрах», never a bare A1–C2 claim.**
/// The levels are our own AI estimate calibrated by the v3 subtitle corpus, not
/// an Instituto Cervantes product — `copy_truthfulness_test.dart`'s level-claim
/// group enforces that every string naming them says so. The qualifier lives in
/// `onboardingLevelsBody`, read right above the checkboxes: a checkbox title
/// (`levelsCard`) is a bare "A1: N слов" and carries no claim on its own, so the
/// sentence above the whole group is what makes the group honest.
///
/// **Own words first, levels as the one peer choice below it.** A `FilledButton`
/// on a textbook slice with the empty start demoted to a left-aligned
/// `TextButton` once made somebody else's wordlist the product and an empty
/// start read as a dismissal — the exact inversion of what this app is for.
/// Learning your own captured words IS the premise, so its button leads the
/// column, unchanged in shape; six level checkboxes and their own start button
/// are the second path, at the same width and the same weight as the first —
/// never a second wordlist smuggled in as the "real" default underneath it.
///
/// The reassurance line is not decoration either: it answers what happens right
/// after either button is tapped. Enabling a level schedules its words into the
/// introduction queue immediately, paced by `dailyNewUnitLimit` — never a wall
/// of new cards on the first morning — while words caught from life still wait,
/// unscheduled, in the Инбокс until promoted by hand.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  bool _busy = false;

  /// The levels checked so far. Empty means the start button stays disabled —
  /// enabling zero levels is not a choice this screen offers, because own
  /// words already covers "nothing from the catalog".
  final _picked = <String>{};

  /// «Начну со своих слов» — the empty start, and the product's normal case.
  ///
  /// It costs nothing and closes nothing: the whole catalog stays reachable
  /// from Settings and from the bundle browser, so choosing it is a preference
  /// about where to begin rather than a door that shuts.
  Future<void> _startWithOwnWords() async {
    if (_busy) return;
    setState(() => _busy = true);
    await AppScope.of(context).settings.setOnboardingSeen(value: true);
  }

  /// Enables the picked levels and lets the paced feed take over.
  ///
  /// No progress bar: the top-up creates roughly a month of introductions
  /// (tens of units), not the old 500-lemma copy. `onboardingSeen` flips
  /// after the settings write, so a crash mid-top-up costs words, never the
  /// gate — the same ordering the old seed import used.
  Future<void> _startWithLevels() async {
    if (_busy) return;
    setState(() => _busy = true);
    final services = AppScope.of(context);
    try {
      await services.settings.setEnabledLevels(_picked);
      await services.levelImport.topUpIfNeeded();
      await services.settings.setOnboardingSeen(value: true);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'onboarding levels');
      if (!mounted) return;
      PalabraMessenger.show(context, AppLocalizations.of(context).errorTitle);
      setState(() => _busy = false);
    }
  }

  /// Lemma counts per level, read from the bundle's own manifest — never typed
  /// into copy, so a rebuilt bundle changes the number without anybody
  /// remembering to edit a constant. Same rule `LevelsScreen` follows.
  Map<String, int> _levelCounts(BuildContext context) =>
      AppScope.of(context).dictionary.levelCounts;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PalabraScreen(
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: PalabraSpacing.xxl),
        children: [
          Text(
            l10n.onboardingTitle,
            style: PalabraTypography.textTheme.headlineLarge,
          ),
          const SizedBox(height: PalabraSpacing.xl),

          // Own words first — the product's premise, not its escape hatch —
          // and a peer of the levels choice below it: same widget, same
          // width, never a `FilledButton` re-answering the question the
          // screen is asking.
          OutlinedButton(
            onPressed: _busy ? null : _startWithOwnWords,
            child: Text(l10n.onboardingSeedNone),
          ),

          const SizedBox(height: PalabraSpacing.lg),
          Text(l10n.onboardingLevelsBody, style: PalabraTypography.gloss),
          const SizedBox(height: PalabraSpacing.sm),
          for (final level in cefrLevels)
            CheckboxListTile(
              key: ValueKey('onboarding-level-$level'),
              value: _picked.contains(level),
              onChanged: _busy
                  ? null
                  : (checked) => setState(
                      () => checked!
                          ? _picked.add(level)
                          : _picked.remove(level),
                    ),
              title: Text(
                l10n.levelsCard(level, _levelCounts(context)[level] ?? 0),
              ),
            ),
          const SizedBox(height: PalabraSpacing.sm),
          OutlinedButton(
            onPressed: _busy || _picked.isEmpty ? null : _startWithLevels,
            child: Text(l10n.onboardingLevelsStart),
          ),

          const SizedBox(height: PalabraSpacing.xl),
          Text(l10n.onboardingReassurance, style: PalabraTypography.gloss),

          const SizedBox(height: PalabraSpacing.xxl),
          for (final line in [
            l10n.onboardingLoopCatch,
            l10n.onboardingLoopTriage,
            l10n.onboardingLoopReturn,
            l10n.onboardingLoopOffline,
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: PalabraSpacing.md),
              child: Text(line, style: PalabraTypography.label),
            ),
        ],
      ),
    );
  }
}
