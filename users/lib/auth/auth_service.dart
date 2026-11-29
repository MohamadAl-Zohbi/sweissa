import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/supabase_config.dart';
import 'auth_failure.dart';

/// Login helpers for the users app.
/// The app works without login (guest mode); login is only asked for
/// when a feature needs it (see auth_guard.dart).
class AuthService {
  static SupabaseClient get _client => Supabase.instance.client;

  static bool get isLoggedIn => _client.auth.currentSession != null;

  static User? get currentUser => _client.auth.currentUser;

  /// Fires whenever the user logs in or out (use it to refresh the UI).
  static Stream<AuthState> get onAuthStateChange =>
      _client.auth.onAuthStateChange;

  /// "70 123 456" -> "70123456@app.local"
  static String phoneToEmail(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    return '$digits@${SupabaseConfig.phoneEmailDomain}';
  }

  /// Logs in with phone + password and checks the profile is active.
  /// Returns true if the user must change the password set by the admin.
  /// Throws [AuthFailure] if something is wrong.
  static Future<bool> signIn({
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
        throw const AuthFailure(AuthFailureCode.wrongCredentials);
      }
      throw AuthFailure(AuthFailureCode.other, e.message);
    }

    final profile = await _client
        .from('profiles')
        .select('is_active, must_change_password')
        .eq('id', res.user!.id)
        .maybeSingle();

    AuthFailureCode? problem;
    if (profile == null) {
      problem = AuthFailureCode.noProfile;
    } else if (profile['is_active'] != true) {
      problem = AuthFailureCode.accountDisabled;
    }

    if (problem != null) {
      await _client.auth.signOut();
      throw AuthFailure(problem);
    }

    return profile!['must_change_password'] == true;
  }

  /// For users who were already logged in when the app opened.
  static Future<bool> mustChangePassword() async {
    final user = currentUser;
    if (user == null) return false;
    try {
      final row = await _client
          .from('profiles')
          .select('must_change_password')
          .eq('id', user.id)
          .maybeSingle();
      return row?['must_change_password'] == true;
    } catch (_) {
      return false; // offline etc. — just skip the reminder
    }
  }

  /// Saves the new password, then clears the "must change" flag
  /// (SQL function public.mark_password_changed).
  /// Throws [AuthFailure] if something is wrong.
  static Future<void> changePassword(String newPassword) async {
    try {
      await _client.auth.updateUser(UserAttributes(password: newPassword));
    } on AuthException catch (e) {
      if (e.message.toLowerCase().contains('different from the old')) {
        throw const AuthFailure(AuthFailureCode.samePassword);
      }
      throw AuthFailure(AuthFailureCode.other, e.message);
    }
    await _client.rpc('mark_password_changed');
  }

  static Future<void> signOut() => _client.auth.signOut();
}
