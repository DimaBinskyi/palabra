import 'package:flutter/material.dart';

/// The "Palabra Editorial System" from the brief: warm, literary, calm, adult.
///
/// Deliberately not a learning-app look — no streaks, mascots, XP bars, neon or
/// tech-blue (brief, "Forbidden"). Closer to Moleskine and Readwise than to
/// Duolingo, because the product is an archive you keep, not a course you pass.
abstract final class PalabraColors {
  /// Warm cream, never pure white.
  static const cream = Color(0xFFFFF8F6);
  static const terracotta = Color(0xFF98382C);
  static const terracottaLight = Color(0xFFB85042);
  static const sage = Color(0xFFE3E4CD);
  static const sageDark = Color(0xFF485D50);

  /// Espresso, never black.
  static const espresso = Color(0xFF3A2E2A);
  static const muted = Color(0xFF8A7A73);
}

abstract final class PalabraTheme {
  /// Serif for words and headings. Literata is the design's choice; it is not
  /// bundled yet, so we fall back through the platform serifs.
  static const _serif = 'Georgia';
  static const _serifFallback = ['Literata', 'Times New Roman', 'serif'];

  /// Sans for chrome and controls.
  static const _sans = 'Inter';
  static const _sansFallback = ['SF Pro Text', 'Roboto', 'sans-serif'];

  /// How a Spanish word is always rendered: italic serif. This single rule does
  /// most of the work of making the app feel editorial rather than technical.
  static const spanishWord = TextStyle(
    fontFamily: _serif,
    fontFamilyFallback: _serifFallback,
    fontStyle: FontStyle.italic,
    fontSize: 30,
    height: 1.2,
    color: PalabraColors.espresso,
  );

  static const spanishWordSmall = TextStyle(
    fontFamily: _serif,
    fontFamilyFallback: _serifFallback,
    fontStyle: FontStyle.italic,
    fontSize: 19,
    color: PalabraColors.espresso,
  );

  /// Glosses are in the user's own language — upright serif, not italic.
  static const gloss = TextStyle(
    fontFamily: _serif,
    fontFamilyFallback: _serifFallback,
    fontSize: 16,
    height: 1.35,
    color: PalabraColors.espresso,
  );

  static const label = TextStyle(
    fontFamily: _sans,
    fontFamilyFallback: _sansFallback,
    fontSize: 12,
    letterSpacing: 0.6,
    color: PalabraColors.muted,
  );

  static ThemeData get light {
    const scheme = ColorScheme.light(
      primary: PalabraColors.terracotta,
      secondary: PalabraColors.sageDark,
      surface: PalabraColors.cream,
      onSurface: PalabraColors.espresso,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: PalabraColors.cream,
      fontFamily: _sans,
      fontFamilyFallback: _sansFallback,
      appBarTheme: const AppBarTheme(
        backgroundColor: PalabraColors.cream,
        surfaceTintColor: Colors.transparent,
        foregroundColor: PalabraColors.espresso,
        elevation: 0,
        centerTitle: false,
      ),
      dividerTheme: const DividerThemeData(
        color: PalabraColors.sage,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: PalabraColors.espresso,
        contentTextStyle: TextStyle(color: PalabraColors.cream),
        behavior: SnackBarBehavior.floating,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: InputBorder.none,
        focusedBorder: InputBorder.none,
        enabledBorder: InputBorder.none,
        hintStyle: TextStyle(color: PalabraColors.muted),
      ),
    );
  }
}
