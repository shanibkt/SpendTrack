import 'package:material_ui/material_ui.dart';

import '../../util/app_color.dart';

/// Light and Dark Material ThemeData definitions for SpendTrack.
class AppTheme {
  AppTheme._();

  static ThemeData lightTheme() {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColor.midnightNavy,
      onPrimary: Colors.white,
      secondary: AppColor.electricEmerald,
      onSecondary: Colors.white,
      tertiary: AppColor.premiumBlue,
      onTertiary: Colors.white,
      error: AppColor.expenseRed,
      onError: Colors.white,
      surface: AppColor.lightSurface,
      onSurface: AppColor.lightPrimaryText,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColor.lightBackground,
      dividerColor: AppColor.lightDivider,
      cardColor: AppColor.lightSurface,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColor.lightBackground,
        foregroundColor: AppColor.lightPrimaryText,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColor.lightSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColor.lightSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24)),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColor.lightDivider,
        thickness: 1,
        space: 1,
      ),
    );
  }

  static ThemeData darkTheme() {
    const colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: AppColor.electricEmerald,
      onPrimary: AppColor.midnightNavy,
      secondary: AppColor.electricEmerald,
      onSecondary: AppColor.midnightNavy,
      tertiary: AppColor.premiumBlue,
      onTertiary: Colors.white,
      error: AppColor.expenseRed,
      onError: Colors.white,
      surface: AppColor.darkSurface,
      onSurface: AppColor.darkPrimaryText,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColor.darkBackground,
      dividerColor: AppColor.darkDivider,
      cardColor: AppColor.darkSurface,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColor.darkBackground,
        foregroundColor: AppColor.darkPrimaryText,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColor.darkSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColor.darkSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24)),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColor.darkDivider,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
