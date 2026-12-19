import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_widgets.dart';

class TreasuryPage extends ConsumerWidget {
  const TreasuryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(dataVersionProvider);
    final repo = ref.watch(repositoryProvider);
    final company = repo.getCompany();
    final accounts = repo.listAccounts();
    final payments = repo.listPayments(limit: 20);
    final totalCash = accounts.fold<int>(0, (s, a) => s + a.balanceMinor);
    final t = Theme.of(context).textTheme;
    final dateFmt = DateFormat('dd/MM/yyyy HH:mm');

    return Scaffold(
      appBar: AppBar(title: const Text('Trésorerie & Caisse')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppCard(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Solde total de trésorerie', style: t.labelLarge),
                    Text(
                      Money.formatMinor(totalCash, company.currency),
                      style: t.headlineMedium?.copyWith(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                AppButton(
                  label: 'Virement interne',
                  icon: Icons.swap_horiz,
                  onPressed: accounts.length < 2 ? null : () => _openTransferDialog(context, ref),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          for (final a in accounts) ...[
            AppCard(
              child: Row(
                children: [
                  Icon(
                    a.type == 'bank'
                        ? Icons.account_balance_outlined
                        : (a.type == 'mobile' ? Icons.phone_android : Icons.point_of_sale),
                    color: AppColors.brand,
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Text(a.name, style: t.titleMedium?.copyWith(fontSize: 16))),
                  Text(
                    Money.formatMinor(a.balanceMinor, a.currency),
                    style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 16),
          Text('Derniers encaissements', style: t.titleMedium),
          const SizedBox(height: 10),
          if (payments.isEmpty)
            Text('Aucun paiement enregistré.', style: TextStyle(color: context.mutedText))
          else
            for (final p in payments) ...[
              AppCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.invoiceNumber ?? 'Encaissement', style: t.labelLarge),
                          Text('${p.accountName ?? ''} · ${p.method} · ${dateFmt.format(p.paidAt)}',
                              style: t.bodySmall?.copyWith(color: context.mutedText)),
                        ],
                      ),
                    ),
                    Text(
                      '+${Money.formatMinor(p.amountMinor, company.currency)}',
                      style: t.labelLarge?.copyWith(color: context.successColor, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  Future<void> _openTransferDialog(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(repositoryProvider);
    final company = repo.getCompany();
    final accounts = repo.listAccounts();
    String fromId = accounts.first.id;
    String toId = accounts.last.id;
    final amountCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Transfert entre comptes'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: fromId,
                  decoration: const InputDecoration(labelText: 'Compte source'),
                  items: [for (final a in accounts) DropdownMenuItem(value: a.id, child: Text(a.name))],
                  onChanged: (v) => setLocal(() => fromId = v ?? fromId),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: toId,
                  decoration: const InputDecoration(labelText: 'Compte destination'),
                  items: [for (final a in accounts) DropdownMenuItem(value: a.id, child: Text(a.name))],
                  onChanged: (v) => setLocal(() => toId = v ?? toId),
                ),
                const SizedBox(height: 12),
                AppTextField(label: 'Montant (${company.currency})', controller: amountCtrl, keyboardType: TextInputType.number),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
            AppButton(
              label: 'Transférer',
              onPressed: () {
                final minor = Money.toMinor(double.tryParse(amountCtrl.text.replaceAll(',', '.')) ?? 0, company.currency);
                if (minor <= 0) {
                  showMessage(ctx, 'Saisissez un montant supérieur à zéro.', error: true);
                  return;
                }
                try {
                  repo.transferBetweenAccounts(fromAccountId: fromId, toAccountId: toId, amountMinor: minor);
                } on ArgumentError catch (e) {
                  showMessage(ctx, '${e.message}', error: true);
                  return;
                } on StateError catch (e) {
                  showMessage(ctx, e.message, error: true);
                  return;
                }
                notifyDataChanged(ref);
                Navigator.pop(ctx);
                showMessage(context, 'Virement effectué.');
              },
            ),
          ],
        ),
      ),
    );
  }
}
