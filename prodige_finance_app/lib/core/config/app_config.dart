/// Configuration injectée à la compilation :
/// flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=... --dart-define=API_BASE_URL=...
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:4000/api',
  );

  static bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// DEV UNIQUEMENT : autorise une base non chiffrée si SQLCipher est absent (Windows/Linux).
  static const allowUnencryptedDb =
      bool.fromEnvironment('ALLOW_UNENCRYPTED_DB', defaultValue: true);

  static const appName = 'Prodige Finance';
  static const tagline = 'Gérez, Analysez, Développez.';
  static const footerTagline = 'Votre partenaire pour une gestion financière intelligente';
  static const defaultCurrency = 'CDF';
  static const offlineLicenseGraceDays = 7;
}
