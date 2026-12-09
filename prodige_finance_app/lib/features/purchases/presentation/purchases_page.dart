import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../domain/models/entities.dart';

class PurchasesPage extends ConsumerWidget {
  const PurchasesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(dataVersionProvider);
    final repo = ref.watch(repositoryProvider);
    final company = repo.getCompany();
    final purchases = repo.listPurchases();
    final t = Theme.of(context).textTheme;
    final dateFmt = DateFormat('dd/MM/yyyy');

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
                Text('Achats & Approvisionnements', style: t.headlineMedium),
                Text('Chaque réception met à jour le stock et le coût moyen pondéré.', style: t.bodyMedium?.copyWith(color: context.mutedText)),
              ],
            ),
            AppButton(
              label: 'Nouvel achat',
              icon: Icons.add,
              onPressed: () => _openPurchaseDialog(context, ref),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (purchases.isEmpty)
          EmptyStateCard(
            icon: Icons.local_shipping_outlined,
            title: 'Aucun bon d\'achat',
            subtitle: 'Enregistrez vos approvisionnements fournisseurs pour alimenter votre stock.',
            actionLabel: 'Enregistrer un achat',
            onAction: () => _openPurchaseDialog(context, ref),
          )
        else
          for (final p in purchases) ...[
            AppCard(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(p.number, style: t.titleMedium?.copyWith(fontSize: 16)),
                            const SizedBox(width: 8),
                            const StatusPill(
                              label: 'Réceptionné',
                              backgroundColor: AppColors.pale,
                              foregroundColor: AppColors.forest,
                              icon: Icons.check_circle_outline,
                            ),
                          ],
                        ),
                        Text(
                          '${p.supplierName ?? 'Fournisseur divers'} · ${dateFmt.format(p.date)}',
                          style: t.bodySmall?.copyWith(color: context.mutedText),
                        ),
                      ],
                    ),
                  ),
                  Text(Money.formatMinor(p.totalMinor, company.currency), style: t.titleMedium),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Future<void> _openPurchaseDialog(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(repositoryProvider);
    final company = repo.getCompany();
    final suppliers = repo.listSuppliers();
    final products = repo.listProducts().where((p) => !p.isService).toList();
    final accounts = repo.listAccounts();
    const uuid = Uuid();

    String? supplierId = suppliers.isNotEmpty ? suppliers.first.id : null;
    String? accountId = accounts.isNotEmpty ? accounts.first.id : null;
    Product? selectedProduct = products.isNotEmpty ? products.first : null;
    final qtyCtrl = TextEditingController(text: '5');
    final costCtrl = TextEditingController(
      text: selectedProduct == null
          ? '0'
          : Money.fromMinor(selectedProduct.purchasePriceMinor, company.currency)
              .toStringAsFixed(Money.decimals(company.currency)),
    );
    final lines = <PurchaseLine>[];

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final totalMinor = lines.fold<int>(0, (s, l) => s + l.lineTotalMinor);
          return AlertDialog(
            title: const Text('Nouvel approvisionnement'),
            content: SizedBox(
              width: 500,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String?>(
                      initialValue: supplierId,
                      decoration: const InputDecoration(labelText: 'Fournisseur'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Fournisseur divers')),
                        for (final s in suppliers) DropdownMenuItem(value: s.id, child: Text(s.name)),
                      ],
                      onChanged: (v) => setLocal(() => supplierId = v),
                    ),
                    const SizedBox(height: 12),
                    if (products.isEmpty)
                      const Text('Ajoutez d\'abord un produit physique dans Stocks.')
                    else ...[
                      DropdownButtonFormField<Product>(
                        initialValue: selectedProduct,
                        decoration: const InputDecoration(labelText: 'Produit'),
                        items: [
                          for (final p in products) DropdownMenuItem(value: p, child: Text(p.name)),
                        ],
                        onChanged: (p) => setLocal(() {
                          selectedProduct = p;
                          if (p != null) {
                            costCtrl.text = Money.fromMinor(p.purchasePriceMinor, company.currency)
                                .toStringAsFixed(Money.decimals(company.currency));
                          }
                        }),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: AppTextField(label: 'Quantité', controller: qtyCtrl, keyboardType: TextInputType.number)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AppTextField(
                              label: 'Coût unitaire (${company.currency})',
                              controller: costCtrl,
                              keyboardType: TextInputType.number,
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            onPressed: selectedProduct == null
                                ? null
                                : () {
                                    final qty = double.tryParse(qtyCtrl.text.replaceAll(',', '.')) ?? 0;
                                    final costMajor = double.tryParse(costCtrl.text.replaceAll(',', '.')) ?? 0;
                                    if (qty <= 0) return;
                                    setLocal(() {
                                      lines.add(PurchaseLine(
                                        id: uuid.v4(),
                                        productId: selectedProduct!.id,
                                        description: selectedProduct!.name,
                                        quantity: qty,
                                        unitCostMinor: Money.toMinor(costMajor, company.currency),
                                      ));
                                    });
                                  },
                            icon: const Icon(Icons.add),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    for (final l in lines)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(l.description),
                        subtitle: Text('${l.quantity.toStringAsFixed(0)} × ${Money.formatMinor(l.unitCostMinor, company.currency)}'),
                        trailing: Text(Money.formatMinor(l.lineTotalMinor, company.currency)),
                      ),
                    const Divider(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Total achat', style: TextStyle(fontWeight: FontWeight.w700)),
                        Text(Money.formatMinor(totalMinor, company.currency), style: const TextStyle(fontWeight: FontWeight.w800)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: accountId,
                      decoration: const InputDecoration(labelText: 'Compte débité (optionnel)'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('À crédit (dette fournisseur)')),
                        for (final a in accounts) DropdownMenuItem(value: a.id, child: Text(a.name)),
                      ],
                      onChanged: (v) => setLocal(() => accountId = v),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
              AppButton(
                label: 'Réceptionner en stock',
                onPressed: lines.isEmpty
                    ? null
                    : () {
                        repo.createAndReceivePurchase(
                          supplierId: supplierId,
                          date: DateTime.now(),
                          lines: lines,
                          accountId: accountId,
                        );
                        notifyDataChanged(ref);
                        Navigator.pop(ctx);
                        showMessage(context, 'Approvisionnement réceptionné et stock mis à jour.');
                      },
              ),
            ],
          );
        },
      ),
    );
  }
}
