/// Supabase project connection configuration.
///
/// Paste your Supabase Project URL and `anon` public key below (from
/// Supabase Dashboard -> Project Settings -> API), or pass them at build time
/// via `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`.
class SupabaseOptions {
  SupabaseOptions._();

  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'YOUR_SUPABASE_URL',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'YOUR_SUPABASE_ANON_KEY',
  );

  /// Deep-link URI registered in `AndroidManifest.xml` and Supabase Auth -> URL Configuration.
  static const String oauthRedirectUrl = 'io.supabase.focusmeme://login-callback';

  /// Name of the Supabase Storage bucket storing sectioned meme files (`<section>/<file>`).
  static const String memesBucket = 'memes';

  /// Whether valid project credentials have been configured.
  static bool get isConfigured =>
      url.isNotEmpty &&
      anonKey.isNotEmpty &&
      !url.startsWith('YOUR_') &&
      !anonKey.startsWith('YOUR_');
}
