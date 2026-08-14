import 'package:flutter/material.dart';

import '../../../theme/palabra_colors.dart';
import '../../../theme/palabra_spacing.dart';
import '../../../ui/spanish_text.dart';

/// The nine characters a Russian keyboard layout cannot reach.
///
/// Small, and load-bearing. Every typed answer in this app is Spanish, typed on
/// a phone whose keyboard is Cyrillic; without this row `á` costs a layout
/// switch plus a long-press, which is enough friction that users simply stop
/// typing accents — and an answer with a missing accent grades **Hard** every
/// single time. That is the difference between accents being learnable and
/// accents being a permanent tax on the schedule.
///
/// `¿` and `¡` are here for cloze answers, which are surface forms lifted out
/// of real sentences and occasionally carry them.
///
/// The row inserts at the CURSOR rather than appending, because the commonest
/// use is fixing a word already typed — and it calls [onInsert] itself, since a
/// programmatic edit of a [TextEditingController] does not fire the field's
/// `onChanged`, and the review timer's keystroke mark hangs off that callback.
class AccentKeyRow extends StatelessWidget {
  const AccentKeyRow({
    required this.controller,
    this.onInsert,
    this.enabled = true,
    super.key,
  });

  /// In writing order for a Spanish keyboard: the five vowels, the diaeresis,
  /// `ñ`, then the two inverted marks.
  static const keys = <String>['á', 'é', 'í', 'ó', 'ú', 'ü', 'ñ', '¿', '¡'];

  final TextEditingController controller;

  /// Called after every insertion. Wire it to
  /// `ReviewSessionController.noteKeystroke`.
  final VoidCallback? onInsert;

  /// False once the answer is committed: the field is read-only then, and a key
  /// that edited it would let the user rewrite an answer that has already been
  /// graded and written to `review_logs`.
  final bool enabled;

  void _insert(String character) {
    final value = controller.value;
    final selection = value.selection;
    final text = value.text;

    // A controller that has never been focused reports an invalid selection
    // (offset -1); appending is the only sane reading of "at the cursor" then,
    // and `replaceRange(-1, ...)` would throw.
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;

    controller.value = TextEditingValue(
      text: text.replaceRange(start, end, character),
      selection: TextSelection.collapsed(offset: start + character.length),
    );
    onInsert?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(
            color: PalabraColors.hairline,
            width: PalabraSpacing.hairlineWidth,
          ),
        ),
      ),
      // Scrollable rather than wrapped: nine 44pt targets overflow a 360dp
      // phone by a few points, and a row that reflows to two lines moves the
      // «Проверить» button under the user's thumb between one card and the next.
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final key in keys)
              SizedBox(
                width: PalabraSpacing.minTapTarget,
                height: PalabraSpacing.minTapTarget,
                child: InkWell(
                  onTap: enabled ? () => _insert(key) : null,
                  child: Center(
                    child: SpanishText(
                      key,
                      size: SpanishTextSize.inline,
                      color: enabled
                          ? PalabraColors.espresso
                          : PalabraColors.muted,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
