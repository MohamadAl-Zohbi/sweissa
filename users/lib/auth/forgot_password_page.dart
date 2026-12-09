import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../widgets/phone_field.dart';
import 'auth_failure.dart';
import 'auth_scaffold.dart';
import 'new_device_page.dart';
import 'signup_page.dart' show signupErrorText;
import 'signup_service.dart';

/// Forgot password: 1. his number -> a code on WhatsApp, 2. the code + a
/// new password -> saved, every phone logged in with the old password is
/// logged out, and he is logged in here. Pops with `true` once logged in.
class ForgotPasswordPage extends StatefulWidget {
  final String? phone;
  const ForgotPasswordPage({super.key, this.phone});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _phoneKey = GlobalKey<FormState>();
  final _resetKey = GlobalKey<FormState>();
  late final _phone = PhoneInput(initial: widget.phone);
  final _code = TextEditingController();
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
    for (final c in [_code, _password, _confirm]) {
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
      await SignupService.sendCode(_phone.international, reset: true);
      if (!mounted) return;
      setState(() => _codeSent = true);
      _startTimer();
    });
  }

  Future<void> _reset() async {
    if (!_resetKey.currentState!.validate()) return;
    var otherDevice = false;
    await _run(() async {
      try {
        await SignupService.resetPassword(
          phone: _phone.international,
          code: _code.text,
          password: _password.text,
        );
      } on AuthFailure catch (e) {
        // the password IS changed; the account is linked to another device
        if (e.code != AuthFailureCode.otherDevice) rethrow;
        otherDevice = true;
      }
      if (!mounted) return;
      final t = AppLocalizations.of(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t.resetDone)));
      if (!otherDevice) Navigator.of(context).pop(true);
    });
    if (!otherDevice || !mounted) return;
    // confirm this device with a WhatsApp code; not now -> back to login
    final moved = await NewDevicePage.open(context);
    if (mounted) Navigator.of(context).pop(moved);
  }

  Widget _errorLine(AppLocalizations t) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      signupErrorText(t, _error!),
      textAlign: TextAlign.center,
      style: const TextStyle(color: Colors.red),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    const busy = SizedBox(
      width: 22,
      height: 22,
      child: CircularProgressIndicator(strokeWidth: 2),
    );

    return AuthScaffold(
      title: t.resetTitle,
      subtitle: _codeSent ? t.resetStep2 : t.resetStep1,
      icon: Icons.lock_reset_rounded,
      step: _codeSent ? 2 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Form(
            key: _phoneKey,
            child: PhoneField(
              input: _phone,
              enabled: !_codeSent,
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
              key: _resetKey,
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
                    controller: _password,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      labelText: t.newPasswordLabel,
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
                      labelText: t.confirmPasswordLabel,
                      prefixIcon: const Icon(Icons.lock_outline),
                    ),
                    validator: (v) =>
                        v != _password.text ? t.passwordsDontMatch : null,
                    onFieldSubmitted: (_) => _reset(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    t.resetLogsOut,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  if (_error != null) _errorLine(t),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _loading ? null : _reset,
                      child: _loading ? busy : Text(t.savePassword),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _loading || _resendIn > 0
                        ? null
                        : () => _run(() async {
                            await SignupService.sendCode(
                              _phone.international,
                              reset: true,
                            );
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
}
