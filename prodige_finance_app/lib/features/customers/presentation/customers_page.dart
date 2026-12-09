import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../domain/models/entities.dart';

class CustomersPage extends ConsumerStatefulWidget {
  const CustomersPage({super.key});

  @override
  ConsumerState<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends ConsumerState<CustomersPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    ref.watch(dataVersionProvider);
    final repo = ref.watch(repositoryProvider);
    final company = repo.getCompany();
    final customers = repo.listCustomers(query: _query);
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Clients')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            children: [
              SizedBox(
                width: 280,
                child: TextField(
                  decoration: const InputDecoration(hintText: 'Rechercher un client...', prefixIcon: Icon(Icons.search)),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              AppButton(
                label: 'Nouveau client',
                icon: Icons.person_add_alt_1_outlined,
                onPressed: () => _openCustomerDialog(context),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (customers.isEmpty)
            EmptyStateCard(
              icon: Icons.people_outline,
              title: 'Aucun client enregistré',
              subtitle: 'Ajoutez vos clients pour suivre leurs factures et soldes dus.',
              actionLabel: 'Ajouter un client',
              onAction: () => _openCustomerDialog(context),
            )
          else
            for (final c in customers) ...[
              AppCard(
                onTap: () => _openCustomerDialog(context, existing: c),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: AppColors.pale,
                      foregroundColor: AppColors.forest,
                      child: Text(c.name.isEmpty ? '?' : c.name[0].toUpperCase()),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c.name, style: t.titleMedium?.copyWith(fontSize: 16)),
                          Text(
                            [if (c.phone.isNotEmpty) c.phone, if (c.email.isNotEmpty) c.email].join(' · '),
                            style: t.bodySmall?.copyWith(color: context.mutedText),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('Solde dû', style: t.bodySmall?.copyWith(color: context.mutedText)),
                        Text(
                          Money.formatMinor(c.balanceDueMinor, company.currency),
                          style: t.labelLarge?.copyWith(
                            color: c.balanceDueMinor > 0 ? context.warningColor : context.successColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }

  Future<void> _openCustomerDialog(BuildContext context, {Customer? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final emailCtrl = TextEditingController(text: existing?.email ?? '');
    final addressCtrl = TextEditingController(text: existing?.address ?? '');
    final taxCtrl = TextEditingController(text: existing?.taxId ?? '');
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Nouveau client' : 'Modifier ${existing.name}'),
        content: SizedBox(
          width: 400,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppTextField(label: 'Nom / Raison sociale', controller: nameCtrl, validator: (v) => Validators.requiredField(v, 'Nom')),
                const SizedBox(height: 10),
                AppTextField(label: 'Téléphone', controller: phoneCtrl, keyboardType: TextInputType.phone),
                const SizedBox(height: 10),
                AppTextField(label: 'E-mail', controller: emailCtrl, keyboardType: TextInputType.emailAddress),
                const SizedBox(height: 10),
                AppTextField(label: 'Adresse', controller: addressCtrl),
                const SizedBox(height: 10),
                AppTextField(label: 'NIF / ID Nat', controller: taxCtrl),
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
              ref.read(repositoryProvider).saveCustomer(Customer(
                    id: existing?.id ?? '',
                    name: nameCtrl.text,
                    phone: phoneCtrl.text,
                    email: emailCtrl.text,
                    address: addressCtrl.text,
                    taxId: taxCtrl.text,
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
