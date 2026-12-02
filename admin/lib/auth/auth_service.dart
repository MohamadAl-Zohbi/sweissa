import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/supabase_config.dart';
import '../core/i18n.dart';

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

  /// The login of the account with this number, typed in any form
  /// ("03 222 222", "3222222", "+961 3 222 222" -> the same account),
  /// see login_email in 23_account_phones.sql. Falls back to the number
  /// as typed when the database does not have that function (yet).
  static Future<String> loginEmail(String phone) async {
    try {
      final e = await _client.rpc('login_email', params: {'p_phone': phone});
      if (e is String && e.contains('@')) return e;
    } catch (_) {
      // older database: log in with the number exactly as typed
    }
    return phoneToEmail(phone);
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
        email: await loginEmail(phone),
        password: password,
      );
    } on AuthException catch (e) {
      final m = e.message.toLowerCase();
      if (m.contains('invalid login credentials')) {
        throw tr('Wrong phone number or password.');
      }
      if (m.contains('banned')) throw tr('This account is disabled.');
      // Supabase limits login attempts (protection against guessing)
      if (e.statusCode == '429' || m.contains('rate limit')) {
        throw tr('Too many attempts. Wait a few minutes and try again.');
      }
      throw e.message;
    }

    final problem = await _adminProblem(res.user!.id);
    if (problem != null) {
      await _client.auth.signOut();
      throw problem;
    }
  }

  /// null = this user is an active admin, otherwise the reason they are not.
  static Future<String?> _adminProblem(String userId) async {
    final profile = await _client
        .from('profiles')
        .select('role, is_active')
        .eq('id', userId)
        .maybeSingle();

    if (profile == null) return tr('No profile found for this account.');
    if (profile['is_active'] != true) return tr('This account is disabled.');
    if (!adminRoles.contains(profile['role'])) {
      return tr('This account is not an admin.');
    }
    return null;
  }

  /// Called on app start: a saved session is only kept if the account is
  /// still an active admin (it may have been frozen or demoted meanwhile).
  /// If the check cannot run (e.g. offline) the session is kept; the
  /// database rules (RLS) still protect the data.
  static Future<void> verifySavedSession() async {
    final userId = currentUserId;
    if (userId == null) return;
    try {
      if (await _adminProblem(userId) != null) await _client.auth.signOut();
    } on AuthException {
      await _client.auth.signOut(); // session no longer valid
    } catch (_) {
      // network problem: keep the session
    }
  }

  /// Fires when the user is logged out (by us, by another tab, or because
  /// the session could not be refreshed).
  static Stream<void> get onSignedOut => _client.auth.onAuthStateChange
      .where((s) => s.event == AuthChangeEvent.signedOut)
      .map((_) {});

  /// true when the administrator must choose a new password (after an
  /// SQL-Editor password recovery, see 11_single_admin.sql).
  static Future<bool> mustChangePassword() async {
    final userId = currentUserId;
    if (userId == null) return false;
    try {
      final row = await _client
          .from('profiles')
          .select('must_change_password')
          .eq('id', userId)
          .maybeSingle();
      return row?['must_change_password'] == true;
    } catch (_) {
      return false; // offline: asked again next time
    }
  }

  /// Changes the administrator's own password.
  /// The current password is checked first (by logging in with it), so an
  /// unattended open session cannot be used to take over the account.
  /// Afterwards the "must change password" flag is cleared on the server,
  /// which only works if the password really changed.
  static Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final email = _client.auth.currentUser?.email;
    if (email == null) throw tr('You are not logged in.');

    try {
      await _client.auth.signInWithPassword(
        email: email,
        password: currentPassword,
      );
    } on AuthException {
      throw tr('The current password is wrong.');
    }

    try {
      await _client.auth.updateUser(UserAttributes(password: newPassword));
    } on AuthException catch (e) {
      if (e.message.toLowerCase().contains('different')) {
        throw tr('The new password must be different from the current one.');
      }
      throw e.message;
    }
    await _client.rpc('mark_password_changed');
  }

  static Future<void> signOut() => _client.auth.signOut();

  static bool get isLoggedIn => _client.auth.currentSession != null;
}
