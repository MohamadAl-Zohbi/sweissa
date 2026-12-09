import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../l10n/app_localizations.dart';
import '../widgets/phone_field.dart';
import 'auth_failure.dart';
import 'auth_scaffold.dart';
import 'signup_service.dart';

String signupErrorText(AppLocalizations t, Object e) {
  if (e is AuthFailure) return errorText(t, e);
  if (e is! SignupFailure) return t.errorGeneric;
  return switch (e.error) {
    SignupError.badPhone => t.signupBadPhone,
    SignupError.hasAccount => t.signupHasAccount,
    SignupError.noAccount => t.resetNoAccount,
    SignupError.notAllowed => t.resetNotAllowed,
    SignupError.samePassword => t.errorSamePassword,
    SignupError.wait => t.signupWait,
    SignupError.tooMany => t.signupTooMany,
    SignupError.notWhatsapp => t.signupNotWhatsapp,
    SignupError.sendFailed => t.signupSendFailed,
    SignupError.badName => t.signupBadName,
    SignupError.badPassword => t.passwordMinLength(8),
    SignupError.wrongCode => t.signupWrongCode,
    SignupError.expiredCode => t.signupExpiredCode,
    SignupError.tooManyTries => t.signupTooManyTries,
    SignupError.photo => t.signupPhotoFailed,
    SignupError.frozen => t.errorAccountDisabled,
    SignupError.moveLimit => t.deviceMoveLimit,
    SignupError.other => t.errorGeneric,
  };
}

/// Sign up: 1. WhatsApp number -> code on WhatsApp, 2. code + name +
/// password -> account created and logged in, 3. the account request for
/// the admin. Pops with `true` once he is logged in.
class SignupPage extends StatefulWidget {
  const SignupPage({super.key});

  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  final _phoneKey = GlobalKey<FormState>();
  final _accountKey = GlobalKey<FormState>();
  final _phone = PhoneInput();
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _codeSent = false;
  bool _loading = false;
  bool _obscure = true;
  Object? _error;
  int _resendIn = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    for (final c in [_code, _name, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _resendIn = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendCode() async {
    if (!_phoneKey.currentState!.validate()) return;
    await _run(() async {
      await SignupService.sendCode(_phone.international);
      if (!mounted) return;
      setState(() => _codeSent = true);
      _startTimer();
    });
  }

  Future<void> _create() async {
    if (!_accountKey.currentState!.validate()) return;
    await _run(() async {
      await SignupService.createAccount(
        phone: _phone.international,
        code: _code.text,
        fullName: _name.text,
        password: _password.text,
      );
      if (!mounted) return;
      // the account exists and he is logged in: now the request
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AccountRequestPage(fullName: _name.text.trim()),
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final busy = const SizedBox(
      width: 22,
      height: 22,
      child: CircularProgressIndicator(strokeWidth: 2),
    );

    return AuthScaffold(
      title: t.signupTitle,
      subtitle: _codeSent ? t.signupStep2 : t.signupStep1,
      icon: Icons.person_add_alt_1_rounded,
      step: _codeSent ? 2 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Form(
            key: _phoneKey,
            child: PhoneField(
              input: _phone,
              enabled: !_codeSent,
              label: t.signupWhatsappNumber,
              helperText: _codeSent ? null : t.signupPhoneHint,
              onFieldSubmitted: (_) => _sendCode(),
            ),
          ),
          if (!_codeSent) ...[
            const SizedBox(height: 16),
            if (_error != null) _errorLine(t),
            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                onPressed: _loading ? null : _sendCode,
                icon: const Icon(Icons.chat_outlined),
                label: _loading ? busy : Text(t.signupSendCode),
              ),
            ),
          ] else
            Form(
              key: _accountKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.signupCodeSent,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: _loading
                            ? null
                            : () => setState(() {
                                _codeSent = false;
                                _error = null;
                                _code.clear();
                              }),
                        child: Text(t.signupChangeNumber),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _code,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    maxLength: 6,
                    decoration: InputDecoration(
                      labelText: t.signupCode,
                      prefixIcon: const Icon(Icons.pin_outlined),
                    ),
                    validator: (v) => RegExp(r'^\s*\d{6}\s*$').hasMatch(v ?? '')
                        ? null
                        : t.signupCodeRequired,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: t.fullName,
                      helperText: t.signupNameHint,
                      prefixIcon: const Icon(Icons.badge_outlined),
                    ),
                    validator: (v) =>
                        (v ?? '').trim().length < 3 ? t.signupBadName : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _password,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      labelText: t.passwordLabel,
                      helperText: t.passwordMinLength(8),
                      prefixIcon: const Icon(Icons.lock),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscure ? Icons.visibility : Icons.visibility_off,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    validator: (v) =>
                        (v ?? '').length < 8 ? t.passwordMinLength(8) : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _confirm,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      labelText: t.signupConfirmPassword,
                      prefixIcon: const Icon(Icons.lock_outline),
                    ),
                    validator: (v) =>
                        v != _password.text ? t.passwordsDontMatch : null,
                    onFieldSubmitted: (_) => _create(),
                  ),
                  const SizedBox(height: 16),
                  if (_error != null) _errorLine(t),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _loading ? null : _create,
                      child: _loading ? busy : Text(t.signupCreate),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _loading || _resendIn > 0
                        ? null
                        : () => _run(() async {
                            await SignupService.sendCode(_phone.international);
                            _startTimer();
                          }),
                    child: Text(
                      _resendIn > 0
                          ? t.signupResendIn(_resendIn)
                          : t.signupResend,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _errorLine(AppLocalizations t) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      signupErrorText(t, _error!),
      textAlign: TextAlign.center,
      style: const TextStyle(color: Colors.red),
    ),
  );
}

/// The account request the admin reviews: who he is, so the admin can link
/// the account to his citizen record. [existing] = the request sent before
/// (edited and sent again when the admin asked for more information).
class AccountRequestPage extends StatefulWidget {
  final String? fullName;
  final DbRow? existing;
  const AccountRequestPage({super.key, this.fullName, this.existing});

  @override
  State<AccountRequestPage> createState() => _AccountRequestPageState();
}

class _AccountRequestPageState extends State<AccountRequestPage> {
  final _key = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.existing?['full_name'] ?? widget.fullName ?? '',
  );
  late final _father = _ctl('father_name');
  late final _mother = _ctl('mother_name');
  late final _nationalId = _ctl('national_id');
  late final _address = _ctl('address');
  late final _neighborhood = _ctl('neighborhood');
  late DateTime? _birth = DateTime.tryParse(
    '${widget.existing?['date_of_birth'] ?? ''}',
  );
  late String? _gender = widget.existing?['gender'] as String?;
  Uint8List? _photo;
  String _photoExt = 'jpg';
  bool _loading = false;
  Object? _error;
  bool _birthMissing = false;

  TextEditingController _ctl(String k) =>
      TextEditingController(text: '${widget.existing?[k] ?? ''}');

  @override
  void dispose() {
    for (final c in [
      _name,
      _father,
      _mother,
      _nationalId,
      _address,
      _neighborhood,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _v(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _pickBirth() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _birth ?? DateTime(now.year - 30),
      firstDate: DateTime(1900),
      lastDate: now,
      initialDatePickerMode: DatePickerMode.year,
    );
    if (d != null) setState(() => _birth = d);
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final t = AppLocalizations.of(context);
    final x = await ImagePicker().pickImage(
      source: source,
      maxWidth: 2000,
      maxHeight: 2000,
      imageQuality: 85,
    );
    if (x == null) return;
    final bytes = await x.readAsBytes();
    if (!mounted) return;
    if (bytes.length > SignupService.maxPhotoBytes) {
      setState(() => _error = t.paperFileTooBig);
      return;
    }
    final name = x.name.toLowerCase();
    setState(() {
      _photo = bytes;
      _photoExt = name.endsWith('.png')
          ? 'png'
          : name.endsWith('.webp')
          ? 'webp'
          : 'jpg';
      _error = null;
    });
  }

  Future<void> _send() async {
    final ok = _key.currentState!.validate();
    setState(() => _birthMissing = _birth == null);
    if (!ok || _birth == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final b = _birth!;
      await SignupService.sendRequest(
        {
          'full_name': _name.text.trim(),
          'father_name': _v(_father),
          'mother_name': _v(_mother),
          'national_id': _v(_nationalId),
          'date_of_birth':
              '${b.year.toString().padLeft(4, '0')}-'
              '${b.month.toString().padLeft(2, '0')}-'
              '${b.day.toString().padLeft(2, '0')}',
          'gender': _gender,
          'address': _v(_address),
          'neighborhood': _v(_neighborhood),
        },
        requestId: widget.existing?['id'] as String?,
        photo: _photo,
        photoExt: _photoExt,
      );
      if (!mounted) return;
      final t = AppLocalizations.of(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t.accountRequestSent)));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _field(
    TextEditingController c,
    String label, {
    bool required = false,
    TextInputType? keyboard,
    TextDirection? dir,
  }) {
    final t = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        keyboardType: keyboard,
        textDirection: dir,
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          border: const OutlineInputBorder(),
        ),
        validator: required
            ? (v) => (v ?? '').trim().isEmpty ? t.fieldRequired : null
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final note = '${widget.existing?['status_note'] ?? ''}'.trim();
    final loc = MaterialLocalizations.of(context);

    return AuthScaffold(
      title: t.accountRequestTitle,
      subtitle: t.accountRequestIntro,
      icon: Icons.badge_outlined,
      child: Form(
        key: _key,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (note.isNotEmpty) ...[
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                color: Colors.orange.shade50,
                child: ListTile(
                  leading: Icon(
                    Icons.info_outline,
                    color: Colors.orange.shade800,
                  ),
                  title: Text(t.accountRequestNeedsInfo),
                  subtitle: Text(note),
                ),
              ),
              const SizedBox(height: 12),
            ],
            _field(_name, t.fullName, required: true),
            _field(_father, t.fatherName, required: true),
            _field(_mother, t.motherName),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: InkWell(
                onTap: _pickBirth,
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: '${t.dateOfBirth} *',
                    errorText: _birthMissing && _birth == null
                        ? t.fieldRequired
                        : null,
                    suffixIcon: const Icon(Icons.calendar_today),
                  ),
                  child: Text(
                    _birth == null ? '' : loc.formatFullDate(_birth!),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<String>(
                initialValue: _gender,
                decoration: InputDecoration(labelText: t.gender),
                items: [
                  DropdownMenuItem(value: 'male', child: Text(t.genderMale)),
                  DropdownMenuItem(
                    value: 'female',
                    child: Text(t.genderFemale),
                  ),
                ],
                onChanged: (v) => setState(() => _gender = v),
              ),
            ),
            _field(
              _nationalId,
              t.nationalId,
              keyboard: TextInputType.number,
              dir: TextDirection.ltr,
            ),
            _field(_address, t.address),
            _field(_neighborhood, t.neighborhood),
            const SizedBox(height: 4),
            Text(
              t.accountRequestPhoto,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              t.accountRequestPhotoHint,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            if (_photo != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Stack(
                  alignment: AlignmentDirectional.topEnd,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        _photo!,
                        height: 160,
                        fit: BoxFit.cover,
                        width: double.infinity,
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: t.removePhoto,
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _photo = null),
                    ),
                  ],
                ),
              )
            else if (widget.existing?['id_photo'] != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Icon(Icons.check_circle, color: Colors.green.shade700),
                    const SizedBox(width: 8),
                    Expanded(child: Text(t.accountRequestPhotoSent)),
                  ],
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _pickPhoto(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(t.takePhoto),
                ),
                OutlinedButton.icon(
                  onPressed: () => _pickPhoto(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(t.choosePhoto),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _error is String
                      ? _error as String
                      : signupErrorText(t, _error!),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: _loading ? null : _send,
                child: _loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(t.accountRequestSend),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// On the home page while the account waits for the admin: what to do next.
class AccountWaitingCard extends StatefulWidget {
  const AccountWaitingCard({super.key});

  @override
  State<AccountWaitingCard> createState() => _AccountWaitingCardState();
}

class _AccountWaitingCardState extends State<AccountWaitingCard> {
  late Future<({DbRow? request})?> _future = SignupService.waiting();

  void _reload() {
    if (mounted) setState(() => _future = SignupService.waiting());
  }

  @override
  void initState() {
    super.initState();
    SignupService.changes.addListener(_reload);
  }

  @override
  void dispose() {
    SignupService.changes.removeListener(_reload);
    super.dispose();
  }

  Future<void> _open(DbRow? existing) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AccountRequestPage(
          existing: existing,
          fullName: existing == null ? null : '${existing['full_name'] ?? ''}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return FutureBuilder(
      future: _future,
      builder: (context, snap) {
        final w = snap.data;
        if (w == null) return const SizedBox.shrink();
        final r = w.request;
        final status = '${r?['status'] ?? ''}';
        final note = '${r?['status_note'] ?? ''}'.trim();

        final (
          IconData icon,
          Color color,
          String title,
          String? body,
        ) = switch (status) {
          '' => (
            Icons.assignment_ind_outlined,
            Colors.blue.shade700,
            t.accountWaitingNoRequest,
            t.accountWaitingNoRequestBody,
          ),
          'needs_info' => (
            Icons.info_outline,
            Colors.orange.shade800,
            t.accountRequestNeedsInfo,
            note.isEmpty ? null : note,
          ),
          'refused' => (
            Icons.block,
            Colors.red.shade700,
            t.notifRequestRefused,
            note.isEmpty ? null : note,
          ),
          _ => (
            Icons.hourglass_top,
            Colors.purple.shade700,
            t.accountWaitingPending,
            t.accountWaitingPendingBody,
          ),
        };
        final action = switch (status) {
          '' => t.accountRequestFill,
          'needs_info' => t.accountRequestEdit,
          _ => null,
        };

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Card(
            semanticContainer: false,
            color: Color.lerp(Colors.white, color, 0.07),
            shape: RoundedRectangleBorder(
              side: BorderSide(color: color.withValues(alpha: 0.4)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, color: color),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  if (body != null) ...[const SizedBox(height: 8), Text(body)],
                  if (action != null) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => _open(r),
                      icon: const Icon(Icons.edit_note),
                      label: Text(action),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
