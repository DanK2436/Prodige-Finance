import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../utils/money.dart';

/// Badge « pilule » vert pâle avec icône (ex. « Solution de gestion financière pour entreprises »).
class SectionBadge extends StatelessWidget {
  const SectionBadge({super.key, required this.text, this.icon = Icons.trending_up});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final d = context.isDark;
    final fg = d ? AppColors.mint : AppColors.forest;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: ShapeDecoration(color: d ? AppColors.night : AppColors.pale, shape: const StadiumBorder()),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 18, color: fg),
        const SizedBox(width: 8),
        Flexible(child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w500, fontSize: 13))),
      ]),
    );
  }
}

enum KpiVariant { green, dark, mint, neutral }

/// Carte indicateur du tableau de bord, 4 variantes comme sur la maquette :
/// vert (Chiffre d'affaires) · vert nuit (Dépenses) · menthe (Bénéfice) · neutre (Stock).
class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.label,
    required this.valueMinor,
    required this.currency,
    this.variant = KpiVariant.neutral,
    this.trend, // 'up' | 'down' | null
    this.footnote,
  });
  final String label;
  final int valueMinor;
  final String currency;
  final KpiVariant variant;
  final String? trend;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    final d = context.isDark;
    late Color bg, fg;
    BorderSide side = BorderSide.none;
    switch (variant) {
      case KpiVariant.green:
        bg = AppColors.vivid;
        fg = Colors.white;
      case KpiVariant.dark:
        bg = AppColors.night;
        fg = Colors.white;
        if (d) side = const BorderSide(color: AppColors.dBorder);
      case KpiVariant.mint:
        bg = AppColors.mint;
        fg = AppColors.ink;
      case KpiVariant.neutral:
        bg = Theme.of(context).colorScheme.surface;
        fg = Theme.of(context).colorScheme.onSurface;
        side = BorderSide(color: context.borderColor);
    }
    final t = Theme.of(context).textTheme;
    final isNegative = valueMinor < 0;
    final formattedValue = Money.numberMinor(valueMinor, currency);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: ShapeDecoration(
        color: bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: side),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label, style: t.labelLarge?.copyWith(color: fg))),
          if (trend != null)
            Icon(trend == 'up' ? Icons.north_east : Icons.south_east, size: 18, color: fg),
        ]),
        const SizedBox(height: 12),
        Text.rich(
          TextSpan(children: [
            TextSpan(
              text: formattedValue,
              style: t.headlineMedium?.merge(AppTypography.amount).copyWith(
                    color: isNegative && variant == KpiVariant.neutral ? context.errorColor : fg,
                    fontWeight: FontWeight.w800,
                  ),
            ),
            TextSpan(
              text: '\u00A0${Money.symbol(currency)}',
              style: t.labelLarge?.copyWith(color: fg.withValues(alpha: 0.85)),
            ),
          ]),
        ),
        if (footnote != null) ...[
          const SizedBox(height: 4),
          Text(footnote!, style: t.bodySmall?.copyWith(color: fg.withValues(alpha: 0.85))),
        ],
      ]),
    );
  }
}

/// Bandeau de signature (pied de page / écran de connexion), comme le bas de la maquette.
class BrandFooter extends StatelessWidget {
  const BrandFooter({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.forest,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Row(children: [
        const Icon(Icons.bar_chart_rounded, color: Colors.white, size: 28),
        const SizedBox(width: 16),
        Expanded(child: Text(text, style: AppTypography.tagline.copyWith(color: Colors.white.withValues(alpha: 0.9)))),
      ]),
    );
  }
}
