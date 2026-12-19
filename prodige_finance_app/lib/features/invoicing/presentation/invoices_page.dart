import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';
import 'package:uuid/uuid.dart';
import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../data/services/pdf_service.dart';
import '../../../domain/models/entities.dart';

class InvoicesPage extends ConsumerStatefulWidget {
  const InvoicesPage({super.key});

  @override
  ConsumerState<InvoicesPage> createState() => _InvoicesPageState();
}

class _InvoicesPageState extends ConsumerState<InvoicesPage> {
  String _query = '';
  String? _statusFilter;
  String _docTypeFilter = 'invoice';

  @override
  Widget build(BuildContext context) {
    ref.watch(dataVersionProvider);
    final repo = ref.watch(repositoryProvider);
    final company = repo.getCompany();
    final invoices = repo.listInvoices(
      status: _statusFilter,
      docType: _docTypeFilter,
      query: _query,
    );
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
                Text('Facturation & Ventes', style: t.headlineMedium),
                Text('${invoices.length} document(s)', style: t.bodyMedium?.copyWith(color: context.mutedText)),
              ],
            ),
            AppButton(
              label: 'Nouvelle facture',
              icon: Icons.add,
              onPressed: () => _openCreateInvoiceDialog(context),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 260,
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Numéro ou client...',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            DropdownButton<String>(
              value: _docTypeFilter,
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem(value: 'invoice', child: Text('Factures')),
                DropdownMenuItem(value: 'quote', child: Text('Devis')),
                DropdownMenuItem(value: 'delivery', child: Text('Bons de livraison')),
                DropdownMenuItem(value: 'credit_note', child: Text('Notes de crédit')),
              ],
              onChanged: (v) => setState(() => _docTypeFilter = v ?? 'invoice'),
            ),
            for (final s in <(String?, String)>[
              (null, 'Tous'),
              ('draft', 'Brouillons'),
              ('sent', 'Envoyées'),
              ('partial', 'Partielles'),
              ('paid', 'Payées'),
            ])
              ChoiceChip(
                label: Text(s.$2),
                selected: _statusFilter == s.$1,
                onSelected: (_) => setState(() => _statusFilter = s.$1),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (invoices.isEmpty)
          EmptyStateCard(
            icon: Icons.receipt_long_outlined,
            title: 'Aucun document commercial',
            subtitle: 'Créez votre première facture : le stock sera décrémenté automatiquement à la validation.',
            actionLabel: 'Créer une facture',
            onAction: () => _openCreateInvoiceDialog(context),
          )
        else
          for (final inv in invoices) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(inv.number, style: t.titleMedium?.copyWith(fontSize: 16)),
                                _InvoiceStatusBadge(invoice: inv),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${inv.customerName ?? 'Client comptoir'} · ${dateFmt.format(inv.issueDate)}',
                              style: t.bodySmall?.copyWith(color: context.mutedText),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            Money.formatMinor(inv.totalMinor, inv.currency),
                            style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          if (inv.balanceDueMinor > 0 && inv.status != 'cancelled')
                            Text(
                              'Reste : ${Money.formatMinor(inv.balanceDueMinor, inv.currency)}',
                              style: t.bodySmall?.copyWith(color: context.warningColor),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (inv.status == 'draft')
                        OutlinedButton.icon(
                          onPressed: () {
                            try {
                              repo.validateDraftInvoice(inv.id);
                              notifyDataChanged(ref);
                              showMessage(context, 'Facture validée et stock mis à jour.');
                            } catch (e) {
                              showMessage(context, _errorText(e), error: true);
                            }
                          },
                          icon: const Icon(Icons.check_circle_outline, size: 17),
                          label: const Text('Valider'),
                        ),
                      if (inv.docType == 'invoice' && inv.balanceDueMinor > 0 && inv.status != 'cancelled')
                        OutlinedButton.icon(
                          onPressed: () => _openPaymentDialog(context, inv),
                          icon: const Icon(Icons.payments_outlined, size: 17),
                          label: const Text('Encaisser'),
                        ),
                      if (inv.status != 'cancelled' && inv.paidTotalMinor == 0)
                        TextButton.icon(
                          onPressed: () => _confirmCancel(context, inv),
                          icon: const Icon(Icons.block, size: 17),
                          label: const Text('Annuler'),
                        ),
                      OutlinedButton.icon(
                        onPressed: () => _printPdf(context, company, inv, ticket80mm: false),
                        icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                        label: const Text('PDF A4'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _printPdf(context, company, inv, ticket80mm: true),
                        icon: const Icon(Icons.receipt_outlined, size: 17),
                        label: const Text('Ticket 80 mm'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Future<void> _printPdf(BuildContext context, CompanyInfo company, Invoice inv, {required bool ticket80mm}) async {
    try {
      final repo = ref.read(repositoryProvider);
      final customer = inv.customerId == null
          ? null
          : repo.listCustomers().where((c) => c.id == inv.customerId).firstOrNull;
      final bytes = ticket80mm
          ? await PdfInvoiceService.buildThermalTicket80mm(company: company, invoice: inv)
          : await PdfInvoiceService.buildA4Invoice(company: company, invoice: inv, customer: customer);
      await Printing.layoutPdf(onLayout: (_) async => bytes, name: '${inv.number}.pdf');
    } catch (e) {
      if (context.mounted) {
        showMessage(context, 'Impossible d\'ouvrir l\'aperçu PDF : $e', error: true);
      }
    }
  }

  Future<void> _openPaymentDialog(BuildContext context, Invoice inv) async {
    final repo = ref.read(repositoryProvider);
    final accounts = repo.listAccounts();
    String? accountId = accounts.isNotEmpty ? accounts.first.id : null;
    final amountCtrl = TextEditingController(
      text: Money.fromMinor(inv.balanceDueMinor, inv.currency).toStringAsFixed(Money.decimals(inv.currency)),
    );
    String method = 'Espèces';
    final refCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Encaisser ${inv.number}'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppTextField(
                  label: 'Montant (${inv.currency})',
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),
                if (accounts.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: accountId,
                    decoration: const InputDecoration(labelText: 'Compte crédité'),
                    items: [
                      for (final a in accounts)
                        DropdownMenuItem(value: a.id, child: Text(a.name)),
                    ],
                    onChanged: (v) => setLocal(() => accountId = v),
                  ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(labelText: 'Mode de paiement'),
                  items: const [
                    DropdownMenuItem(value: 'Espèces', child: Text('Espèces')),
                    DropdownMenuItem(value: 'Mobile Money', child: Text('Mobile Money')),
                    DropdownMenuItem(value: 'Banque', child: Text('Virement / Banque')),
                  ],
                  onChanged: (v) => setLocal(() => method = v ?? method),
                ),
                const SizedBox(height: 12),
                AppTextField(label: 'Référence', controller: refCtrl),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
            AppButton(
              label: 'Enregistrer',
              onPressed: () {
                if (accountId == null) return;
                final major = double.tryParse(amountCtrl.text.replaceAll(',', '.')) ?? 0;
                final minor = Money.toMinor(major, inv.currency);
                if (minor <= 0) return;
                try {
                  repo.recordInvoicePayment(
                    invoiceId: inv.id,
                    accountId: accountId!,
                    amountMinor: minor,
                    method: method,
                    reference: refCtrl.text.trim(),
                  );
                } catch (e) {
                  showMessage(ctx, _errorText(e), error: true);
                  return;
                }
                notifyDataChanged(ref);
                Navigator.pop(ctx);
                showMessage(context, 'Paiement enregistré.');
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Texte lisible d'une erreur métier (sans « Bad state: » ni « Invalid argument(s): »).
  static String _errorText(Object e) {
    if (e is StateError) return e.message;
    if (e is ArgumentError) return '${e.message}';
    return 'Action impossible : $e';
  }

  Future<void> _confirmCancel(BuildContext context, Invoice inv) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Annuler ${inv.number} ?'),
        content: Text(
          inv.status == 'draft'
              ? 'Le brouillon sera marqué comme annulé.'
              : 'La facture sera annulée et ses articles remis en stock. Cette action est enregistrée dans le journal.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Garder')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Annuler la facture')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      ref.read(repositoryProvider).cancelInvoice(inv.id);
      notifyDataChanged(ref);
      showMessage(context, 'Facture ${inv.number} annulée.');
    } catch (e) {
      showMessage(context, _errorText(e), error: true);
    }
  }

  Future<void> _openCreateInvoiceDialog(BuildContext context) async {
    final repo = ref.read(repositoryProvider);
    final company = repo.getCompany();
    final customers = repo.listCustomers();
    final products = repo.listProducts();
    const uuid = Uuid();

    String docType = _docTypeFilter;
    String? customerId = customers.isNotEmpty ? customers.first.id : null;
    final lines = <InvoiceLine>[];
    final notesCtrl = TextEditingController();
    bool validateNow = true;

    Product? selectedProduct = products.isNotEmpty ? products.first : null;
    final qtyCtrl = TextEditingController(text: '1');

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final totalMinor = lines.fold<int>(0, (s, l) => s + l.lineTotalMinor);

          return AlertDialog(
            title: const Text('Nouveau document commercial'),
            content: SizedBox(
              width: 540,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: docType,
                            decoration: const InputDecoration(labelText: 'Type'),
                            items: const [
                              DropdownMenuItem(value: 'invoice', child: Text('Facture')),
                              DropdownMenuItem(value: 'quote', child: Text('Devis')),
                              DropdownMenuItem(value: 'delivery', child: Text('Bon de livraison')),
                              DropdownMenuItem(value: 'credit_note', child: Text('Note de crédit')),
                            ],
                            onChanged: (v) => setLocal(() => docType = v ?? 'invoice'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String?>(
                            initialValue: customerId,
                            decoration: const InputDecoration(labelText: 'Client'),
                            items: [
                              const DropdownMenuItem<String?>(value: null, child: Text('Client comptoir')),
                              for (final c in customers)
                                DropdownMenuItem<String?>(value: c.id, child: Text(c.name)),
                            ],
                            onChanged: (v) => setLocal(() => customerId = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<Product>(
                            initialValue: selectedProduct,
                            decoration: const InputDecoration(labelText: 'Ajouter un produit'),
                            items: [
                              for (final p in products)
                                DropdownMenuItem(
                                  value: p,
                                  child: Text('${p.name} (${Money.formatMinor(p.salePriceMinor, company.currency)})'),
                                ),
                            ],
                            onChanged: (p) => setLocal(() => selectedProduct = p),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 80,
                          child: AppTextField(
                            label: 'Qté',
                            controller: qtyCtrl,
                            keyboardType: TextInputType.number,
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          onPressed: selectedProduct == null
                              ? null
                              : () {
                                  final qty = double.tryParse(qtyCtrl.text.replaceAll(',', '.')) ?? 1;
                                  if (qty <= 0) return;
                                  setLocal(() {
                                    lines.add(InvoiceLine(
                                      id: uuid.v4(),
                                      productId: selectedProduct!.id,
                                      description: selectedProduct!.name,
                                      quantity: qty,
                                      unitPriceMinor: selectedProduct!.salePriceMinor,
                                      taxRate: selectedProduct!.taxRate,
                                    ));
                                  });
                                },
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (lines.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text('Ajoutez au moins un article.', style: TextStyle(color: context.mutedText)),
                      )
                    else
                      for (var i = 0; i < lines.length; i++)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(lines[i].description),
                          subtitle: Text('${lines[i].quantity.toStringAsFixed(0)} × ${Money.formatMinor(lines[i].unitPriceMinor, company.currency)} (TVA ${lines[i].taxRate.toStringAsFixed(0)} %)'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(Money.formatMinor(lines[i].lineTotalMinor, company.currency),
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 18),
                                onPressed: () => setLocal(() => lines.removeAt(i)),
                              ),
                            ],
                          ),
                        ),
                    const Divider(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Total TTC', style: TextStyle(fontWeight: FontWeight.w700)),
                        Text(
                          Money.formatMinor(totalMinor, company.currency),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: validateNow,
                      onChanged: (v) => setLocal(() => validateNow = v),
                      title: const Text('Valider immédiatement (décrémente le stock)'),
                    ),
                    AppTextField(label: 'Notes', controller: notesCtrl),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
              AppButton(
                label: validateNow ? 'Créer & valider' : 'Enregistrer brouillon',
                onPressed: lines.isEmpty
                    ? null
                    : () {
                        repo.createInvoice(
                          docType: docType,
                          customerId: customerId,
                          issueDate: DateTime.now(),
                          dueDate: DateTime.now().add(const Duration(days: 15)),
                          lines: lines,
                          currency: company.currency,
                          notes: notesCtrl.text.trim(),
                          validateNow: validateNow,
                        );
                        notifyDataChanged(ref);
                        Navigator.pop(ctx);
                        showMessage(context, 'Document créé avec succès.');
                      },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _InvoiceStatusBadge extends StatelessWidget {
  const _InvoiceStatusBadge({required this.invoice});
  final Invoice invoice;

  @override
  Widget build(BuildContext context) {
    final (label, bg, fg, icon) = switch (invoice.status) {
      'paid' => ('Payée', AppColors.pale, AppColors.forest, Icons.check_circle_outline),
      'partial' => ('Partielle', const Color(0xFFFDE9CC), const Color(0xFF7A3A06), Icons.timelapse),
      'cancelled' => ('Annulée', context.surfaceHighColor, context.mutedText, Icons.cancel_outlined),
      'draft' => ('Brouillon', context.surfaceHighColor, context.mutedText, Icons.edit_note),
      _ when invoice.isOverdue => ('En retard', const Color(0xFFFBDADA), const Color(0xFF8F1414), Icons.error_outline),
      _ => ('Envoyée', AppColors.pale, AppColors.brand, Icons.send_outlined),
    };
    return StatusPill(label: label, backgroundColor: bg, foregroundColor: fg, icon: icon);
  }
}
