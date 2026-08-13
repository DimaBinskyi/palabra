// `CupertinoPageTransitionsBuilder` lives in the cupertino library, not in
// material — this is the only reason this import exists.
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'palabra_colors.dart';
import 'palabra_spacing.dart';
import 'palabra_typography.dart';

// Re-exported so a screen needs one theme import, not three, and so the tokens
// keep a single entry point after they were split out of this file.
export 'palabra_colors.dart';
export 'palabra_spacing.dart';
export 'palabra_typography.dart';

/// Composition only: this file turns the tokens into the component themes, and
/// holds no values of its own.
///
/// It exists because Material's defaults are loud. Every entry below is either
/// removing something Material adds (elevation, surface tints, splashes, the
/// ERROR-RED badge, the blue selection handles) or restating a token so a stock
/// widget inherits it without the call site passing a style. A screen that has
/// to style a `ListTile` is a bug in this file.
abstract final class PalabraTheme {
  /// The only theme. `darkTheme` points here too — see [dark].
  static ThemeData get light {
    // Spelled out rather than derived from a seed: `ColorScheme.fromSeed` would
    // generate tonal palettes we do not want, and a single unset role is enough
    // for Material to put its default purple on a menu or a text field.
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: PalabraColors.terracotta,
      onPrimary: PalabraColors.cream,
      primaryContainer: PalabraColors.sandTint,
      onPrimaryContainer: PalabraColors.espresso,
      secondary: PalabraColors.sageDark,
      onSecondary: PalabraColors.cream,
      secondaryContainer: PalabraColors.sage,
      onSecondaryContainer: PalabraColors.espresso,
      tertiary: PalabraColors.terracottaLight,
      onTertiary: PalabraColors.cream,
      // Deliberately terracotta, not red: the palette has no red/green semantic
      // pair, and Material would otherwise paint validation errors and badges
      // in a hue that appears nowhere else in the product.
      error: PalabraColors.terracotta,
      onError: PalabraColors.cream,
      errorContainer: PalabraColors.sandTint,
      onErrorContainer: PalabraColors.terracotta,
      surface: PalabraColors.cream,
      onSurface: PalabraColors.espresso,
      surfaceContainerLowest: PalabraColors.cream,
      surfaceContainerLow: PalabraColors.surfaceRaised,
      surfaceContainer: PalabraColors.surfaceRaised,
      surfaceContainerHigh: PalabraColors.sandTint,
      surfaceContainerHighest: PalabraColors.sandTint,
      onSurfaceVariant: PalabraColors.muted,
      outline: PalabraColors.hairline,
      outlineVariant: PalabraColors.hairline,
      shadow: PalabraColors.espresso,
      scrim: PalabraColors.espresso,
      inverseSurface: PalabraColors.espresso,
      onInverseSurface: PalabraColors.cream,
      inversePrimary: PalabraColors.sage,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: PalabraColors.cream,
      canvasColor: PalabraColors.cream,
      dividerColor: PalabraColors.hairline,
      fontFamily: PalabraTypography.sans,
      fontFamilyFallback: PalabraTypography.sansFallback,
      textTheme: PalabraTypography.textTheme,

      // "No excess animation" is a hard principle, so the ink ripple goes and a
      // flat sand highlight takes its place — enough to confirm a tap landed,
      // not enough to draw the eye.
      splashFactory: NoSplash.splashFactory,
      highlightColor: PalabraColors.sandTint,
      hoverColor: PalabraColors.sandTint,
      focusColor: PalabraColors.sandTint,
      splashColor: Colors.transparent,

      // Cupertino on iOS keeps the edge-swipe back gesture, which users there
      // treat as a system guarantee; FadeUpwards on Android is the quietest of
      // the stock builders.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
        },
      ),

      appBarTheme: const AppBarThemeData(
        backgroundColor: PalabraColors.cream,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        foregroundColor: PalabraColors.espresso,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: PalabraTypography.spanishTitle,
        iconTheme: IconThemeData(color: PalabraColors.espresso, size: 22),
      ),

      iconTheme: const IconThemeData(color: PalabraColors.espresso, size: 20),

      dividerTheme: const DividerThemeData(
        color: PalabraColors.hairline,
        thickness: PalabraSpacing.hairlineWidth,
        space: PalabraSpacing.hairlineWidth,
      ),

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: PalabraColors.cream,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        indicatorColor: PalabraColors.sage,
        indicatorShape: const StadiumBorder(),
        elevation: 0,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          return states.contains(WidgetState.selected)
              ? PalabraTypography.labelStrong.copyWith(
                  color: PalabraColors.terracotta,
                )
              : PalabraTypography.label;
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          return IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? PalabraColors.terracotta
                : PalabraColors.muted,
          );
        }),
      ),

      // Material paints badges in `colorScheme.error` by default, which on any
      // stock theme is a shouting red. A red badge is a manipulation device; a
      // sage one is a fact. Numerals always, never a bare dot — an unexplained
      // dot is "unfinished business", which is the FOMO the brief forbids.
      badgeTheme: const BadgeThemeData(
        backgroundColor: PalabraColors.sage,
        textColor: PalabraColors.espresso,
        textStyle: PalabraTypography.labelStrong,
        smallSize: 8,
        largeSize: 18,
        padding: EdgeInsets.symmetric(horizontal: PalabraSpacing.xs),
      ),

      cardTheme: const CardThemeData(
        color: PalabraColors.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        // Flat, with a rule instead of a shadow: a shadow implies a floating
        // object and nothing in this product floats.
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: PalabraSpacing.cardRadius,
          side: BorderSide(
            color: PalabraColors.hairline,
            width: PalabraSpacing.hairlineWidth,
          ),
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: PalabraColors.terracotta,
          foregroundColor: PalabraColors.cream,
          disabledBackgroundColor: PalabraColors.sandTint,
          disabledForegroundColor: PalabraColors.muted,
          elevation: 0,
          minimumSize: const Size(0, PalabraSpacing.minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: PalabraSpacing.xl),
          textStyle: PalabraTypography.textTheme.labelLarge,
          shape: const RoundedRectangleBorder(
            borderRadius: PalabraSpacing.cardRadius,
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: PalabraColors.terracotta,
          disabledForegroundColor: PalabraColors.muted,
          minimumSize: const Size(0, PalabraSpacing.minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: PalabraSpacing.md),
          textStyle: PalabraTypography.textTheme.labelLarge,
          shape: const RoundedRectangleBorder(
            borderRadius: PalabraSpacing.cardRadius,
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: PalabraColors.espresso,
          disabledForegroundColor: PalabraColors.muted,
          side: const BorderSide(
            color: PalabraColors.hairline,
            width: PalabraSpacing.hairlineWidth,
          ),
          minimumSize: const Size(0, PalabraSpacing.minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: PalabraSpacing.xl),
          textStyle: PalabraTypography.textTheme.labelLarge,
          shape: const RoundedRectangleBorder(
            borderRadius: PalabraSpacing.cardRadius,
          ),
        ),
      ),

      chipTheme: const ChipThemeData(
        backgroundColor: PalabraColors.surfaceRaised,
        selectedColor: PalabraColors.sage,
        disabledColor: PalabraColors.sandTint,
        surfaceTintColor: Colors.transparent,
        checkmarkColor: PalabraColors.espresso,
        showCheckmark: false,
        elevation: 0,
        pressElevation: 0,
        labelStyle: PalabraTypography.labelStrong,
        secondaryLabelStyle: PalabraTypography.label,
        padding: EdgeInsets.symmetric(
          horizontal: PalabraSpacing.md,
          vertical: PalabraSpacing.sm,
        ),
        side: BorderSide(
          color: PalabraColors.hairline,
          width: PalabraSpacing.hairlineWidth,
        ),
        shape: RoundedRectangleBorder(borderRadius: PalabraSpacing.cardRadius),
      ),

      listTileTheme: const ListTileThemeData(
        tileColor: Colors.transparent,
        selectedTileColor: PalabraColors.sandTint,
        iconColor: PalabraColors.muted,
        textColor: PalabraColors.espresso,
        selectedColor: PalabraColors.terracotta,
        minVerticalPadding: PalabraSpacing.md,
        horizontalTitleGap: PalabraSpacing.md,
        contentPadding: EdgeInsets.symmetric(horizontal: PalabraSpacing.gutter),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),

      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: PalabraColors.cream,
        modalBackgroundColor: PalabraColors.cream,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        showDragHandle: true,
        dragHandleColor: PalabraColors.hairline,
        shape: RoundedRectangleBorder(
          borderRadius: PalabraSpacing.sheetTopRadius,
        ),
      ),

      dialogTheme: const DialogThemeData(
        backgroundColor: PalabraColors.cream,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: PalabraTypography.spanishTitle,
        contentTextStyle: PalabraTypography.gloss,
        shape: RoundedRectangleBorder(borderRadius: PalabraSpacing.cardRadius),
      ),

      snackBarTheme: const SnackBarThemeData(
        backgroundColor: PalabraColors.espresso,
        contentTextStyle: TextStyle(
          fontFamily: PalabraTypography.sans,
          fontFamilyFallback: PalabraTypography.sansFallback,
          fontSize: 14,
          height: 1.35,
          color: PalabraColors.cream,
        ),
        actionTextColor: PalabraColors.sage,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: PalabraSpacing.cardRadius),
      ),

      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: PalabraColors.terracotta,
        circularTrackColor: PalabraColors.sandTint,
        linearTrackColor: PalabraColors.sandTint,
        linearMinHeight: 2,
        strokeWidth: 2,
      ),

      // Material's default selection handles and cursor are the platform blue,
      // the one hue the brief names as forbidden.
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: PalabraColors.terracotta,
        selectionColor: PalabraColors.sage,
        selectionHandleColor: PalabraColors.terracotta,
      ),

      // Fields in this product are lines of writing, not boxes to fill in.
      inputDecorationTheme: const InputDecorationThemeData(
        border: InputBorder.none,
        focusedBorder: InputBorder.none,
        enabledBorder: InputBorder.none,
        errorBorder: InputBorder.none,
        focusedErrorBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        isDense: true,
        filled: false,
        contentPadding: EdgeInsets.symmetric(vertical: PalabraSpacing.sm),
        hintStyle: TextStyle(color: PalabraColors.muted),
        errorStyle: PalabraTypography.label,
      ),

      // Used by the «Подробности» expander on the error view; the stock version
      // draws a divider above and below itself.
      expansionTileTheme: const ExpansionTileThemeData(
        backgroundColor: Colors.transparent,
        collapsedBackgroundColor: Colors.transparent,
        iconColor: PalabraColors.muted,
        collapsedIconColor: PalabraColors.muted,
        textColor: PalabraColors.espresso,
        collapsedTextColor: PalabraColors.muted,
        shape: Border(),
        collapsedShape: Border(),
        tilePadding: EdgeInsets.zero,
        childrenPadding: EdgeInsets.only(bottom: PalabraSpacing.md),
      ),

      tooltipTheme: const TooltipThemeData(
        decoration: BoxDecoration(
          color: PalabraColors.espresso,
          borderRadius: PalabraSpacing.cardRadius,
        ),
        textStyle: TextStyle(
          fontFamily: PalabraTypography.sans,
          fontFamilyFallback: PalabraTypography.sansFallback,
          fontSize: 12,
          color: PalabraColors.cream,
        ),
      ),
    );
  }

  /// There is no dark theme, and this is not an omission.
  ///
  /// `MaterialApp.darkTheme` still has to be given something: without it, a
  /// phone in dark mode gets Material's default dark dialogs, menus and
  /// selection toolbars floating over a cream page. Pointing it at [light] is
  /// what makes "light only" actually mean light only.
  static ThemeData get dark => light;

  // ---------------------------------------------------------------------------
  // Compatibility surface.
  //
  // `app.dart` (T4.1) and `capture_screen.dart` (T5.1) still reference these
  // four names. They are aliases onto `PalabraTypography`, kept only so the tree
  // compiles between waves; both call sites move to `SpanishText` and the
  // typography tokens, and these go with them.
  // ---------------------------------------------------------------------------

  static const spanishWord = PalabraTypography.spanishDisplay;
  static const spanishWordSmall = PalabraTypography.spanishBody;
  static const gloss = PalabraTypography.gloss;
  static const label = PalabraTypography.label;
}
