import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../data/admin_api_client.dart';
import 'admin_security_tabs.dart' show AdminPasswordCard, adminErrorMessage;

String fmtCdf(num value) => '${NumberFormat.decimalPattern('fr_FR').format(value)} FC';

/// Devises sans décimales (montant stocké = montant affiché) ; les autres sont en centimes.
const _zeroDecimalCurrencies = {'CDF', 'XAF', 'XOF'};

/// Montant lisible à partir de son unité de stockage (centimes, sauf CDF/FCFA).
String fmtMoney(num minor, String? currency) {
  final cur = (currency ?? 'CDF').toUpperCase();
  if (_zeroDecimalCurrencies.contains(cur)) {
    final symbol = cur == 'CDF' ? 'FC' : 'FCFA';
    return '${NumberFormat.decimalPattern('fr_FR').format(minor)} $symbol';
  }
  final symbol = switch (cur) { 'USD' => r'$', 'EUR' => '€', _ => cur };
  return NumberFormat.currency(locale: 'fr_FR', symbol: symbol, decimalDigits: 2).format(minor / 100);
}

/// Montant saisi (unités usuelles, virgule acceptée) converti en unité de stockage.
int? parseMoneyInput(String text, String currency) {
  final value = double.tryParse(text.trim().replaceAll(' ', '').replaceAll(',', '.'));
  if (value == null || value <= 0) return null;
  return _zeroDecimalCurrencies.contains(currency.toUpperCase()) ? value.round() : (value * 100).round();
}

String _withdrawalStatusLabel(Object? status) => switch ('${status ?? ''}') {
      'completed' => 'Effectué',
      'pending' => 'En cours',
      'failed' => 'Échoué',
      final other => other.isEmpty ? 'Statut inconnu' : other,
    };

String _shortDate(Object? raw) {
  final dt = DateTime.tryParse('${raw ?? ''}');
  return dt == null ? '—' : DateFormat('dd/MM/yyyy HH:mm').format(dt.toLocal());
}

class AdminDashboardTab extends StatelessWidget {
  const AdminDashboardTab({super.key, required this.data, required this.onRefresh});
  final Map<String, dynamic> data;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final analytics = (data['analytics'] as Map<String, dynamic>?) ?? {};
    return RefreshIndicator(
      onRefresh: () async => onRefresh(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              _AdminKpi(label: 'Revenus MaishaPay (mois)', value: fmtCdf((data['revenueMonthCents'] as num?) ?? 0), bg: AppColors.vivid, fg: Colors.white),
              _AdminKpi(label: 'Revenus du jour', value: fmtCdf((data['revenueDayCents'] as num?) ?? 0), bg: AppColors.night, fg: Colors.white),
              _AdminKpi(label: 'Licences actives', value: '${data['activeLicenses'] ?? 0}', bg: AppColors.mint, fg: AppColors.ink),
              _AdminKpi(label: 'Utilisateurs inscrits', value: '${data['usersCount'] ?? 0}', bg: Theme.of(context).colorScheme.surface, fg: Theme.of(context).colorScheme.onSurface),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Theme.of(context).colorScheme.outline)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Analytique Supabase (7 derniers jours)', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text('Utilisateurs actifs : ${analytics['activeUsers7d'] ?? 0}'),
                  Text('Taux de conversion essai → payant : ${analytics['conversionRatePercent'] ?? 0} %'),
                  Text('Événements enregistrés : ${analytics['totalEvents7d'] ?? 0}'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminKpi extends StatelessWidget {
  const _AdminKpi({required this.label, required this.value, required this.bg, required this.fg});
  final String label;
  final String value;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          Text(value, style: TextStyle(color: fg, fontSize: 22, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class AdminUsersTab extends StatelessWidget {
  const AdminUsersTab({super.key, required this.users, required this.api, required this.onRefresh});
  final List<Map<String, dynamic>> users;
  final AdminApiClient api;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: users.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final u = users[i];
        final active = u['status'] == 'active';
        return Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: Theme.of(context).colorScheme.outline)),
          child: ListTile(
            title: Text(u['full_name'] as String? ?? ''),
            subtitle: Text('${u['company_name'] ?? '—'} · ${u['phone'] ?? ''}'),
            trailing: OutlinedButton(
              onPressed: () async {
                await api.setUserStatus(u['id'] as String, active ? 'suspended' : 'active');
                onRefresh();
              },
              child: Text(active ? 'Suspendre' : 'Réactiver'),
            ),
          ),
        );
      },
    );
  }
}

class AdminLicensesTab extends StatelessWidget {
  const AdminLicensesTab({super.key, required this.licenses, required this.api, required this.onRefresh});
  final List<Map<String, dynamic>> licenses;
  final AdminApiClient api;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: licenses.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final l = licenses[i];
        return Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: Theme.of(context).colorScheme.outline)),
          child: ListTile(
            title: Text('${l['user_name']} — ${l['plan_name']}'),
            subtitle: Text('Statut : ${l['status']} · Expire : ${(l['expires_at'] as String).substring(0, 10)}'),
            trailing: Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: () async {
                    final days = await _askExtensionDays(context, '${l['user_name']}');
                    if (days == null) return;
                    await api.extendLicense(l['id'] as String, days);
                    onRefresh();
                  },
                  child: const Text('Prolonger'),
                ),
                OutlinedButton(
                  onPressed: () async {
                    final ok = await confirmAction(
                      context,
                      title: 'Révoquer la licence ?',
                      message: 'Le client ${l['user_name']} perdra l\'accès en écriture dès la prochaine vérification de licence.',
                      confirmLabel: 'Révoquer',
                    );
                    if (!ok) return;
                    await api.revokeLicense(l['id'] as String);
                    onRefresh();
                  },
                  child: const Text('Révoquer'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Durée de prolongation choisie par l'admin (au lieu d'un +30 jours figé).
Future<int?> _askExtensionDays(BuildContext context, String customer) {
  return showDialog<int>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text('Prolonger la licence de $customer'),
      children: [
        for (final (days, label) in const [(7, '7 jours'), (30, '1 mois'), (90, '3 mois'), (180, '6 mois'), (365, '1 an')])
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, days),
            child: Text('+ $label'),
          ),
      ],
    ),
  );
}

/// Confirmation avant une action sensible.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(confirmLabel)),
      ],
    ),
  );
  return ok ?? false;
}

class AdminPaymentsTab extends StatelessWidget {
  const AdminPaymentsTab({super.key, required this.payments});
  final List<Map<String, dynamic>> payments;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: payments.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final p = payments[i];
        return Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: Theme.of(context).colorScheme.outline)),
          child: ListTile(
            title: Text('${p['provider_reference']} · ${p['user_name']}'),
            subtitle: Text('${p['plan_name']} · Statut : ${p['status']} · Brevo : ${p['email_sent_at'] != null ? 'Envoyé' : '—'}'),
            trailing: Text(
              fmtMoney((p['amount_cents'] as num?) ?? 0, p['currency'] as String?),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        );
      },
    );
  }
}

class AdminTreasuryTab extends StatefulWidget {
  const AdminTreasuryTab({
    super.key,
    required this.api,
    required this.treasury,
    required this.onRefresh,
  });

  final AdminApiClient api;
  final Map<String, dynamic> treasury;
  final VoidCallback onRefresh;

  @override
  State<AdminTreasuryTab> createState() => _AdminTreasuryTabState();
}

class _AdminTreasuryTabState extends State<AdminTreasuryTab> {
  String _provider = 'AIRTEL';
  String _currency = 'CDF';
  final _destCtrl = TextEditingController();
  final _nameCtrl = TextEditingController(text: 'Prodige Finance');
  final _amountCtrl = TextEditingController();
  bool _submitting = false;
  String? _statusMsg;
  bool _isError = false;

  static const _providers = [
    ('AIRTEL', 'Airtel Money'),
    ('ORANGE', 'Orange Money'),
    ('MPESA', 'M-Pesa'),
    ('MTN', 'MTN MoMo'),
    ('MOOV', 'Moov Money'),
    ('WAVE', 'Wave'),
    ('MASTERCARD', 'MasterCard'),
    ('VISA', 'Visa Card'),
  ];

  @override
  void dispose() {
    _destCtrl.dispose();
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<String?> _confirmWithdrawal(int amount) {
    final ctrl = TextEditingController();
    final amountText = fmtMoney(amount, _currency);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmer le retrait'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Montant : $amountText'),
            Text('Via : $_provider'),
            Text('Vers : ${_destCtrl.text.trim()}'),
            const SizedBox(height: 12),
            const Text('Ce transfert ne peut pas être annulé depuis la console.'),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Mot de passe administrateur'),
              onSubmitted: (v) => Navigator.pop(ctx, v.isEmpty ? null : v),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.isEmpty ? null : ctrl.text),
            child: const Text('Confirmer le retrait'),
          ),
        ],
      ),
    ).whenComplete(ctrl.dispose);
  }

  Future<void> _submitWithdrawal() async {
    // Saisie en unités usuelles (ex. 50 pour 50 $) convertie en unité de stockage (centimes hors CDF).
    final rawAmount = parseMoneyInput(_amountCtrl.text, _currency) ?? 0;
    if (rawAmount <= 0 || _destCtrl.text.trim().length < 4) {
      setState(() {
        _isError = true;
        _statusMsg = 'Saisissez un montant valide et une destination.';
      });
      return;
    }

    // Confirmation explicite + mot de passe : un retrait envoie de l'argent réel.
    final password = await _confirmWithdrawal(rawAmount);
    if (password == null) return;

    setState(() {
      _submitting = true;
      _statusMsg = null;
    });
    try {
      await widget.api.withdrawTreasury(
        provider: _provider,
        destination: _destCtrl.text.trim(),
        amountCents: rawAmount,
        currency: _currency,
        accountName: _nameCtrl.text.trim(),
        currentPassword: password,
      );
      _amountCtrl.clear();
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _isError = false;
        _statusMsg = 'Retrait envoyé via $_provider avec succès.';
      });
      widget.onRefresh();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _isError = true;
        _statusMsg = 'Erreur lors du retrait : $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final byCur = (widget.treasury['byCurrency'] as Map<String, dynamic>?) ?? {};
    final withdrawals = (widget.treasury['withdrawals'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    final activeBucket = (byCur[_currency] as Map<String, dynamic>?) ??
        {'collectedCents': 0, 'withdrawnCents': 0, 'availableCents': 0};
    final currencies = byCur.isEmpty ? ['CDF'] : byCur.keys.toList();
    if (!currencies.contains(_currency)) _currency = currencies.first;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            _AdminKpi(
              label: 'Solde disponible ($_currency)',
              value: fmtMoney((activeBucket['availableCents'] as num?) ?? 0, _currency),
              bg: AppColors.vivid,
              fg: Colors.white,
            ),
            _AdminKpi(
              label: 'Total encaissé ($_currency)',
              value: fmtMoney((activeBucket['collectedCents'] as num?) ?? 0, _currency),
              bg: AppColors.night,
              fg: Colors.white,
            ),
            _AdminKpi(
              label: 'Total retiré ($_currency)',
              value: fmtMoney((activeBucket['withdrawnCents'] as num?) ?? 0, _currency),
              bg: AppColors.mint,
              fg: AppColors.ink,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Theme.of(context).colorScheme.outline),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Retirer des fonds via un agrégateur', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _currency,
                  decoration: const InputDecoration(labelText: 'Devise du solde'),
                  items: [
                    for (final c in currencies) DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) => setState(() => _currency = v ?? 'CDF'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _provider,
                  decoration: const InputDecoration(labelText: 'Agrégateur de retrait'),
                  items: [
                    for (final p in _providers) DropdownMenuItem(value: p.$1, child: Text(p.$2)),
                  ],
                  onChanged: (v) => setState(() => _provider = v ?? _provider),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _destCtrl,
                  decoration: const InputDecoration(labelText: 'Numéro Mobile Money ou Référence Carte'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nom du bénéficiaire'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'Montant à retirer ($_currency)'),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _submitting ? null : _submitWithdrawal,
                  child: Text(_submitting ? 'Traitement...' : 'Effectuer le retrait'),
                ),
                if (_statusMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _statusMsg!,
                    style: TextStyle(
                      color: _isError ? Colors.red.shade700 : AppColors.brand,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text('Historique des retraits', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (withdrawals.isEmpty)
          const Text('Aucun retrait effectué pour le moment.')
        else
          for (final w in withdrawals)
            Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Theme.of(context).colorScheme.outline),
              ),
              child: ListTile(
                title: Text('${w['provider']} → ${w['destination']}'),
                subtitle: Text(
                  '${_withdrawalStatusLabel(w['status'])} · ${_shortDate(w['created_at'])}'
                  '${w['provider_reference'] != null ? ' · Réf. ${w['provider_reference']}' : ''}',
                ),
                trailing: Text(
                  fmtMoney((w['amount_cents'] as num?) ?? 0, w['currency'] as String?),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
      ],
    );
  }
}

class AdminPlansTab extends StatelessWidget {
  const AdminPlansTab({
    super.key,
    required this.plans,
    required this.api,
    required this.onRefresh,
  });

  final List<Map<String, dynamic>> plans;
  final AdminApiClient api;
  final VoidCallback onRefresh;

  Future<void> _editPlanDialog(BuildContext context, Map<String, dynamic> plan) async {
    final priceCtrl = TextEditingController(text: '${plan['price_cents'] ?? 0}');
    final daysCtrl = TextEditingController(text: '${plan['duration_days'] ?? 30}');
    final devCtrl = TextEditingController(text: '${plan['max_devices'] ?? 1}');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Modifier : ${plan['name']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: priceCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: 'Montant (${plan['currency'] ?? 'CDF'})'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: daysCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Durée (jours)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: devCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Appareils max'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
        ],
      ),
    );

    if (saved == true) {
      await api.updatePlan(
        plan['id'] as String,
        priceCents: int.tryParse(priceCtrl.text.trim()),
        durationDays: int.tryParse(daysCtrl.text.trim()),
        maxDevices: int.tryParse(devCtrl.text.trim()),
      );
      onRefresh();
    }
    priceCtrl.dispose();
    daysCtrl.dispose();
    devCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: plans.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final p = plans[i];
        return Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: Theme.of(context).colorScheme.outline),
          ),
          child: ListTile(
            title: Text('${p['name']} (${p['id']})'),
            subtitle: Text('${p['duration_days']} jours · ${p['max_devices']} appareil(s)'),
            trailing: Wrap(
              spacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  fmtCdf((p['price_cents'] as num?) ?? 0),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                FilledButton(
                  onPressed: () => _editPlanDialog(context, p),
                  child: const Text('Modifier'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class AdminSettingsTab extends StatefulWidget {
  const AdminSettingsTab({super.key, required this.api, required this.settings, required this.onRefresh});
  final AdminApiClient api;
  final Map<String, dynamic> settings;
  final VoidCallback onRefresh;

  @override
  State<AdminSettingsTab> createState() => _AdminSettingsTabState();
}

class _AdminSettingsTabState extends State<AdminSettingsTab> {
  late final _otpEmailCtrl = TextEditingController(
    text: (widget.settings['otpEmail'] ?? widget.settings['email']) as String? ?? '',
  );
  final _confirmOtpCtrl = TextEditingController();
  late String _channel = widget.settings['otpChannel'] as String? ?? 'email';
  bool _awaitingOtpConfirm = false;
  String? _totpSecret;
  String? _message;

  @override
  void dispose() {
    _otpEmailCtrl.dispose();
    _confirmOtpCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final integrations = (widget.settings['integrations'] as Map<String, dynamic>?) ?? {};
    final otpEnabled = widget.settings['otpEnabled'] == true;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!otpEnabled)
          Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: const Color(0xFFFDE9CC),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Text(
              'L\'authentification par OTP n\'est pas encore activée. Paramétrez votre canal OTP ci-dessous pour sécuriser vos prochaines connexions.',
              style: TextStyle(color: Color(0xFF7A3A06), fontWeight: FontWeight.w600),
            ),
          ),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Theme.of(context).colorScheme.outline)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('État des intégrations serveur', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text('MaishaPay : ${integrations['maishapayConfigured'] == true ? integrations['maishapayMode'] : 'non configuré'}'),
                Text('Supabase : ${integrations['supabaseConnected'] == true ? 'connecté' : 'mode local'}'),
                Text('Brevo : ${integrations['brevoConfigured'] == true ? 'connecté' : 'non configuré'}'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Theme.of(context).colorScheme.outline)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Paramétrage OTP Administrateur', style: Theme.of(context).textTheme.titleMedium),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: otpEnabled ? AppColors.pale : const Color(0xFFFDE9CC),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        otpEnabled ? 'OTP Actif' : 'OTP Inactif',
                        style: TextStyle(
                          color: otpEnabled ? AppColors.forest : const Color(0xFF7A3A06),
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _otpEmailCtrl,
                  decoration: const InputDecoration(labelText: 'E-mail de réception des OTP (Brevo)'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _channel,
                  decoration: const InputDecoration(labelText: 'Mécanisme OTP'),
                  items: const [
                    DropdownMenuItem(value: 'email', child: Text('OTP par E-mail (Brevo)')),
                    DropdownMenuItem(value: 'totp', child: Text('Application Authenticator (TOTP)')),
                    DropdownMenuItem(value: 'both', child: Text('E-mail Brevo + Authenticator')),
                  ],
                  onChanged: (v) => setState(() => _channel = v ?? _channel),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton(
                      onPressed: () async {
                        final res = await widget.api.prepareOtpSettings(
                          otpEmail: _otpEmailCtrl.text.trim(),
                          otpChannel: _channel,
                        );
                        setState(() {
                          _awaitingOtpConfirm = true;
                          _totpSecret = res['totpSecret'] as String?;
                          final hint = res['devOtpPreview'] as String?;
                          _message = hint != null
                              ? 'Code OTP de validation (dev) : $hint'
                              : 'Code OTP envoyé à ${_otpEmailCtrl.text.trim()} pour activer l\'authentification OTP.';
                        });
                      },
                      child: Text(otpEnabled ? 'Reconfigurer OTP' : 'Activer l\'authentification OTP'),
                    ),
                    OutlinedButton(
                      onPressed: () async {
                        final res = await widget.api.sendTestEmail();
                        setState(() => _message = 'Test Brevo : ${res['result']}');
                      },
                      child: const Text('Tester e-mail Brevo'),
                    ),
                  ],
                ),
                if (_awaitingOtpConfirm) ...[
                  const SizedBox(height: 16),
                  if (_totpSecret != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: SelectableText('Secret TOTP : $_totpSecret', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  TextField(
                    controller: _confirmOtpCtrl,
                    maxLength: 6,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Saisir le code OTP à 6 chiffres pour confirmer'),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: () async {
                      try {
                        await widget.api.confirmOtpSettings(otp: _confirmOtpCtrl.text.trim());
                      } catch (e) {
                        setState(() => _message = adminErrorMessage(e, fallback: 'Code OTP invalide ou expiré.'));
                        return;
                      }
                      _confirmOtpCtrl.clear();
                      setState(() {
                        _awaitingOtpConfirm = false;
                        _message = 'Authentification OTP activée ! Elle sera requise dès la prochaine connexion.';
                      });
                      widget.onRefresh();
                    },
                    child: const Text('Confirmer et activer l\'OTP'),
                  ),
                ],
                if (_message != null) ...[
                  const SizedBox(height: 10),
                  Text(_message!, style: const TextStyle(color: AppColors.brand, fontWeight: FontWeight.w600)),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        AdminPasswordCard(api: widget.api),
      ],
    );
  }
}
