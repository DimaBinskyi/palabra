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
/// The reassurance line is not decoration either: it answers what happens
/// right after either button is tapped. Nothing gets scheduled — a picked
/// level's words land in the Инбокс, where promotion stays the user's own
/// deliberate act, exactly as it is for words caught from life.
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

  /// The level currently importing, for the determinate progress line. The
  /// levels are imported one at a time, in CEFR order.
  String? _importing;
  int _done = 0;
  int _total = 0;

  /// «Начну со своих слов» — the empty start, and the product's normal case.
  ///
  /// It costs nothing and closes nothing: the whole catalog stays reachable
  /// from Settings and from the bundle browser, so choosing it is a preference
  /// about where to begin rather than a door that shuts.
  Future<void> _startWithOwnWords() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await AppScope.of(context).settings.setOnboardingSeen(value: true);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'onboarding own words');
      if (!mounted) return;
      PalabraMessenger.show(context, AppLocalizations.of(context).errorTitle);
      setState(() => _busy = false);
    }
  }

  /// Enables the picked levels and fills the Инбокс with their words.
  ///
  /// Sequential, with determinate progress: two whole-level imports racing
  /// each other would interleave their dedupe reads, and «A2: 640 из 1937»
  /// is the difference between a working screen and a frozen one.
  /// `onboardingSeen` flips only after every import committed, so a crash
  /// mid-way re-offers the gate rather than half a choice.
  Future<void> _startWithLevels() async {
    if (_busy) return;
    setState(() => _busy = true);
    final services = AppScope.of(context);
    final succeeded = <String>{};
    try {
      await services.settings.setEnabledLevels(_picked);
      for (final level in cefrLevels) {
        if (!_picked.contains(level)) continue;
        setState(() {
          _importing = level;
          _done = 0;
          _total = 0;
        });
        await services.importLevel(
          level,
          onProgress: (done, total) {
            if (!mounted) return;
            setState(() {
              _done = done;
              _total = total;
            });
          },
        );
        succeeded.add(level);
      }
      await services.settings.setOnboardingSeen(value: true);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'onboarding levels');
      // Enabled must mean imported: a level the sequence never delivered
      // would stay empty forever, so the setting rolls back to what
      // actually landed — regardless of whether the screen is still up.
      try {
        await services.settings.setEnabledLevels(succeeded);
      } catch (error, stack) {
        ErrorLog.installed?.record(error, stack, context: 'onboarding revert');
      }
      if (!mounted) return;
      PalabraMessenger.show(context, AppLocalizations.of(context).errorTitle);
      setState(() {
        _busy = false;
        _importing = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final services = AppScope.of(context);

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
                      () =>
                          checked! ? _picked.add(level) : _picked.remove(level),
                    ),
              title: Text(
                l10n.levelsCard(
                  level,
                  services.dictionary.levelCounts[level] ?? 0,
                ),
              ),
            ),
          const SizedBox(height: PalabraSpacing.sm),
          OutlinedButton(
            onPressed: _busy || _picked.isEmpty ? null : _startWithLevels,
            child: Text(l10n.onboardingLevelsStart),
          ),
          if (_importing case final level?) ...[
            const SizedBox(height: PalabraSpacing.sm),
            Text(
              l10n.levelsImporting(level, _done, _total),
              style: PalabraTypography.label,
            ),
            const SizedBox(height: PalabraSpacing.xs),
            LinearProgressIndicator(value: _total > 0 ? _done / _total : null),
          ],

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
