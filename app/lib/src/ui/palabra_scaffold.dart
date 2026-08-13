import 'package:flutter/material.dart';

import '../theme/palabra_spacing.dart';
import '../theme/palabra_typography.dart';

/// The page frame every screen uses.
///
/// It exists so that "cream page, flat app bar, 24pt gutter, no elevation" is
/// stated once. A screen that builds its own `Scaffold` + `AppBar` is how the
/// eleventh screen ends up with a shadow under its title and nobody notices for
/// a month.
class PalabraScreen extends StatelessWidget {
  const PalabraScreen({
    required this.child,
    this.title,
    this.titleWidget,
    this.actions,
    this.leading,
    this.bottom,
    this.floatingActionButton,
    this.gutter = true,
    this.safeArea = true,
    super.key,
  }) : assert(
         title == null || titleWidget == null,
         'give a title or a titleWidget, not both',
       );

  final Widget child;

  /// A Russian screen title. A SPANISH one goes in [titleWidget] as a
  /// `SpanishText`, because the italic-serif rule has no exceptions.
  final String? title;
  final Widget? titleWidget;

  final List<Widget>? actions;
  final Widget? leading;
  final PreferredSizeWidget? bottom;
  final Widget? floatingActionButton;

  /// Applies the 24pt page margin. Off for full-bleed lists that pad their own
  /// rows, which is most of them.
  final bool gutter;

  final bool safeArea;

  @override
  Widget build(BuildContext context) {
    final hasBar =
        title != null ||
        titleWidget != null ||
        actions != null ||
        leading != null ||
        bottom != null;

    Widget body = child;
    if (gutter) {
      body = Padding(padding: PalabraSpacing.pagePadding, child: body);
    }
    if (safeArea) {
      body = SafeArea(top: !hasBar, child: body);
    }

    return Scaffold(
      appBar: hasBar
          ? AppBar(
              title: titleWidget ?? (title == null ? null : Text(title!)),
              actions: actions,
              leading: leading,
              bottom: bottom,
            )
          : null,
      body: body,
      floatingActionButton: floatingActionButton,
    );
  }
}

/// The small caps line that opens a section: «ИНБОКС — 12», «ЗНАЧЕНИЕ».
///
/// It does not upper-case anything itself. Russian upper-casing is lossy in
/// ways that matter (`ё` and abbreviations), and the strings that should shout
/// already arrive shouting from the ARB — so what you write is what is read
/// aloud, and a screen reader never spells out a word letter by letter.
class PalabraSectionLabel extends StatelessWidget {
  const PalabraSectionLabel(this.text, {this.trailing, super.key});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final label = Text(text, style: PalabraTypography.labelStrong);
    return Padding(
      padding: const EdgeInsets.only(bottom: PalabraSpacing.sm),
      child: trailing == null
          ? label
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(child: label),
                trailing!,
              ],
            ),
    );
  }
}
