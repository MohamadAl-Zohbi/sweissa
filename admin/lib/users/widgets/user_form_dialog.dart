import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../auth/auth_service.dart';
import '../user_model.dart';
import '../users_service.dart';

/// Add a new user (user == null) or edit an existing one.
/// Returns true when saved.
class UserFormDialog extends StatefulWidget {
  final UserProfile? user;
  const UserFormDialog({super.key, this.user});

  @override
  State<UserFormDialog> createState() => _UserFormDialogState();
}

class _UserFormDialogState extends State<UserFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user?.fullName ?? '');
  late final _phone = TextEditingController(text: widget.user?.phone ?? '');
  late final _email = TextEditingController(text: widget.user?.realEmail ?? '');
  final _password = TextEditingController(text: UsersService.generatePassword());
  late String _role = widget.user?.role ?? 'user';
  bool _saving = false;
  String? _error;

  bool get _isNew => widget.user == null;
  bool get _isMe => widget.user?.id == AuthService.currentUserId;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    final email = _email.text.trim().isEmpty ? null : _email.text.trim();
    try {
      if (_isNew) {
        await UsersService.createUser(
          fullName: _name.text.trim(),
          phone: _phone.text.trim(),
          password: _password.text,
          role: _role,
          email: email,
        );
      } else {
        await UsersService.updateUser(
          userId: widget.user!.id,
          fullName: _name.text.trim(),
          phone: _phone.text.trim(),
          role: _role,
          email: email,
        );
      }
      if (!mounted) return;

      if (_isNew) {
        // show the login details once so the admin can give them to the person
        await showDialog<void>(
          context: context,
          builder: (_) => _CredentialsDialog(
            phone: _phone.text.trim(),
            password: _password.text,
          ),
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() {
        _error = e.toString();
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final roles = {...kUserRoles, _role}.toList();

    return AlertDialog(
      title: Text(_isNew ? 'Add user' : 'Edit user'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Full name *'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Phone (username) *',
                  ),
                  validator: (v) => (v == null || v.trim().length < 6)
                      ? 'Enter a valid phone number'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration:
                      const InputDecoration(labelText: 'Email (optional)'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: [
                    for (final r in roles)
                      DropdownMenuItem(value: r, child: Text(r)),
                  ],
                  onChanged: _isMe ? null : (v) => setState(() => _role = v!),
                ),
                if (_isNew) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    decoration: InputDecoration(
                      labelText: 'First password *',
                      helperText: 'The user must change it on first login',
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.refresh),
                        tooltip: 'Generate',
                        onPressed: () => setState(() =>
                            _password.text = UsersService.generatePassword()),
                      ),
                    ),
                    validator: (v) => (v == null || v.length < 6)
                        ? 'At least 6 characters'
                        : null,
                  ),
                ],
                if (_isMe)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('You cannot change your own role.',
                        style: TextStyle(color: Colors.grey, fontSize: 12)),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : Text(_isNew ? 'Create' : 'Save'),
        ),
      ],
    );
  }
}

/// Shown once after creating a user / resetting a password.
class _CredentialsDialog extends StatelessWidget {
  final String phone;
  final String password;
  const _CredentialsDialog({required this.phone, required this.password});

  @override
  Widget build(BuildContext context) => CredentialsDialog(
        title: 'User created ✅',
        phone: phone,
        password: password,
      );
}

/// Shows username + password with a copy button.
class CredentialsDialog extends StatelessWidget {
  final String title;
  final String phone;
  final String password;
  const CredentialsDialog({
    super.key,
    required this.title,
    required this.phone,
    required this.password,
  });

  @override
  Widget build(BuildContext context) {
    final text = 'Username: $phone\nPassword: $password';
    return AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(text, style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 12),
          const Text(
            'Give these to the user now. You will not be able to see '
            'the password again. They must change it on first login.',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.copy),
          label: const Text('Copy'),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: text));
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('Copied')));
          },
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
