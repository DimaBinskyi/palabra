import 'dart:async';

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/settings_repository.dart';
import '../../domain/conjugation/conjugation_paradigm.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../navigation/palabra_routes.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_messenger.dart';
import '../../ui/conjugation_labels.dart';
import '../../ui/palabra_scaffold.dart';
import '../../ui/spanish_text.dart';
import 'review_session_controller.dart' show SessionSummary;

/// «Спряжение» — choose the tenses, then drill them.
///
/// A screen of its own, and the whole reason the conjugation mode is not just
/// another entry in the «Сегодня» mode selector. Those modes pin how a question
/// is ASKED over whatever is due; this one chooses WHAT is asked, out of 123
/// forms per verb, and that choice needs 21 rows and a filter rather than a chip.
///
/// The selection persists (`AppSettings.conjugationTenses`), because somebody
/// working through the subjunctive this month should not re-tick it every
/// morning. It is stored on «Начать» rather than on every tap: a half-made
/// selection the user backed out of is not a preference.
class ConjugationPickerScreen extends StatefulWidget {
  const ConjugationPickerScreen({super.key});

  @override
  State<ConjugationPickerScreen> createState() =>
      _ConjugationPickerScreenState();
}

class _ConjugationPickerScreenState extends State<ConjugationPickerScreen> {
  PalabraServices? _services;

  /// Null until the stored selection has been read. The list renders a spinner
  /// rather than the defaults in the meantime — showing the defaults and then
  /// replacing them would make the user's own choice flicker past.
  ConjugationDrillFilter? _filter;

  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (identical(services, _services)) return;
    _services = services;
    unawaited(_load(services));
  }

  Future<void> _load(PalabraServices services) async {
    final settings = await services.settings.read();
    if (!mounted) return;
    setState(() => _filter = SettingsRepository.conjugationFilterOf(settings));
  }

  void _toggle(ConjugationTense tense) {
    final filter = _filter;
    if (filter == null) return;
    final tenses = {...filter.tenses};
    if (!tenses.remove(tense)) tenses.add(tense);
    setState(() => _filter = filter.copyWith(tenses: tenses));
  }

  void _setIrregularOnly({required bool value}) {
    final filter = _filter;
    if (filter == null) return;
    setState(() => _filter = filter.copyWith(irregularOnly: value));
  }

  /// Stores the selection and opens the session.
  ///
  /// The session may still turn out to be empty — the user may own no verbs at
  /// all — and that is reported here rather than by pushing a screen that says
  /// «На сегодня всё»: they just asked a specific question and deserve a
  /// specific answer.
  Future<void> _start() async {
    final services = _services;
    final filter = _filter;
    if (services == null || filter == null || filter.isEmpty || _busy) return;

    setState(() => _busy = true);
    try {
      await services.settings.setConjugationFilter(filter);
      final slots = await services.review.queue.conjugationSlots(filter);
      if (!mounted) return;
      if (slots.isEmpty) {
        PalabraMessenger.show(
          context,
          AppLocalizations.of(context).conjugationNothingToDrill,
        );
        return;
      }
      await PalabraRoutes.reviewSession<SessionSummary>(
        context,
        conjugation: filter,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final filter = _filter;

    return PalabraScreen(
      leading: const BackButton(),
      title: l10n.conjugationModeTitle,
      gutter: false,
      child: filter == null
          ? const Center(child: CircularProgressIndicator())
          : _body(l10n, filter),
    );
  }

  Widget _body(AppLocalizations l10n, ConjugationDrillFilter filter) {
    // Grouped up front rather than by tracking the previous mood while the list
    // builds: a `Builder` that mutated a local during build worked only as long
    // as the children were built in order, which is not a promise the framework
    // makes.
    final byMood = <ConjugationMood, List<ConjugationTense>>{};
    for (final tense in ConjugationTense.drillableTenses) {
      (byMood[tense.mood] ??= []).add(tense);
    }

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: PalabraSpacing.lg),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  PalabraSpacing.gutter,
                  PalabraSpacing.sm,
                  PalabraSpacing.gutter,
                  PalabraSpacing.lg,
                ),
                child: Text(
                  l10n.conjugationModeIntro,
                  style: PalabraTypography.gloss,
                ),
              ),
              SwitchListTile(
                value: filter.irregularOnly,
                onChanged: (value) => _setIrregularOnly(value: value),
                title: Text(
                  l10n.conjugationIrregularOnly,
                  style: PalabraTypography.gloss,
                ),
                subtitle: Text(
                  l10n.conjugationIrregularOnlyHint,
                  style: PalabraTypography.label,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: PalabraSpacing.gutter,
                ),
              ),
              for (final entry in byMood.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    PalabraSpacing.gutter,
                    PalabraSpacing.lg,
                    PalabraSpacing.gutter,
                    PalabraSpacing.xs,
                  ),
                  child: Text(
                    conjugationMoodHeading(l10n, entry.key),
                    style: PalabraTypography.labelStrong,
                  ),
                ),
                for (final tense in entry.value)
                  CheckboxListTile(
                    value: filter.tenses.contains(tense),
                    onChanged: (_) => _toggle(tense),
                    title: SpanishText(
                      tense.spanish,
                      size: SpanishTextSize.inline,
                    ),
                    subtitle: Text(
                      conjugationTenseGloss(l10n, tense),
                      style: PalabraTypography.label,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: PalabraSpacing.gutter,
                    ),
                  ),
              ],
            ],
          ),
        ),
        SafeArea(
          minimum: const EdgeInsets.fromLTRB(
            PalabraSpacing.gutter,
            0,
            PalabraSpacing.gutter,
            PalabraSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // An honest count, not a promise: the session is capped and most
              // forms have never been drilled, so «сколько времён выбрано» is
              // the only number that is true before the queue runs.
              Text(
                filter.isEmpty
                    ? l10n.conjugationPickAtLeastOne
                    : l10n.conjugationSelectedTenses(filter.tenses.length),
                style: PalabraTypography.label,
              ),
              const SizedBox(height: PalabraSpacing.sm),
              FilledButton(
                onPressed: filter.isEmpty || _busy ? null : () => unawaited(_start()),
                child: Text(l10n.actionStart),
              ),
            ],
          ),
        ),
      ],
    );
  }

}
