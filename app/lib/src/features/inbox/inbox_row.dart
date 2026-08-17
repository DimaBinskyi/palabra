import 'package:flutter/material.dart';

import '../../data/triage_repository.dart';
import '../../domain/text/gloss_text.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/palabra_colors.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/spanish_text.dart';

/// One decision, rendered.
///
/// Three lines and nothing else: the Spanish word, what it means, and the two
/// or three facts that change the decision. No bouncing icons, no confetti, no
/// counter that looks like a streak — the Инбокс is a queue of judgements a
/// user makes hundreds of times, and anything that rewards a swipe turns a
/// judgement into a reflex.
///
/// The meta line carries the one thing that would otherwise be a surprise:
/// **«+6 форм» on a verb.** Promoting a verb creates its six presente units at
/// the same moment, so a row that promises "one word" and delivers seven cards
/// is a lie the user only discovers a week later, inside a session. «+2
/// значения» does the mirror job — it says that this row is ONE meaning of a
/// word that has more, so promoting it is not promoting the word.
class InboxRow extends StatelessWidget {
  const InboxRow({
    required this.entry,
    required this.selecting,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    super.key,
  });

  /// Rows in this list have real room, so the gloss is allowed far more than
  /// `GlossText.display`'s default caps.
  ///
  /// Those defaults (2 variants, 42 characters) exist so that a multiple-choice
  /// option's LENGTH is not a free hint — a constraint that has nothing to do
  /// with a list row. Clamping to two lines is the visual limit here; the
  /// character cap only stops a 187-character Wiktionary gloss from being
  /// measured in full on every frame.
  static const _glossVariants = 3;
  static const _glossChars = 96;

  /// The part of speech `CaptureRepository.captureManual` files a word the
  /// bundle has never heard of under.
  ///
  /// It is a placeholder, not a fact about the word — and it is an English one,
  /// so every word the user caught THEMSELVES used to carry «unknown» under it
  /// in a Russian UI. Dropped here rather than at capture, because that string
  /// is half of the `(language, text, part_of_speech)` dedupe key and changing
  /// it would fork every word already stored.
  static const _unknownPartOfSpeech = 'unknown';

  final InboxEntry entry;

  /// Multi-select is on somewhere in the list. Changes what a tap MEANS, which
  /// is why every row needs to know and not just the selected ones.
  final bool selecting;

  final bool selected;
  final VoidCallback onTap;

  /// Enters multi-select, or — already in it — offers «выбрать до сюда».
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    // The absence of a translation is a FACT about this row, not a line to
    // leave out. `GlossText.isEmpty` is the same test `ExerciseEligibility`
    // uses to refuse to ask about a unit, so a row that quietly closed up was
    // hiding the one thing that decides what promoting it will do: nothing.
    // The capture screen already promises this word will be «нужен перевод»
    // here — until now the Инбокс simply did not keep that promise.
    final needsGloss = GlossText.isEmpty(entry.gloss);
    final gloss = needsGloss
        ? ''
        : GlossText.display(
            entry.gloss,
            maxVariants: _glossVariants,
            maxChars: _glossChars,
          );
    final meta = _meta(l10n);

    return ListTile(
      // The checkmark appears only in multi-select. A permanently visible
      // checkbox column would make the resting state of the screen look like a
      // form to fill in, when it is a list to read.
      leading: selecting
          ? Icon(
              selected ? Icons.check_circle : Icons.circle_outlined,
              color: selected
                  ? PalabraColors.terracotta
                  : PalabraColors.hairline,
            )
          : null,
      title: SpanishText(
        entry.headword,
        size: SpanishTextSize.inline,
        maxLines: 1,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 122 senses in the shipped bundle have no usable gloss at all, and a
          // word caught on the Слово tab can be saved without one on purpose.
          // Both read as «нужен перевод» rather than as a blank line: the word
          // card is where it gets fixed, and nothing can ask about the unit
          // until it is.
          if (needsGloss)
            Text(l10n.captureNeedsGloss, style: PalabraTypography.label)
          else if (gloss.isNotEmpty)
            Text(
              gloss,
              style: PalabraTypography.gloss,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          if (meta.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: PalabraSpacing.xs),
              child: Text(meta, style: PalabraTypography.label),
            ),
        ],
      ),
      isThreeLine: (needsGloss || gloss.isNotEmpty) && meta.isNotEmpty,
      selected: selected,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }

  /// «verb · #12 · +2 значения · +6 форм», with every absent part dropped.
  ///
  /// The part of speech is rendered as the bundle stores it — free text,
  /// possibly multi-valued (`adj|noun`) — rather than through a Russian lookup
  /// table. Wiktionary's tag vocabulary is open-ended, so a table would be a
  /// permanent source of «?» for tags nobody predicted, and the tags themselves
  /// are the international lexicographic ones a language learner already reads.
  String _meta(AppLocalizations l10n) {
    // Multi-valued and free text, so the placeholder is filtered out of the
    // LIST rather than compared against the whole string.
    final partOfSpeech = [
      for (final tag in entry.partOfSpeech.split('|'))
        if (tag.isNotEmpty && tag != _unknownPartOfSpeech) tag,
    ].join('/');

    final parts = <String>[
      if (partOfSpeech.isNotEmpty) partOfSpeech,
      if (entry.frequencyRank case final rank?) '#$rank',
      if (entry.otherSenseCount > 0)
        l10n.inboxExtraSenses(entry.otherSenseCount),
      // «+6 форм» used to stand here, quoting the cascade a promotion would
      // run. It is gone with the cascade: promoting a verb now creates exactly
      // one card, and the number would be 123 rather than 6 — a promise of a
      // hundred cards that nothing is about to make. The paradigm is on the
      // word card and drilled only when the user asks for it, so the Inbox row
      // has nothing left to warn about.
    ];
    return parts.join(' · ');
  }
}

/// The row a window has not been hydrated into yet.
///
/// Static sand blocks at roughly a row's height, never a spinner and never a
/// shimmer — the same rule `PalabraAsync` states: a shimmer animates to suggest
/// progress it cannot know about, and this wait is four SQLite queries long.
/// The height matters more than the look: a placeholder shorter than the row
/// that replaces it makes the list jump under the user's thumb mid-scroll.
class InboxRowPlaceholder extends StatelessWidget {
  const InboxRowPlaceholder({super.key});

  /// Matches a two-line row with its meta line, at the default text scale.
  static const height = 88.0;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            PalabraSpacing.gutter,
            PalabraSpacing.lg,
            PalabraSpacing.gutter,
            PalabraSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final width in const [0.38, 0.72])
                Padding(
                  padding: const EdgeInsets.only(bottom: PalabraSpacing.md),
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: width,
                    child: const _Block(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block();

  @override
  Widget build(BuildContext context) => Container(
    height: 12,
    decoration: const BoxDecoration(
      color: PalabraColors.sandTint,
      borderRadius: PalabraSpacing.cardRadius,
    ),
  );
}
