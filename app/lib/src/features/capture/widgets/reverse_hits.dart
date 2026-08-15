import 'package:flutter/material.dart';

import '../../../domain/enrichment/enrichment_provider.dart';
import '../../../domain/text/gloss_text.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../theme/palabra_spacing.dart';
import '../../../theme/palabra_typography.dart';
import '../../../ui/palabra_scaffold.dart';
import '../../../ui/spanish_text.dart';

/// The ru→es half of the capture field.
///
/// A Russian speaker's phone sits in the Cyrillic layout, so «дом» is typed into
/// the capture field constantly — and until this existed it produced «НЕТ В
/// СЛОВАРЕ — НАПИШИТЕ ПЕРЕВОД САМИ» about a word the bundle has had all along,
/// which is both wrong and slightly insulting. Given `glossFolded` and
/// [ReverseHit] already existed, turning the worst dead end in the product into
/// a working dictionary was nearly free.
///
/// A row is a *candidate*, not a capture: tapping one hands the Spanish headword
/// back to the field, and the normal es→ru path then asks the question this
/// screen always asks — which of these meanings did you actually meet. That is
/// deliberate. A reverse hit knows one sense of one lemma, and capturing
/// straight from it would silently pick a meaning for the user.
class ReverseHits extends StatelessWidget {
  const ReverseHits({
    required this.hits,
    required this.onSelect,
    this.padding,
    super.key,
  });

  /// Best match first, as [EnrichmentProvider] ranked them.
  final List<ReverseHit> hits;

  final ValueChanged<ReverseHit> onSelect;

  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return ListView.builder(
      // The capture field holds focus while these candidates are on screen, so
      // the software keyboard is covering the tab bar. Dragging the list is the
      // gesture that gets it back — see `CaptureScreen._dismissKeyboard`.
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding:
          padding ??
          const EdgeInsets.fromLTRB(
            0,
            PalabraSpacing.lg,
            0,
            PalabraSpacing.xxl,
          ),
      itemCount: hits.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: PalabraSpacing.gutter,
            ),
            child: PalabraSectionLabel(l10n.captureReverseTitle),
          );
        }
        final hit = hits[index - 1];
        return _ReverseHitRow(hit: hit, onTap: () => onSelect(hit));
      },
    );
  }
}

class _ReverseHitRow extends StatelessWidget {
  const _ReverseHitRow({required this.hit, required this.onTap});

  final ReverseHit hit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ipa = hit.ipa;

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: PalabraSpacing.minTapTarget,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: PalabraSpacing.gutter,
            vertical: PalabraSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // A Wrap, not a baseline-aligned Row: at 3x text scale the IPA
              // would otherwise run off the right edge instead of dropping to
              // its own line. IPA renders in the sans by token — Literata is
              // missing 22 of the characters the bundle uses.
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: PalabraSpacing.sm,
                runSpacing: PalabraSpacing.xs,
                children: [
                  SpanishText(hit.word),
                  if (ipa != null) Text(ipa, style: PalabraTypography.ipa),
                ],
              ),
              const SizedBox(height: PalabraSpacing.xs),
              // Shortened here rather than in the provider: raw glosses run to
              // 187 characters, and a row is not where a user reads prose.
              Text(
                GlossText.display(hit.gloss),
                style: PalabraTypography.gloss,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
