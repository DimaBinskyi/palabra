import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/settings_repository.dart';
import '../../diagnostics/error_log.dart';
import '../../domain/level/cefr_level.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_messenger.dart';
import '../../ui/palabra_scaffold.dart';

/// «Уровни» — the catalog channel's control panel.
///
/// Six checkboxes and two honest sentences. Enabling a level fills the
/// Инбокс with its words — nothing is scheduled, the user decides there —
/// and disabling takes the untriaged ones back. Progress here is two
/// numbers per level: «изучаются X из Y» (asked at least once) and
/// «в инбоксе N» (waiting for the decision); the dictionary screen keeps
/// its documented no-mastery-bars rule, so these numbers live on THIS
/// screen only.
class LevelsScreen extends StatefulWidget {
  const LevelsScreen({super.key});

  @override
  State<LevelsScreen> createState() => _LevelsScreenState();
}

class _LevelsScreenState extends State<LevelsScreen> {
  Set<String> _enabled = const {};
  Map<String, int> _learned = const {};
  Map<String, int> _inbox = const {};
  bool _loaded = false;

  /// The level a toggle is currently importing or removing. One at a time:
  /// two whole-level imports racing each other would interleave their
  /// dedupe reads.
  String? _busyLevel;
  int _done = 0;
  int _total = 0;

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
    final inbox = await services.vocabulary.inboxPerLevel();
    if (!mounted) return;
    setState(() {
      _enabled = SettingsRepository.enabledLevelsOf(settings);
      _learned = learned;
      _inbox = inbox;
    });
  }

  Future<void> _toggle(String level, bool enable) async {
    if (_busyLevel != null) return;
    final services = AppScope.of(context);
    final l10n = AppLocalizations.of(context);
    final previous = _enabled;
    final next = {..._enabled};
    enable ? next.add(level) : next.remove(level);
    setState(() {
      _enabled = next;
      _busyLevel = level;
      _done = 0;
      _total = 0;
    });

    try {
      await services.settings.setEnabledLevels(next);
      if (enable) {
        final result = await services.importLevel(
          level,
          onProgress: (done, total) {
            if (!mounted) return;
            setState(() {
              _done = done;
              _total = total;
            });
          },
        );
        if (mounted) {
          // The count is what is NEW: a re-enable where every word was
          // already owned must not read as an import of zero.
          PalabraMessenger.show(
            context,
            result.unitsCreated == 0
                ? l10n.levelsAlreadyThere(level)
                : l10n.levelsImported(
                    level,
                    l10n.wordsCount(result.unitsCreated),
                  ),
          );
        }
      } else {
        final removed = await services.levelImport.removeLevel(level);
        if (mounted) {
          PalabraMessenger.show(
            context,
            l10n.levelsRemoved(level, l10n.wordsCount(removed)),
          );
        }
      }
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'level toggle');
      // The settings row must not keep claiming a level the import never
      // delivered: nothing refills a level after the fact, so enabled-but-
      // empty would be permanent. This write cannot depend on the widget
      // still being on screen.
      try {
        await services.settings.setEnabledLevels(previous);
      } catch (error, stack) {
        // Nothing actionable is left — the reload below re-reads the truth
        // for whoever is still looking — but the failure is worth a line.
        ErrorLog.installed?.record(error, stack, context: 'level revert');
      }
      if (!mounted) return;
      setState(() => _enabled = previous);
      PalabraMessenger.show(context, l10n.errorTitle);
    } finally {
      if (mounted) {
        setState(() => _busyLevel = null);
        await _load();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final services = AppScope.of(context);
    final totals = services.dictionary.levelCounts;

    return PalabraScreen(
      title: l10n.levelsTitle,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: PalabraSpacing.lg),
        children: [
          Text(l10n.levelsEnableHint, style: PalabraTypography.gloss),
          const SizedBox(height: PalabraSpacing.lg),
          for (final level in cefrLevels) ...[
            CheckboxListTile(
              key: ValueKey('level-$level'),
              value: _enabled.contains(level),
              onChanged: _busyLevel != null
                  ? null
                  : (v) => _toggle(level, v ?? false),
              title: Text(l10n.levelsCard(level, totals[level] ?? 0)),
              subtitle: Text(
                '${l10n.levelsLearned(_learned[level] ?? 0, totals[level] ?? 0)}'
                ' · ${l10n.levelsInbox(_inbox[level] ?? 0)}',
                style: PalabraTypography.label,
              ),
            ),
            if (_busyLevel == level) ...[
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: PalabraSpacing.gutter,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.levelsImporting(level, _done, _total),
                      style: PalabraTypography.label,
                    ),
                    const SizedBox(height: PalabraSpacing.xs),
                    // Determinate, always: a whole level is seconds, and a
                    // spinner is the same screen for two of them and twenty.
                    LinearProgressIndicator(
                      value: _total > 0 ? _done / _total : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: PalabraSpacing.sm),
            ],
          ],
          const SizedBox(height: PalabraSpacing.xl),
          Text(l10n.levelsProvenance, style: PalabraTypography.gloss),
        ],
      ),
    );
  }
}
