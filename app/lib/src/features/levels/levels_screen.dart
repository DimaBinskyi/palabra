import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/settings_repository.dart';
import '../../diagnostics/error_log.dart';
import '../../domain/level/cefr_level.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_scaffold.dart';

/// «Уровни» — the catalog channel's control panel.
///
/// Six checkboxes and two honest sentences. Enabling a level is THE decision
/// that lets catalog words into the introduction queue (the spec's deliberate
/// Inbox bypass), so the hint says what will happen and the provenance line
/// says what a level is — an AI estimate, not a certificate. Progress here is
/// «изучаются X из Y»; the dictionary screen keeps its documented
/// no-mastery-bars rule, so these numbers live on THIS screen only.
class LevelsScreen extends StatefulWidget {
  const LevelsScreen({super.key});

  @override
  State<LevelsScreen> createState() => _LevelsScreenState();
}

class _LevelsScreenState extends State<LevelsScreen> {
  Set<String> _enabled = const {};
  Map<String, int> _learned = const {};
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    _load();
  }

  Future<void> _load() async {
    final services = AppScope.of(context);
    final settings = await services.settings.read();
    final learned = await services.vocabulary.learnedPerLevel();
    if (!mounted) return;
    setState(() {
      _enabled = SettingsRepository.enabledLevelsOf(settings);
      _learned = learned;
    });
  }

  Future<void> _toggle(String level, bool enable) async {
    final services = AppScope.of(context);
    final next = {..._enabled};
    enable ? next.add(level) : next.remove(level);
    setState(() => _enabled = next);
    await services.settings.setEnabledLevels(next);
    if (enable) {
      // Words start flowing now, not on the next launch. Fire-and-forget for
      // the same reason boot's call is: the screen must not block on it.
      try {
        await services.levelImport.topUpIfNeeded();
      } catch (error, stack) {
        ErrorLog.installed?.record(error, stack, context: 'level toggle');
      }
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final services = AppScope.of(context);
    final totals = services.dictionary.levelCounts;
    final limit = services.initialSettings.dailyNewUnitLimit;

    return PalabraScreen(
      title: l10n.levelsTitle,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: PalabraSpacing.lg),
        children: [
          Text(l10n.levelsEnableHint, style: PalabraTypography.gloss),
          const SizedBox(height: PalabraSpacing.sm),
          Text(l10n.levelsPacing(limit), style: PalabraTypography.label),
          const SizedBox(height: PalabraSpacing.lg),
          for (final level in cefrLevels)
            CheckboxListTile(
              key: ValueKey('level-$level'),
              value: _enabled.contains(level),
              onChanged: (v) => _toggle(level, v ?? false),
              title: Text(l10n.levelsCard(level, totals[level] ?? 0)),
              subtitle: Text(
                l10n.levelsLearned(_learned[level] ?? 0, totals[level] ?? 0),
                style: PalabraTypography.label,
              ),
            ),
          const SizedBox(height: PalabraSpacing.xl),
          Text(l10n.levelsProvenance, style: PalabraTypography.gloss),
        ],
      ),
    );
  }
}
