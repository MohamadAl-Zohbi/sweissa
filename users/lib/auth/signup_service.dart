import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/device_identity.dart';
import 'auth_service.dart';

typedef DbRow = Map<String, dynamic>;

/// What can go wrong while signing up (codes of the Edge Function
/// "signup", supabase/functions/signup/index.ts).
enum SignupError {
  badPhone,
  hasAccount,
  noAccount,
  notAllowed,
  samePassword,
  wait,
  tooMany,
  notWhatsapp,
  sendFailed,
  badName,
  badPassword,
  wrongCode,
  expiredCode,
  tooManyTries,
  photo,
  frozen,
  moveLimit,
  other,
}

class SignupFailure implements Exception {
  final SignupError error;
  const SignupFailure(this.error);
}

/// Sign up with a code sent on WhatsApp (35_whatsapp_signup.sql), then the
/// account request the admin reviews (22_account_requests.sql).
class SignupService {
  static SupabaseClient get _c => Supabase.instance.client;

  static const maxPhotoBytes = 5 * 1024 * 1024;

  /// Bumped when a request is sent, so the home card reloads.
  static final changes = ValueNotifier<int>(0);

  /// Sends a 6-digit code to [phone] on WhatsApp.
  static Future<void> sendCode(String phone, {bool reset = false}) => _call({
    'action': 'send_code',
    'phone': phone.trim(),
    'purpose': reset ? 'reset' : 'signup',
  });

  /// Forgot password: checks the code, sets the new password (every phone
  /// logged in with the old one is logged out), then logs in with it.
  static Future<void> resetPassword({
    required String phone,
    required String code,
    required String password,
  }) async {
    await _call({
      'action': 'reset_password',
      'phone': phone.trim(),
      'code': code.trim(),
      'password': password,
    });
    await AuthService.signIn(phone: phone.trim(), password: password);
  }

  /// New device (36_device_move.sql): the account is logged in here with
  /// its password but linked to another device. Sends a code to the
  /// ACCOUNT's own WhatsApp number (the server takes it from the login).
  static Future<void> sendDeviceCode() =>
      _call({'action': 'send_code', 'purpose': 'device'});

  /// Checks the code and links THIS device; the other device is logged out.
  static Future<void> moveDevice(String code) async => _call({
    'action': 'move_device',
    'code': code.trim(),
    'device_id': await DeviceIdentity.id(),
    'device_name': await DeviceIdentity.name(),
  });

  /// Checks the code and creates the account, then logs in with it.
  static Future<void> createAccount({
    required String phone,
    required String code,
    required String fullName,
    required String password,
  }) async {
    await _call({
      'action': 'create_account',
      'phone': phone.trim(),
      'code': code.trim(),
      'full_name': fullName.trim(),
      'password': password,
    });
    await AuthService.signIn(phone: phone.trim(), password: password);
  }

  static Future<void> _call(Map<String, dynamic> body) async {
    try {
      await _c.functions.invoke('signup', body: body);
    } on FunctionException catch (e) {
      final d = e.details;
      final code = d is Map ? '${d['error']}' : '';
      throw SignupFailure(switch (code) {
        'bad_phone' => SignupError.badPhone,
        'has_account' => SignupError.hasAccount,
        'no_account' => SignupError.noAccount,
        'not_allowed' => SignupError.notAllowed,
        'same_password' => SignupError.samePassword,
        'wait' => SignupError.wait,
        'too_many' => SignupError.tooMany,
        'not_whatsapp' => SignupError.notWhatsapp,
        'send_failed' => SignupError.sendFailed,
        'bad_name' => SignupError.badName,
        'bad_password' => SignupError.badPassword,
        'wrong_code' => SignupError.wrongCode,
        'expired_code' => SignupError.expiredCode,
        'too_many_tries' => SignupError.tooManyTries,
        'frozen' => SignupError.frozen,
        'move_limit' => SignupError.moveLimit,
        _ => SignupError.other,
      });
    } catch (_) {
      throw const SignupFailure(SignupError.other);
    }
  }

  /// Is the logged-in account waiting for the admin? With its request
  /// (null = not sent yet). Returns null when nothing is waiting.
  static Future<({DbRow? request})?> waiting() async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return null;
    final p = await _c
        .from('profiles')
        .select('awaiting_approval')
        .eq('id', uid)
        .maybeSingle();
    if (p?['awaiting_approval'] != true) return null;
    final r = await _c
        .from('account_requests')
        .select(
          'id, full_name, father_name, mother_name, national_id, '
          'date_of_birth, gender, address, neighborhood, id_photo, '
          'status, status_note',
        )
        .eq('user_id', uid)
        .maybeSingle();
    return (request: r == null ? null : Map<String, dynamic>.from(r));
  }

  /// Sends the request (or sends it again after the admin asked for more).
  static Future<void> sendRequest(
    DbRow values, {
    String? requestId,
    Uint8List? photo,
    String photoExt = 'jpg',
  }) async {
    final uid = AuthService.currentUser!.id;
    final row = Map<String, dynamic>.from(values);
    if (photo != null) {
      final ext = photoExt == 'jpeg' ? 'jpg' : photoExt;
      final path =
          'account-requests/$uid/${DateTime.now().millisecondsSinceEpoch}-'
          '${Random.secure().nextInt(1 << 30)}.$ext';
      try {
        await _c.storage
            .from('private-files')
            .uploadBinary(
              path,
              photo,
              fileOptions: FileOptions(
                contentType: ext == 'png'
                    ? 'image/png'
                    : ext == 'webp'
                    ? 'image/webp'
                    : 'image/jpeg',
              ),
            );
      } catch (_) {
        throw const SignupFailure(SignupError.photo);
      }
      row['id_photo'] = 'private-files/$path';
    }
    try {
      if (requestId == null) {
        await _c.from('account_requests').insert(row);
      } else {
        await _c.from('account_requests').update(row).eq('id', requestId);
      }
      changes.value++;
    } on PostgrestException catch (e) {
      throw SignupFailure(
        e.message.contains('photo') ? SignupError.photo : SignupError.other,
      );
    }
  }
}
