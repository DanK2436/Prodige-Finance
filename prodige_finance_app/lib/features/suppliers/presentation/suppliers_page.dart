import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../domain/models/entities.dart';

class SuppliersPage extends ConsumerWidget {
  const SuppliersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(dataVersionProvider);
    final repo = ref.watch(repositoryProvider);
    final company = repo.getCompany();
    final suppliers = repo.listSuppliers();
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Fournisseurs')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: AppButton(
              label: 'Nouveau fournisseur',
              icon: Icons.add,
              onPressed: () => _openDialog(context, ref),
            ),
          ),
          const SizedBox(height: 16),
          if (suppliers.isEmpty)
            EmptyStateCard(
              icon: Icons.factory_outlined,
              title: 'Aucun fournisseur',
              subtitle: 'Ajoutez vos fournisseurs pour enregistrer vos achats et réapprovisionnements.',
              actionLabel: 'Ajouter un fournisseur',
              onAction: () => _openDialog(context, ref),
            )
          else
            for (final s in suppliers) ...[
              AppCard(
                onTap: () => _openDialog(context, ref, existing: s),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: AppColors.night,
                      foregroundColor: Colors.white,
                      child: Text(s.name.isEmpty ? '?' : s.name[0].toUpperCase()),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.name, style: t.titleMedium?.copyWith(fontSize: 16)),
                          Text(
                            [if (s.phone.isNotEmpty) s.phone, if (s.address.isNotEmpty) s.address].join(' · '),
                            style: t.bodySmall?.copyWith(color: context.mutedText),
                          ),
                        ],
                      ),
                    ),
                    Text(Money.formatMinor(s.debtMinor, company.currency), style: t.labelLarge),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }

  Future<void> _openDialog(BuildContext context, WidgetRef ref, {Supplier? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final emailCtrl = TextEditingController(text: existing?.email ?? '');
    final addressCtrl = TextEditingController(text: existing?.address ?? '');
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Nouveau fournisseur' : 'Modifier ${existing.name}'),
        content: SizedBox(
          width: 400,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppTextField(label: 'Nom', controller: nameCtrl, validator: (v) => Validators.requiredField(v, 'Nom')),
                const SizedBox(height: 10),
                AppTextField(label: 'Téléphone', controller: phoneCtrl),
                const SizedBox(height: 10),
                AppTextField(label: 'E-mail', controller: emailCtrl),
                const SizedBox(height: 10),
                AppTextField(label: 'Adresse', controller: addressCtrl),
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
              ref.read(repositoryProvider).saveSupplier(Supplier(
                    id: existing?.id ?? '',
                    name: nameCtrl.text,
                    phone: phoneCtrl.text,
                    email: emailCtrl.text,
                    address: addressCtrl.text,
                  ));
              notifyDataChanged(ref);
              Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }
}
