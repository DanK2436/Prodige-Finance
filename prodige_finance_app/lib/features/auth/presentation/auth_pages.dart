import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:local_auth/local_auth.dart';
import '../../../app/providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/brand_widgets.dart';

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const LogoMark(size: 84),
            const SizedBox(height: 16),
            Text(AppConfig.appName, style: Theme.of(context).textTheme.headlineLarge),
            const SizedBox(height: 8),
            const CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}

class WelcomePage extends ConsumerWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: AuthScaffold(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      LogoMark(size: 48),
                      SizedBox(width: 12),
                      Text('PRODIGE FINANCE', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: SectionBadge(text: 'Solution de gestion financière pour entreprises'),
                  ),
                  const SizedBox(height: 18),
                  Text.rich(
                    TextSpan(children: [
                      const TextSpan(text: 'Gérez, Analysez,\n'),
                      TextSpan(
                        text: 'Développez.',
                        style: TextStyle(color: Theme.of(context).colorScheme.primary),
                      ),
                    ]),
                    style: t.displayLarge,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Stocks, facturation, dépenses, trésorerie et rapports dans une application simple, sécurisée et 100 % utilisable hors-ligne.',
                    style: t.bodyLarge?.copyWith(color: context.mutedText),
                  ),
                  const SizedBox(height: 28),
                  AppButton(
                    label: 'Créer un compte',
                    trailingIcon: Icons.arrow_forward,
                    onPressed: () => context.go('/register'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => context.go('/login'),
                    icon: const Icon(Icons.login),
                    label: const Text('Se connecter'),
                  ),
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: () => ref.read(sessionProvider).enterDemoMode(),
                    icon: const Icon(Icons.play_circle_outline),
                    label: const Text('Explorer en mode démo (hors-ligne)'),
                  ),
                ],
              ),
            ),
          ),
          const BrandFooter(text: AppConfig.footerTagline),
        ],
      ),
    );
  }
}

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final err = await ref.read(sessionProvider).signIn(
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
        );
    if (!mounted) return;
    setState(() => _loading = false);
    if (err != null) {
      showMessage(context, err, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AuthScaffold(
      showBack: true,
      child: AppCard(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Align(alignment: Alignment.centerLeft, child: LogoMark(size: 44)),
              const SizedBox(height: 16),
              Text('Connexion', style: t.headlineMedium),
              const SizedBox(height: 4),
              Text('Accédez à votre espace comptable', style: t.bodyMedium?.copyWith(color: context.mutedText)),
              const SizedBox(height: 20),
              AppTextField(
                label: 'Adresse e-mail',
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                prefixIcon: Icons.email_outlined,
                validator: Validators.email,
              ),
              const SizedBox(height: 14),
              AppTextField(
                label: 'Mot de passe',
                controller: _passwordCtrl,
                obscure: true,
                prefixIcon: Icons.lock_outline,
                validator: (v) => Validators.requiredField(v, 'Le mot de passe'),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 20),
              AppButton(
                label: 'Se connecter',
                trailingIcon: Icons.arrow_forward,
                loading: _loading,
                onPressed: _submit,
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => context.go('/register'),
                child: const Text('Pas encore de compte ? Créer un compte'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});

  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends ConsumerState<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  // Consentement explicite : jamais pré-coché.
  bool _acceptedTerms = false;
  bool _loading = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_acceptedTerms) {
      showMessage(context, 'Veuillez accepter les conditions d\'utilisation.', error: true);
      return;
    }
    setState(() => _loading = true);
    final err = await ref.read(sessionProvider).register(
          fullName: _nameCtrl.text,
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
          phone: _phoneCtrl.text,
        );
    if (!mounted) return;
    setState(() => _loading = false);
    if (err != null) {
      showMessage(context, err, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final strength = Validators.passwordStrength(_passwordCtrl.text);

    return AuthScaffold(
      showBack: true,
      child: AppCard(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Créer un compte', style: t.headlineMedium),
              const SizedBox(height: 4),
              Text('Essai gratuit de 14 jours inclus', style: t.bodyMedium?.copyWith(color: context.mutedText)),
              const SizedBox(height: 20),
              AppTextField(
                label: 'Nom complet',
                controller: _nameCtrl,
                prefixIcon: Icons.person_outline,
                validator: (v) => Validators.requiredField(v, 'Le nom'),
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Adresse e-mail',
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                prefixIcon: Icons.email_outlined,
                validator: Validators.email,
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Téléphone (optionnel)',
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                prefixIcon: Icons.phone_outlined,
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Mot de passe (min. 10 caractères)',
                controller: _passwordCtrl,
                obscure: true,
                prefixIcon: Icons.lock_outline,
                validator: Validators.password,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: strength,
                minHeight: 6,
                backgroundColor: context.borderColor,
                borderRadius: BorderRadius.circular(99),
                color: strength >= 0.7 ? context.successColor : (strength >= 0.4 ? context.warningColor : context.errorColor),
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _acceptedTerms,
                onChanged: (v) => setState(() => _acceptedTerms = v ?? false),
                title: const Text('J\'accepte les conditions d\'utilisation et la politique de confidentialité', style: TextStyle(fontSize: 13)),
              ),
              const SizedBox(height: 16),
              AppButton(
                label: 'Continuer',
                trailingIcon: Icons.arrow_forward,
                loading: _loading,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PinSetupPage extends ConsumerStatefulWidget {
  const PinSetupPage({super.key});

  @override
  ConsumerState<PinSetupPage> createState() => _PinSetupPageState();
}

class _PinSetupPageState extends ConsumerState<PinSetupPage> {
  final _pinCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _enableBiometric = false;
  bool _saving = false;

  @override
  void dispose() {
    _pinCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final pin = _pinCtrl.text.trim();
    if (pin.length < 4 || pin.length > 6 || int.tryParse(pin) == null) {
      showMessage(context, 'Saisissez un code PIN de 4 à 6 chiffres.', error: true);
      return;
    }
    if (pin != _confirmCtrl.text.trim()) {
      showMessage(context, 'Les deux codes PIN ne correspondent pas.', error: true);
      return;
    }
    setState(() => _saving = true);
    await ref.read(sessionProvider).setupPin(pin, enableBiometric: _enableBiometric);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AuthScaffold(
      child: AppCard(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.security_rounded, size: 44, color: AppColors.brand),
            const SizedBox(height: 12),
            Text('Code PIN local', style: t.headlineMedium, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(
              'Protégez l\'accès hors-ligne à vos données comptables (4 à 6 chiffres).',
              style: t.bodyMedium?.copyWith(color: context.mutedText),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            AppTextField(
              label: 'Code PIN (4 à 6 chiffres)',
              controller: _pinCtrl,
              obscure: true,
              keyboardType: TextInputType.number,
              prefixIcon: Icons.pin_outlined,
            ),
            const SizedBox(height: 12),
            AppTextField(
              label: 'Confirmer le code PIN',
              controller: _confirmCtrl,
              obscure: true,
              keyboardType: TextInputType.number,
              prefixIcon: Icons.pin_outlined,
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _enableBiometric,
              onChanged: (v) => setState(() => _enableBiometric = v),
              title: const Text('Activer la biométrie (si disponible)'),
            ),
            const SizedBox(height: 16),
            AppButton(
              label: 'Enregistrer le PIN',
              loading: _saving,
              trailingIcon: Icons.arrow_forward,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}

class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  int _step = 0;
  final _companyCtrl = TextEditingController(text: 'Ma Boutique SARL');
  String _sector = 'Commerce général';
  String _currency = 'CDF';
  final _taxCtrl = TextEditingController(text: '16');
  // Désactivé par défaut : un nouveau compte démarre avec SES données, pas des exemples.
  bool _seedDemo = false;

  @override
  void dispose() {
    _companyCtrl.dispose();
    _taxCtrl.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await ref.read(sessionProvider).completeOnboarding(
          companyName: _companyCtrl.text.trim().isEmpty ? 'Mon Entreprise' : _companyCtrl.text.trim(),
          sector: _sector,
          currency: _currency,
          taxRate: double.tryParse(_taxCtrl.text) ?? 16.0,
          seedDemo: _seedDemo,
        );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AuthScaffold(
      child: AppCard(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionBadge(text: 'Étape ${_step + 1} sur 3'),
            const SizedBox(height: 14),
            Text('Configurez votre entreprise', style: t.headlineMedium),
            const SizedBox(height: 18),
            if (_step == 0) ...[
              AppTextField(
                label: 'Nom de l\'entreprise',
                controller: _companyCtrl,
                prefixIcon: Icons.storefront_outlined,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _sector,
                decoration: const InputDecoration(labelText: 'Secteur d\'activité'),
                items: const [
                  DropdownMenuItem(value: 'Commerce général', child: Text('Commerce général')),
                  DropdownMenuItem(value: 'Prestation de services', child: Text('Prestation de services')),
                  DropdownMenuItem(value: 'Pharmacie / Santé', child: Text('Pharmacie / Santé')),
                  DropdownMenuItem(value: 'Restauration', child: Text('Restauration')),
                ],
                onChanged: (v) => setState(() => _sector = v ?? _sector),
              ),
            ] else if (_step == 1) ...[
              DropdownButtonFormField<String>(
                initialValue: _currency,
                decoration: const InputDecoration(labelText: 'Devise principale'),
                items: const [
                  DropdownMenuItem(value: 'CDF', child: Text('Franc Congolais (FC / CDF)')),
                  DropdownMenuItem(value: 'USD', child: Text('Dollar Américain (\$ / USD)')),
                  DropdownMenuItem(value: 'EUR', child: Text('Euro (€ / EUR)')),
                  DropdownMenuItem(value: 'XAF', child: Text('Franc CFA (FCFA)')),
                ],
                onChanged: (v) => setState(() => _currency = v ?? 'CDF'),
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Taux de TVA par défaut (%)',
                controller: _taxCtrl,
                keyboardType: TextInputType.number,
                prefixIcon: Icons.percent,
              ),
            ] else ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _seedDemo,
                onChanged: (v) => setState(() => _seedDemo = v),
                title: const Text('Ajouter des données d\'exemple'),
                subtitle: const Text('Produits, clients et factures fictifs pour découvrir le logiciel. À laisser désactivé pour une vraie entreprise.'),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                if (_step > 0)
                  OutlinedButton(
                    onPressed: () => setState(() => _step--),
                    child: const Text('Précédent'),
                  ),
                const Spacer(),
                AppButton(
                  label: _step < 2 ? 'Suivant' : 'Lancer Prodige Finance',
                  trailingIcon: Icons.arrow_forward,
                  onPressed: _step < 2 ? () => setState(() => _step++) : _finish,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class PinLockPage extends ConsumerStatefulWidget {
  const PinLockPage({super.key});

  @override
  ConsumerState<PinLockPage> createState() => _PinLockPageState();
}

class _PinLockPageState extends ConsumerState<PinLockPage> {
  final _pinCtrl = TextEditingController();
  final _localAuth = LocalAuthentication();

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final ok = await ref.read(sessionProvider).unlockWithPin(_pinCtrl.text.trim());
    if (!mounted) return;
    if (!ok) {
      _pinCtrl.clear();
      final lockout = ref.read(sessionProvider).state.lockout;
      final rem = lockout.remainingLock(DateTime.now());
      if (rem > Duration.zero) {
        showMessage(context, 'Trop de tentatives. Réessayez dans ${rem.inSeconds}s.', error: true);
      } else {
        showMessage(context, 'Code PIN incorrect', error: true);
      }
    }
  }

  Future<void> _tryBiometric() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      if (!supported) return;
      final ok = await _localAuth.authenticate(
        localizedReason: 'Déverrouiller Prodige Finance',
      );
      if (ok && mounted) {
        ref.read(sessionProvider).unlockViaBiometric();
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).state;
    final t = Theme.of(context).textTheme;

    return AuthScaffold(
      child: AppCard(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: LogoMark(size: 56)),
            const SizedBox(height: 16),
            Text('Bonjour, ${session.userName}', style: t.headlineMedium, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(
              'Saisissez votre code PIN pour accéder à vos comptes',
              style: t.bodyMedium?.copyWith(color: context.mutedText),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            AppTextField(
              label: 'Code PIN',
              controller: _pinCtrl,
              obscure: true,
              keyboardType: TextInputType.number,
              prefixIcon: Icons.lock_outline,
              onSubmitted: (_) => _unlock(),
            ),
            const SizedBox(height: 16),
            AppButton(
              label: 'Déverrouiller',
              trailingIcon: Icons.arrow_forward,
              onPressed: _unlock,
            ),
            if (session.biometricEnabled) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _tryBiometric,
                icon: const Icon(Icons.fingerprint),
                label: const Text('Utiliser la biométrie'),
              ),
            ],
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => ref.read(sessionProvider).signOut(),
              child: const Text('Changer de compte'),
            ),
          ],
        ),
      ),
    );
  }
}
