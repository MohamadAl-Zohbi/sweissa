import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/i18n.dart';

import 'user_model.dart';

/// All Supabase calls for the Users feature.
///
/// Reading the list uses the table directly (allowed for admins by RLS).
/// Create (always for a citizen) / edit / reset password / freeze go
/// through the "admin-users" Edge Function (needs the secret key).
class UsersService {
  static SupabaseClient get _client => Supabase.instance.client;

  // ---------------------------------------------------------------- read
  static Future<List<UserProfile>> fetchUsers({
    String search = '',
    String? role,
  }) async {
    var query = _client.from('profiles').select();

    if (role != null) query = query.eq('role', role);

    final s = search.trim().replaceAll(RegExp(r'[,()%]'), '');
    if (s.isNotEmpty) {
      query = query.or(
        'full_name.ilike.%$s%,phone.ilike.%$s%,email.ilike.%$s%',
      );
    }

    final rows = await query.order('created_at', ascending: false);
    return rows.map(UserProfile.fromMap).toList();
  }

  // ------------------------------------------------------------- actions
  static Future<void> updateUser({
    required String userId,
    required String fullName,
    required String phone,
    String? email,
  }) => _call({
    'action': 'update',
    'user_id': userId,
    'full_name': fullName,
    'phone': phone,
    'email': email,
  });

  static Future<void> resetPassword(String userId, String password) => _call({
    'action': 'reset_password',
    'user_id': userId,
    'password': password,
  });

  /// isActive = false -> account is frozen (cannot log in).
  static Future<void> setActive(String userId, bool isActive) =>
      _call({'action': 'set_active', 'user_id': userId, 'is_active': isActive});

  /// Unlinks the user's phone so they can log in on a new one
  /// (SQL function public.admin_reset_device, 07_device_lock.sql).
  static Future<void> resetDevice(String userId) =>
      _client.rpc('admin_reset_device', params: {'p_user_id': userId});

  /// Moves the citizens made THEMSELVES with a WhatsApp code in the last
  /// 30 days (36_device_move.sql), per account. 3 in 30 days is the limit.
  static Future<Map<String, DeviceMoves>> recentDeviceMoves() async {
    final since = DateTime.now()
        .toUtc()
        .subtract(const Duration(days: 30))
        .toIso8601String();
    final rows = await _client
        .from('device_moves')
        .select('user_id, moved_at')
        .gt('moved_at', since)
        .order('moved_at', ascending: false);
    final out = <String, DeviceMoves>{};
    for (final r in rows) {
      final id = r['user_id'] as String;
      final at = DateTime.parse(r['moved_at'] as String).toLocal();
      final m = out[id];
      out[id] = DeviceMoves(
        count: (m?.count ?? 0) + 1,
        last: m == null || at.isAfter(m.last) ? at : m.last,
      );
    }
    return out;
  }

  /// Every device move of one account, newest first.
  static Future<List<Map<String, dynamic>>> deviceMoveHistory(
    String userId,
  ) async {
    final rows = await _client
        .from('device_moves')
        .select('from_device_name, to_device_name, moved_at')
        .eq('user_id', userId)
        .order('moved_at', ascending: false)
        .limit(50);
    return List<Map<String, dynamic>>.from(rows);
  }

  /// Creates an app account for a citizen record and links them.
  /// [phone] defaults to the citizen's phone. Returns the username (phone).
  static Future<String> createAccountForCitizen({
    required String citizenId,
    required String password,
    String? phone,
  }) async {
    final data = await _call({
      'action': 'create_for_citizen',
      'citizen_id': citizenId,
      'password': password,
      if (phone != null && phone.trim().isNotEmpty) 'phone': phone,
    });
    return (data is Map ? data['phone'] : null)?.toString() ?? phone ?? '';
  }

  /// Creates app accounts for many citizen records (Import citizens).
  /// items: [{citizen_id, phone, password}]. One result per item:
  /// { citizen_id, ok, error, user_id, phone }
  static Future<List<Map<String, dynamic>>> bulkCreateAccountsForCitizens(
    List<Map<String, dynamic>> items,
  ) async {
    final data = await _call({
      'action': 'bulk_create_for_citizens',
      'items': items,
    });
    final results = (data is Map ? data['results'] : null) as List? ?? [];
    return results.cast<Map<String, dynamic>>();
  }

  /// Which of these phones are already used in profiles.
  static Future<Set<String>> existingPhones(List<String> phones) async {
    final found = <String>{};
    const chunk = 200;
    for (var i = 0; i < phones.length; i += chunk) {
      final part = phones.sublist(
        i,
        i + chunk > phones.length ? phones.length : i + chunk,
      );
      final rows = await _client
          .from('profiles')
          .select('phone')
          .inFilter('phone', part);
      for (final r in rows) {
        final p = r['phone'];
        if (p is String) found.add(p);
      }
    }
    return found;
  }

  // ------------------------------------------------------------- helpers
  static Future<dynamic> _call(Map<String, dynamic> body) async {
    try {
      final res = await _client.functions.invoke('admin-users', body: body);
      return res.data;
    } on FunctionException catch (e) {
      final d = e.details;
      // the function's messages are English; shown in the app's language
      if (d is Map && d['error'] != null) throw tr(d['error'].toString());
      throw tr(
        'Server error ({status}). Is the "admin-users" function deployed?',
        {'status': e.status},
      );
    }
  }

  /// Random 8-character password without confusing letters (0/O, 1/l).
  static String generatePassword([int length = 8]) {
    const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(length, (_) => chars[r.nextInt(chars.length)]).join();
  }
}
