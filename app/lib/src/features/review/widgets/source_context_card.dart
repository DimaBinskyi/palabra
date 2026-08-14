import 'package:flutter/material.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../../theme/palabra_colors.dart';
import '../../../theme/palabra_spacing.dart';
import '../../../theme/palabra_typography.dart';

/// Where and when the user met this word.
///
/// This is the product's whole answer to «I keep forgetting this». A word that
/// keeps lapsing is not a failure to be branded — in an archive of words you
/// actually lived with, it is a memory that has come loose, and the way to
/// re-anchor it is to say where it came from. A leech counter would say the
/// same thing in the language of a scoreboard, which is the language this
/// product does not speak.
///
/// It appears on a LAPSE and nowhere else. Shown after every correct answer it
/// would be spent within a week and mean nothing by the time it was needed.
///
/// [contextPhrase] is rendered in the upright serif rather than as
/// `SpanishText`, and that is deliberate: the capture field behind it is
/// labelled «где / от кого», so the string may be Russian provenance, a Spanish
/// sentence, or both in one line. Nothing can tell them apart, and italicising a
/// Russian note would be a worse guess than leaving it upright.
class SourceContextCard extends StatelessWidget {
  const SourceContextCard({
    this.contextPhrase,
    this.placeName,
    this.capturedAt,
    this.onTap,
    super.key,
  });

  /// The sentence, or the note, the word was caught in.
  final String? contextPhrase;

  final String? placeName;

  final DateTime? capturedAt;

  /// Opens the word card. Null where there is nothing to open — a phrase with
  /// no head lemma has no card.
  final VoidCallback? onTap;

  /// True when there is nothing worth drawing a box around.
  ///
  /// Callers check this rather than the three fields, because "has provenance"
  /// is one question and it should have one answer.
  bool get isEmpty =>
      (contextPhrase?.trim().isEmpty ?? true) &&
      placeName == null &&
      capturedAt == null;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final phrase = contextPhrase?.trim();
    final place = placeName?.trim();

    final meta = <String>[
      if (capturedAt != null) l10n.reviewSourceMet(capturedAt!),
      if (place != null && place.isNotEmpty) place,
    ];

    final card = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(PalabraSpacing.md),
      decoration: const BoxDecoration(
        // Flat, with a rule instead of a shadow: a shadow implies a floating
        // object and nothing in this product floats.
        color: PalabraColors.surfaceRaised,
        borderRadius: PalabraSpacing.cardRadius,
        border: Border.fromBorderSide(
          BorderSide(
            color: PalabraColors.hairline,
            width: PalabraSpacing.hairlineWidth,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (phrase != null && phrase.isNotEmpty)
            Text(phrase, style: PalabraTypography.gloss),
          if (meta.isNotEmpty) ...[
            if (phrase != null && phrase.isNotEmpty)
              const SizedBox(height: PalabraSpacing.xs),
            Text(meta.join(' · '), style: PalabraTypography.label),
          ],
        ],
      ),
    );

    if (onTap == null) return card;
    return InkWell(
      onTap: onTap,
      borderRadius: PalabraSpacing.cardRadius,
      child: card,
    );
  }
}
