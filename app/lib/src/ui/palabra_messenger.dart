import 'package:flutter/material.dart';

import '../l10n/generated/app_localizations.dart';
import '../theme/palabra_spacing.dart';

/// Implemented by the navigation shell's scope so the messenger can tell a tab
/// page from a pushed route.
///
/// The shell lives in `features/`, which the UI kit must not import — a widget
/// kit that depends on a feature is a cycle waiting to happen. An interface the
/// shell implements inverts that dependency and costs one ancestor walk per
/// snackbar.
abstract interface class PalabraShellMarker {
  bool get insideShell;
}

/// Every snackbar in the app.
///
/// Two things go wrong if screens call `ScaffoldMessenger` directly. First,
/// a floating snackbar sits at the bottom of the `Scaffold`, which inside the
/// tab shell is BEHIND the `NavigationBar` — so the capture confirmation, the
/// most-seen message in the product, is invisible exactly where it matters.
/// Second, undo is the app's answer to destructive actions (a confirm dialog
/// per deletion is friction; undo is strictly better), and an undo that is
/// hand-rolled per screen will eventually be hand-rolled without the undo.
abstract final class PalabraMessenger {
  /// Clears the `NavigationBar`. 64pt of bar plus a 16pt margin.
  static const _shellInset = 80.0;
  static const _routeInset = 16.0;

  static void show(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 2),
    SnackBarAction? action,
  }) {
    final messenger = ScaffoldMessenger.of(context)
      // Capture is fast enough that two words can be saved inside one snackbar's
      // life; queueing them would show a stale confirmation for the word before.
      ..hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        duration: duration,
        // `SnackBar.persist` defaults to `action != null`, so EVERY «Отменить»
        // message in this app ignored its own [duration] and stayed on screen
        // until something else replaced it. Measured on the simulator: the
        // «496 слов — в словаре» bar from a bulk promotion was still covering
        // the bottom of the screen 25 seconds later — over the collection list,
        // over the word card's action row, over «+ ещё одна встреча», and over
        // a modal dialog. A snackbar is a message, not a permanent chrome
        // element, and undo lives on for [duration] because that is how long
        // the app promised to hold the door open.
        persist: false,
        action: action,
        margin: EdgeInsets.fromLTRB(
          PalabraSpacing.lg,
          0,
          PalabraSpacing.lg,
          _insideShell(context) ? _shellInset : _routeInset,
        ),
      ),
    );
  }

  /// A message with «Отменить», held open long enough to actually be read and
  /// acted on. One entry per action, including a bulk action.
  static void undo(
    BuildContext context,
    String message, {
    required VoidCallback onUndo,
    Duration duration = const Duration(seconds: 6),
  }) {
    final label = AppLocalizations.of(context).actionUndo;
    show(
      context,
      message,
      duration: duration,
      action: SnackBarAction(label: label, onPressed: onUndo),
    );
  }

  static bool _insideShell(BuildContext context) {
    var inside = false;
    context.visitAncestorElements((element) {
      // Typed as Object so `is` promotes: the marker is deliberately not a
      // Widget subtype, and a pushed route's ancestors do not include the
      // shell's scope even though both live under the same Navigator — which is
      // exactly the distinction being made here.
      final Object widget = element.widget;
      if (widget is PalabraShellMarker) {
        inside = widget.insideShell;
        return false;
      }
      return true;
    });
    return inside;
  }
}
