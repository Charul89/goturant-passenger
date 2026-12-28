/// Configuration for GoTurant Passenger App.
/// Injected securely at build time via `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`.
class AppConfig {
  AppConfig._();

  static const String appName = 'GoTurant';
  static const int appVersionCode = 20;
  static const String appVersionName = '2.0.18';
  static const String websiteUrl = 'https://goturant.dpdns.org';

  static const String supabaseUrl =
      String.fromEnvironment('SUPABASE_URL', defaultValue: '');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');

  static bool get hasBuiltInBackend =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
