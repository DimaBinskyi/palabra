import 'package:flutter/painting.dart';

/// The spacing scale. Small enough to memorise, which is the point: a scale
/// nobody can hold in their head gets ignored and the padding starts drifting.
abstract final class PalabraSpacing {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 32.0;

  /// The page margin. Every screen breathes at 24 — the capture screen already
  /// did, and matching it is most of what makes the rest of the app look like
  /// the same product.
  static const gutter = 24.0;

  /// Cards, chips, fields. Almost square: a pill radius reads as a toy.
  static const radius = 6.0;

  /// Bottom sheets only, where the curve has to be visible against the page.
  static const sheetRadius = 16.0;

  static const hairlineWidth = 1.0;

  /// The floor for anything tappable, asserted by the a11y tests. Material's
  /// own default is 48 on Android and 44 on iOS; we take the stricter reading
  /// and apply 44 everywhere.
  static const minTapTarget = 44.0;

  static const pagePadding = EdgeInsets.symmetric(horizontal: gutter);
  static const cardRadius = BorderRadius.all(Radius.circular(radius));
  static const sheetTopRadius = BorderRadius.vertical(
    top: Radius.circular(sheetRadius),
  );
}
