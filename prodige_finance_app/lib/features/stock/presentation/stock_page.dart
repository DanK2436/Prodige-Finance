import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../domain/models/entities.dart';

class StockPage extends ConsumerStatefulWidget {
  const StockPage({super.key});

  @override
  ConsumerState<StockPage> createState() => _StockPageState();
}

class _StockPageState extends ConsumerState<StockPage> {
  String _query = '';
  bool _lowStockOnly = false;
  bool _showMovements = false;

  @override
  Widget build(BuildContext context) {
    ref.watch(dataVersionProvider);
    final repo = ref.watch(repositoryProvider);
    final company = repo.getCompany();
    final products = repo.listProducts(query: _query, lowStockOnly: _lowStockOnly);
    final movements = repo.listStockMovements(limit: 40);
    final totalValuation = products.fold<int>(0, (s, p) => s + p.stockValuationMinor);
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
                Text('Gestion des stocks', style: t.headlineMedium),
                Text(
                  '${products.length} article(s) · Valorisation CMP : ${Money.formatMinor(totalValuation, company.currency)}',
                  style: t.bodyMedium?.copyWith(color: context.mutedText),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => setState(() => _showMovements = !_showMovements),
                  icon: Icon(_showMovements ? Icons.inventory_2_outlined : Icons.history),
                  label: Text(_showMovements ? 'Produits' : 'Mouvements'),
                ),
                AppButton(
                  label: 'Ajouter un produit',
                  icon: Icons.add,
                  onPressed: () => _openProductDialog(context, currency: company.currency),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (!_showMovements) ...[
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 300,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Rechercher (nom, SKU, code-barres)...',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              FilterChip(
                selected: _lowStockOnly,
                label: const Text('Stock bas uniquement'),
                onSelected: (v) => setState(() => _lowStockOnly = v),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (products.isEmpty)
            EmptyStateCard(
              icon: Icons.inventory_2_outlined,
              title: 'Aucun produit trouvé',
              subtitle: 'Ajoutez votre premier article ou service pour suivre vos ventes et stocks.',
              actionLabel: 'Nouveau produit',
              onAction: () => _openProductDialog(context, currency: company.currency),
            )
          else
            for (final p in products) ...[
              AppCard(
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: p.isLowStock
                            ? context.warningColor.withValues(alpha: 0.14)
                            : (context.isDark ? AppColors.night : AppColors.pale),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        p.isService ? Icons.design_services_outlined : Icons.inventory_2_outlined,
                        color: p.isLowStock ? context.warningColor : Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(child: Text(p.name, style: t.titleMedium?.copyWith(fontSize: 16))),
                              const SizedBox(width: 8),
                              if (p.isLowStock)
                                StatusPill(
                                  label: 'Stock bas',
                                  backgroundColor: context.warningColor.withValues(alpha: 0.15),
                                  foregroundColor: context.warningColor,
                                  icon: Icons.warning_amber_rounded,
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (p.sku.isNotEmpty) 'SKU: ${p.sku}',
                              if (p.categoryName != null) p.categoryName!,
                              if (!p.isService) 'Stock: ${p.stockQty.toStringAsFixed(0)} ${p.unit}',
                              if (p.isService) 'Service',
                            ].join(' · '),
                            style: t.bodySmall?.copyWith(color: context.mutedText),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          Money.formatMinor(p.salePriceMinor, company.currency),
                          style: t.labelLarge?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'CMP: ${Money.formatMinor(p.avgCostMinor, company.currency)}',
                          style: t.bodySmall?.copyWith(color: context.mutedText),
                        ),
                      ],
                    ),
                    const SizedBox(width: 8),
                    if (!p.isService)
                      IconButton(
                        tooltip: 'Mouvement de stock',
                        icon: const Icon(Icons.swap_vert_rounded),
                        onPressed: () => _openMovementDialog(context, p),
                      ),
                    IconButton(
                      tooltip: 'Modifier',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _openProductDialog(context, existing: p, currency: company.currency),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
        ] else ...[
          if (movements.isEmpty)
            const EmptyStateCard(
              icon: Icons.history,
              title: 'Aucun mouvement de stock',
              subtitle: 'Les entrées, sorties et ajustements s\'afficheront ici.',
            )
          else
            for (final m in movements) ...[
              AppCard(
                child: Row(
                  children: [
                    Icon(
                      m.type == 'in' ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                      color: m.type == 'in' ? context.successColor : context.warningColor,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(m.productName, style: t.labelLarge),
                          Text(
                            '${m.type.toUpperCase()} · ${m.reason.isEmpty ? 'Mouvement' : m.reason}',
                            style: t.bodySmall?.copyWith(color: context.mutedText),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${m.type == 'out' ? '−' : '+'}${m.quantity.toStringAsFixed(0)}',
                      style: t.titleMedium?.copyWith(
                        color: m.type == 'out' ? context.errorColor : context.successColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
        ],
      ],
    );
  }

  Future<void> _openProductDialog(BuildContext context, {Product? existing, required String currency}) async {
    final repo = ref.read(repositoryProvider);
    final categories = repo.listCategories(type: 'product');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final skuCtrl = TextEditingController(text: existing?.sku ?? '');
    final barcodeCtrl = TextEditingController(text: existing?.barcode ?? '');
    final unitCtrl = TextEditingController(text: existing?.unit ?? 'pièce');
    final purchaseCtrl = TextEditingController(
      text: existing == null ? '' : Money.fromMinor(existing.purchasePriceMinor, currency).toStringAsFixed(Money.decimals(currency)),
    );
    final saleCtrl = TextEditingController(
      text: existing == null ? '' : Money.fromMinor(existing.salePriceMinor, currency).toStringAsFixed(Money.decimals(currency)),
    );
    final qtyCtrl = TextEditingController(text: existing == null ? '0' : existing.stockQty.toStringAsFixed(0));
    final alertCtrl = TextEditingController(text: existing == null ? '5' : existing.alertQty.toStringAsFixed(0));
    String? categoryId = existing?.categoryId ?? (categories.isNotEmpty ? categories.first.id : null);
    bool isService = existing?.isService ?? false;
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null ? 'Nouveau produit' : 'Modifier ${existing.name}'),
          content: SizedBox(
            width: 440,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppTextField(
                      label: 'Nom du produit / service',
                      controller: nameCtrl,
                      validator: (v) => Validators.requiredField(v, 'Le nom'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: AppTextField(label: 'SKU', controller: skuCtrl)),
                        const SizedBox(width: 10),
                        Expanded(child: AppTextField(label: 'Code-barres', controller: barcodeCtrl)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (categories.isNotEmpty)
                      DropdownButtonFormField<String>(
                        initialValue: categoryId,
                        decoration: const InputDecoration(labelText: 'Catégorie'),
                        items: [
                          for (final c in categories)
                            DropdownMenuItem(value: c.id, child: Text(c.name)),
                        ],
                        onChanged: (v) => setLocal(() => categoryId = v),
                      ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: AppTextField(
                            label: 'Prix d\'achat ($currency)',
                            controller: purchaseCtrl,
                            keyboardType: TextInputType.number,
                            validator: (v) => Validators.positiveNumber(v, 'Prix d\'achat'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AppTextField(
                            label: 'Prix de vente ($currency)',
                            controller: saleCtrl,
                            keyboardType: TextInputType.number,
                            validator: (v) => Validators.positiveNumber(v, 'Prix de vente'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: isService,
                      onChanged: (v) => setLocal(() => isService = v),
                      title: const Text('Prestation de service (sans stock)'),
                    ),
                    if (!isService)
                      Row(
                        children: [
                          if (existing == null)
                            Expanded(
                              child: AppTextField(
                                label: 'Quantité initiale',
                                controller: qtyCtrl,
                                keyboardType: TextInputType.number,
                              ),
                            ),
                          if (existing == null) const SizedBox(width: 10),
                          Expanded(
                            child: AppTextField(
                              label: 'Seuil d\'alerte',
                              controller: alertCtrl,
                              keyboardType: TextInputType.number,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: AppTextField(label: 'Unité', controller: unitCtrl)),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
            AppButton(
              label: 'Enregistrer',
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                final pPrice = Money.toMinor(double.tryParse(purchaseCtrl.text.replaceAll(',', '.')) ?? 0, currency);
                final sPrice = Money.toMinor(double.tryParse(saleCtrl.text.replaceAll(',', '.')) ?? 0, currency);
                repo.saveProduct(
                  Product(
                    id: existing?.id ?? '',
                    name: nameCtrl.text,
                    sku: skuCtrl.text,
                    barcode: barcodeCtrl.text,
                    categoryId: categoryId,
                    unit: unitCtrl.text.trim().isEmpty ? 'pièce' : unitCtrl.text.trim(),
                    purchasePriceMinor: pPrice,
                    salePriceMinor: sPrice,
                    stockQty: existing?.stockQty ?? (double.tryParse(qtyCtrl.text) ?? 0),
                    alertQty: double.tryParse(alertCtrl.text) ?? 5,
                    avgCostMinor: existing?.avgCostMinor ?? pPrice,
                    isService: isService,
                  ),
                );
                notifyDataChanged(ref);
                Navigator.pop(ctx);
                showMessage(context, 'Produit enregistré.');
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openMovementDialog(BuildContext context, Product product) async {
    String type = 'in';
    final qtyCtrl = TextEditingController(text: '1');
    final reasonCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Mouvement — ${product.name}'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Type de mouvement'),
                  items: const [
                    DropdownMenuItem(value: 'in', child: Text('Entrée de stock (+)')),
                    DropdownMenuItem(value: 'out', child: Text('Sortie de stock (−)')),
                    DropdownMenuItem(value: 'inventory', child: Text('Inventaire (définir la quantité exacte)')),
                  ],
                  onChanged: (v) => setLocal(() => type = v ?? 'in'),
                ),
                const SizedBox(height: 12),
                AppTextField(label: 'Quantité', controller: qtyCtrl, keyboardType: TextInputType.number),
                const SizedBox(height: 12),
                AppTextField(label: 'Motif / Référence', controller: reasonCtrl),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
            AppButton(
              label: 'Valider',
              onPressed: () {
                final qty = double.tryParse(qtyCtrl.text.replaceAll(',', '.')) ?? 0;
                if (qty <= 0) return;
                ref.read(repositoryProvider).recordStockMovement(
                      productId: product.id,
                      type: type,
                      quantity: qty,
                      reason: reasonCtrl.text.trim(),
                    );
                notifyDataChanged(ref);
                Navigator.pop(ctx);
                showMessage(context, 'Stock mis à jour.');
              },
            ),
          ],
        ),
      ),
    );
  }
}
