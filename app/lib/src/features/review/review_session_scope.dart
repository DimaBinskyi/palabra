/// Publishes the running review session to the exercise widgets below it.
///
/// `InheritedNotifier` is the whole mechanism: it holds a `Listenable`, and any
/// widget that calls `dependOnInheritedWidgetOfExactType` on it rebuilds when
/// the notifier fires. That last part is the trap this file is shaped to avoid.
///
/// **Read with [of], repaint with `ListenableBuilder`.** [of] deliberately does
/// NOT subscribe: a session scaffold that depended on the notifier would rebuild
/// its app bar, its progress line and its whole question area on every keystroke
/// — and a review session is the one screen in this app where a dropped frame is
/// unmissable, because the user is typing into it. The widgets that must
/// actually repaint wrap themselves in a `ListenableBuilder` at the LEAF, which
/// is a rebuild of a text span instead of a rebuild of a route.
///
/// [watch] exists for the rare widget that genuinely wants the whole subtree
/// rebuilt — the phase switch at the top of the session route is the only one in
/// this codebase — and it is a separate name so that choosing it is a decision
/// rather than an accident.
library;

import 'package:flutter/widgets.dart';

import 'review_session_controller.dart';

/// The `InheritedNotifier` carrying one [ReviewSessionController].
///
/// The controller is created by the route that pushes the session and disposed
/// with it, which is what makes «abandoning a session loses nothing» true: every
/// answer has already committed to the database, so there is nothing here worth
/// keeping alive past the pop.
class ReviewSessionScope extends InheritedNotifier<ReviewSessionController> {
  const ReviewSessionScope({
    required ReviewSessionController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  /// The session, WITHOUT subscribing to it.
  ///
  /// Safe to call from `build`, `initState` (via `didChangeDependencies`) and
  /// from a tap handler. Wrap whatever must repaint in a `ListenableBuilder`
  /// listening to the returned controller.
  static ReviewSessionController of(BuildContext context) {
    final controller = maybeOf(context);
    assert(
      controller != null,
      'no ReviewSessionScope above this widget — an exercise widget was built '
      'outside the review route',
    );
    return controller!;
  }

  /// [of], but null instead of an assertion when there is no session.
  ///
  /// For widgets that appear both inside a session and on the word card, where
  /// «is a review running» is a real question rather than a programming error.
  static ReviewSessionController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ReviewSessionScope>()?.notifier;

  /// The session, SUBSCRIBING this widget to every change it makes.
  ///
  /// Rebuilds the caller on every answer, every advance and every timer-driven
  /// notification. Use it only where the whole subtree really is a function of
  /// the phase; anywhere else it is the frame budget of a screen the user types
  /// into.
  static ReviewSessionController watch(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<ReviewSessionScope>();
    assert(
      scope != null,
      'no ReviewSessionScope above this widget — an exercise widget was built '
      'outside the review route',
    );
    return scope!.notifier!;
  }
}
