import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../theme/palabra_spacing.dart';
import '../../ui/palabra_error_view.dart';
import '../../ui/palabra_scaffold.dart';

/// The only full-screen error state in the app.
///
/// It exists for exactly one failure: the app could not open its own bundled
/// dictionary, so there is no service graph and nothing else to draw. Every
/// other error in this product is inline, next to the thing that failed.
///
/// The «Подробности» expander is load-bearing rather than developer debris.
/// `BundledDictionary.open` throws a message that names the fix
/// («dictionary.sqlite is schema v1, this build needs v2. Run
/// tools/dictionary-pipeline/build_all.sh.»), and with no crash reporting
/// anywhere in this product, text on screen is the only route that message has
/// out of the device. [PalabraErrorView] renders it verbatim and selectable.
class BootFailureScreen extends StatelessWidget {
  const BootFailureScreen({required this.error, this.onRetry, super.key});

  final Object error;

  /// Re-runs boot. Worth offering because the realistic failures — a dictionary
  /// copy interrupted mid-write, a transient filesystem error — clear on a
  /// second attempt, and the alternative instruction is "reinstall the app".
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PalabraScreen(
      gutter: false,
      // Scrollable because this screen has to survive the largest Dynamic Type
      // setting on the smallest phone: a stack trace behind an expander plus
      // two paragraphs is exactly the shape that overflows a Column.
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: PalabraSpacing.xxl),
        child: PalabraErrorView(
          error: error,
          title: l10n.bootFailureTitle,
          message: l10n.bootFailureBody,
          onRetry: onRetry,
        ),
      ),
    );
  }
}
