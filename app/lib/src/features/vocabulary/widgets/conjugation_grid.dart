import 'package:flutter/material.dart';

import '../../../data/vocabulary_repository.dart';
import '../../../domain/conjugation/conjugation_paradigm.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../theme/palabra_colors.dart';
import '../../../theme/palabra_spacing.dart';
import '../../../theme/palabra_typography.dart';
import '../../../ui/spanish_text.dart';
import 'sense_row.dart';

/// The whole paradigm of one verb: 25 tenses, grouped by mood, one collapsible
/// section per tense.
///
/// This was a flat list of six rows while the bundle carried `presente` only.
/// 122 forms cannot be a flat list — so the shape is: a mood heading, then a
/// row of tense sections under it, `Presente de indicativo` open and everything
/// else shut. A learner opening a verb wants the present tense and a way to
/// reach the rest, in that order, and 122 rows unrolled satisfies neither.
///
/// Pronoun order inside a section is `yo · tú · él/ella · nosotros · vosotros ·
/// ellos/ellas` and it is not negotiable: that is the order every Spanish
/// textbook prints a paradigm in, and a grid the learner has to re-read is
/// worse than no grid. The rows arrive already sorted by
/// [VocabularyRepository.wordCard] — sorting in SQL would put `pl` before `sg`
/// and `condicional` before `presente`, both of which read as bugs on the one
/// screen a learner studies a paradigm on.
///
/// Each row still carries its own status marker, because the forms are
/// scheduled independently: after a few weeks `hablo` can be a month out while
/// `habláis` has never been practised, and a grid that hid that would be
/// describing a paradigm the app is not actually teaching.
class ConjugationGrid extends StatefulWidget {
  const ConjugationGrid({required this.forms, this.highlightUnitId, super.key});

  final List<FormCard> forms;

  /// The form a review or an Inbox row navigated here to show.
  ///
  /// Its section opens regardless of the default: arriving from a card about
  /// `hablaríamos` and landing on a collapsed `Condicional` would be the screen
  /// failing at the one job that navigation gave it.
  final String? highlightUnitId;

  @override
  State<ConjugationGrid> createState() => _ConjugationGridState();
}

class _ConjugationGridState extends State<ConjugationGrid> {
  /// Sections the user has opened or shut, overriding the default. Absent means
  /// "whatever the tense says", which keeps the map empty in the common case.
  final _toggled = <String, bool>{};

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sections = _groupByTense(widget.forms);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in _groupByMood(sections)) ...[
          _MoodHeading(
            spanish: group.mood?.spanish ?? l10n.conjugationOtherForms,
            russian: group.mood == null ? '' : _moodGloss(l10n, group.mood!),
          ),
          for (final section in group.sections)
            _TenseSection(
              section: section,
              expanded: _isExpanded(section),
              onToggle: () => setState(() {
                _toggled[section.key] = !_isExpanded(section);
              }),
              highlightUnitId: widget.highlightUnitId,
            ),
        ],
      ],
    );
  }

  bool _isExpanded(_TenseGroup section) {
    // The highlighted form wins over both the stored toggle and the default:
    // navigation asked for this row to be visible.
    if (section.containsUnit(widget.highlightUnitId)) return true;
    return _toggled[section.key] ?? (section.tense?.expandedByDefault ?? false);
  }

  /// Rows into one group per `(mood, tense)`, preserving the order they arrive
  /// in — which the repository has already made the registry's order.
  static List<_TenseGroup> _groupByTense(List<FormCard> forms) {
    final groups = <String, _TenseGroup>{};
    final order = <String>[];
    for (final card in forms) {
      final key = '${card.form.mood}/${card.form.tense}';
      if (groups[key] == null) {
        order.add(key);
        groups[key] = _TenseGroup(
          key: key,
          tense: ConjugationTense.fromDb(card.form.mood, card.form.tense),
          rows: [],
        );
      }
      groups[key]!.rows.add(card);
    }
    return [for (final key in order) groups[key]!];
  }

  /// Tense sections into runs of the same mood.
  ///
  /// A run, not a lookup: [ConjugationTense] guarantees the moods are
  /// contiguous in display order (asserted in `conjugation_paradigm_test.dart`),
  /// so walking once is enough and an unrecognised slot lands in its own
  /// trailing group instead of being dropped.
  static List<_MoodGroup> _groupByMood(List<_TenseGroup> sections) {
    final out = <_MoodGroup>[];
    for (final section in sections) {
      final mood = section.tense?.mood;
      if (out.isEmpty || out.last.mood != mood) {
        out.add(_MoodGroup(mood: mood, sections: []));
      }
      out.last.sections.add(section);
    }
    return out;
  }

  static String _moodGloss(AppLocalizations l10n, ConjugationMood mood) =>
      switch (mood) {
        ConjugationMood.indicative => l10n.conjugationMoodIndicative,
        ConjugationMood.subjunctive => l10n.conjugationMoodSubjunctive,
        ConjugationMood.imperative => l10n.conjugationMoodImperative,
        ConjugationMood.impersonal => l10n.conjugationMoodImpersonal,
      };
}

class _MoodGroup {
  _MoodGroup({required this.mood, required this.sections});

  /// Null for rows whose mood this build does not recognise.
  final ConjugationMood? mood;
  final List<_TenseGroup> sections;
}

class _TenseGroup {
  _TenseGroup({required this.key, required this.tense, required this.rows});

  /// `mood/tense` as the bundle spells it. Stable across rebuilds of the list,
  /// which is what lets the expand/collapse state survive a repaint.
  final String key;

  /// Null for a slot this build has no registry entry for.
  final ConjugationTense? tense;

  final List<FormCard> rows;

  bool containsUnit(String? unitId) =>
      unitId != null && rows.any((row) => row.unit?.id == unitId);
}

class _MoodHeading extends StatelessWidget {
  const _MoodHeading({required this.spanish, required this.russian});

  final String spanish;
  final String russian;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      PalabraSpacing.gutter,
      PalabraSpacing.lg,
      PalabraSpacing.gutter,
      PalabraSpacing.xs,
    ),
    // ONE wrapping Text, not a Row of two. `FORMAS IMPERSONALES` alone is wider
    // than a phone at AX5, so any Row that gave it an unbounded slot overflowed
    // — which is what the 3x golden caught.
    child: Text(
      russian.isEmpty
          ? spanish.toUpperCase()
          : '${spanish.toUpperCase()} · $russian',
      style: PalabraTypography.labelStrong,
    ),
  );
}

/// One tense: a tappable header and, when open, its rows.
class _TenseSection extends StatelessWidget {
  const _TenseSection({
    required this.section,
    required this.expanded,
    required this.onToggle,
    required this.highlightUnitId,
  });

  final _TenseGroup section;
  final bool expanded;
  final VoidCallback onToggle;
  final String? highlightUnitId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tense = section.tense;
    final title = tense?.spanish ?? section.key;
    final gloss = tense == null ? '' : _tenseGloss(l10n, tense);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: expanded,
          child: InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: PalabraSpacing.gutter,
                vertical: PalabraSpacing.sm,
              ),
              child: Row(
                children: [
                  // Rotated rather than two glyphs so the chevron animates and
                  // the row height cannot change between states.
                  AnimatedRotation(
                    turns: expanded ? 0.25 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: const Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: PalabraColors.muted,
                    ),
                  ),
                  const SizedBox(width: PalabraSpacing.xs),
                  // Everything but the chevron lives in ONE flexible column.
                  // The form count used to be a trailing `Text` competing with
                  // the title for width, and `Pretérito pluscuamperfecto (-ra)`
                  // beside «6 форм» overflowed the row at AX5.
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SpanishText(title, size: SpanishTextSize.inline),
                        Text(
                          gloss.isEmpty
                              ? l10n.formsCount(section.rows.length)
                              : '$gloss · ${l10n.formsCount(section.rows.length)}',
                          style: PalabraTypography.label,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (expanded)
          for (final card in section.rows)
            _FormRow(
              card: card,
              mood: tense?.mood,
              highlighted:
                  highlightUnitId != null &&
                  card.unit?.id == highlightUnitId,
            ),
      ],
    );
  }

  static String _tenseGloss(AppLocalizations l10n, ConjugationTense tense) =>
      switch (tense) {
        ConjugationTense.presenteIndicativo =>
          l10n.conjugationTensePresenteIndicativo,
        ConjugationTense.preteritoIndefinido =>
          l10n.conjugationTensePreteritoIndefinido,
        ConjugationTense.preteritoImperfecto =>
          l10n.conjugationTensePreteritoImperfecto,
        ConjugationTense.futuro => l10n.conjugationTenseFuturo,
        ConjugationTense.condicional => l10n.conjugationTenseCondicional,
        ConjugationTense.preteritoPerfecto =>
          l10n.conjugationTensePreteritoPerfecto,
        ConjugationTense.preteritoPluscuamperfecto =>
          l10n.conjugationTensePreteritoPluscuamperfecto,
        ConjugationTense.futuroPerfecto => l10n.conjugationTenseFuturoPerfecto,
        ConjugationTense.condicionalPerfecto =>
          l10n.conjugationTenseCondicionalPerfecto,
        ConjugationTense.preteritoAnterior =>
          l10n.conjugationTensePreteritoAnterior,
        ConjugationTense.presenteSubjuntivo =>
          l10n.conjugationTensePresenteSubjuntivo,
        ConjugationTense.imperfectoSubjuntivoRa =>
          l10n.conjugationTenseImperfectoSubjuntivoRa,
        ConjugationTense.imperfectoSubjuntivoSe =>
          l10n.conjugationTenseImperfectoSubjuntivoSe,
        ConjugationTense.perfectoSubjuntivo =>
          l10n.conjugationTensePerfectoSubjuntivo,
        ConjugationTense.pluscuamperfectoSubjuntivoRa =>
          l10n.conjugationTensePluscuamperfectoSubjuntivoRa,
        ConjugationTense.pluscuamperfectoSubjuntivoSe =>
          l10n.conjugationTensePluscuamperfectoSubjuntivoSe,
        ConjugationTense.futuroSubjuntivo =>
          l10n.conjugationTenseFuturoSubjuntivo,
        ConjugationTense.futuroPerfectoSubjuntivo =>
          l10n.conjugationTenseFuturoPerfectoSubjuntivo,
        ConjugationTense.imperativoAfirmativo =>
          l10n.conjugationTenseImperativoAfirmativo,
        ConjugationTense.imperativoNegativo =>
          l10n.conjugationTenseImperativoNegativo,
        ConjugationTense.infinitivo => l10n.conjugationTenseInfinitivo,
        ConjugationTense.gerundio => l10n.conjugationTenseGerundio,
        ConjugationTense.participio => l10n.conjugationTenseParticipio,
        ConjugationTense.infinitivoCompuesto =>
          l10n.conjugationTenseInfinitivoCompuesto,
        ConjugationTense.gerundioCompuesto =>
          l10n.conjugationTenseGerundioCompuesto,
      };
}

class _FormRow extends StatelessWidget {
  const _FormRow({
    required this.card,
    required this.mood,
    required this.highlighted,
  });

  final FormCard card;
  final ConjugationMood? mood;
  final bool highlighted;

  /// Width of the pronoun column.
  ///
  /// Fixed rather than intrinsic so the forms of one tense start on one
  /// vertical line — the alignment that makes `hablo`/`hablas`/`habla` legible
  /// as a pattern instead of as six unrelated words. `nosotros` is the widest
  /// label and this clears it at the default text scale; beyond that the label
  /// wraps rather than pushing the forms out of line.
  static const _pronounColumn = 92.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Container(
      color: highlighted ? PalabraColors.sandTint : null,
      padding: const EdgeInsets.symmetric(
        horizontal: PalabraSpacing.gutter,
        vertical: PalabraSpacing.sm,
      ),
      child: Row(
        children: [
          UnitStatusMarker(unit: card.unit),
          const SizedBox(width: PalabraSpacing.md),
          SizedBox(
            width: _pronounColumn,
            child: SpanishText(
              _pronoun(l10n, card, mood),
              size: SpanishTextSize.inline,
              color: PalabraColors.muted,
            ),
          ),
          Expanded(
            flex: 3,
            child: Semantics(
              // Colour alone may not carry information, and the terracotta tint
              // below is the only thing marking an irregular form.
              label: card.form.isIrregular
                  ? l10n.conjugationIrregularForm
                  : null,
              child: SpanishText(
                card.form.form,
                size: SpanishTextSize.inline,
                // `tener` -> `tengo`, `ir` -> `voy`: the forms a learner
                // actually gets wrong. The flag is now PER FORM, so `tenemos`
                // sits here untinted next to a tinted `tengo`, which is the
                // whole point of the drill.
                color: card.form.isIrregular ? PalabraColors.terracotta : null,
              ),
            ),
          ),
          // Flexible, not a bare Text. «ждёт первого показа» beside a fixed
          // pronoun column and the form overflowed this row at AX5 — the same
          // shape the presente-only grid had, which only escaped notice because
          // its rows sat far enough down the card never to be laid out at 3x.
          Flexible(
            flex: 2,
            child: Text(
              unitStatusLabel(l10n, card.unit),
              style: PalabraTypography.label,
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }

  /// The pronoun label, from the ARB rather than from [FormCard.pronoun].
  ///
  /// [FormCard.pronoun] exists for the repository's own ordering and for tests;
  /// the strings a user reads come from `app_ru.arb` like every other string in
  /// the product, and falling back to it keeps a row with an unexpected
  /// person/number from rendering blank.
  ///
  /// [mood] is what makes the imperative right. Its third-person rows are
  /// `usted` and `ustedes` — an order is given to the person you are speaking
  /// to, and «él/ella: hable» would be describing a sentence nobody says.
  /// Person 0 is an impersonal form, which has no pronoun at all.
  static String _pronoun(
    AppLocalizations l10n,
    FormCard card,
    ConjugationMood? mood,
  ) {
    if (card.form.person == 0) return '';
    if (mood == ConjugationMood.imperative) {
      return switch ((card.form.person, card.form.number)) {
        (2, 'sg') => l10n.conjugationTu,
        (3, 'sg') => l10n.conjugationUsted,
        (1, 'pl') => l10n.conjugationNosotros,
        (2, 'pl') => l10n.conjugationVosotros,
        (3, 'pl') => l10n.conjugationUstedes,
        _ => card.pronoun,
      };
    }
    return switch ((card.form.person, card.form.number)) {
      (1, 'sg') => l10n.conjugationYo,
      (2, 'sg') => l10n.conjugationTu,
      (3, 'sg') => l10n.conjugationEl,
      (1, 'pl') => l10n.conjugationNosotros,
      (2, 'pl') => l10n.conjugationVosotros,
      (3, 'pl') => l10n.conjugationEllos,
      _ => card.pronoun,
    };
  }
}
