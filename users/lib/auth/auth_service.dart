import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/supabase_config.dart';
import '../core/device_identity.dart';
import '../push/push_service.dart';
import 'auth_failure.dart';

/// active      -> OK
/// frozen      -> frozen or deleted by the admin
/// otherDevice -> account is linked to another phone
/// unknown     -> could not check (offline) — do nothing
enum AccountStatus { active, frozen, otherDevice, unknown }

/// Login helpers for the users app.
/// The app works without login (guest mode); login is only asked for
/// when a feature needs it (see auth_guard.dart).
class AuthService {
  static SupabaseClient get _client => Supabase.instance.client;

  static bool get isLoggedIn => _client.auth.currentSession != null;

  /// True while a login on a NEW device waits for its WhatsApp code
  /// (the account is linked to another device). The account checks leave
  /// it alone meanwhile; it is cleared when the device is confirmed or
  /// the person logs out.
  static bool deviceMovePending = false;

  static User? get currentUser => _client.auth.currentUser;

  /// Fires whenever the user logs in or out (use it to refresh the UI).
  static Stream<AuthState> get onAuthStateChange =>
      _client.auth.onAuthStateChange;

  /// "70 123 456" -> "70123456@app.local"
  static String phoneToEmail(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    return '$digits@${SupabaseConfig.phoneEmailDomain}';
  }

  /// The login of the account with this number, typed in any form
  /// ("03 222 222", "3222222", "+961 3 222 222" -> the same account),
  /// see login_email in supabase/23_account_phones.sql. Falls back to the
  /// number as typed when the database cannot answer.
  static Future<String> loginEmail(String phone) async {
    try {
      final e = await _client.rpc('login_email', params: {'p_phone': phone});
      if (e is String && e.contains('@')) return e;
    } catch (_) {
      // older database / offline: log in with the number exactly as typed
    }
    return phoneToEmail(phone);
  }

  /// Supabase limits login attempts (protection against guessing).
  static bool _isRateLimited(AuthException e) =>
      e.statusCode == '429' || e.message.toLowerCase().contains('rate limit');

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
        email: await loginEmail(phone),
        password: password,
      );
    } on AuthException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('invalid login credentials')) {
        throw const AuthFailure(AuthFailureCode.wrongCredentials);
      }
      if (msg.contains('banned')) {
        // Frozen from the admin app.
        throw const AuthFailure(AuthFailureCode.accountDisabled);
      }
      if (_isRateLimited(e)) {
        throw const AuthFailure(AuthFailureCode.tooManyAttempts);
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

    // One account = one phone (07_device_lock.sql).
    if (problem == null) {
      try {
        final result = await _checkDevice(claim: true);
        if (result == 'other_device') problem = AuthFailureCode.otherDevice;
        if (result == 'frozen') problem = AuthFailureCode.accountDisabled;
        if (result == 'no_profile') problem = AuthFailureCode.noProfile;
      } catch (e) {
        await _client.auth.signOut();
        throw AuthFailure(AuthFailureCode.other, '$e');
      }
    }

    // Linked to another device: the login is KEPT for a moment, so the
    // person can confirm this device with a WhatsApp code (NewDevicePage,
    // 36_device_move.sql). The page logs out again if he does not.
    if (problem == AuthFailureCode.otherDevice) {
      deviceMovePending = true;
      throw const AuthFailure(AuthFailureCode.otherDevice);
    }

    if (problem != null) {
      await _client.auth.signOut();
      throw AuthFailure(problem);
    }

    return profile!['must_change_password'] == true;
  }

  /// Calls SQL check_device(): links this phone if none is linked yet.
  /// Returns 'ok' | 'other_device' | 'frozen' | 'no_profile'.
  /// [claim] = true only at login (links the phone if none is linked).
  static Future<String> _checkDevice({bool claim = false}) async {
    final result = await _client.rpc(
      'check_device',
      params: {
        'p_device_id': await DeviceIdentity.id(),
        'p_device_name': await DeviceIdentity.name(),
        'p_claim': claim,
      },
    );
    return result as String;
  }

  /// Is the logged-in user still allowed in on THIS phone?
  static Future<AccountStatus> accountStatus() async {
    if (currentUser == null) return AccountStatus.unknown;
    try {
      return switch (await _checkDevice()) {
        'ok' => AccountStatus.active,
        'other_device' => AccountStatus.otherDevice,
        _ => AccountStatus.frozen, // frozen / no_profile
      };
    } on AuthException {
      // Session was revoked / user banned -> cannot be used any more.
      return AccountStatus.frozen;
    } catch (_) {
      return AccountStatus.unknown; // offline etc. — do not log out
    }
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

  /// Checks the current password first (by logging in with it), so a
  /// phone left open cannot be used to take over the account. Then saves
  /// the new password and clears the "must change" flag
  /// (SQL function public.mark_password_changed).
  /// Throws [AuthFailure] if something is wrong.
  static Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final email = currentUser?.email;
    if (email == null) throw const AuthFailure(AuthFailureCode.noProfile);
    try {
      await _client.auth.signInWithPassword(
        email: email,
        password: currentPassword,
      );
    } on AuthException catch (e) {
      if (_isRateLimited(e)) {
        throw const AuthFailure(AuthFailureCode.tooManyAttempts);
      }
      throw const AuthFailure(AuthFailureCode.wrongCurrentPassword);
    }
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

  static Future<void> signOut() async {
    // this device stops getting the account's push notifications
    await PushService.disable();
    deviceMovePending = false;
    await _client.auth.signOut();
  }

  /// Clears the session on this device only (no server call), so it
  /// works even when the server already revoked the session.
  static Future<void> signOutLocal() {
    deviceMovePending = false;
    return _client.auth.signOut(scope: SignOutScope.local);
  }
}
