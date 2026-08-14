import 'package:flutter/material.dart';

import '../../../data/db/app_database.dart';
import '../../../data/db/tables.dart';
import '../../../data/vocabulary_repository.dart';
import '../../../domain/time/clock.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../theme/palabra_colors.dart';
import '../../../theme/palabra_spacing.dart';
import '../../../theme/palabra_typography.dart';
import '../../../ui/spanish_text.dart';

/// One meaning on the word card, with everything the user may decide about it.
///
/// This is **the only place per-sense promotion exists**, and that is the reason
/// the row is this heavy. An Inbox row exposes sense 0 and nothing else, so
/// without this row the second and third meanings of a captured lemma — which
/// `CaptureRepository` copies faithfully and which the bundle is full of, at 5272
/// senses over 2920 lemmas — would be reference data the user can read and can
/// never take up.
///
/// Every action is a callback rather than a repository call: the row is rebuilt
/// by a Drift stream on every write it triggers, so it must stay a pure function
/// of [sense], or the button that starts a write and the state that write
/// produces end up disagreeing for one frame.
class SenseRow extends StatelessWidget {
  const SenseRow({
    required this.sense,
    required this.dayStartMs,
    required this.onPromote,
    required this.onSuspend,
    required this.onResume,
    required this.onEdit,
    required this.onRevert,
    this.highlighted = false,
    this.busy = false,
    super.key,
  });

  final SenseCard sense;

  /// Start of the current review day, from the injected [Clock].
  ///
  /// Passed in rather than derived here because nothing in this app may call
  /// `DateTime.now()` — the whole graph takes one clock so a test can move time
  /// and every screen moves with it, and «через 12 дней» is exactly the kind of
  /// string that is only reproducible until midnight otherwise.
  final int dayStartMs;

  /// Marks the sense a review or an Inbox row navigated here to show.
  final bool highlighted;

  /// A write is in flight; every action is disabled until it lands.
  final bool busy;

  /// «Учить это значение» — creates the unit if there is none, then promotes it.
  final VoidCallback onPromote;

  /// «Отложить», offered only while the unit is scheduled.
  final VoidCallback onSuspend;

  /// «Вернуть в повторение», the inverse.
  final VoidCallback onResume;

  /// «Исправить перевод» — through `EditingRepository`, which is what flips
  /// `dataSource` to `user` while preserving `originalGloss`.
  final VoidCallback onEdit;

  /// «вернуть исходное», offered only when [SenseCard.isEdited].
  final VoidCallback onRevert;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final unit = sense.unit;

    return Container(
      // A tint rather than a border or an animation: the highlight says "this
      // is the meaning you came from", and it has to survive being scrolled
      // past without becoming the loudest thing on the page.
      color: highlighted ? PalabraColors.sandTint : null,
      padding: const EdgeInsets.symmetric(
        horizontal: PalabraSpacing.gutter,
        vertical: PalabraSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                // Optically centred on the first line of the gloss rather than
                // on the whole paragraph, which for a 187-character gloss —
                // the longest in the shipped bundle — would put the marker
                // three lines down.
                padding: const EdgeInsets.only(top: PalabraSpacing.xs),
                child: UnitStatusMarker(unit: unit),
              ),
              const SizedBox(width: PalabraSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The FULL gloss, never `GlossText.display`. Shortening
                    // exists so a list row and a multiple-choice option are the
                    // same length; the word card is the record, and a record
                    // that ellipsises the thing it is a record of is useless.
                    Text(sense.sense.gloss, style: PalabraTypography.gloss),
                    if (sense.sense.definition case final definition?)
                      Padding(
                        padding: const EdgeInsets.only(top: PalabraSpacing.xs),
                        child: Text(definition, style: PalabraTypography.label),
                      ),
                    const SizedBox(height: PalabraSpacing.xs),
                    Text(_metaLine(l10n), style: PalabraTypography.label),
                    if (_scheduleLine(l10n) case final schedule?)
                      Padding(
                        padding: const EdgeInsets.only(top: PalabraSpacing.xs),
                        child: Text(schedule, style: PalabraTypography.label),
                      ),
                  ],
                ),
              ),
            ],
          ),
          _actions(l10n, unit),
          if (sense.examples.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: PalabraSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final example in sense.examples)
                    _ExampleLine(example: example),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// «в словаре · ваш перевод · значение из модели».
  ///
  /// Assembled with a separator rather than as one ARB string because the parts
  /// are independently present: only 3 of the 8 combinations ever occur on a
  /// bundled sense, and an ICU message with three optional clauses is unreadable
  /// as copy.
  String _metaLine(AppLocalizations l10n) => [
    unitStatusLabel(l10n, sense.unit),
    if (sense.isEdited) l10n.wordCardYourTranslation,
    if (sense.sense.dataSource == DataSource.aiFilled)
      l10n.wordCardAiFilledMarker,
  ].join(' · ');

  /// FSRS state in a sentence a human can act on, or null when there is none.
  ///
  /// At the app's fixed 0.9 retention FSRS schedules `interval ≈ round(stability)`,
  /// so «держится ~12 дней» is not a re-labelled internal number — it is what the
  /// number means. Nothing here renders stability, difficulty or a retrievability
  /// percentage raw: a figure the user cannot interpret is either noise or a
  /// score, and this product has neither.
  ///
  /// **The lapse clause appears only when there are lapses.** It used to be
  /// unconditional, so a word answered correctly three sessions running read
  /// «… · 0 срывов» — a failure counter volunteered about a word that has never
  /// failed, which is the shaming mechanic the brief forbids, and it turned the
  /// most common state in the product into a scoreboard with a zero on it. When
  /// the number is non-zero it stays, because there it is not a score but the
  /// explanation for why an old word is still on a short interval.
  String? _scheduleLine(AppLocalizations l10n) {
    final unit = sense.unit;
    if (unit == null || unit.status != UnitStatus.active) return null;

    // A promoted unit FSRS has never graded carries stability 0 and difficulty
    // 0 — there is no memory to describe yet, and quoting «держится ~0 дней»
    // would describe a word the user has simply not been shown.
    if (unit.fsrsState == FsrsState.fresh) return l10n.wordCardScheduleFresh;

    final stability = l10n.daysCount(unit.fsrsStability.round());
    final lapses = unit.lapses > 0 ? l10n.lapsesCount(unit.lapses) : null;
    final dueAt = unit.dueAt;

    // Day granularity, measured from the START of today's review day, so a card
    // scheduled for tomorrow reads «через 1 день» at 09:00 and at 23:00 alike.
    // A unit with no `dueAt` is one waiting to come back, which is the same
    // sentence as one that is due today — hence 0 rather than a third branch.
    final days = dueAt == null
        ? 0
        : ((dueAt - dayStartMs) / Duration.millisecondsPerDay).ceil();

    if (days <= 0) {
      return lapses == null
          ? l10n.wordCardScheduleDueNowNoLapses(stability)
          : l10n.wordCardScheduleDueNow(stability, lapses);
    }
    return lapses == null
        ? l10n.wordCardScheduleLineNoLapses(l10n.daysCount(days), stability)
        : l10n.wordCardScheduleLine(l10n.daysCount(days), stability, lapses);
  }

  Widget _actions(AppLocalizations l10n, LearningUnit? unit) {
    final scheduled = unit != null && unit.status == UnitStatus.active;
    final paused = unit != null && unit.status == UnitStatus.suspended;

    return Padding(
      padding: const EdgeInsets.only(left: PalabraSpacing.xl),
      child: Wrap(
        spacing: PalabraSpacing.sm,
        children: [
          if (scheduled)
            TextButton(
              onPressed: busy ? null : onSuspend,
              child: Text(l10n.wordCardPostpone),
            )
          else
            TextButton(
              onPressed: busy ? null : (paused ? onResume : onPromote),
              child: Text(
                paused ? l10n.wordCardResume : l10n.wordCardPromoteSense,
              ),
            ),
          TextButton(
            onPressed: busy ? null : onEdit,
            child: Text(l10n.wordCardEditGloss),
          ),
          if (sense.isEdited)
            TextButton(
              onPressed: busy ? null : onRevert,
              child: Text(l10n.wordCardRestoreOriginal),
            ),
        ],
      ),
    );
  }
}

/// A 12px mark for what the app is doing with one learning unit.
///
/// Lives here rather than in its own file because the two things that draw it —
/// this row and the conjugation grid — are two of the six files this feature
/// owns, and a widget with two call sites in one directory does not earn a
/// third.
///
/// Shape carries the meaning as well as colour: filled is scheduled, ringed is
/// waiting, hollow is not being learned. A user who cannot distinguish sage from
/// sand still reads three different marks — and the label next to it says the
/// same thing in words.
class UnitStatusMarker extends StatelessWidget {
  const UnitStatusMarker({required this.unit, super.key});

  /// Null when the sense or form was never taken up.
  final LearningUnit? unit;

  static const _size = 12.0;

  @override
  Widget build(BuildContext context) {
    final status = unit?.status;
    final filled = status == UnitStatus.active;
    final ringed = status == UnitStatus.inbox || status == UnitStatus.suspended;

    return ExcludeSemantics(
      child: Container(
        width: _size,
        height: _size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: filled
              ? PalabraColors.sageDark
              : (status == UnitStatus.suspended
                    ? PalabraColors.sandTint
                    : PalabraColors.cream),
          border: filled
              ? null
              : Border.all(
                  color: ringed
                      ? PalabraColors.sageDark
                      : PalabraColors.hairline,
                  width: PalabraSpacing.hairlineWidth,
                ),
        ),
      ),
    );
  }
}

/// «в словаре» / «в инбоксе» / «отложено» / «не изучается».
///
/// One function so the four screens that state a unit's status cannot drift into
/// four vocabularies for the same four states.
String unitStatusLabel(AppLocalizations l10n, LearningUnit? unit) =>
    switch (unit?.status) {
      UnitStatus.active => l10n.wordCardStatusActive,
      UnitStatus.inbox => l10n.wordCardStatusInbox,
      UnitStatus.suspended => l10n.wordCardStatusSuspended,
      null => l10n.wordCardStatusNotLearning,
    };

/// One attested sentence, with the citation CC BY-SA obliges us to carry.
///
/// The attribution is rendered verbatim and never linkified: nothing in this app
/// may initiate a network request, and a blue underlined string that does
/// nothing when tapped is worse than plain text.
class _ExampleLine extends StatelessWidget {
  const _ExampleLine({required this.example});

  final ExampleSentence example;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        left: PalabraSpacing.xl,
        top: PalabraSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SpanishText(example.sentence, size: SpanishTextSize.inline),
          if (example.translation case final translation?)
            Text(translation, style: PalabraTypography.label),
          if (example.attribution case final attribution?)
            Padding(
              padding: const EdgeInsets.only(top: PalabraSpacing.xs),
              // Plain `label`, with no colour override. The override restated
              // `label`'s own colour, which made it a no-op — and then an active
              // harm the moment `label` moved to `mutedStrong` for contrast: it
              // would have pinned the one line here that carries a licence
              // obligation back under the 4.5:1 floor.
              child: Text(attribution, style: PalabraTypography.label),
            ),
        ],
      ),
    );
  }
}
