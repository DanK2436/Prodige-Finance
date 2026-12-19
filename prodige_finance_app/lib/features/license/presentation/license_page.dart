import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app/providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/security/license_verifier.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_widgets.dart';

class PaymentAggregator {
  const PaymentAggregator({
    required this.id,
    required this.name,
    required this.channel,
    required this.requiresPhone,
    required this.assetPath,
    required this.prefixesHint,
  });

  final String id;
  final String name;
  final String channel; // 'MOBILEMONEY' | 'CARD'
  final bool requiresPhone;
  final String assetPath;
  final String prefixesHint;
}

const paymentAggregators = [
  PaymentAggregator(
    id: 'AIRTEL',
    name: 'Airtel Money',
    channel: 'MOBILEMONEY',
    requiresPhone: true,
    assetPath: 'assets/payments/airtel_money.png',
    prefixesHint: '+243 97 / 98 / 99',
  ),
  PaymentAggregator(
    id: 'ORANGE',
    name: 'Orange Money',
    channel: 'MOBILEMONEY',
    requiresPhone: true,
    assetPath: 'assets/payments/orange_money.png',
    prefixesHint: '+243 84 / 85 / 89',
  ),
  PaymentAggregator(
    id: 'MPESA',
    name: 'M-Pesa',
    channel: 'MOBILEMONEY',
    requiresPhone: true,
    assetPath: 'assets/payments/mpesa.png',
    prefixesHint: '+243 81 / 82 / 83',
  ),
  PaymentAggregator(
    id: 'MASTERCARD',
    name: 'MasterCard',
    channel: 'CARD',
    requiresPhone: false,
    assetPath: 'assets/payments/mastercard.png',
    prefixesHint: 'Carte bancaire 3D Secure',
  ),
  PaymentAggregator(
    id: 'VISA',
    name: 'Visa Card',
    channel: 'CARD',
    requiresPhone: false,
    assetPath: 'assets/payments/visa.png',
    prefixesHint: 'Carte bancaire 3D Secure',
  ),
];

class LicenseManagementPage extends ConsumerStatefulWidget {
  const LicenseManagementPage({super.key});

  @override
  ConsumerState<LicenseManagementPage> createState() => _LicenseManagementPageState();
}

class _LicenseManagementPageState extends ConsumerState<LicenseManagementPage> {
  bool _processing = false;

  @override
  Widget build(BuildContext context) {
    final license = ref.watch(sessionProvider).state.license;
    final t = Theme.of(context).textTheme;
    final dateFmt = DateFormat('dd/MM/yyyy');

    final (statusLabel, bg, fg) = switch (license.status) {
      LicenseStatus.trial => ('Essai gratuit', AppColors.pale, AppColors.forest),
      LicenseStatus.active => ('Active', AppColors.pale, AppColors.forest),
      LicenseStatus.grace => ('Période de grâce', const Color(0xFFFDE9CC), const Color(0xFF7A3A06)),
      LicenseStatus.expired => ('Expirée', const Color(0xFFFBDADA), const Color(0xFF8F1414)),
      LicenseStatus.suspended => ('Suspendue', const Color(0xFFFBDADA), const Color(0xFF8F1414)),
      LicenseStatus.clockTampered => ('Horloge incohérente', const Color(0xFFFBDADA), const Color(0xFF8F1414)),
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Licence & Abonnement MaishaPay')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(license.planName, style: t.titleLarge),
                    StatusPill(label: statusLabel, backgroundColor: bg, foregroundColor: fg, icon: Icons.verified_user_outlined),
                  ],
                ),
                const SizedBox(height: 10),
                Text('Expire le : ${dateFmt.format(license.expiresAt.toLocal())}', style: t.bodyMedium),
                Text('Appareils autorisés : ${license.maxDevices}', style: t.bodySmall?.copyWith(color: context.mutedText)),
                Text(
                  'Tolérance hors-ligne restante : ${license.offlineDaysRemaining} jour(s) / 7',
                  style: t.bodySmall?.copyWith(color: context.mutedText),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('Abonnements & Acquisition du logiciel', style: t.titleMedium),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              _PlanCard(
                title: 'Abonnement Mensuel',
                priceLabel: Money.format(35000, 'CDF'),
                duration: '30 jours · 2 appareils',
                busy: _processing,
                onSelect: () => _startPayment('monthly', 'Abonnement Mensuel', 30, 2),
              ),
              _PlanCard(
                title: 'Abonnement Annuel',
                priceLabel: Money.format(350000, 'CDF'),
                duration: '365 jours · 3 appareils (2 mois offerts)',
                recommended: true,
                busy: _processing,
                onSelect: () => _startPayment('annual', 'Abonnement Annuel', 365, 3),
              ),
              _PlanCard(
                title: 'Logiciel Complet',
                priceLabel: Money.format(950000, 'CDF'),
                duration: 'Licence perpétuelle · 5 appareils',
                busy: _processing,
                onSelect: () => _startPayment('full_software', 'Logiciel Complet', 36500, 5),
              ),
            ],
          ),
          const SizedBox(height: 24),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Moyens de paiement acceptés (MaishaPay)', style: t.titleMedium),
                const SizedBox(height: 6),
                Text(
                  'Lors d\'un paiement Mobile Money, la demande USSD envoyée sur votre téléphone affiche le nom marchand Prodige Finance.',
                  style: t.bodySmall?.copyWith(color: context.mutedText),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final agg in paymentAggregators)
                      Container(
                        width: 148,
                        height: 54,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: context.borderColor),
                        ),
                        child: Image.asset(agg.assetPath, fit: BoxFit.contain),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _startPayment(String planId, String planName, int days, int maxDevices) async {
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController(text: ref.read(sessionProvider).state.userEmail);
    var selected = paymentAggregators[2]; // M-Pesa par défaut
    String? phoneError;

    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Payer $planName'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Choisissez votre agrégateur officiel :', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final agg in paymentAggregators)
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => setLocal(() {
                            selected = agg;
                            phoneError = null;
                          }),
                          child: Container(
                            width: 140,
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected.id == agg.id ? AppColors.brand : ctx.borderColor,
                                width: selected.id == agg.id ? 2.5 : 1,
                              ),
                              color: selected.id == agg.id ? AppColors.pale.withValues(alpha: 0.35) : null,
                            ),
                            child: Column(
                              children: [
                                Container(
                                  height: 44,
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Image.asset(agg.assetPath, fit: BoxFit.contain),
                                ),
                                const SizedBox(height: 6),
                                Text(agg.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700), textAlign: TextAlign.center),
                                Text(agg.prefixesHint, style: const TextStyle(fontSize: 10), textAlign: TextAlign.center),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (selected.requiresPhone) ...[
                    AppTextField(
                      label: 'Numéro ${selected.name} (${selected.prefixesHint})',
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      prefixIcon: Icons.phone_android,
                    ),
                    if (phoneError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(phoneError!, style: TextStyle(color: ctx.errorColor, fontSize: 12)),
                      ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.pale.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline, size: 18, color: AppColors.forest),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Une demande USSD au nom de Prodige Finance va être envoyée sur ce numéro pour confirmer le paiement.',
                              style: TextStyle(fontSize: 12, color: AppColors.forest, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.pale.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.lock_outline, size: 18, color: AppColors.forest),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Vous serez redirigé vers la page sécurisée MaishaPay (${selected.name} · 3D Secure) au nom de Prodige Finance.',
                              style: const TextStyle(fontSize: 12, color: AppColors.forest, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  AppTextField(
                    label: 'E-mail de confirmation (reçu officiel)',
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    prefixIcon: Icons.email_outlined,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            AppButton(
              label: selected.requiresPhone ? 'Envoyer demande USSD' : 'Payer par carte',
              onPressed: () {
                if (selected.requiresPhone && phoneCtrl.text.trim().length < 9) {
                  setLocal(() => phoneError = 'Saisissez un numéro valide (${selected.prefixesHint}).');
                  return;
                }
                Navigator.pop(ctx, true);
              },
            ),
          ],
        ),
      ),
    );

    if (proceed != true || !mounted) return;

    setState(() => _processing = true);
    final api = ref.read(apiClientProvider);
    final sessionState = ref.read(sessionProvider).state;
    final token = AppConfig.hasSupabase
        ? (Supabase.instance.client.auth.currentSession?.accessToken ?? 'demo-user:22222222-2222-4222-8222-222222222222')
        : 'demo-user:22222222-2222-4222-8222-222222222222';

    final res = await api.createMaishaPayOrder(
      accessToken: token,
      planId: planId,
      customerPhone: phoneCtrl.text.trim(),
      customerEmail: emailCtrl.text.trim(),
      customerName: sessionState.userName,
      provider: selected.id,
    );

    if (!mounted) return;
    setState(() => _processing = false);

    await res.when(
      success: (order) async {
        if (!selected.requiresPhone && order.checkoutUrl.isNotEmpty) {
          final uri = Uri.tryParse(order.checkoutUrl);
          if (uri != null) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        }
        if (mounted) {
          showMessage(
            context,
            selected.requiresPhone
                ? 'Demande USSD "${order.ussdMerchantName}" envoyée via ${selected.name} (${order.reference}). Validez sur votre téléphone.'
                : 'Paiement ${selected.name} initié (${order.reference}). Un reçu par e-mail sera envoyé dès confirmation.',
          );
        }
      },
      failure: (_, __) async {
        if (!kDebugMode) {
          // En production, une licence n'est accordée qu'après confirmation par le serveur.
          if (mounted) {
            showMessage(
              context,
              'Serveur de paiement injoignable. Vérifiez votre connexion internet puis réessayez.',
            );
          }
          return;
        }
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Paiement ${selected.name} — $planName'),
            content: Text(
              selected.requiresPhone
                  ? 'Serveur MaishaPay non joignable en local. Voulez-vous simuler la validation USSD "Prodige Finance" ?'
                  : 'Serveur MaishaPay non joignable en local. Voulez-vous simuler la confirmation ${selected.name} ?',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
              AppButton(label: 'Simuler paiement validé', onPressed: () => Navigator.pop(ctx, true)),
            ],
          ),
        );
        if (confirm == true && mounted) {
          ref.read(sessionProvider).activateLocalLicense(
                planId: planId,
                planName: planName,
                durationDays: days,
                maxDevices: maxDevices,
              );
          showMessage(context, 'Licence $planName activée.');
        }
      },
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.title,
    required this.priceLabel,
    required this.duration,
    required this.onSelect,
    this.recommended = false,
    this.busy = false,
  });

  final String title;
  final String priceLabel;
  final String duration;
  final VoidCallback onSelect;
  final bool recommended;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SizedBox(
      width: 280,
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Même hauteur réservée sur toutes les cartes : titres, prix et boutons restent alignés.
            SizedBox(
              height: 32,
              child: recommended
                  ? const Align(
                      alignment: Alignment.topLeft,
                      child: StatusPill(label: 'Recommandé', backgroundColor: AppColors.pale, foregroundColor: AppColors.forest),
                    )
                  : null,
            ),
            Text(title, style: t.titleMedium),
            const SizedBox(height: 6),
            Text(priceLabel, style: t.headlineMedium?.copyWith(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(duration, style: t.bodySmall?.copyWith(color: context.mutedText)),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: AppButton(
                label: 'Payer via MaishaPay',
                loading: busy,
                onPressed: onSelect,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
