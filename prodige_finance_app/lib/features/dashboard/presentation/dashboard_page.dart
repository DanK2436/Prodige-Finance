import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/providers.dart';
import '../../../core/security/license_verifier.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/brand_widgets.dart';

enum _PeriodFilter {
  today('Aujourd\'hui'),
  week('7 derniers jours'),
  month('30 derniers jours'),
  year('Cette année'),
  all('Tout');

  const _PeriodFilter(this.label);
  final String label;

  (DateTime, DateTime) range() {
    final now = DateTime.now();
    return switch (this) {
      _PeriodFilter.today => (DateTime(now.year, now.month, now.day), now),
      _PeriodFilter.week => (now.subtract(const Duration(days: 7)), now),
      _PeriodFilter.month => (now.subtract(const Duration(days: 30)), now),
      _PeriodFilter.year => (DateTime(now.year, 1, 1), now),
      _PeriodFilter.all => (DateTime(2020, 1, 1), now.add(const Duration(days: 1))),
    };
  }
}

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  _PeriodFilter _period = _PeriodFilter.all;

  @override
  Widget build(BuildContext context) {
    ref.watch(dataVersionProvider);
    final repo = ref.watch(repositoryProvider);
    final company = repo.getCompany();
    final currency = company.currency;
    final (from, to) = _period.range();
    final summary = repo.getDashboardSummary(from: from, to: to);
    final license = ref.watch(sessionProvider).state.license;
    final t = Theme.of(context).textTheme;

    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 960 ? 4 : (c.maxWidth >= 560 ? 2 : 1);
        final cardWidth = (c.maxWidth - 32 - (cols - 1) * 16) / cols;
        final twoColChart = c.maxWidth >= 880;
        final chartWidth = twoColChart ? (c.maxWidth - 48) / 2 : c.maxWidth - 32;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // En-tête + Sélecteur de période + Raccourcis rapides
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tableau de bord', style: t.headlineMedium),
                    Text(company.name, style: t.bodyMedium?.copyWith(color: context.mutedText)),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    DropdownButton<_PeriodFilter>(
                      value: _period,
                      underline: const SizedBox.shrink(),
                      borderRadius: BorderRadius.circular(12),
                      items: [
                        for (final p in _PeriodFilter.values)
                          DropdownMenuItem(value: p, child: Text(p.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _period = v);
                      },
                    ),
                    AppButton(
                      label: 'Nouvelle facture',
                      icon: Icons.add,
                      onPressed: () => context.go('/sales'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/expenses'),
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      label: const Text('Dépense'),
                    ),
                  ],
                ),
              ],
            ),

            // Alertes métier
            if (summary.lowStockCount > 0 ||
                summary.overdueInvoicesCount > 0 ||
                license.daysUntilExpiration <= 5 ||
                license.status == LicenseStatus.grace) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (summary.lowStockCount > 0)
                    ActionChip(
                      avatar: Icon(Icons.warning_amber_rounded, color: context.warningColor, size: 18),
                      label: Text('${summary.lowStockCount} produit(s) en stock bas'),
                      onPressed: () => context.go('/stock'),
                    ),
                  if (summary.overdueInvoicesCount > 0)
                    ActionChip(
                      avatar: Icon(Icons.schedule_rounded, color: context.errorColor, size: 18),
                      label: Text('${summary.overdueInvoicesCount} facture(s) en retard'),
                      onPressed: () => context.go('/sales'),
                    ),
                  if (license.daysUntilExpiration <= 5)
                    ActionChip(
                      avatar: Icon(Icons.verified_user_outlined, color: context.infoColor, size: 18),
                      label: Text('Licence : ${license.daysUntilExpiration.clamp(0, 999)} j restant(s)'),
                      onPressed: () => context.go('/settings/license'),
                    ),
                ],
              ),
            ],

            const SizedBox(height: 16),

            // Les 4 cartes KPI de la maquette
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                SizedBox(
                  width: cardWidth,
                  child: KpiCard(
                    label: 'Chiffre d’affaires',
                    valueMinor: summary.revenueMinor,
                    currency: currency,
                    variant: KpiVariant.green,
                    trend: 'up',
                    footnote: 'Factures validées',
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: KpiCard(
                    label: 'Dépenses',
                    valueMinor: summary.expensesMinor,
                    currency: currency,
                    variant: KpiVariant.dark,
                    trend: 'down',
                    footnote: 'Charges de la période',
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: KpiCard(
                    label: 'Bénéfice net',
                    valueMinor: summary.netProfitMinor,
                    currency: currency,
                    variant: KpiVariant.mint,
                    trend: summary.netProfitMinor >= 0 ? 'up' : 'down',
                    // Sinon on croit lire « chiffre d'affaires − dépenses ».
                    footnote: 'Après coût des ventes',
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text('Stock', style: t.labelLarge)),
                            Text(
                              '${(summary.stockFillRate * 100).round()}%',
                              style: t.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        LinearProgressIndicator(
                          value: summary.stockFillRate,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(99),
                          backgroundColor: context.surfaceHighColor,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Valeur : ${Money.formatMinor(summary.stockValueMinor, currency)}',
                          style: t.bodySmall?.copyWith(color: context.mutedText),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Créances & Dettes
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                SizedBox(
                  width: twoColChart ? (c.maxWidth - 48) / 2 : c.maxWidth - 32,
                  child: AppCard(
                    onTap: () => context.go('/settings/customers'),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Créances clients', style: t.labelLarge),
                            Text('Factures en attente de règlement', style: t.bodySmall?.copyWith(color: context.mutedText)),
                          ],
                        ),
                        Text(
                          Money.formatMinor(summary.receivablesMinor, currency),
                          style: t.titleMedium?.copyWith(color: context.warningColor, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: twoColChart ? (c.maxWidth - 48) / 2 : c.maxWidth - 32,
                  child: AppCard(
                    onTap: () => context.go('/settings/suppliers'),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Dettes fournisseurs', style: t.labelLarge),
                            Text('Bons d\'achat à régler', style: t.bodySmall?.copyWith(color: context.mutedText)),
                          ],
                        ),
                        Text(
                          Money.formatMinor(summary.payablesMinor, currency),
                          style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Graphiques fidèles à la maquette : Courbe des ventes + Anneau des dépenses
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                SizedBox(
                  width: chartWidth,
                  child: AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Évolution des ventes', style: t.titleMedium),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 210,
                          child: _SalesLineChart(series: summary.monthlySales, currency: currency),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: chartWidth,
                  child: AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Répartition des dépenses', style: t.titleMedium),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 210,
                          child: _ExpensesDonutChart(items: summary.expenseBreakdown, currency: currency),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Top produits vendus
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Top produits / services', style: t.titleMedium),
                  const SizedBox(height: 12),
                  if (summary.topProducts.isEmpty)
                    Text('Aucune vente enregistrée sur la période.', style: t.bodyMedium?.copyWith(color: context.mutedText))
                  else
                    for (final item in summary.topProducts)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Expanded(child: Text(item.name, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600))),
                            Text('${item.qtySold.toStringAsFixed(0)} vendu(s)', style: t.bodySmall?.copyWith(color: context.mutedText)),
                            const SizedBox(width: 16),
                            Text(Money.formatMinor(item.totalMinor, currency), style: t.labelLarge),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SalesLineChart extends StatelessWidget {
  const _SalesLineChart({required this.series, required this.currency});
  final List<({String label, int revenueMinor, int expenseMinor})> series;
  final String currency;

  @override
  Widget build(BuildContext context) {
    if (series.isEmpty) {
      return const Center(child: Text('Pas encore de données'));
    }
    final spots = [
      for (var i = 0; i < series.length; i++)
        FlSpot(i.toDouble(), Money.fromMinor(series[i].revenueMinor, currency)),
    ];
    final maxY = spots.fold<double>(10, (m, s) => s.y > m ? s.y : m) * 1.15;

    return LineChart(
      LineChartData(
        minY: 0,
        maxY: maxY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(color: context.borderColor, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 54,
              getTitlesWidget: (val, _) => Text(
                Money.compact(val, currency).replaceAll('\u00A0${Money.symbol(currency)}', ''),
                style: TextStyle(fontSize: 10, color: context.mutedText),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              getTitlesWidget: (val, _) {
                final idx = val.toInt();
                if (idx < 0 || idx >= series.length) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(series[idx].label, style: TextStyle(fontSize: 11, color: context.mutedText)),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: false,
            color: AppColors.vivid,
            barWidth: 2.5,
            dotData: FlDotData(
              show: true,
              getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(
                radius: 4,
                color: AppColors.vivid,
                strokeWidth: 1.5,
                strokeColor: Colors.white,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.vivid.withValues(alpha: 0.28),
                  AppColors.vivid.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpensesDonutChart extends StatelessWidget {
  const _ExpensesDonutChart({required this.items, required this.currency});
  final List<({String category, int amountMinor})> items;
  final String currency;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Center(
        child: Text('Aucune dépense sur la période', style: TextStyle(color: context.mutedText)),
      );
    }

    return Row(
      children: [
        Expanded(
          child: PieChart(
            PieChartData(
              centerSpaceRadius: 48,
              sectionsSpace: 2,
              sections: [
                for (var i = 0; i < items.length; i++)
                  PieChartSectionData(
                    value: items[i].amountMinor.toDouble(),
                    color: AppColors.chart[i % AppColors.chart.length],
                    radius: 26,
                    showTitle: false,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 150,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < items.length && i < 6; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.chart[i % AppColors.chart.length],
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          items[i].category,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
