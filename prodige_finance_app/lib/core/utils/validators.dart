class Validators {
  Validators._();

  static String? requiredField(String? value, [String label = 'Ce champ']) {
    if (value == null || value.trim().isEmpty) {
      return '$label est requis';
    }
    return null;
  }

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) return 'Adresse e-mail requise';
    final re = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!re.hasMatch(value.trim())) return 'Adresse e-mail invalide';
    return null;
  }

  static const _commonPasswords = {
    '1234567890',
    'password123',
    'azerty1234',
    'qwerty1234',
    '0000000000',
    'prodigefinance',
  };

  /// Politique mot de passe (06_connexion_authentification.md §3) : >= 10 caractères.
  static String? password(String? value) {
    if (value == null || value.isEmpty) return 'Mot de passe requis';
    if (value.length < 10) return 'Minimum 10 caractères requis';
    if (_commonPasswords.contains(value.toLowerCase())) {
      return 'Ce mot de passe est trop courant';
    }
    return null;
  }

  static double passwordStrength(String value) {
    if (value.isEmpty) return 0;
    var score = 0.0;
    if (value.length >= 10) score += 0.35;
    if (value.length >= 14) score += 0.15;
    if (RegExp(r'[A-Z]').hasMatch(value)) score += 0.15;
    if (RegExp(r'[a-z]').hasMatch(value)) score += 0.1;
    if (RegExp(r'[0-9]').hasMatch(value)) score += 0.15;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(value)) score += 0.1;
    return score.clamp(0.0, 1.0);
  }

  static String? positiveNumber(String? value, [String label = 'Montant']) {
    if (value == null || value.trim().isEmpty) return '$label requis';
    final parsed = num.tryParse(value.trim().replaceAll(',', '.').replaceAll(' ', ''));
    if (parsed == null || parsed < 0) return '$label invalide';
    return null;
  }
}
