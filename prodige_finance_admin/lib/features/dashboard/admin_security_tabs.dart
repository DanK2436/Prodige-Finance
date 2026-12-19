import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../data/admin_api_client.dart';
import 'admin_tabs.dart' show confirmAction;

String _fmtDate(Object? raw) {
  final dt = DateTime.tryParse('${raw ?? ''}');
  if (dt == null) return '—';
  return DateFormat('dd/MM/yyyy HH:mm').format(dt.toLocal());
}

String _platformLabel(Object? fingerprint, Object? platform) {
  final fp = '${fingerprint ?? ''}';
  if (fp.startsWith('win-')) return 'Windows';
  final p = '${platform ?? ''}'.trim();
  return p.isEmpty || p == 'flutter' || p == 'unknown' ? 'Mobile / autre' : p;
}

Widget _emptyState(BuildContext context, IconData icon, String text) {
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

/// Essais gratuits consommés, un par appareil. Permet de réautoriser un essai
/// (client de bonne foi qui a changé de compte, poste réattribué…).
class AdminTrialDevicesTab extends StatefulWidget {
  const AdminTrialDevicesTab({super.key, required this.api});
  final AdminApiClient api;

  @override
  State<AdminTrialDevicesTab> createState() => _AdminTrialDevicesTabState();
}

class _AdminTrialDevicesTabState extends State<AdminTrialDevicesTab> {
  late Future<List<Map<String, dynamic>>> _future = widget.api.getTrialDevices();
  String _query = '';

  void _reload() => setState(() => _future = widget.api.getTrialDevices());

  Future<void> _release(Map<String, dynamic> d) async {
    final ok = await confirmAction(
      context,
      title: 'Réautoriser l\'essai sur cet appareil ?',
      message: 'Un nouveau compte pourra de nouveau démarrer un essai gratuit de 14 jours '
          'sur cet appareil (${_platformLabel(d['device_fingerprint'], d['platform'])}). '
          'Cette action est enregistrée dans le journal d\'audit.',
      confirmLabel: 'Réautoriser',
    );
    if (!ok) return;
    try {
      await widget.api.releaseTrialDevice('${d['device_fingerprint']}');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Essai réautorisé sur cet appareil.')));
      _reload();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible de réautoriser cet essai.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Chargement impossible (serveur injoignable ou session expirée).'),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: _reload, child: const Text('Réessayer')),
              ],
            ),
          );
        }
        final q = _query.toLowerCase();
        final devices = (snap.data ?? [])
            .where((d) => q.isEmpty ||
                '${d['user_name']} ${d['user_email']} ${d['device_fingerprint']}'.toLowerCase().contains(q))
            .toList();
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Rechercher un client ou un appareil',
                ),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(
                'Chaque appareil ne peut consommer l\'essai gratuit qu\'une seule fois, tous comptes confondus.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            Expanded(
              child: devices.isEmpty
                  ? _emptyState(context, Icons.devices_other_outlined, 'Aucun essai enregistré.')
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: devices.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final d = devices[i];
                        final name = '${d['user_name'] ?? ''}'.trim();
                        return Card(
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: Theme.of(context).colorScheme.outline),
                          ),
                          child: ListTile(
                            leading: Icon(
                              '${d['device_fingerprint']}'.startsWith('win-')
                                  ? Icons.desktop_windows_outlined
                                  : Icons.phone_android_outlined,
                            ),
                            title: Text(name.isEmpty ? 'Compte ${d['user_id']}' : name),
                            subtitle: Text(
                              '${_platformLabel(d['device_fingerprint'], d['platform'])} · '
                              'Essai démarré le ${_fmtDate(d['created_at'])}\n'
                              'Appareil : ${d['device_fingerprint']}',
                            ),
                            isThreeLine: true,
                            trailing: OutlinedButton(
                              onPressed: () => _release(d),
                              child: const Text('Réautoriser'),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Journal des actions sensibles (connexions admin, licences, retraits, essais…).
class AdminAuditTab extends StatefulWidget {
  const AdminAuditTab({super.key, required this.api});
  final AdminApiClient api;

  @override
  State<AdminAuditTab> createState() => _AdminAuditTabState();
}

class _AdminAuditTabState extends State<AdminAuditTab> {
  late Future<List<Map<String, dynamic>>> _future = widget.api.getAudit();

  // Actions enregistrées par le serveur (server/src/routes/admin.js).
  static const _labels = {
    'admin_login': 'Connexion admin (OTP)',
    'admin_login_without_otp': 'Connexion admin sans OTP',
    'admin_login_otp_failed': 'Échec de code OTP admin',
    'admin_otp_enabled': 'OTP admin activé',
    'admin_security_updated': 'Sécurité admin modifiée',
    'admin_withdrawal': 'Retrait de trésorerie',
    'extend_license': 'Licence prolongée',
    'revoke_license': 'Licence révoquée',
    'release_device': 'Appareil libéré',
    'release_trial_device': 'Essai réautorisé',
    'update_plan_price': 'Tarif modifié',
    'user_active': 'Utilisateur réactivé',
    'user_suspended': 'Utilisateur suspendu',
    'bootstrap_server': 'Initialisation du serveur',
  };

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: OutlinedButton(
              onPressed: () => setState(() => _future = widget.api.getAudit()),
              child: const Text('Réessayer'),
            ),
          );
        }
        final logs = snap.data ?? [];
        if (logs.isEmpty) {
          return _emptyState(context, Icons.history, 'Aucune action enregistrée.');
        }
        return RefreshIndicator(
          onRefresh: () async {
            setState(() => _future = widget.api.getAudit());
            await _future;
          },
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: logs.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final log = logs[i];
              final action = '${log['action'] ?? ''}';
              return ListTile(
                leading: const Icon(Icons.history),
                title: Text(_labels[action] ?? action),
                subtitle: Text(
                  'Cible : ${log['target'] ?? '—'}'
                  '${log['ip_address'] != null ? ' · IP ${log['ip_address']}' : ''}',
                ),
                trailing: Text(_fmtDate(log['created_at']), style: Theme.of(context).textTheme.bodySmall),
              );
            },
          ),
        );
      },
    );
  }
}
