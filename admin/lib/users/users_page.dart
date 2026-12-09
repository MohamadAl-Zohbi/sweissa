import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/auth_service.dart';
import 'user_model.dart';
import 'users_service.dart';
import 'widgets/reset_password_dialog.dart';
import 'widgets/user_form_dialog.dart';
import '../core/crud/format.dart';
import '../core/i18n.dart';
import '../core/phone_format.dart';

/// Users list: search, filter, add, edit, reset password, freeze.
class UsersPage extends StatefulWidget {
  const UsersPage({super.key});

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  final _searchController = TextEditingController();
  Timer? _searchDelay; // search while typing, after a short pause
  String? _roleFilter;
  bool _loading = true;
  String? _error;
  List<UserProfile> _users = [];
  Map<String, DeviceMoves> _moves = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchDelay?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  int _loadNo = 0; // only the newest request may update the list

  Future<void> _load() async {
    final no = ++_loadNo;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final users = await UsersService.fetchUsers(
        search: _searchController.text,
        role: _roleFilter,
      );
      // device moves by WhatsApp code; an older database has none
      final moves = await UsersService.recentDeviceMoves().catchError(
        (_) => <String, DeviceMoves>{},
      );
      if (!mounted || no != _loadNo) return;
      setState(() {
        _users = users;
        _moves = moves;
      });
    } catch (e) {
      if (!mounted || no != _loadNo) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted && no == _loadNo) setState(() => _loading = false);
    }
  }

  // ------------------------------------------------------------ actions
  Future<void> _openForm(UserProfile user) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => UserFormDialog(user: user),
    );
    if (saved == true) {
      _toast(tr('User updated'));
      await _load();
    }
  }

  Future<void> _resetPassword(UserProfile u) async {
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ResetPasswordDialog(user: u),
    );
    if (done == true) await _load();
  }

  Future<void> _toggleFreeze(UserProfile u) async {
    final freeze = u.isActive;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(freeze ? 'Freeze account?' : 'Unfreeze account?')),
        content: Text(
          freeze
              ? tr(
                  '{name} will not be able to log in until you unfreeze the account.',
                  {'name': u.displayName},
                )
              : tr('{name} will be able to log in again.', {
                  'name': u.displayName,
                }),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(freeze ? 'Freeze' : 'Unfreeze'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await UsersService.setActive(u.id, !freeze);
      _toast(tr(freeze ? 'Account frozen' : 'Account unfrozen'));
      await _load();
    } catch (e) {
      _toast('Error: $e');
    }
  }

  Future<void> _resetDevice(UserProfile u) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Reset device?')),
        content: Text(
          '${tr('{name} is linked to: {device}.', {'name': u.displayName, 'device': u.deviceName ?? tr('a phone')})}\n\n${tr('After reset, the NEXT phone they log in on becomes the linked one. '
          'The old phone will be logged out.')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Reset device')),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await UsersService.resetDevice(u.id);
      _toast(tr('Device reset'));
      await _load();
    } catch (e) {
      _toast('Error: $e');
    }
  }

  Future<void> _deviceHistory(UserProfile u) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Device history: {name}', {'name': u.displayName})),
        content: SizedBox(
          width: 460,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: UsersService.deviceMoveHistory(u.id),
            builder: (ctx, snap) {
              if (snap.hasError) return Text('${snap.error}');
              if (!snap.hasData) {
                return const SizedBox(
                  height: 80,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final rows = snap.data!;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    tr(
                      'Moves the citizen made with a WhatsApp code. '
                      'At most {n} in 30 days; after that only "Reset device" here.',
                      {'n': '${DeviceMoves.limit}'},
                    ),
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  if (rows.isEmpty)
                    Text(tr('No device moves.'))
                  else
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final r in rows)
                            ListTile(
                              dense: true,
                              leading: const Icon(Icons.swap_horiz),
                              title: Text(
                                '${r['from_device_name'] ?? tr('no device')}  →  '
                                '${r['to_device_name'] ?? tr('unknown device')}',
                              ),
                              subtitle: Text(
                                fmtDateTime(
                                  DateTime.parse(
                                    r['moved_at'] as String,
                                  ).toLocal(),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Close')),
          ),
        ],
      ),
    );
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ---------------------------------------------------------------- UI
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 320,
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: tr('Search name, phone or email'),
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) {
                    _searchDelay?.cancel();
                    _searchDelay = Timer(
                      const Duration(milliseconds: 400),
                      _load,
                    );
                  },
                  onSubmitted: (_) {
                    _searchDelay?.cancel();
                    _load();
                  },
                ),
              ),
              DropdownButton<String?>(
                value: _roleFilter,
                hint: Text(tr('All roles')),
                items: [
                  DropdownMenuItem(value: null, child: Text(tr('All roles'))),
                  for (final r in kUserRoles)
                    DropdownMenuItem(value: r, child: Text(r)),
                ],
                onChanged: (v) {
                  setState(() => _roleFilter = v);
                  _load();
                },
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: tr('Refresh'),
                onPressed: _load,
              ),
              Tooltip(
                message: tr(
                  'Open a citizen and click "Create app account", '
                  'or use "Import citizens" on the Citizens page.',
                ),
                child: Chip(
                  avatar: Icon(Icons.info_outline, size: 18),
                  label: Text(tr('Accounts are created from Citizens')),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(child: _buildList()),
      ],
    );
  }

  Widget _buildList() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(child: Text(_error!, textAlign: TextAlign.center));
    }
    if (_users.isEmpty) return Center(child: Text(tr('No users found.')));

    final me = AuthService.currentUserId;

    return ListView.separated(
      itemCount: _users.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final u = _users[i];
        final isMe = u.id == me;
        final isAdmin = u.role == 'admin';
        final moves = _moves[u.id];
        final subtitle = [
          if (u.phone?.isNotEmpty == true) ltr(formatPhone(u.phone)),
          u.realEmail,
          if (u.hasDevice) '📱 ${u.deviceName ?? tr('linked phone')}',
          if (moves != null)
            tr('moved by WhatsApp code on {date} ({n} of {max} in 30 days)', {
              'date': fmtDate(moves.last),
              'n': '${moves.count}',
              'max': '${DeviceMoves.limit}',
            }),
        ].where((x) => x != null && x.isNotEmpty).join(' • ');

        return ListTile(
          leading: CircleAvatar(
            backgroundColor: u.isActive ? null : Colors.grey.shade300,
            backgroundImage: u.avatarUrl != null
                ? NetworkImage(u.avatarUrl!)
                : null,
            child: u.avatarUrl == null
                ? (u.isActive
                      ? (u.fullName.isNotEmpty
                            ? Text(u.fullName.characters.first.toUpperCase())
                            : const Icon(Icons.person_outline))
                      : const Icon(Icons.ac_unit, color: Colors.blueGrey))
                : null,
          ),
          title: Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                u.displayName,
                style: TextStyle(color: u.isActive ? null : Colors.grey),
              ),
              _Tag(
                pretty(u.role),
                u.role == 'admin' ? Colors.indigo : Colors.teal,
              ),
              if (!u.isActive) _Tag(tr('frozen'), Colors.blueGrey),
              if (u.mustChangePassword)
                _Tag(tr('temp password'), Colors.orange),
              if (u.hasDevice) _Tag(tr('phone linked'), Colors.green),
              if (moves != null && moves.atLimit)
                _Tag(tr('device move limit reached'), Colors.orange),
              if (isMe)
                Text(tr('(you)'), style: const TextStyle(color: Colors.grey)),
            ],
          ),
          subtitle: subtitle.isEmpty ? null : Text(subtitle),
          trailing: PopupMenuButton<String>(
            tooltip: tr('Actions'),
            onSelected: (action) {
              switch (action) {
                case 'edit':
                  _openForm(u);
                case 'reset':
                  _resetPassword(u);
                case 'freeze':
                  _toggleFreeze(u);
                case 'device':
                  _resetDevice(u);
                case 'history':
                  _deviceHistory(u);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'edit',
                child: ListTile(
                  leading: Icon(Icons.edit),
                  title: Text(tr('Edit')),
                ),
              ),
              // the administrator changes their own password from the
              // account menu (top right) and can never be frozen
              if (!isAdmin && !isMe)
                PopupMenuItem(
                  value: 'reset',
                  child: ListTile(
                    leading: Icon(Icons.lock_reset),
                    title: Text(tr('Reset password')),
                  ),
                ),
              if (u.hasDevice)
                PopupMenuItem(
                  value: 'device',
                  child: ListTile(
                    leading: Icon(Icons.phonelink_erase),
                    title: Text(tr('Reset device')),
                  ),
                ),
              if (!isAdmin)
                PopupMenuItem(
                  value: 'history',
                  child: ListTile(
                    leading: Icon(Icons.history),
                    title: Text(tr('Device history')),
                  ),
                ),
              if (!isMe && !isAdmin)
                PopupMenuItem(
                  value: 'freeze',
                  child: ListTile(
                    leading: Icon(u.isActive ? Icons.ac_unit : Icons.lock_open),
                    title: Text(
                      tr(u.isActive ? 'Freeze account' : 'Unfreeze account'),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  const _Tag(this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(text, style: TextStyle(color: color, fontSize: 12)),
  );
}
