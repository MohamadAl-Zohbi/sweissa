import 'package:flutter/material.dart';

import '../auth/auth_service.dart';
import '../auth/change_password_page.dart';
import '../l10n/app_localizations.dart';
import 'profile_service.dart';
import '../widgets/ui.dart';
import '../core/app_theme.dart';

/// Keeps numbers, dates and codes left-to-right inside Arabic text.
String _ltr(BuildContext c, String s) =>
    Directionality.of(c) == TextDirection.rtl ? '\u2066$s\u2069' : s;

/// "My profile": the verified citizen's record, household and account.
/// Read-only (the record is the municipality's official record).
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late Future<MyProfile> _future = MyProfile.load();

  Future<void> _reload() async {
    final f = MyProfile.load();
    setState(() => _future = f);
    try {
      await f;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const AppBarGradient(),
        title: Text(t.myProfile),
      ),
      body: PageBody(
        child: FutureBuilder<MyProfile>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return Center(
                child: ErrorState(
                  message: t.profileLoadError,
                  onRetry: _reload,
                ),
              );
            }
            final p = snap.data!;
            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  _header(context, p),
                  const SizedBox(height: 8),
                  if (!p.verified)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.info_outline),
                        title: Text(
                          p.blockedByPassword
                              ? t.moneyNeedsPasswordChange
                              : t.profileNotVerified,
                        ),
                      ),
                    )
                  else ...[
                    _section(
                      context,
                      t.myRecord,
                      Icons.badge_outlined,
                      [
                        _field(t.fullName, p.citizen!['full_name']),
                        _field(t.fatherName, p.citizen!['father_name']),
                        _field(t.motherName, p.citizen!['mother_name']),
                        _field(
                          t.nationalId,
                          p.citizen!['national_id'],
                          ltr: true,
                        ),
                        _field(
                          t.dateOfBirth,
                          p.citizen!['date_of_birth'],
                          ltr: true,
                        ),
                        _field(t.gender, _gender(t, p.citizen!['gender'])),
                        _field(t.phoneLabel, p.citizen!['phone'], ltr: true),
                        _field(t.email, p.citizen!['email'], ltr: true),
                        _field(t.address, p.citizen!['address']),
                        _field(t.neighborhood, p.citizen!['neighborhood']),
                        _field(t.familyMembers, p.citizen!['family_members']),
                      ],
                      note: t.recordCorrectionNote,
                    ),
                    if (p.households.isEmpty)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.home_work_outlined),
                          title: Text(t.noHousehold),
                        ),
                      ),
                    for (final h in p.households)
                      _section(
                        context,
                        t.myHousehold,
                        Icons.home_work_outlined,
                        [
                          _field(
                            t.householdNumber,
                            h['household_number'],
                            ltr: true,
                          ),
                          _field(t.address, h['address']),
                          _field(t.neighborhood, h['neighborhood']),
                          _field(t.headOfHousehold, h['head_name']),
                          _field(t.myRelation, _role(t, h['my_role'])),
                          if (p.members.isNotEmpty) ...[
                            const Divider(height: 20),
                            Text(
                              t.householdMembersList,
                              style: const TextStyle(
                                color: AppColors.textMuted,
                              ),
                            ),
                            for (final m in p.members)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  m['is_head'] == true
                                      ? Icons.person
                                      : Icons.person_outline,
                                ),
                                title: Text(
                                  '${m['full_name'] ?? ''}'
                                  '${m['is_me'] == true ? ' (${t.you})' : ''}',
                                  style: TextStyle(
                                    fontWeight: m['is_me'] == true
                                        ? FontWeight.bold
                                        : null,
                                  ),
                                ),
                                subtitle: _role(t, m['household_role']) == null
                                    ? null
                                    : Text(_role(t, m['household_role'])!),
                              ),
                          ],
                        ],
                        note: t.householdCorrectionNote,
                      ),
                  ],
                  _section(
                    context,
                    t.myAccount,
                    Icons.phone_android,
                    [
                      _field(t.loginPhone, p.account['phone'], ltr: true),
                      _field(t.linkedDevice, p.account['device_name']),
                    ],
                    note: t.linkedDeviceNote,
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.lock_reset),
                    label: Text(t.changePassword),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const ChangePasswordPage(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    icon: const Icon(Icons.logout),
                    label: Text(t.logout),
                    onPressed: () async {
                      await AuthService.signOut();
                      if (context.mounted) Navigator.of(context).pop();
                    },
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  String? _role(AppLocalizations t, Object? r) => switch ('$r') {
    'head' => t.roleHead,
    'spouse' => t.roleSpouse,
    'child' => t.roleChild,
    'parent' => t.roleParent,
    'sibling' => t.roleSibling,
    'other' => t.roleOther,
    _ => null,
  };

  String? _gender(AppLocalizations t, Object? g) => switch ('$g') {
    'male' => t.genderMale,
    'female' => t.genderFemale,
    'other' => t.genderOther,
    _ => null,
  };

  Widget _header(BuildContext context, MyProfile p) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final name = '${p.citizen?['full_name'] ?? p.account['full_name'] ?? ''}'
        .trim();
    // Teal card with the initial, the name and the verified badge.
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.accent, width: 3),
            ),
            child: Text(
              name.isEmpty ? '?' : name.characters.first.toUpperCase(),
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        p.verified
                            ? Icons.verified
                            : Icons.hourglass_empty_rounded,
                        size: 16,
                        color: p.verified
                            ? const Color(0xFF9BE8C4)
                            : AppColors.accent,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          p.verified ? t.verifiedCitizen : t.notVerified,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(
    BuildContext context,
    String title,
    IconData icon,
    List<Widget?> fields, {
    String? note,
  }) {
    final rows = fields.whereType<Widget>().toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, size: 20, color: AppColors.primary),
                ),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...rows,
            if (note != null) ...[
              const SizedBox(height: 8),
              Text(
                note,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// One "label: value" line; empty values are left out.
  Widget? _field(String label, Object? value, {bool ltr = false}) {
    final v = '${value ?? ''}'.trim();
    if (v.isEmpty) return null;
    return Builder(
      builder: (context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 130,
              child: Text(
                label,
                style: const TextStyle(color: AppColors.textMuted),
              ),
            ),
            Expanded(child: Text(ltr ? _ltr(context, v) : v)),
          ],
        ),
      ),
    );
  }
}
