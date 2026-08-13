import 'package:flutter/painting.dart';

/// The palette of the "Palabra Editorial System" from the brief: warm, literary,
/// calm, adult.
///
/// Deliberately not a learning-app look — no streaks, mascots, XP bars, neon or
/// tech-blue (brief, "Forbidden"). Closer to Moleskine and Readwise than to
/// Duolingo, because the product is an archive you keep, not a course you pass.
///
/// **The rule for adding anything here: no new hues, and no red/green semantic
/// pair.** Everything below is either one of the six locked values or a warm
/// derivative of cream. A green "correct" against a red "wrong" would import the
/// exact scoreboard language the brief forbids, so `success` is simply the sage
/// that is already on screen and failure is stated in words, never in red.
abstract final class PalabraColors {
  /// Warm cream, never pure white.
  static const cream = Color(0xFFFFF8F6);
  static const terracotta = Color(0xFF98382C);
  static const terracottaLight = Color(0xFFB85042);
  static const sage = Color(0xFFE3E4CD);
  static const sageDark = Color(0xFF485D50);

  /// Espresso, never black.
  static const espresso = Color(0xFF3A2E2A);

  /// De-emphasised text: labels, meta lines, IPA.
  ///
  /// Measured 3.91:1 on [cream] — enough for large text and UI components, short
  /// of the 4.5:1 WCAG AA asks of 12pt captions. It carries no information that
  /// is not also carried by position or by the string next to it.
  static const muted = Color(0xFF8A7A73);

  /// A 1px rule between rows and around cards. Cards in this product are flat:
  /// a shadow implies a floating object, and nothing here floats.
  static const hairline = Color(0xFFE9DED9);

  /// Barely-there lift for a card or sheet sitting on [cream].
  static const surfaceRaised = Color(0xFFFDF3F0);

  /// Pressed/hovered state and the skeleton blocks in `PalabraAsync` — the only
  /// two places a flat surface is allowed to change colour.
  static const sandTint = Color(0xFFF3E9E5);

  /// Deliberately the same value as [sageDark], not a green: see the class doc.
  static const success = sageDark;
}
