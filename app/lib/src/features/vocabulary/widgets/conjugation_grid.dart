import 'package:flutter/material.dart';

import '../../../data/vocabulary_repository.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../theme/palabra_colors.dart';
import '../../../theme/palabra_spacing.dart';
import '../../../theme/palabra_typography.dart';
import '../../../ui/spanish_text.dart';
import 'sense_row.dart';

/// The six `presente` forms of one verb, in pronoun order.
///
/// Order is `yo · tú · él/ella · nosotros · vosotros · ellos/ellas` and it is
/// not negotiable: that is the order every Spanish textbook prints a paradigm
/// in, and a grid the learner has to re-read is worse than no grid. The rows
/// arrive already sorted by [VocabularyRepository.wordCard] — sorting in SQL
/// would put `pl` before `sg`, which reads as a bug on the one screen a learner
/// studies a paradigm on.
///
/// Each row carries its own status marker because the six units are scheduled
/// independently: after a few weeks `hablo` can be a month out while `habláis`
/// is still learning, and a grid that hid that would be describing a paradigm
/// the app is not actually teaching.
class ConjugationGrid extends StatelessWidget {
  const ConjugationGrid({required this.forms, this.highlightUnitId, super.key});

  final List<FormCard> forms;

  /// The form a review or an Inbox row navigated here to show.
  final String? highlightUnitId;

  /// Width of the pronoun column.
  ///
  /// Fixed rather than intrinsic so the six Spanish forms start on one vertical
  /// line — the alignment that makes `hablo`/`hablas`/`habla` legible as a
  /// pattern instead of as six unrelated words. `nosotros` is the widest label
  /// and this clears it at the default text scale; beyond that the label wraps
  /// rather than pushing the forms out of line.
  static const _pronounColumn = 92.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Column(
      children: [
        for (final card in forms)
          Container(
            color: card.unit?.id == highlightUnitId && highlightUnitId != null
                ? PalabraColors.sandTint
                : null,
            padding: const EdgeInsets.symmetric(
              horizontal: PalabraSpacing.gutter,
              vertical: PalabraSpacing.sm,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                UnitStatusMarker(unit: card.unit),
                const SizedBox(width: PalabraSpacing.md),
                SizedBox(
                  width: _pronounColumn,
                  child: SpanishText(
                    _pronoun(l10n, card),
                    size: SpanishTextSize.inline,
                    color: PalabraColors.muted,
                  ),
                ),
                Expanded(
                  child: Semantics(
                    // Colour alone may not carry information, and the terracotta
                    // tint below is the only thing marking an irregular stem.
                    label: card.form.isIrregular
                        ? l10n.conjugationIrregularForm
                        : null,
                    child: SpanishText(
                      card.form.form,
                      size: SpanishTextSize.inline,
                      // `tener` -> `tengo`, `ir` -> `voy`: the forms a learner
                      // actually gets wrong. 475 of the bundle's verbs carry
                      // conjugations and the irregular ones are why the drill
                      // exists at all.
                      color: card.form.isIrregular
                          ? PalabraColors.terracotta
                          : null,
                    ),
                  ),
                ),
                Text(
                  unitStatusLabel(l10n, card.unit),
                  style: PalabraTypography.label,
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// The pronoun label, from the ARB rather than from [FormCard.pronoun].
  ///
  /// [FormCard.pronoun] exists for the repository's own ordering and for tests;
  /// the strings a user reads come from `app_ru.arb` like every other string in
  /// the product, and falling back to it keeps a row with an unexpected
  /// person/number from rendering blank.
  String _pronoun(AppLocalizations l10n, FormCard card) =>
      switch ((card.form.person, card.form.number)) {
        (1, 'sg') => l10n.conjugationYo,
        (2, 'sg') => l10n.conjugationTu,
        (3, 'sg') => l10n.conjugationEl,
        (1, 'pl') => l10n.conjugationNosotros,
        (2, 'pl') => l10n.conjugationVosotros,
        (3, 'pl') => l10n.conjugationEllos,
        _ => card.pronoun,
      };
}
