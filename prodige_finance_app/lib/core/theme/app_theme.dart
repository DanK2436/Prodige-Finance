import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_typography.dart';

class AppTheme {
  AppTheme._();
  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final d = b == Brightness.dark;
    final scheme = ColorScheme(
      brightness: b,
      primary: d ? AppColors.dPrimary : AppColors.primary,
      onPrimary: d ? AppColors.ink : Colors.white,
      primaryContainer: d ? AppColors.night : AppColors.pale,
      onPrimaryContainer: d ? AppColors.mint : AppColors.forest,
      secondary: d ? AppColors.dSecondary : AppColors.secondary,
      onSecondary: d ? AppColors.ink : Colors.white,
      tertiary: d ? AppColors.dAccent : AppColors.accent,
      onTertiary: AppColors.ink,
      error: d ? AppColors.dError : AppColors.error,
      onError: d ? AppColors.ink : Colors.white,
      surface: d ? AppColors.dSurface : AppColors.surface,
      onSurface: d ? AppColors.dText : AppColors.text,
      onSurfaceVariant: d ? AppColors.dTextMuted : AppColors.textMuted,
      surfaceContainerHighest: d ? AppColors.dSurfaceHigh : AppColors.surfaceHigh,
      outline: d ? AppColors.dBorder : AppColors.border,
      outlineVariant: d ? AppColors.dBorder : AppColors.border,
    );

    const pill = StadiumBorder();
    final r12 = BorderRadius.circular(12);
    OutlineInputBorder border(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: r12, borderSide: BorderSide(color: c, width: w));

    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: d ? AppColors.dBg : AppColors.bg,
      // Police par défaut de tout texte sans style explicite (boutons, puces, menus…).
      fontFamily: AppTypography.body,
      textTheme: AppTypography.textTheme(scheme.onSurface),
      dividerColor: scheme.outline,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: border(scheme.outline),
        enabledBorder: border(scheme.outline),
        focusedBorder: border(scheme.primary, 2),
        errorBorder: border(scheme.error),
        focusedErrorBorder: border(scheme.error, 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          shape: pill,
          textStyle: const TextStyle(fontFamily: AppTypography.body, fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          foregroundColor: scheme.primary,
          side: BorderSide(color: scheme.primary, width: 1.5),
          shape: pill,
          textStyle: const TextStyle(fontFamily: AppTypography.body, fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: scheme.primary, shape: pill),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: d ? AppColors.night : AppColors.pale,
        labelStyle: TextStyle(color: d ? AppColors.mint : AppColors.forest, fontWeight: FontWeight.w500),
        side: BorderSide.none,
        shape: pill,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: d ? AppColors.night : AppColors.pale,
        surfaceTintColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
              color: s.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant,
            )),
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontSize: 12,
              fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
              color: s.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant,
            )),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.forest,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: r12),
      ),
    );
  }
}
