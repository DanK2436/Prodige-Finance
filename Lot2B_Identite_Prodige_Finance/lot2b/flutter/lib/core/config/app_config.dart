/// Configuration injectée à la compilation :
/// flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// DEV UNIQUEMENT : autorise une base non chiffrée si SQLCipher est absent (Windows/Linux).
  static const allowUnencryptedDb =
      bool.fromEnvironment('ALLOW_UNENCRYPTED_DB', defaultValue: false);

  static const appName = 'Prodige Finance';
  static const tagline = 'Gérez, Analysez, Développez.';
  static const footerTagline = 'Votre partenaire pour une gestion financière intelligente';
}
