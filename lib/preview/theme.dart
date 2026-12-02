import 'package:material_ui/material_ui.dart';

/// The group's color palette.
abstract final class AppColors {
  static const background = Color(0xFFF5F7F8);
  static const line = Color(0xFFD7E0E4);
  static const light = Color(0xFF7FBAC6);
  static const primary = Color(0xFF2E7E95);
  static const dark = Color(0xFF1B3A44);
}

ThemeData buildTheme() {
  const scheme = ColorScheme.light(
    primary: AppColors.primary,
    secondary: AppColors.light,
    onSecondary: AppColors.dark,
    secondaryContainer: AppColors.line,
    onSecondaryContainer: AppColors.dark,
    surface: Colors.white,
    onSurface: AppColors.dark,
    onSurfaceVariant: AppColors.dark,
    outline: AppColors.primary,
    outlineVariant: AppColors.line,
    error: AppColors.dark,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    dividerColor: AppColors.line,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: AppColors.dark,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: AppColors.line)),
    ),
    cardTheme: const CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: AppColors.line),
        borderRadius: BorderRadius.all(Radius.circular(8)),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      isDense: true,
      errorMaxLines: 3,
      helperMaxLines: 3,
    ),
  );
}
