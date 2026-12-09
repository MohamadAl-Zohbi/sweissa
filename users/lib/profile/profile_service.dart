import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_service.dart';

typedef DbRow = Map<String, dynamic>;

/// The verified citizen's own data, read-only:
///   * his citizen record      (my_citizen_record, 09/10 - no internal notes)
///   * his household           (my_household, 25 - as member or head, no notes)
///   * its members             (my_household_members, 25 - names + relation)
///   * his login account       (his own profile row: phone, linked device)
/// The citizen record is the municipality's official record: it is shown,
/// never edited here. Corrections are made by the municipality.
class MyProfile {
  final DbRow? citizen; // null = not verified yet (see [blockedByPassword])
  final List<DbRow> households;
  final List<DbRow> members;
  final DbRow account;
  final bool blockedByPassword;

  MyProfile(
    this.citizen,
    this.households,
    this.members,
    this.account, {
    this.blockedByPassword = false,
  });

  bool get verified => citizen != null;

  static SupabaseClient get _c => Supabase.instance.client;

  static Future<MyProfile> load() async {
    final uid = AuthService.currentUser?.id;
    final r = await Future.wait<dynamic>([
      _c.rpc('my_citizen_record'),
      _c.rpc('my_household'),
      _c.rpc('my_household_members'),
      _c
          .from('profiles')
          .select('full_name, phone, device_name, device_bound_at')
          .eq('id', uid ?? '')
          .maybeSingle(),
    ]);
    final records = (r[0] as List).cast<DbRow>();
    final account = (r[3] as DbRow?) ?? <String, dynamic>{};
    if (records.isEmpty) {
      return MyProfile(
        null,
        const [],
        const [],
        account,
        blockedByPassword: await AuthService.mustChangePassword(),
      );
    }
    return MyProfile(
      records.first,
      (r[1] as List).cast<DbRow>(),
      (r[2] as List).cast<DbRow>(),
      account,
    );
  }
}
