import 'package:flutter/material.dart';

import '../user_model.dart';
import '../users_service.dart';
import 'user_form_dialog.dart';
import '../../core/i18n.dart';
import '../../core/error_text.dart';

/// Set a new temporary password for a user. Returns true when done.
class ResetPasswordDialog extends StatefulWidget {
  final UserProfile user;
  const ResetPasswordDialog({super.key, required this.user});

  @override
  State<ResetPasswordDialog> createState() => _ResetPasswordDialogState();
}

class _ResetPasswordDialogState extends State<ResetPasswordDialog> {
  final _password = TextEditingController(
    text: UsersService.generatePassword(),
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _reset() async {
    if (_saving) return; // double click
    if (_password.text.length < 8) {
      setState(() => _error = tr('At least 8 characters'));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await UsersService.resetPassword(widget.user.id, _password.text);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => CredentialsDialog(
          title: tr('Password reset ✅'),
          phone: widget.user.phone ?? '',
          password: _password.text,
        ),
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
      title: Text(
        tr('Reset password – {name}', {'name': widget.user.displayName}),
      ),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _password,
              decoration: InputDecoration(
                labelText: tr('New temporary password'),
                helperText: tr('The user must change it on next login'),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.refresh),
                  tooltip: tr('Generate'),
                  onPressed: () => setState(
                    () => _password.text = UsersService.generatePassword(),
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              ErrorText(_error!),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: Text(tr('Cancel')),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _reset,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(tr('Reset')),
        ),
      ],
    );
  }
}
