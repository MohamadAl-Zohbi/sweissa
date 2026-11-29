import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/supabase_config.dart';

class AuthService {
  static SupabaseClient get _client => Supabase.instance.client;

  /// Roles allowed into the admin app.
  static const adminRoles = ['admin'];

  static String? get currentUserId => _client.auth.currentUser?.id;

  /// "70 123 456" -> "70123456@app.local"
  static String phoneToEmail(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    return '$digits@${SupabaseConfig.phoneEmailDomain}';
  }

  /// Logs in with phone + password, then checks the "profiles" table:
  ///   - a profile row must exist (profiles.id = auth user id)
  ///   - is_active must be true
  ///   - role must be 'admin'
  /// Throws a readable message (String) if something is wrong.
  static Future<void> signInAdmin({
    required String phone,
    required String password,
  }) async {
    final AuthResponse res;
    try {
      res = await _client.auth.signInWithPassword(
        email: phoneToEmail(phone),
        password: password,
      );
    } on AuthException catch (e) {
      if (e.message.toLowerCase().contains('invalid login credentials')) {
        throw 'Wrong phone number or password.';
      }
      throw e.message;
    }

    final profile = await _client
        .from('profiles')
        .select('role, is_active')
        .eq('id', res.user!.id)
        .maybeSingle();

    String? problem;
    if (profile == null) {
      problem = 'No profile found for this account.';
    } else if (profile['is_active'] != true) {
      problem = 'This account is disabled.';
    } else if (!adminRoles.contains(profile['role'])) {
      problem = 'This account is not an admin.';
    }

    if (problem != null) {
      await _client.auth.signOut();
      throw problem;
    }
  }

  static Future<void> signOut() => _client.auth.signOut();

  static bool get isLoggedIn => _client.auth.currentSession != null;
}
