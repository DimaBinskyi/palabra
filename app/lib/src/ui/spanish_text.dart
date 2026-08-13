import 'package:flutter/material.dart';

import '../l10n/generated/app_localizations.dart';
import '../theme/palabra_typography.dart';

/// The four sizes a Spanish word is ever rendered at.
enum SpanishTextSize {
  /// The headword on a word card, the capture field, the prompt of an exercise.
  display,

  /// A section heading or a dialog title.
  title,

  /// A row in a list.
  body,

  /// A word sitting inside a line of Russian.
  inline,
}

/// A Spanish string. Always italic serif — there is no opt-out, and that is the
/// whole point of the widget.
///
/// "Spanish words are always italic serif" is the product's single most
/// identity-defining rule, and a rule that every screen re-implements is a rule
/// that decays: the capture screen alone already grew two hand-rolled copies of
/// it, both of which named a font that does not exist on Android. There is
/// deliberately no `style` parameter; [color] exists only because a distractor
/// option and an irregular verb stem legitimately need one.
class SpanishText extends StatelessWidget {
  const SpanishText(
    this.text, {
    this.size = SpanishTextSize.body,
    this.color,
    this.textAlign,
    this.maxLines,
    this.overflow,
    super.key,
  });

  final String text;
  final SpanishTextSize size;
  final Color? color;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  TextStyle get _style => switch (size) {
    SpanishTextSize.display => PalabraTypography.spanishDisplay,
    SpanishTextSize.title => PalabraTypography.spanishTitle,
    SpanishTextSize.body => PalabraTypography.spanishBody,
    SpanishTextSize.inline => PalabraTypography.spanishInline,
  };

  @override
  Widget build(BuildContext context) {
    Widget child = Text(
      text,
      style: color == null ? _style : _style.copyWith(color: color),
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow ?? (maxLines == null ? null : TextOverflow.ellipsis),
    );

    // At the display size a 30pt line already fills the width of a phone, so
    // beyond ~1.8x the layout stops being a layout. Smaller sizes scale freely:
    // clamping body text would be taking accessibility away from someone who
    // asked for it.
    if (size == SpanishTextSize.display || size == SpanishTextSize.title) {
      child = MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.8,
        child: child,
      );
    }

    // Flutter's semantics tree has no per-node language, so VoiceOver and
    // TalkBack read this Spanish word with the user's Russian voice — «casa»
    // comes out as "каса". Announcing the language first is the honest
    // mitigation; tap-to-hear on the word card is the other half.
    return Semantics(
      label: AppLocalizations.of(context).spanishSemantics(text),
      excludeSemantics: true,
      child: child,
    );
  }
}
