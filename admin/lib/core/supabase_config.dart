class SupabaseConfig {
  static const String url = 'https://orqvkzdkjngdinhcuhwc.supabase.co';
  static const String publishableKey =
      'sb_publishable_QDvdyDUES32R7B6kYi1F3w_ZWOJUZQa';

  /// Phone login trick: the phone number is turned into a hidden email
  /// like 70123456@app.local. Must match the domain in 01_profiles.sql.
  static const String phoneEmailDomain = 'app.local';
}
