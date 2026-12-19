import 'package:flutter/material.dart';

/// Typographie Prodige Finance (voir 04_typographie_prodige.md).
class AppTypography {
  AppTypography._();
  static const heading = 'PlusJakartaSans';
  static const body = 'Inter';

  /// Chiffres tabulaires pour tous les montants.
  static const amount = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);

  static TextTheme textTheme(Color color) => TextTheme(
        displayLarge: TextStyle(fontFamily: heading, fontSize: 32, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: color),
        displayMedium: TextStyle(fontFamily: heading, fontSize: 28, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: color),
        displaySmall: TextStyle(fontFamily: heading, fontSize: 26, height: 1.23, fontWeight: FontWeight.w800, letterSpacing: -0.2, color: color),
        headlineLarge: TextStyle(fontFamily: heading, fontSize: 28, height: 1.29, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: color),
        headlineMedium: TextStyle(fontFamily: heading, fontSize: 24, height: 1.33, fontWeight: FontWeight.w700, color: color),
        headlineSmall: TextStyle(fontFamily: heading, fontSize: 20, height: 1.4, fontWeight: FontWeight.w700, color: color),
        titleLarge: TextStyle(fontFamily: heading, fontSize: 22, height: 1.36, fontWeight: FontWeight.w700, color: color),
        titleMedium: TextStyle(fontFamily: heading, fontSize: 18, height: 1.44, fontWeight: FontWeight.w700, color: color),
        titleSmall: TextStyle(fontFamily: heading, fontSize: 15, height: 1.4, fontWeight: FontWeight.w700, color: color),
        bodyLarge: TextStyle(fontFamily: body, fontSize: 16, height: 1.5, color: color),
        bodyMedium: TextStyle(fontFamily: body, fontSize: 14, height: 1.43, color: color),
        bodySmall: TextStyle(fontFamily: body, fontSize: 12, height: 1.33, color: color),
        labelLarge: TextStyle(fontFamily: body, fontSize: 14, height: 1.43, fontWeight: FontWeight.w600, color: color),
        // Utilisé par le menu latéral, les puces et les barres de navigation.
        labelMedium: TextStyle(fontFamily: body, fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w600, color: color),
        labelSmall: TextStyle(fontFamily: body, fontSize: 11, height: 1.45, fontWeight: FontWeight.w600, letterSpacing: 0.5, color: color),
      );

  static const tagline = TextStyle(
    fontFamily: body,
    fontSize: 14,
    fontStyle: FontStyle.italic,
    letterSpacing: 1.6,
    height: 1.5,
  );
}
