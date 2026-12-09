import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';

/// Typographie Prodige Finance (voir 04_typographie_prodige.md).
/// Titres : Plus Jakarta Sans 700/800 · Texte : Inter.
class AppTypography {
  AppTypography._();
  static const heading = 'PlusJakartaSans';
  static const body = 'Inter';

  /// Chiffres tabulaires pour tous les montants.
  static const amount = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);

  static TextTheme textTheme(Color color) => TextTheme(
        // Hero (site vitrine / grands écrans uniquement)
        displayLarge: TextStyle(fontFamily: heading, fontSize: 32, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: color),
        displayMedium: TextStyle(fontFamily: heading, fontSize: 28, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: color),
        headlineLarge: TextStyle(fontFamily: heading, fontSize: 28, height: 1.29, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: color),
        headlineMedium: TextStyle(fontFamily: heading, fontSize: 24, height: 1.33, fontWeight: FontWeight.w700, color: color),
        titleLarge: TextStyle(fontFamily: heading, fontSize: 22, height: 1.36, fontWeight: FontWeight.w700, color: color),
        titleMedium: TextStyle(fontFamily: heading, fontSize: 18, height: 1.44, fontWeight: FontWeight.w700, color: color),
        bodyLarge: TextStyle(fontFamily: body, fontSize: 16, height: 1.5, color: color),
        bodyMedium: TextStyle(fontFamily: body, fontSize: 14, height: 1.43, color: color),
        bodySmall: TextStyle(fontFamily: body, fontSize: 12, height: 1.33, color: color),
        labelLarge: TextStyle(fontFamily: body, fontSize: 14, height: 1.43, fontWeight: FontWeight.w600, color: color),
        labelSmall: TextStyle(fontFamily: body, fontSize: 11, height: 1.45, fontWeight: FontWeight.w600, letterSpacing: 0.5, color: color),
      );

  /// Signature de marque (bandeau bas de la maquette) : italique, interlettrage large.
  static const tagline = TextStyle(
    fontFamily: body, fontSize: 14, fontStyle: FontStyle.italic, letterSpacing: 1.6, height: 1.5,
  );
}
