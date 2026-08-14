import 'package:flutter/material.dart';

import 'palabra_colors.dart';

/// Every text style in the app, and the two font families behind them.
///
/// Both files are bundled OFL variable fonts, not platform fonts. That is a
/// correctness fix, not polish: the previous theme asked for `Georgia` with a
/// `Literata` fallback, and NEITHER exists on Android — so "Spanish words are
/// always italic serif", the single most identity-defining rule in the product,
/// silently resolved to the platform sans on half of target devices.
///
/// MEASURED, so nobody has to re-derive it: Flutter 3.47 maps [TextStyle.fontWeight]
/// straight onto the `wght` axis of these variable fonts — rendering at
/// `FontWeight.w600` is byte-identical to `FontVariation('wght', 600)`, and w200
/// renders LIGHTER than the default, which synthetic emboldening cannot do. So
/// plain `fontWeight` is used below and `fontVariations` is not needed.
/// `design_system_test.dart` asserts this equivalence, so an engine regression
/// that silently switched to fake-bold would fail the build.
abstract final class PalabraTypography {
  /// Serif for Spanish words, glosses and headings.
  static const serif = 'Literata';

  /// Sans for chrome, controls and IPA.
  static const sans = 'Inter';

  /// Only reached if the bundled asset fails to register, which would be a
  /// packaging bug — but a wrong serif beats no text at all.
  static const serifFallback = ['Georgia', 'Noto Serif', 'serif'];
  static const sansFallback = ['SF Pro Text', 'Roboto', 'sans-serif'];

  /// IPA renders in Inter, NOT in the serif, and this is not a style choice.
  ///
  /// Measured against the shipped bundle: of the 1438 lemmas that carry IPA,
  /// Literata is missing 22 of the characters they use — ɾ (443 occurrences), ʎ,
  /// ɣ, ʃ, ɲ, ʝ, the U+0361 tie bar and 15 more — so **37% of the bundle's IPA
  /// strings would render with tofu**. Inter is missing only six combining
  /// diacritics (U+031E, U+0320, U+0329, U+032A, U+032F, U+033A), which affect
  /// 3% of the strings; [ipaFallback] exists for exactly those six.
  static const ipaFallback = [
    'Charis SIL',
    'Doulos SIL',
    'Noto Sans',
    'Lucida Grande',
    'Arial Unicode MS',
    'DejaVu Sans',
    'sans-serif',
  ];

  /// A Spanish word, at the four sizes the product actually uses. Italic serif
  /// with no opt-out — `SpanishText` is the only sanctioned way to render one.
  static const spanishDisplay = TextStyle(
    fontFamily: serif,
    fontFamilyFallback: serifFallback,
    fontStyle: FontStyle.italic,
    fontSize: 30,
    height: 1.2,
    color: PalabraColors.espresso,
  );

  static const spanishTitle = TextStyle(
    fontFamily: serif,
    fontFamilyFallback: serifFallback,
    fontStyle: FontStyle.italic,
    fontSize: 22,
    height: 1.25,
    color: PalabraColors.espresso,
  );

  static const spanishBody = TextStyle(
    fontFamily: serif,
    fontFamilyFallback: serifFallback,
    fontStyle: FontStyle.italic,
    fontSize: 19,
    height: 1.3,
    color: PalabraColors.espresso,
  );

  /// For a Spanish word sitting inside a row of Russian text.
  static const spanishInline = TextStyle(
    fontFamily: serif,
    fontFamilyFallback: serifFallback,
    fontStyle: FontStyle.italic,
    fontSize: 16,
    height: 1.35,
    color: PalabraColors.espresso,
  );

  /// Glosses are in the user's own language — upright serif, never italic.
  /// The italic/upright contrast is what makes "which of these is the Spanish"
  /// answerable at a glance without any colour or label.
  static const gloss = TextStyle(
    fontFamily: serif,
    fontFamilyFallback: serifFallback,
    fontSize: 16,
    height: 1.35,
    color: PalabraColors.espresso,
  );

  /// Meta lines, section labels, hints.
  ///
  /// [PalabraColors.mutedStrong], not `muted`: at 12pt this is body-sized text
  /// by WCAG's reckoning (large starts at 18pt) and `muted` reads 3.91:1, under
  /// the 4.5:1 AA floor. 42 call sites take this style, which makes it the
  /// single largest piece of small print in the product.
  static const label = TextStyle(
    fontFamily: sans,
    fontFamilyFallback: sansFallback,
    fontSize: 12,
    height: 1.3,
    letterSpacing: 0.6,
    color: PalabraColors.mutedStrong,
  );

  /// A label that has to be read rather than skimmed — section headers above
  /// content, and the one-word answers on a chip.
  static const labelStrong = TextStyle(
    fontFamily: sans,
    fontFamilyFallback: sansFallback,
    fontSize: 12,
    height: 1.3,
    letterSpacing: 0.6,
    fontWeight: FontWeight.w600,
    color: PalabraColors.espresso,
  );

  /// Counts and dates. Tabular figures so a number that ticks down does not
  /// make the line next to it jitter.
  static const numeric = TextStyle(
    fontFamily: sans,
    fontFamilyFallback: sansFallback,
    fontSize: 14,
    height: 1.3,
    color: PalabraColors.espresso,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// Pronunciation. See [ipaFallback] for why this is the sans and not the serif.
  ///
  /// [PalabraColors.mutedStrong] at 14pt, for the reason given on [label] — and
  /// with more at stake: an IPA string is a sequence of unfamiliar glyphs the
  /// reader cannot reconstruct from context the way they can a half-legible
  /// word.
  static const ipa = TextStyle(
    fontFamily: sans,
    fontFamilyFallback: ipaFallback,
    fontSize: 14,
    height: 1.3,
    color: PalabraColors.mutedStrong,
  );

  /// A fully populated [TextTheme] so stock `ListTile`, `AlertDialog`,
  /// `SnackBar`, menus and buttons inherit the right font WITHOUT any call site
  /// passing a style. Every hole left here is a place where Material would fall
  /// back to Roboto and quietly break the page.
  static const textTheme = TextTheme(
    displayLarge: TextStyle(
      fontFamily: serif,
      fontFamilyFallback: serifFallback,
      fontSize: 34,
      height: 1.2,
      color: PalabraColors.espresso,
    ),
    displayMedium: TextStyle(
      fontFamily: serif,
      fontFamilyFallback: serifFallback,
      fontSize: 30,
      height: 1.2,
      color: PalabraColors.espresso,
    ),
    displaySmall: TextStyle(
      fontFamily: serif,
      fontFamilyFallback: serifFallback,
      fontSize: 26,
      height: 1.2,
      color: PalabraColors.espresso,
    ),
    headlineLarge: TextStyle(
      fontFamily: serif,
      fontFamilyFallback: serifFallback,
      fontSize: 24,
      height: 1.25,
      color: PalabraColors.espresso,
    ),
    headlineMedium: TextStyle(
      fontFamily: serif,
      fontFamilyFallback: serifFallback,
      fontSize: 22,
      height: 1.25,
      color: PalabraColors.espresso,
    ),
    // AlertDialog titles land here.
    headlineSmall: TextStyle(
      fontFamily: serif,
      fontFamilyFallback: serifFallback,
      fontSize: 20,
      height: 1.3,
      color: PalabraColors.espresso,
    ),
    titleLarge: TextStyle(
      fontFamily: serif,
      fontFamilyFallback: serifFallback,
      fontSize: 20,
      height: 1.3,
      color: PalabraColors.espresso,
    ),
    titleMedium: TextStyle(
      fontFamily: sans,
      fontFamilyFallback: sansFallback,
      fontSize: 16,
      height: 1.35,
      fontWeight: FontWeight.w600,
      color: PalabraColors.espresso,
    ),
    titleSmall: TextStyle(
      fontFamily: sans,
      fontFamilyFallback: sansFallback,
      fontSize: 14,
      height: 1.35,
      fontWeight: FontWeight.w600,
      color: PalabraColors.espresso,
    ),
    // ListTile titles and dialog bodies land here.
    bodyLarge: TextStyle(
      fontFamily: sans,
      fontFamilyFallback: sansFallback,
      fontSize: 16,
      height: 1.4,
      color: PalabraColors.espresso,
    ),
    bodyMedium: TextStyle(
      fontFamily: sans,
      fontFamilyFallback: sansFallback,
      fontSize: 14,
      height: 1.4,
      color: PalabraColors.espresso,
    ),
    // 13pt, so `mutedStrong` again — this is where Material puts `SnackBar`
    // supporting text and dialog subtitles, which nobody passes a style to.
    bodySmall: TextStyle(
      fontFamily: sans,
      fontFamilyFallback: sansFallback,
      fontSize: 13,
      height: 1.4,
      color: PalabraColors.mutedStrong,
    ),
    // Button labels land here.
    labelLarge: TextStyle(
      fontFamily: sans,
      fontFamilyFallback: sansFallback,
      fontSize: 15,
      height: 1.2,
      fontWeight: FontWeight.w600,
      color: PalabraColors.espresso,
    ),
    labelMedium: TextStyle(
      fontFamily: sans,
      fontFamilyFallback: sansFallback,
      fontSize: 13,
      height: 1.3,
      color: PalabraColors.espresso,
    ),
    labelSmall: label,
  );
}
