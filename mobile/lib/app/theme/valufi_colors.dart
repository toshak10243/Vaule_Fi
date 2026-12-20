import 'package:flutter/material.dart';

/// Core ValuFi Brand Kit colors and semantic UI tokens (docs/03_MOBILE_UI_UX.md [U-03]).
abstract final class ValuFiColors {
  // Brand Kit constants (matching 12_Guidelines/valufi_colors.dart)
  static const deepEmerald = Color(0xFF0B3027);
  static const forestInk = Color(0xFF12392F);
  static const brandGreen = Color(0xFF00835F);
  static const growthMint = Color(0xFF52DDA0);
  static const paleMint = Color(0xFFB4F1D1);
  static const cloud = Color(0xFFF3F8F5);

  // Light neutral surfaces & text
  static const lightBackground = cloud;
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceAlt = Color(0xFFEAF2ED);
  static const lightTextPrimary = Color(0xFF12261E);
  static const lightTextSecondary = Color(0xFF526C61);
  static const lightDivider = Color(0xFFD8E5DD);

  // Dark neutral surfaces & text
  static const darkBackground = Color(0xFF091B16);
  static const darkSurface = Color(0xFF122820);
  static const darkSurfaceAlt = Color(0xFF18392D);
  static const darkTextPrimary = Color(0xFFEDF7F0);
  static const darkTextSecondary = Color(0xFFA7C0B2);
  static const darkDivider = Color(0xFF2B493C);

  // Semantic status tokens (light)
  static const lightIncome = Color(0xFF06734F);
  static const lightExpense = Color(0xFFAA3B43);
  static const lightWarning = Color(0xFF925712);
  static const lightInfo = Color(0xFF255A9A);

  // Semantic status tokens (dark)
  static const darkIncome = Color(0xFF6CE6AD);
  static const darkExpense = Color(0xFFFFA5AA);
  static const darkWarning = Color(0xFFFFC77C);
  static const darkInfo = Color(0xFFA8CFFF);
}

/// Semantic color extension for surfaces and finance statuses across themes.
@immutable
class ValuFiSemanticColors extends ThemeExtension<ValuFiSemanticColors> {
  const ValuFiSemanticColors({
    required this.brandSurface,
    required this.surfaceAlt,
    required this.textSecondary,
    required this.divider,
    required this.income,
    required this.expense,
    required this.warning,
    required this.info,
  });

  final Color brandSurface;
  final Color surfaceAlt;
  final Color textSecondary;
  final Color divider;
  final Color income;
  final Color expense;
  final Color warning;
  final Color info;

  static const light = ValuFiSemanticColors(
    brandSurface: ValuFiColors.deepEmerald,
    surfaceAlt: ValuFiColors.lightSurfaceAlt,
    textSecondary: ValuFiColors.lightTextSecondary,
    divider: ValuFiColors.lightDivider,
    income: ValuFiColors.lightIncome,
    expense: ValuFiColors.lightExpense,
    warning: ValuFiColors.lightWarning,
    info: ValuFiColors.lightInfo,
  );

  static const dark = ValuFiSemanticColors(
    brandSurface: ValuFiColors.deepEmerald,
    surfaceAlt: ValuFiColors.darkSurfaceAlt,
    textSecondary: ValuFiColors.darkTextSecondary,
    divider: ValuFiColors.darkDivider,
    income: ValuFiColors.darkIncome,
    expense: ValuFiColors.darkExpense,
    warning: ValuFiColors.darkWarning,
    info: ValuFiColors.darkInfo,
  );

  @override
  ValuFiSemanticColors copyWith({
    Color? brandSurface,
    Color? surfaceAlt,
    Color? textSecondary,
    Color? divider,
    Color? income,
    Color? expense,
    Color? warning,
    Color? info,
  }) {
    return ValuFiSemanticColors(
      brandSurface: brandSurface ?? this.brandSurface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      textSecondary: textSecondary ?? this.textSecondary,
      divider: divider ?? this.divider,
      income: income ?? this.income,
      expense: expense ?? this.expense,
      warning: warning ?? this.warning,
      info: info ?? this.info,
    );
  }

  @override
  ValuFiSemanticColors lerp(
    covariant ThemeExtension<ValuFiSemanticColors>? other,
    double t,
  ) {
    if (other is! ValuFiSemanticColors) return this;
    return ValuFiSemanticColors(
      brandSurface: Color.lerp(brandSurface, other.brandSurface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      info: Color.lerp(info, other.info, t)!,
    );
  }
}
