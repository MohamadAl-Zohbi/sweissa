import 'package:flutter/material.dart';

import 'auth_service.dart';
import '../core/i18n.dart';
import '../core/error_text.dart';

/// Change the administrator's own password.
/// [forced] = true after a password recovery: the dialog cannot be closed
/// (only "Log out"). Returns true when the password was changed.
class ChangePasswordDialog extends StatefulWidget {
  final bool forced;
  const ChangePasswordDialog({super.key, this.forced = false});

  @override
  State<ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<ChangePasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return; // double click
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AuthService.changePassword(
        currentPassword: _current.text,
        newPassword: _new.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(tr('Password changed'))));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _dec(String label) => InputDecoration(
    labelText: label,
    border: const OutlineInputBorder(),
    suffixIcon: IconButton(
      icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
      onPressed: () => setState(() => _obscure = !_obscure),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !widget.forced,
      child: AlertDialog(
        title: Text(
          tr(widget.forced ? 'Choose a new password' : 'Change password'),
        ),
        content: SizedBox(
          width: 400,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.forced)
                  Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: Text(
                      tr(
                        'You logged in with a temporary password. Choose your own '
                        'password to continue.',
                      ),
                    ),
                  ),
                TextFormField(
                  controller: _current,
                  obscureText: _obscure,
                  decoration: _dec(
                    tr(
                      widget.forced ? 'Temporary password' : 'Current password',
                    ),
                  ),
                  validator: (v) =>
                      (v == null || v.isEmpty) ? tr('Required') : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _new,
                  obscureText: _obscure,
                  decoration: _dec(tr('New password')),
                  validator: (v) {
                    if (v == null || v.length < 8) {
                      return tr('At least 8 characters');
                    }
                    if (v == _current.text) {
                      return tr('Must be different from the current one');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _confirm,
                  obscureText: _obscure,
                  decoration: _dec(tr('Repeat new password')),
                  validator: (v) =>
                      v != _new.text ? tr('The passwords do not match') : null,
                  onFieldSubmitted: (_) => _save(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  ErrorText(_error!),
                ],
              ],
            ),
          ),
        ),
        actions: [
          if (widget.forced)
            TextButton(
              onPressed: _saving ? null : AuthService.signOut,
              child: Text(tr('Log out')),
            )
          else
            TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context, false),
              child: Text(tr('Cancel')),
            ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(tr('Change password')),
          ),
        ],
      ),
    );
  }
}
