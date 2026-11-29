import 'package:flutter/material.dart';

import '../auth/auth_service.dart';
import 'user_model.dart';
import 'import/import_users_dialog.dart';
import 'users_service.dart';
import 'widgets/reset_password_dialog.dart';
import 'widgets/user_form_dialog.dart';

/// Users list: search, filter, add, edit, reset password, freeze.
class UsersPage extends StatefulWidget {
  const UsersPage({super.key});

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  final _searchController = TextEditingController();
  String? _roleFilter;
  bool _loading = true;
  String? _error;
  List<UserProfile> _users = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final users = await UsersService.fetchUsers(
        search: _searchController.text,
        role: _roleFilter,
      );
      if (!mounted) return;
      setState(() => _users = users);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ------------------------------------------------------------ actions
  Future<void> _openForm([UserProfile? user]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => UserFormDialog(user: user),
    );
    if (saved == true) {
      _toast(user == null ? 'User created' : 'User updated');
      await _load();
    }
  }

  Future<void> _openImport() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const ImportUsersDialog(),
    );
    if (created == true) await _load();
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
        title: Text(freeze ? 'Freeze account?' : 'Unfreeze account?'),
        content: Text(freeze
            ? '${u.displayName} will not be able to log in until you unfreeze the account.'
            : '${u.displayName} will be able to log in again.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(freeze ? 'Freeze' : 'Unfreeze')),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await UsersService.setActive(u.id, !freeze);
      _toast(freeze ? 'Account frozen' : 'Account unfrozen');
      await _load();
    } catch (e) {
      _toast('Error: $e');
    }
  }

  Future<void> _resetDevice(UserProfile u) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset device?'),
        content: Text(
            '${u.displayName} is linked to: ${u.deviceName ?? 'a phone'}.\n\n'
            'After reset, the NEXT phone they log in on becomes the linked one. '
            'The old phone will be logged out.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Reset device')),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await UsersService.resetDevice(u.id);
      _toast('Device reset');
      await _load();
    } catch (e) {
      _toast('Error: $e');
    }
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
                  decoration: const InputDecoration(
                    hintText: 'Search name, phone or email',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onSubmitted: (_) => _load(),
                ),
              ),
              DropdownButton<String?>(
                value: _roleFilter,
                hint: const Text('All roles'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('All roles')),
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
                tooltip: 'Refresh',
                onPressed: _load,
              ),
              FilledButton.icon(
                icon: const Icon(Icons.person_add),
                label: const Text('Add user'),
                onPressed: () => _openForm(),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.upload_file),
                label: const Text('Import users'),
                onPressed: _openImport,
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
    if (_users.isEmpty) return const Center(child: Text('No users found.'));

    final me = AuthService.currentUserId;

    return ListView.separated(
      itemCount: _users.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final u = _users[i];
        final isMe = u.id == me;
        final subtitle = [
          u.phone,
          u.realEmail,
          if (u.hasDevice) '📱 ${u.deviceName ?? 'linked phone'}',
        ]
            .where((x) => x != null && x.isNotEmpty)
            .join(' • ');

        return ListTile(
          leading: CircleAvatar(
            backgroundColor: u.isActive ? null : Colors.grey.shade300,
            backgroundImage:
                u.avatarUrl != null ? NetworkImage(u.avatarUrl!) : null,
            child: u.avatarUrl == null
                ? (u.isActive
                    ? Text(u.displayName.characters.first.toUpperCase())
                    : const Icon(Icons.ac_unit, color: Colors.blueGrey))
                : null,
          ),
          title: Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(u.displayName,
                  style: TextStyle(
                    color: u.isActive ? null : Colors.grey,
                  )),
              _Tag(u.role, u.role == 'admin' ? Colors.indigo : Colors.teal),
              if (!u.isActive) const _Tag('frozen', Colors.blueGrey),
              if (u.mustChangePassword)
                const _Tag('temp password', Colors.orange),
              if (u.hasDevice) const _Tag('phone linked', Colors.green),
              if (isMe) const Text('(you)', style: TextStyle(color: Colors.grey)),
            ],
          ),
          subtitle: subtitle.isEmpty ? null : Text(subtitle),
          trailing: PopupMenuButton<String>(
            tooltip: 'Actions',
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
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'edit',
                child: ListTile(leading: Icon(Icons.edit), title: Text('Edit')),
              ),
              const PopupMenuItem(
                value: 'reset',
                child: ListTile(
                    leading: Icon(Icons.lock_reset),
                    title: Text('Reset password')),
              ),
              if (u.hasDevice)
                const PopupMenuItem(
                  value: 'device',
                  child: ListTile(
                      leading: Icon(Icons.phonelink_erase),
                      title: Text('Reset device')),
                ),
              if (!isMe)
                PopupMenuItem(
                  value: 'freeze',
                  child: ListTile(
                    leading: Icon(u.isActive ? Icons.ac_unit : Icons.lock_open),
                    title: Text(u.isActive ? 'Freeze account' : 'Unfreeze account'),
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
