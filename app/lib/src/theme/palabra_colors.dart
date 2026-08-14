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

  /// De-emphasised, at 18pt and up — and everything that is not text at all:
  /// icons, disabled controls, hints, dividers between meta blocks.
  ///
  /// Measured 3.914:1 on [cream] and 3.767:1 on [surfaceRaised]. That clears
  /// WCAG AA for LARGE text and for UI components (3.0:1) and misses the 4.5:1
  /// AA asks of body-sized text, which is why anything under 18pt takes
  /// [mutedStrong] instead. Flutter's own `textContrastGuideline` measures both
  /// numbers in `a11y_test.dart`, so this doc cannot drift from the pixels.
  static const muted = Color(0xFF8A7A73);

  /// The same de-emphasis, dark enough to be read at caption sizes.
  ///
  /// Measured 5.244:1 on [cream], 5.046:1 on [surfaceRaised] and 4.612:1 on
  /// [sandTint] — every surface a small label can land on clears 4.5:1.
  ///
  /// This is NOT a new hue, which the class rule forbids: [muted] is hue 18.3°
  /// at saturation 0.091 and this is hue 15.8° at saturation 0.089 — the same
  /// warm grey, one luminance step down (L 0.496 → 0.418). Side by side the
  /// difference reads as "further away", not as a second colour.
  ///
  /// Used ONLY by `PalabraTypography.label` (12pt), `.ipa` (14pt) and
  /// `textTheme.bodySmall` (13pt). A style that is 18pt or larger keeps [muted]:
  /// darkening those would flatten the hierarchy the palette exists to draw.
  static const mutedStrong = Color(0xFF746661);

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
