class SupabaseConfig {
  /// The live project is the default. For local testing, build/run with:
  ///   --dart-define=SUPABASE_URL=http://127.0.0.1:54321
  ///   --dart-define=SUPABASE_PUBLISHABLE_KEY=(key from `supabase status`)
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://orqvkzdkjngdinhcuhwc.supabase.co',
  );
  static const String publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_QDvdyDUES32R7B6kYi1F3w_ZWOJUZQa',
  );

  /// true when the app talks to a local Supabase (shown in the app bar).
  static bool get isLocal =>
      url.contains('127.0.0.1') || url.contains('localhost');

  /// Phone login trick: the phone number is turned into a hidden email
  /// like 70123456@app.local. Must match the domain in 01_profiles.sql.
  static const String phoneEmailDomain = 'app.local';
}
