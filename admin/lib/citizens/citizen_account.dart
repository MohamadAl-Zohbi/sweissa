import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/crud/resource.dart';
import '../users/users_service.dart';
import '../users/widgets/user_form_dialog.dart' show CredentialsDialog;
import '../core/i18n.dart';
import '../core/one_at_a_time.dart';
import '../core/phone_format.dart';
import '../core/error_text.dart';

/// "App account" box on a citizen's detail page.
///   * no account  -> "Create app account" (temporary password, the citizen
///                    must change it at the first login)
///   * account     -> username, status and "must change password" state
class CitizenAccountCard extends StatefulWidget {
  final DbRow citizen;
  final VoidCallback onChanged;
  const CitizenAccountCard({
    super.key,
    required this.citizen,
    required this.onChanged,
  });

  @override
  State<CitizenAccountCard> createState() => _CitizenAccountCardState();
}

class _CitizenAccountCardState extends State<CitizenAccountCard> {
  Map<String, dynamic>? _account;
  bool _loading = false;

  DbRow get c => widget.citizen;
  bool get _archived => c['archived_at'] != null;

  @override
  void initState() {
    super.initState();
    _loadAccount();
  }

  Future<void> _loadAccount() async {
    final id = c['profile_id'];
    if (id == null) return;
    setState(() => _loading = true);
    try {
      final row = await Supabase.instance.client
          .from('profiles')
          .select('phone, is_active, must_change_password')
          .eq('id', id)
          .maybeSingle();
      if (mounted) setState(() => _account = row);
    } catch (_) {
      // shown as "linked" without details
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _unfreeze() async {
    final id = c['profile_id'];
    if (id == null) return;
    setState(() => _loading = true);
    try {
      await UsersService.setActive('$id', true);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(tr('Account unfrozen'))));
      widget.onChanged();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    final phone = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CreateAccountDialog(citizen: c),
    );
    if (phone == null || !mounted) return;
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final linked = c['profile_id'] != null;
    final frozen = linked && _account != null && _account!['is_active'] != true;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: (linked ? Colors.green : Colors.grey).withValues(
                alpha: 0.15,
              ),
              child: Icon(
                linked ? Icons.phone_android : Icons.no_cell,
                color: linked ? Colors.green : Colors.grey,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: linked ? _linkedInfo() : _noAccountInfo()),
            if (!linked)
              FilledButton.icon(
                icon: const Icon(Icons.person_add),
                label: Text(tr('Create app account')),
                onPressed: _archived ? null : () => oneAtATime(_create),
              ),
            if (frozen)
              Tooltip(
                message: _archived ? tr('Restore the record first') : '',
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.lock_open),
                  label: Text(tr('Unfreeze account')),
                  onPressed: _archived || _loading
                      ? null
                      : () => oneAtATime(_unfreeze),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _noAccountInfo() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(tr('No app account'), style: TextStyle(fontWeight: FontWeight.w600)),
      Text(
        _archived
            ? tr(
                'Archived records cannot get an account. Restore the record first.',
              )
            : tr('Create a login so this citizen can use the Sweissa app.'),
        style: const TextStyle(color: Colors.grey),
      ),
    ],
  );

  Widget _linkedInfo() {
    final a = _account;
    final chips = <Widget>[
      if (a != null && a['is_active'] != true)
        _chip(
          tr(_archived ? 'frozen (record archived)' : 'frozen'),
          Colors.blueGrey,
        ),
      if (a != null && a['must_change_password'] == true)
        _chip(tr('has not changed the temporary password yet'), Colors.orange),
      if (a != null &&
          a['is_active'] == true &&
          a['must_change_password'] != true)
        _chip(tr('active'), Colors.green),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('App account: {phone}', {
            'phone': a?['phone'] != null
                ? ltr(formatPhone(a!['phone']))
                : '${c['ref__profile_id'] ?? tr('linked')}',
          }),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (chips.isNotEmpty) ...[
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 4, children: chips),
        ],
        Text(
          tr('Password resets and freezing: "Users & accounts".'),
          style: TextStyle(color: Colors.grey, fontSize: 12),
        ),
      ],
    );
  }

  Widget _chip(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(text, style: TextStyle(color: color, fontSize: 12)),
  );
}

/// Asks for the username (phone) and a temporary password, creates the
/// account through the admin-users Edge Function, then shows the login
/// details once. Returns the username when created.
class _CreateAccountDialog extends StatefulWidget {
  final DbRow citizen;
  const _CreateAccountDialog({required this.citizen});

  @override
  State<_CreateAccountDialog> createState() => _CreateAccountDialogState();
}

class _CreateAccountDialogState extends State<_CreateAccountDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _phone = TextEditingController(
    text: '${widget.citizen['phone'] ?? ''}'.replaceAll(RegExp(r'[^0-9]'), ''),
  );
  final _password = TextEditingController(
    text: UsersService.generatePassword(),
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_saving) return; // double click
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final username = await UsersService.createAccountForCitizen(
        citizenId: '${widget.citizen['id']}',
        phone: _phone.text.trim(),
        password: _password.text,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => CredentialsDialog(
          title: tr('App account created ✅'),
          phone: username,
          password: _password.text,
        ),
      );
      if (mounted) Navigator.pop(context, username);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        tr('App account for {name}', {
          'name': widget.citizen['full_name'] ?? tr('citizen'),
        }),
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: tr('Phone (username) *'),
                  border: OutlineInputBorder(),
                  helperText: tr('The citizen logs in with this phone number'),
                ),
                validator: (v) {
                  final d = (v ?? '').trim();
                  if (d.length < 6) return tr('Enter a valid phone number');
                  if (d.length == 7) {
                    return tr('7 digits – is the leading 0 missing?');
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                decoration: InputDecoration(
                  labelText: tr('Temporary password *'),
                  border: const OutlineInputBorder(),
                  helperText: tr(
                    tr('The citizen must change it at the first login'),
                  ),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: tr('Generate'),
                    onPressed: () => setState(
                      () => _password.text = UsersService.generatePassword(),
                    ),
                  ),
                ),
                validator: (v) => (v == null || v.length < 8)
                    ? tr('At least 8 characters')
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
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        FilledButton.icon(
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.person_add),
          label: Text(tr('Create account')),
          onPressed: _saving ? null : _create,
        ),
      ],
    );
  }
}
