import 'package:material_ui/material_ui.dart';

/// SpendTrack design tokens for light and dark themes.
class AppColor {
  AppColor._();

  // Brand & Primary
  static const Color midnightNavy = Color(0xFF101827);
  static const Color deepSlate = Color(0xFF19253B);
  static const Color electricEmerald = Color(0xFF16C784);
  static const Color emeraldDark = Color(0xFF10A86E);
  static const Color softMint = Color(0xFFDDF8EB);
  static const Color darkMintTint = Color(0xFF12362C);
  static const Color premiumBlue = Color(0xFF4C7DFF);
  static const Color softBlue = Color(0xFFEAF0FF);
  static const Color darkBlueTint = Color(0xFF162544);

  // Light Theme Surfaces & Text
  static const Color lightBackground = Color(0xFFF6F8FC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightElevated = Color(0xFFF1F5FB);
  static const Color lightPrimaryText = Color(0xFF172033);
  static const Color lightSecondaryText = Color(0xFF8791A3);
  static const Color lightDivider = Color(0xFFE9EDF3);

  // Dark Theme Surfaces & Text
  static const Color darkBackground = Color(0xFF0B1020);
  static const Color darkSurface = Color(0xFF141C2E);
  static const Color darkElevated = Color(0xFF1C2740);
  static const Color darkPrimaryText = Color(0xFFF2F5FC);
  static const Color darkSecondaryText = Color(0xFF94A1B8);
  static const Color darkDivider = Color(0xFF23304D);

  // Semantic Status Colors
  static const Color expenseRed = Color(0xFFF06565);
  static const Color softExpense = Color(0xFFFDECEC);
  static const Color darkExpenseTint = Color(0xFF3A1C24);

  static const Color incomeGreen = Color(0xFF16A36A);
  static const Color softIncome = Color(0xFFE3F7EE);

  static const Color warningAmber = Color(0xFFF59E0B);
  static const Color softWarning = Color(0xFFFEF5E2);
  static const Color darkWarningTint = Color(0xFF3A2D14);

  static const Color transferPurple = Color(0xFF8B5CF6);
  static const Color softPurple = Color(0xFFF1ECFE);
  static const Color darkPurpleTint = Color(0xFF281F44);

  // Context-aware adaptive helpers
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color background(BuildContext context) =>
      isDark(context) ? darkBackground : lightBackground;

  static Color surface(BuildContext context) =>
      isDark(context) ? darkSurface : lightSurface;

  static Color elevatedSurface(BuildContext context) =>
      isDark(context) ? darkElevated : lightElevated;

  static Color primaryText(BuildContext context) =>
      isDark(context) ? darkPrimaryText : lightPrimaryText;

  static Color secondaryText(BuildContext context) =>
      isDark(context) ? darkSecondaryText : lightSecondaryText;

  static Color divider(BuildContext context) =>
      isDark(context) ? darkDivider : lightDivider;

  static Color mintTint(BuildContext context) =>
      isDark(context) ? darkMintTint : softMint;

  static Color blueTint(BuildContext context) =>
      isDark(context) ? darkBlueTint : softBlue;

  static Color expenseTint(BuildContext context) =>
      isDark(context) ? darkExpenseTint : softExpense;

  static Color warningTint(BuildContext context) =>
      isDark(context) ? darkWarningTint : softWarning;

  static Color transferTint(BuildContext context) =>
      isDark(context) ? darkPurpleTint : softPurple;

  static Color cardShadow(BuildContext context) => isDark(context)
      ? Colors.black.withValues(alpha: 0.35)
      : midnightNavy.withValues(alpha: 0.055);
}
