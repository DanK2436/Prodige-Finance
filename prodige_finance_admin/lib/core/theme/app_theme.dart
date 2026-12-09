import 'package:flutter/material.dart';
import 'app_colors.dart';

class AppTheme {
  AppTheme._();

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final d = b == Brightness.dark;
    final scheme = ColorScheme(
      brightness: b,
      primary: d ? AppColors.leaf : AppColors.brand,
      onPrimary: d ? AppColors.ink : Colors.white,
      secondary: d ? AppColors.mint : AppColors.vivid,
      onSecondary: d ? AppColors.ink : Colors.white,
      error: AppColors.error,
      onError: Colors.white,
      surface: d ? AppColors.dSurface : AppColors.surface,
      onSurface: d ? AppColors.dText : AppColors.ink,
      onSurfaceVariant: d ? AppColors.dTextMuted : AppColors.textMuted,
      outline: d ? AppColors.dBorder : AppColors.border,
    );

    const pill = StadiumBorder();
    final r12 = BorderRadius.circular(12);

    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: d ? AppColors.dBg : AppColors.bg,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        border: OutlineInputBorder(borderRadius: r12, borderSide: BorderSide(color: scheme.outline)),
        enabledBorder: OutlineInputBorder(borderRadius: r12, borderSide: BorderSide(color: scheme.outline)),
        focusedBorder: OutlineInputBorder(borderRadius: r12, borderSide: BorderSide(color: scheme.primary, width: 2)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(64, 46), padding: const EdgeInsets.symmetric(horizontal: 22), shape: pill),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: const Size(64, 46), padding: const EdgeInsets.symmetric(horizontal: 22), shape: pill),
      ),
    );
  }
}
