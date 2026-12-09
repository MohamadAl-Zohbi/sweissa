import '../core/phone_format.dart';
import '../core/supabase_config.dart';

export '../core/validators.dart' show isValidEmail;

/// Roles used in the app. Only 'admin' can open the admin app.
const List<String> kUserRoles = ['admin', 'user'];

/// Device moves an account made itself (WhatsApp code) in the last 30 days.
class DeviceMoves {
  /// The users app allows this many moves in 30 days (36_device_move.sql).
  static const limit = 3;

  final int count;
  final DateTime last;
  const DeviceMoves({required this.count, required this.last});

  bool get atLimit => count >= limit;
}

/// One row of the "profiles" table.
class UserProfile {
  final String id;
  final String fullName;
  final String? phone;
  final String? email;
  final String role;
  final String? avatarUrl;
  final bool isActive;
  final bool mustChangePassword;
  final DateTime? createdAt;

  /// Phone the account is locked to (users app). null = not linked yet.
  final String? deviceName;
  final bool hasDevice;

  const UserProfile({
    required this.id,
    required this.fullName,
    this.phone,
    this.email,
    required this.role,
    this.avatarUrl,
    required this.isActive,
    this.mustChangePassword = false,
    this.createdAt,
    this.deviceName,
    this.hasDevice = false,
  });

  factory UserProfile.fromMap(Map<String, dynamic> m) => UserProfile(
    id: m['id'] as String,
    fullName: (m['full_name'] as String?) ?? '',
    phone: m['phone'] as String?,
    email: m['email'] as String?,
    role: (m['role'] as String?) ?? 'user',
    avatarUrl: m['avatar_url'] as String?,
    isActive: (m['is_active'] as bool?) ?? true,
    mustChangePassword: (m['must_change_password'] as bool?) ?? false,
    createdAt: m['created_at'] == null
        ? null
        : DateTime.tryParse(m['created_at'] as String),
    deviceName: m['device_name'] as String?,
    hasDevice: m['device_id'] != null,
  );

  /// Name to show; falls back to phone / email when name is empty.
  String get displayName {
    if (fullName.isNotEmpty) return fullName;
    if (phone?.isNotEmpty == true) return formatPhone(phone);
    if (email?.isNotEmpty == true) return email!;
    return 'No name';
  }

  /// Hidden login emails (70123456@app.local) are not real emails.
  String? get realEmail =>
      (email != null &&
          email!.isNotEmpty &&
          !email!.endsWith('@${SupabaseConfig.phoneEmailDomain}'))
      ? email
      : null;
}
