import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../core/theme/app_colors.dart';
import '../../data/admin_api_client.dart';

class AdminAuthScreen extends StatefulWidget {
  const AdminAuthScreen({
    super.key,
    required this.api,
    required this.onAuthenticated,
  });

  final AdminApiClient api;
  final void Function(Map<String, dynamic> admin) onAuthenticated;

  @override
  State<AdminAuthScreen> createState() => _AdminAuthScreenState();
}

class _AdminAuthScreenState extends State<AdminAuthScreen> {
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  bool _otpRequired = false;
  bool _loading = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  String _extractErr(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['error'] is String) return data['error'] as String;
      return 'Erreur réseau (${e.message})';
    }
    return e.toString();
  }

  Future<void> _submitStep1() async {
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    try {
      final res = await widget.api.initiateLogin(
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
      );
      if (res['otpRequired'] == false) {
        widget.onAuthenticated((res['admin'] as Map<String, dynamic>?) ?? {'email': _emailCtrl.text.trim(), 'otpEnabled': false});
        return;
      }

      setState(() {
        _otpRequired = true;
        final hint = res['devOtpPreview'] as String?;
        final ch = res['channel'] as String? ?? 'email';
        _info = hint != null
            ? 'Code OTP (aperçu dev) : $hint'
            : (ch == 'totp'
                ? 'Saisissez le code de votre application Authenticator.'
                : 'Un code OTP vient d\'être envoyé à ${res['maskedEmail'] ?? _emailCtrl.text.trim()}.');
      });
    } catch (e) {
      setState(() => _error = _extractErr(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitStep2() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.api.verifyLoginOtp(
        email: _emailCtrl.text.trim(),
        otp: _otpCtrl.text.trim(),
      );
      widget.onAuthenticated((res['admin'] as Map<String, dynamic>?) ?? {'email': _emailCtrl.text.trim(), 'otpEnabled': true});
    } catch (e) {
      setState(() => _error = _extractErr(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Theme.of(context).colorScheme.outline),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 44,
                          height: 44,
                          child: SvgPicture.asset('assets/brand/logo_icon.svg'),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('PRODIGE FINANCE', style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                            const Text('Console Administration', style: TextStyle(color: AppColors.vivid, fontWeight: FontWeight.w600, fontSize: 12)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      _otpRequired ? 'Vérification OTP' : 'Connexion Administrateur',
                      style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    if (_error != null)
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(color: AppColors.error.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                        child: Text(_error!, style: const TextStyle(color: AppColors.error, fontWeight: FontWeight.w600)),
                      ),
                    if (_info != null)
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(color: AppColors.pale, borderRadius: BorderRadius.circular(10)),
                        child: Text(_info!, style: const TextStyle(color: AppColors.forest, fontWeight: FontWeight.w600)),
                      ),
                    if (!_otpRequired) ...[
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'Adresse e-mail administrateur'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passwordCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Mot de passe'),
                      ),
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: _loading ? null : _submitStep1,
                        child: Text(_loading ? 'Connexion...' : 'Se connecter →'),
                      ),
                    ] else ...[
                      TextField(
                        controller: _otpCtrl,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        decoration: const InputDecoration(labelText: 'Code OTP à 6 chiffres'),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _loading ? null : _submitStep2,
                        child: Text(_loading ? 'Vérification...' : 'Valider l\'OTP →'),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => setState(() => _otpRequired = false),
                        child: const Text('Retour'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
