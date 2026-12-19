import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_widgets.dart';

class ExpensesPage extends ConsumerStatefulWidget {
  const ExpensesPage({super.key});

  @override
  ConsumerState<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends ConsumerState<ExpensesPage> {
  String? _categoryFilter;

  @override
  Widget build(BuildContext context) {
    ref.watch(dataVersionProvider);
    final repo = ref.watch(repositoryProvider);
    final company = repo.getCompany();
    final categories = repo.listCategories(type: 'expense');
    final expenses = repo.listExpenses(categoryId: _categoryFilter);
    final totalMinor = expenses.fold<int>(0, (s, e) => s + e.amountMinor);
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
                Text('Dépenses', style: t.headlineMedium),
                Text(
                  '${expenses.length} dépense(s) · Total : ${Money.formatMinor(totalMinor, company.currency)}',
                  style: t.bodyMedium?.copyWith(color: context.mutedText),
                ),
              ],
            ),
            AppButton(
              label: 'Nouvelle dépense',
              icon: Icons.add,
              onPressed: () => _openCreateExpenseDialog(context, company.currency),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Toutes'),
              selected: _categoryFilter == null,
              onSelected: (_) => setState(() => _categoryFilter = null),
            ),
            for (final cat in categories)
              ChoiceChip(
                label: Text(cat.name),
                selected: _categoryFilter == cat.id,
                onSelected: (_) => setState(() => _categoryFilter = cat.id),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (expenses.isEmpty)
          EmptyStateCard(
            icon: Icons.payments_outlined,
            title: 'Aucune dépense enregistrée',
            subtitle: 'Suivez vos charges (loyer, transport, salaires...) et maîtrisez vos budgets.',
            actionLabel: 'Ajouter une dépense',
            onAction: () => _openCreateExpenseDialog(context, company.currency),
          )
        else
          for (final exp in expenses) ...[
            AppCard(
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.night,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.payments_outlined, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(exp.note.isEmpty ? (exp.categoryName ?? 'Dépense') : exp.note,
                            style: t.titleMedium?.copyWith(fontSize: 15)),
                        Text(
                          [
                            exp.categoryName ?? 'Autres',
                            dateFmt.format(exp.date),
                            exp.method,
                            if (exp.recurringRule != null && exp.recurringRule!.isNotEmpty) 'Récurrente',
                          ].join(' · '),
                          style: t.bodySmall?.copyWith(color: context.mutedText),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '−${Money.formatMinor(exp.amountMinor, company.currency)}',
                    style: t.titleMedium?.copyWith(color: context.errorColor, fontWeight: FontWeight.w700),
                  ),
                  IconButton(
                    tooltip: 'Supprimer',
                    icon: const Icon(Icons.delete_outline, size: 20),
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Supprimer cette dépense ?'),
                          content: const Text('Le montant sera recrédité sur le compte de trésorerie utilisé.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Garder')),
                            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Supprimer')),
                          ],
                        ),
                      );
                      if (ok != true) return;
                      repo.deleteExpense(exp.id);
                      notifyDataChanged(ref);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Future<void> _openCreateExpenseDialog(BuildContext context, String currency) async {
    final repo = ref.read(repositoryProvider);
    final categories = repo.listCategories(type: 'expense');
    final accounts = repo.listAccounts();
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String? categoryId = categories.isNotEmpty ? categories.first.id : null;
    String? accountId = accounts.isNotEmpty ? accounts.first.id : null;
    String method = 'Espèces';
    String? recurring;
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Nouvelle dépense'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppTextField(
                    label: 'Montant ($currency)',
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    validator: (v) => Validators.positiveNumber(v, 'Montant'),
                  ),
                  const SizedBox(height: 12),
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
                  const SizedBox(height: 12),
                  if (accounts.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue: accountId,
                      decoration: const InputDecoration(labelText: 'Compte débité'),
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
                      DropdownMenuItem(value: 'Virement', child: Text('Virement bancaire')),
                    ],
                    onChanged: (v) => setLocal(() => method = v ?? method),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    initialValue: recurring,
                    decoration: const InputDecoration(labelText: 'Récurrence'),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('Ponctuelle')),
                      DropdownMenuItem(value: 'monthly', child: Text('Mensuelle')),
                      DropdownMenuItem(value: 'weekly', child: Text('Hebdomadaire')),
                    ],
                    onChanged: (v) => setLocal(() => recurring = v),
                  ),
                  const SizedBox(height: 12),
                  AppTextField(label: 'Libellé / Note', controller: noteCtrl),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
            AppButton(
              label: 'Enregistrer',
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                final major = double.tryParse(amountCtrl.text.replaceAll(',', '.')) ?? 0;
                final minor = Money.toMinor(major, currency);
                if (minor <= 0) return;
                repo.createExpense(
                  date: DateTime.now(),
                  amountMinor: minor,
                  categoryId: categoryId,
                  accountId: accountId,
                  method: method,
                  note: noteCtrl.text.trim(),
                  recurringRule: recurring,
                );
                notifyDataChanged(ref);
                Navigator.pop(ctx);
                showMessage(context, 'Dépense enregistrée.');
              },
            ),
          ],
        ),
      ),
    );
  }
}
