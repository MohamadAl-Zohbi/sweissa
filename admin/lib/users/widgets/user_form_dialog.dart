import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../user_model.dart';
import '../users_service.dart';
import '../../core/i18n.dart';
import '../../core/error_text.dart';

/// Edit an app account (name, phone = username, email). Accounts are
/// created from a citizen's page. Returns true when saved.
class UserFormDialog extends StatefulWidget {
  final UserProfile user;
  const UserFormDialog({super.key, required this.user});

  @override
  State<UserFormDialog> createState() => _UserFormDialogState();
}

class _UserFormDialogState extends State<UserFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user.fullName);
  late final _phone = TextEditingController(text: widget.user.phone ?? '');
  late final _email = TextEditingController(text: widget.user.realEmail ?? '');
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return; // double click
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    final email = _email.text.trim().isEmpty ? null : _email.text.trim();
    try {
      await UsersService.updateUser(
        userId: widget.user.id,
        fullName: _name.text.trim(),
        phone: _phone.text.trim(),
        email: email,
      );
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
    return AlertDialog(
      title: Text(tr('Edit account')),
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
                  decoration: InputDecoration(labelText: tr('Full name *')),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? tr('Required') : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: tr('Phone (username) *'),
                  ),
                  validator: (v) => (v == null || v.trim().length < 6)
                      ? tr('Enter a valid phone number')
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: tr('Email (optional)'),
                  ),
                  validator: (v) =>
                      (v != null && v.trim().isNotEmpty && !isValidEmail(v))
                      ? tr('Enter a valid email or leave it empty')
                      : null,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  ErrorText(_error!),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: Text(tr('Cancel')),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(tr('Save')),
        ),
      ],
    );
  }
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
          Text(
            tr(
              'Give these to the user now. You will not be able to see '
              'the password again. They must change it on first login.',
            ),
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.copy),
          label: Text(tr('Copy')),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: text));
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(tr('Copied'))));
          },
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Done')),
        ),
      ],
    );
  }
}
