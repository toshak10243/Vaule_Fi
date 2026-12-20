import 'package:flutter/material.dart';

import 'valufi_colors.dart';

/// Central theme builder for ValuFi light and dark modes (docs/03_MOBILE_UI_UX.md [U-03]).
abstract final class ValuFiTheme {
  static const double radiusSmall = 8;
  static const double radiusChip = 12;
  static const double radiusForm = 16;
  static const double radiusCard = 20;
  static const double radiusHero = 24;

  static ThemeData light() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: ValuFiColors.brandGreen,
      onPrimary: Colors.white,
      secondary: ValuFiColors.forestInk,
      onSecondary: Colors.white,
      tertiary: ValuFiColors.growthMint,
      onTertiary: ValuFiColors.deepEmerald,
      error: ValuFiColors.lightExpense,
      onError: Colors.white,
      surface: ValuFiColors.lightSurface,
      onSurface: ValuFiColors.lightTextPrimary,
      outline: ValuFiColors.lightDivider,
    );

    return _baseTheme(
      colorScheme: scheme,
      scaffoldBackgroundColor: ValuFiColors.lightBackground,
      semantic: ValuFiSemanticColors.light,
      appBarForeground: ValuFiColors.lightTextPrimary,
    );
  }

  static ThemeData dark() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: ValuFiColors.growthMint,
      onPrimary: ValuFiColors.deepEmerald,
      secondary: ValuFiColors.paleMint,
      onSecondary: ValuFiColors.deepEmerald,
      tertiary: ValuFiColors.brandGreen,
      onTertiary: Colors.white,
      error: ValuFiColors.darkExpense,
      onError: ValuFiColors.deepEmerald,
      surface: ValuFiColors.darkSurface,
      onSurface: ValuFiColors.darkTextPrimary,
      outline: ValuFiColors.darkDivider,
    );

    return _baseTheme(
      colorScheme: scheme,
      scaffoldBackgroundColor: ValuFiColors.darkBackground,
      semantic: ValuFiSemanticColors.dark,
      appBarForeground: ValuFiColors.darkTextPrimary,
    );
  }

  static ThemeData _baseTheme({
    required ColorScheme colorScheme,
    required Color scaffoldBackgroundColor,
    required ValuFiSemanticColors semantic,
    required Color appBarForeground,
  }) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBackgroundColor,
      extensions: [semantic],
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBackgroundColor,
        foregroundColor: appBarForeground,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: colorScheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: BorderSide(color: semantic.divider),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: semantic.divider,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusForm),
          ),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      textTheme: _textTheme(colorScheme.onSurface, semantic.textSecondary),
    );
  }

  static TextTheme _textTheme(Color primary, Color secondary) {
    return TextTheme(
      displaySmall: TextStyle(
        fontSize: 34,
        height: 1.24,
        fontWeight: FontWeight.w700,
        color: primary,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      headlineMedium: TextStyle(
        fontSize: 26,
        height: 1.3,
        fontWeight: FontWeight.w700,
        color: primary,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: primary,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        height: 1.35,
        fontWeight: FontWeight.w600,
        color: primary,
      ),
      bodyLarge: TextStyle(
        fontSize: 16,
        height: 1.4,
        fontWeight: FontWeight.w400,
        color: primary,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        height: 1.45,
        fontWeight: FontWeight.w400,
        color: primary,
      ),
      bodySmall: TextStyle(
        fontSize: 13,
        height: 1.4,
        fontWeight: FontWeight.w400,
        color: secondary,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        height: 1.35,
        fontWeight: FontWeight.w600,
        color: primary,
      ),
    );
  }
}

extension ValuFiThemeContext on BuildContext {
  ValuFiSemanticColors get semanticColors =>
      Theme.of(this).extension<ValuFiSemanticColors>() ??
      ValuFiSemanticColors.light;
}
