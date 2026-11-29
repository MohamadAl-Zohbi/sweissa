import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/supabase_config.dart';

class AuthService {
  static SupabaseClient get _client => Supabase.instance.client;

  /// "70 123 456" -> "70123456@app.local"
  static String phoneToEmail(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    return '$digits@${SupabaseConfig.phoneEmailDomain}';
  }

  /// Logs in with phone + password and makes sure the user is an admin.
  /// Throws a readable message (String) if something is wrong.
  static Future<void> signInAdmin({
    required String phone,
    required String password,
  }) async {
    try {
      final res = await _client.auth.signInWithPassword(
        email: phoneToEmail(phone),
        password: password,
      );

      final profile = await _client
          .from('profiles')
          .select('role')
          .eq('id', res.user!.id)
          .maybeSingle();

      if (profile == null || profile['role'] != 'admin') {
        await _client.auth.signOut();
        throw 'This account is not an admin.';
      }
    } on AuthException catch (e) {
      if (e.message.toLowerCase().contains('invalid login credentials')) {
        throw 'Wrong phone number or password.';
      }
      throw e.message;
    }
  }

  static Future<void> signOut() => _client.auth.signOut();

  static bool get isLoggedIn => _client.auth.currentSession != null;
}
