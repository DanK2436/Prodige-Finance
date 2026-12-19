import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_widgets.dart';

class ReportsPage extends ConsumerWidget {
  const ReportsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(dataVersionProvider);
    final repo = ref.watch(repositoryProvider);
    final company = repo.getCompany();
    final summary = repo.getDashboardSummary(
      from: DateTime(2020, 1, 1),
      to: DateTime.now().add(const Duration(days: 1)),
    );
    final invoices = repo.listInvoices(docType: 'invoice');
    final collectedTaxMinor = invoices
        .where((i) => i.status != 'draft' && i.status != 'cancelled')
        .fold<int>(0, (s, i) => s + i.taxTotalMinor);
    final t = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Rapports & Comptabilité', style: t.headlineMedium),
                Text('Synthèse financière consolidée (${company.currency})', style: t.bodyMedium?.copyWith(color: context.mutedText)),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _exportFile(context, ref, isBackup: false),
                  icon: const Icon(Icons.table_chart_outlined),
                  label: const Text('Exporter CSV'),
                ),
                AppButton(
                  label: 'Sauvegarde JSON',
                  icon: Icons.download_outlined,
                  onPressed: () => _exportFile(context, ref, isBackup: true),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Compte de résultat simplifié', style: t.titleMedium),
              const SizedBox(height: 12),
              _ReportLine(label: 'Chiffre d\'affaires validé', value: Money.formatMinor(summary.revenueMinor, company.currency), highlight: true),
              _ReportLine(
                label: 'Coût d\'achat des marchandises vendues',
                value: '−${Money.formatMinor(summary.costOfGoodsMinor, company.currency)}',
                isNegative: true,
              ),
              _ReportLine(
                label: 'Marge brute',
                value: Money.formatMinor(summary.revenueMinor - summary.costOfGoodsMinor, company.currency),
              ),
              _ReportLine(label: 'Total des dépenses', value: '−${Money.formatMinor(summary.expensesMinor, company.currency)}', isNegative: true),
              const Divider(),
              _ReportLine(
                label: 'Résultat net',
                value: Money.formatMinor(summary.netProfitMinor, company.currency),
                highlight: true,
                isNegative: summary.netProfitMinor < 0,
              ),
              const SizedBox(height: 8),
              _ReportLine(label: 'TVA facturée collectée', value: Money.formatMinor(collectedTaxMinor, company.currency)),
              _ReportLine(label: 'Valeur totale du stock (CMP)', value: Money.formatMinor(summary.stockValueMinor, company.currency)),
              _ReportLine(label: 'Créances clients en cours', value: Money.formatMinor(summary.receivablesMinor, company.currency)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Dépenses par catégorie', style: t.titleMedium),
              const SizedBox(height: 12),
              if (summary.expenseBreakdown.isEmpty)
                Text('Aucune dépense enregistrée.', style: TextStyle(color: context.mutedText))
              else
                for (final row in summary.expenseBreakdown)
                  _ReportLine(
                    label: row.category,
                    value: Money.formatMinor(row.amountMinor, company.currency),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _exportFile(BuildContext context, WidgetRef ref, {required bool isBackup}) async {
    try {
      final repo = ref.read(repositoryProvider);
      final dir = await getApplicationDocumentsDirectory();
      final outDir = Directory(p.join(dir.path, 'ProdigeFinance', 'Exports'));
      if (!await outDir.exists()) await outDir.create(recursive: true);
      final ts = DateTime.now().toIso8601String().replaceAll(':', '-').substring(0, 19);
      final file = File(p.join(outDir.path, isBackup ? 'backup_$ts.json' : 'rapport_ventes_$ts.csv'));
      await file.writeAsString(isBackup ? repo.exportFullJsonBackup() : repo.exportSummaryCsv());
      if (context.mounted) {
        showMessage(context, 'Fichier exporté : ${file.path}');
      }
    } catch (e) {
      if (context.mounted) showMessage(context, 'Erreur d\'export : $e', error: true);
    }
  }
}

class _ReportLine extends StatelessWidget {
  const _ReportLine({
    required this.label,
    required this.value,
    this.highlight = false,
    this.isNegative = false,
  });

  final String label;
  final String value;
  final bool highlight;
  final bool isNegative;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontWeight: highlight ? FontWeight.w700 : FontWeight.w400)),
          Text(
            value,
            style: TextStyle(
              fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
              color: isNegative ? context.errorColor : null,
            ),
          ),
        ],
      ),
    );
  }
}
