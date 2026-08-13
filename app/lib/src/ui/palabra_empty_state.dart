import 'package:flutter/material.dart';

import '../theme/palabra_spacing.dart';
import '../theme/palabra_typography.dart';

/// An empty list, said in a sentence.
///
/// No illustration, no icon, no mascot: an empty Inbox is a normal state of a
/// well-used archive, not a hole that needs decorating. Every empty state in
/// this app either states a fact («На сегодня всё.») or offers the one action
/// that fills it — never both a picture and an apology.
class PalabraEmptyState extends StatelessWidget {
  const PalabraEmptyState({
    required this.title,
    this.body,
    this.actionLabel,
    this.onAction,
    this.padding,
    super.key,
  }) : assert(
         (actionLabel == null) == (onAction == null),
         'an action needs both a label and a callback',
       );

  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          padding ??
          const EdgeInsets.fromLTRB(
            PalabraSpacing.gutter,
            PalabraSpacing.xxl,
            PalabraSpacing.gutter,
            PalabraSpacing.gutter,
          ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: PalabraTypography.gloss),
          if (body != null) ...[
            const SizedBox(height: PalabraSpacing.xs),
            Text(
              body!,
              style: PalabraTypography.gloss.copyWith(
                color: PalabraTypography.label.color,
              ),
            ),
          ],
          if (actionLabel != null) ...[
            const SizedBox(height: PalabraSpacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: PalabraSpacing.xs,
                  ),
                ),
                child: Text(actionLabel!),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
