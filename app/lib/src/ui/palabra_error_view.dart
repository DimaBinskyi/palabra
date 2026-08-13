import 'package:flutter/material.dart';

import '../l10n/generated/app_localizations.dart';
import '../theme/palabra_spacing.dart';
import '../theme/palabra_typography.dart';

/// What the user sees when something failed.
///
/// The «Подробности» expander is not developer debris: this app has no crash
/// reporting, no analytics and no server, so raw text on screen is the ONLY
/// channel by which a failure can travel from the device to a fix. It stays
/// collapsed because a stack trace is not an explanation, and it is selectable
/// because the next step is always "paste this somewhere".
class PalabraErrorView extends StatelessWidget {
  const PalabraErrorView({
    required this.error,
    this.title,
    this.message,
    this.onRetry,
    this.compact = false,
    super.key,
  });

  final Object error;

  /// Defaults to «Что-то пошло не так».
  final String? title;

  /// A sentence that says what failed in the user's terms, when we know.
  final String? message;

  final VoidCallback? onRetry;

  /// Inline inside a list or a card rather than filling a screen.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 0 : PalabraSpacing.gutter,
        vertical: compact ? PalabraSpacing.md : PalabraSpacing.xxl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title ?? l10n.errorTitle,
            style: PalabraTypography.textTheme.headlineSmall,
          ),
          if (message != null) ...[
            const SizedBox(height: PalabraSpacing.sm),
            Text(message!, style: PalabraTypography.gloss),
          ],
          const SizedBox(height: PalabraSpacing.md),
          Theme(
            // The expander's own divider lines would read as a second, unrelated
            // list separator inside whatever is already drawing rules.
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              title: Text(l10n.actionDetails, style: PalabraTypography.label),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: SelectableText(
                    '$error',
                    style: PalabraTypography.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: PalabraSpacing.lg),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: onRetry,
                child: Text(l10n.actionRetry),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
