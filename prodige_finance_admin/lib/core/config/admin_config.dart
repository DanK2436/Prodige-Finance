class AdminConfig {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://prodigefinance.netlify.app/api',
  );
  static const appName = 'Prodige Finance Admin';
}
