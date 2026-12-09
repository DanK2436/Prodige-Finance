import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../domain/models/entities.dart';

class MoreAndSettingsHubPage extends ConsumerWidget {
  const MoreAndSettingsHubPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).state;
    final company = ref.watch(repositoryProvider).getCompany();
    final t = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Modules & Paramètres', style: t.headlineMedium),
        const SizedBox(height: 4),
        Text('${company.name} · ${session.userName} (${session.role.label})',
            style: t.bodyMedium?.copyWith(color: context.mutedText)),
        const SizedBox(height: 16),
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            _HubTile(
              icon: Icons.people_outline,
              title: 'Clients',
              subtitle: 'Fiches, historique, créances',
              onTap: () => context.go('/settings/customers'),
            ),
            _HubTile(
              icon: Icons.factory_outlined,
              title: 'Fournisseurs',
              subtitle: 'Contacts, achats et dettes',
              onTap: () => context.go('/settings/suppliers'),
            ),
            _HubTile(
              icon: Icons.account_balance_wallet_outlined,
              title: 'Trésorerie / Caisse',
              subtitle: 'Caisse, banque, mobile money, virements',
              onTap: () => context.go('/settings/treasury'),
            ),
            _HubTile(
              icon: Icons.verified_user_outlined,
              title: 'Licence & MaishaPay',
              subtitle: '${session.license.planName} · ${session.license.offlineDaysRemaining}j hors-ligne',
              onTap: () => context.go('/settings/license'),
            ),
            _HubTile(
              icon: Icons.tune_outlined,
              title: 'Entreprise & Sécurité',
              subtitle: 'Devise, TVA, verrouillage PIN, utilisateurs, audit',
              onTap: () => context.go('/settings/company'),
            ),
          ],
        ),
        const SizedBox(height: 24),
        AppCard(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Déconnexion de la session'),
              OutlinedButton.icon(
                onPressed: () => ref.read(sessionProvider).signOut(),
                icon: const Icon(Icons.logout),
                label: const Text('Se déconnecter'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HubTile extends StatelessWidget {
  const _HubTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 280,
      child: AppCard(
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: context.isDark ? AppColors.night : AppColors.pale,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: Theme.of(context).colorScheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 16)),
                  Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: context.mutedText)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }
}

class SettingsDetailsPage extends ConsumerStatefulWidget {
  const SettingsDetailsPage({super.key});

  @override
  ConsumerState<SettingsDetailsPage> createState() => _SettingsDetailsPageState();
}

class _SettingsDetailsPageState extends ConsumerState<SettingsDetailsPage> {
  late TextEditingController _nameCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _prefixCtrl;
  late TextEditingController _taxCtrl;
  late String _currency;

  @override
  void initState() {
    super.initState();
    final c = ref.read(repositoryProvider).getCompany();
    _nameCtrl = TextEditingController(text: c.name);
    _addressCtrl = TextEditingController(text: c.address);
    _phoneCtrl = TextEditingController(text: c.phone);
    _prefixCtrl = TextEditingController(text: c.invoicePrefix);
    _taxCtrl = TextEditingController(text: c.defaultTaxRate.toStringAsFixed(0));
    _currency = c.currency;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _prefixCtrl.dispose();
    _taxCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repositoryProvider);
    final session = ref.watch(sessionProvider).state;
    final logs = repo.listAuditLogs(limit: 12);
    final users = repo.listUsers();
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Paramètres entreprise & sécurité')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Identité de l\'entreprise', style: t.titleMedium),
                const SizedBox(height: 14),
                AppTextField(label: 'Nom de l\'entreprise', controller: _nameCtrl),
                const SizedBox(height: 10),
                AppTextField(label: 'Adresse', controller: _addressCtrl),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: AppTextField(label: 'Téléphone', controller: _phoneCtrl)),
                    const SizedBox(width: 10),
                    Expanded(child: AppTextField(label: 'Préfixe factures', controller: _prefixCtrl)),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _currency,
                        decoration: const InputDecoration(labelText: 'Devise principale'),
                        items: [
                          for (final code in Money.supportedCurrencies)
                            DropdownMenuItem(value: code, child: Text('$code (${Money.symbol(code)})')),
                        ],
                        onChanged: (v) => setState(() => _currency = v ?? _currency),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppTextField(label: 'TVA par défaut (%)', controller: _taxCtrl, keyboardType: TextInputType.number),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: AppButton(
                    label: 'Enregistrer',
                    onPressed: () {
                      final cur = repo.getCompany();
                      repo.saveCompany(cur.copyWith(
                        name: _nameCtrl.text.trim(),
                        address: _addressCtrl.text.trim(),
                        phone: _phoneCtrl.text.trim(),
                        invoicePrefix: _prefixCtrl.text.trim().isEmpty ? 'FAC' : _prefixCtrl.text.trim(),
                        currency: _currency,
                        defaultTaxRate: double.tryParse(_taxCtrl.text) ?? 16,
                      ));
                      notifyDataChanged(ref);
                      showMessage(context, 'Paramètres enregistrés.');
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Verrouillage & Sécurité', style: t.titleMedium),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: session.autoLockMinutes,
                  decoration: const InputDecoration(labelText: 'Verrouillage automatique après inactivité'),
                  items: const [
                    DropdownMenuItem(value: 1, child: Text('1 minute')),
                    DropdownMenuItem(value: 5, child: Text('5 minutes')),
                    DropdownMenuItem(value: 15, child: Text('15 minutes')),
                  ],
                  onChanged: (v) {
                    if (v != null) ref.read(sessionProvider).setAutoLockMinutes(v);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Utilisateurs & Rôles (RBAC)', style: t.titleMedium),
                    OutlinedButton.icon(
                      onPressed: () => _openAddUserDialog(context, repo),
                      icon: const Icon(Icons.person_add_alt_1, size: 18),
                      label: const Text('Ajouter'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (users.isEmpty)
                  Text('Compte principal : ${session.userName} (${session.role.label})',
                      style: TextStyle(color: context.mutedText))
                else
                  for (final u in users)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(u.name),
                      subtitle: Text(u.email),
                      trailing: StatusPill(
                        label: u.role.label,
                        backgroundColor: AppColors.pale,
                        foregroundColor: AppColors.forest,
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Journal d\'audit récent', style: t.titleMedium),
                const SizedBox(height: 10),
                for (final l in logs)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text('${l.createdAt.toLocal().toString().substring(0, 16)} · ${l.action} (${l.entity})',
                        style: t.bodySmall?.copyWith(color: context.mutedText)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openAddUserDialog(BuildContext context, dynamic repo) async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    var role = AppRole.seller;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Ajouter un collaborateur'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppTextField(label: 'Nom', controller: nameCtrl),
              const SizedBox(height: 10),
              AppTextField(label: 'E-mail', controller: emailCtrl),
              const SizedBox(height: 10),
              DropdownButtonFormField<AppRole>(
                initialValue: role,
                decoration: const InputDecoration(labelText: 'Rôle'),
                items: [for (final r in AppRole.values) DropdownMenuItem(value: r, child: Text(r.label))],
                onChanged: (v) => setLocal(() => role = v ?? role),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
            AppButton(
              label: 'Ajouter',
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                repo.saveUser(AppUser(id: '', name: nameCtrl.text.trim(), email: emailCtrl.text.trim(), role: role));
                notifyDataChanged(ref);
                Navigator.pop(ctx);
              },
            ),
          ],
        ),
      ),
    );
  }
}
