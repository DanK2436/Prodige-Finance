import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/brand_widgets.dart';

/// Squelette fidèle à la maquette : 3 cartes colorées + carte Stock neutre.
/// Les vraies données (SQLite) arrivent au Lot 3 ; les montants ci-dessous sont des exemples.
class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    const currency = 'CDF';
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 900 ? 4 : (c.maxWidth >= 560 ? 2 : 1);
      final w = (c.maxWidth - 32 - (cols - 1) * 16) / cols;
      final t = Theme.of(context).textTheme;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Tableau de bord', style: t.headlineMedium),
          const SizedBox(height: 16),
          Wrap(spacing: 16, runSpacing: 16, children: [
            SizedBox(width: w, child: const KpiCard(label: 'Chiffre d’affaires', value: 0, currency: currency, variant: KpiVariant.green, trend: 'up')),
            SizedBox(width: w, child: const KpiCard(label: 'Dépenses', value: 0, currency: currency, variant: KpiVariant.dark, trend: 'down')),
            SizedBox(width: w, child: const KpiCard(label: 'Bénéfice', value: 0, currency: currency, variant: KpiVariant.mint, trend: 'up')),
            SizedBox(
              width: w,
              child: AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Stock', style: t.labelLarge),
                  const SizedBox(height: 12),
                  Text('—', style: t.headlineMedium),
                  Text('Taux de remplissage', style: t.bodySmall?.copyWith(color: context.mutedText)),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: 16),
          const Wrap(spacing: 16, runSpacing: 16, children: [
            AppCard(child: SizedBox(width: 320, height: 200, child: Center(child: Text('Évolution des ventes — Lot 3')))),
            AppCard(child: SizedBox(width: 320, height: 200, child: Center(child: Text('Répartition des dépenses — Lot 3')))),
          ]),
        ],
      );
    });
  }
}
