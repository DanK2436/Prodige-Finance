import 'package:flutter/material.dart';

/// Palette Prodige Finance, relevée sur la maquette fournie (voir 05_palette_couleurs_prodige.md).
/// Les noms de l'ancienne palette (primary, success, dBg…) sont conservés : le reste de l'app compile sans changement.
class AppColors {
  AppColors._();

  // ---- Couleurs de marque (relevées sur la maquette)
  static const ink = Color(0xFF001C10);     // titres
  static const forest = Color(0xFF002C18);  // bandeau bas, panneaux profonds
  static const night = Color(0xFF042C24);   // sidebar, carte « Dépenses »
  static const brand = Color(0xFF046820);   // boutons principaux
  static const vivid = Color(0xFF08852E);   // carte « Chiffre d'affaires » (ajusté pour contraste AA)
  static const leaf = Color(0xFF5CB84C);    // « FINANCE » du logo, actifs en thème sombre
  static const mint = Color(0xFF9CDC84);    // carte « Bénéfice », accents clairs
  static const pale = Color(0xFFD0E8CC);    // badges, fonds d'icônes

  // ---- Thème clair
  static const primary = brand;
  static const secondary = vivid;
  static const accent = Color(0xFFF59E0B);  // alertes uniquement (absent de la maquette)
  static const success = Color(0xFF0A7A2C);
  static const warning = Color(0xFFB45309);
  static const error = Color(0xFFB91C1C);
  static const info = Color(0xFF2563EB);
  static const bg = Color(0xFFF2F5F1);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceHigh = Color(0xFFE9EFE9);
  static const border = Color(0xFFDCE5DD);
  static const text = ink;
  static const textMuted = Color(0xFF475A4F);
  static const textDisabled = Color(0xFF8A9A8F);

  // ---- Thème sombre
  static const dPrimary = leaf;
  static const dSecondary = mint;
  static const dAccent = Color(0xFFFBBF24);
  static const dSuccess = Color(0xFF5CB84C);
  static const dWarning = Color(0xFFFBBF24);
  static const dError = Color(0xFFF87171);
  static const dInfo = Color(0xFF60A5FA);
  static const dBg = Color(0xFF07130E);
  static const dSurface = Color(0xFF0E2118);
  static const dSurfaceHigh = Color(0xFF153024);
  static const dBorder = Color(0xFF24402F);
  static const dText = Color(0xFFE6F0E8);
  static const dTextMuted = Color(0xFFA9BBAE);

  /// Graphiques : 4 verts de la maquette + vert nuit + ambre pour différencier.
  static const chart = [vivid, leaf, mint, brand, night, Color(0xFFF59E0B)];
}

extension SemanticColors on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Color get successColor => isDark ? AppColors.dSuccess : AppColors.success;
  Color get warningColor => isDark ? AppColors.dWarning : AppColors.warning;
  Color get errorColor => isDark ? AppColors.dError : AppColors.error;
  Color get infoColor => isDark ? AppColors.dInfo : AppColors.info;
  Color get mutedText => isDark ? AppColors.dTextMuted : AppColors.textMuted;
  Color get borderColor => isDark ? AppColors.dBorder : AppColors.border;
  Color get sidebarColor => isDark ? AppColors.forest : AppColors.night;
}
