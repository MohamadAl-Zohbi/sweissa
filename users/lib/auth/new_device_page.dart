import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'auth_scaffold.dart';
import 'auth_service.dart';
import 'signup_page.dart' show signupErrorText;
import 'signup_service.dart';

/// The account logged in here with its password, but it is linked to
/// another device (one account = one device, 07_device_lock.sql).
/// 1. a code is sent to the account's own WhatsApp number,
/// 2. the code -> this device becomes the linked one and the other device
///    is logged out (36_device_move.sql).
/// Pops with `true` once this device is linked. Leaving the page in any
/// other way logs out again.
class NewDevicePage extends StatefulWidget {
  const NewDevicePage({super.key});

  /// Opens the page; true = this device is now linked and logged in.
  static Future<bool> open(BuildContext context) async {
    final ok = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const NewDevicePage()));
    return ok == true;
  }

  @override
  State<NewDevicePage> createState() => _NewDevicePageState();
}

class _NewDevicePageState extends State<NewDevicePage> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _loading = false;
  bool _moved = false;
  Object? _error;
  int _resendIn = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    // not confirmed: this device must not stay logged in
    if (!_moved && AuthService.deviceMovePending) {
      AuthService.signOutLocal().catchError((_) {});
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

  Future<void> _sendCode() => _run(() async {
    await SignupService.sendDeviceCode();
    if (!mounted) return;
    setState(() => _codeSent = true);
    _startTimer();
  });

  Future<void> _confirm() async {
    if (!_formKey.currentState!.validate()) return;
    await _run(() async {
      await SignupService.moveDevice(_code.text);
      _moved = true;
      AuthService.deviceMovePending = false;
      if (!mounted) return;
      final t = AppLocalizations.of(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t.deviceMoved)));
      Navigator.of(context).pop(true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    const busy = SizedBox(
      width: 22,
      height: 22,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
    final errorLine = _error == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              signupErrorText(t, _error!),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red),
            ),
          );

    return AuthScaffold(
      title: t.deviceTitle,
      subtitle: _codeSent ? t.deviceStep2 : t.deviceIntro,
      icon: Icons.phonelink_lock_rounded,
      step: _codeSent ? 2 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_codeSent) ...[
            errorLine,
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
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    t.signupCodeSent,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _code,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    maxLength: 6,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: t.signupCode,
                      prefixIcon: const Icon(Icons.pin_outlined),
                    ),
                    validator: (v) => RegExp(r'^\s*\d{6}\s*$').hasMatch(v ?? '')
                        ? null
                        : t.signupCodeRequired,
                    onFieldSubmitted: (_) => _confirm(),
                  ),
                  const SizedBox(height: 8),
                  errorLine,
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _loading ? null : _confirm,
                      child: _loading ? busy : Text(t.deviceConfirm),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _loading || _resendIn > 0
                        ? null
                        : () => _run(() async {
                            await SignupService.sendDeviceCode();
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
          const SizedBox(height: 8),
          TextButton(
            onPressed: _loading ? null : () => Navigator.of(context).pop(false),
            child: Text(t.deviceNotNow),
          ),
        ],
      ),
    );
  }
}
