import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../widgets/phone_field.dart';
import 'auth_failure.dart';
import 'auth_scaffold.dart';
import 'auth_service.dart';
import 'forgot_password_page.dart';
import 'new_device_page.dart';
import 'password_prompt.dart';
import 'signup_page.dart';

/// Phone + password login.
/// Pops with `true` after a successful login, so callers can continue
/// what the user was trying to do.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _phone = PhoneInput();
  final _passwordController = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  Object? _error;

  @override
  void dispose() {
    _phone.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final mustChange = await AuthService.signIn(
        phone: _phone.international,
        password: _passwordController.text,
      );
      if (!mounted) return;
      if (mustChange) await showChangePasswordPrompt(context);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AuthFailure catch (e) {
      if (e.code != AuthFailureCode.otherDevice) {
        setState(() => _error = e);
        return;
      }
      // linked to another device: confirm this one with a WhatsApp code
      if (!mounted) {
        await AuthService.signOutLocal(); // page gone: do not stay half in
        return;
      }
      setState(() => _loading = false);
      final moved = await NewDevicePage.open(context);
      if (!moved || !mounted) return;
      if (await AuthService.mustChangePassword() && mounted) {
        await showChangePasswordPrompt(context);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Forgot password: a code on WhatsApp; he is logged in when it pops `true`.
  Future<void> _forgot() async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        // with "+", so the number keeps its country on the next page
        builder: (_) => ForgotPasswordPage(
          phone: _phone.international.isEmpty
              ? null
              : '+${_phone.international}',
        ),
      ),
    );
    if (ok == true && mounted) Navigator.of(context).pop(true);
  }

  /// Sign up with a WhatsApp code; he is logged in when it pops `true`.
  Future<void> _signup() async {
    final ok = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const SignupPage()));
    if (ok == true && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);

    return AuthScaffold(
      title: t.loginTitle,
      subtitle: t.homeWelcome,
      icon: Icons.login_rounded,
      showLogo: true,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PhoneField(input: _phone, textInputAction: TextInputAction.next),
            const SizedBox(height: 16),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: t.passwordLabel,
                prefixIcon: const Icon(Icons.lock),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscure ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              validator: (v) =>
                  (v == null || v.isEmpty) ? t.passwordRequired : null,
              onFieldSubmitted: (_) => _login(),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: _loading ? null : _forgot,
                child: Text(t.forgotPassword),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                errorText(t, _error!),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red),
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: _loading ? null : _login,
                child: _loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(t.login),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(t.signupNoAccount),
                TextButton(
                  onPressed: _loading ? null : _signup,
                  child: Text(t.signup),
                ),
              ],
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(t.continueAsGuest),
            ),
          ],
        ),
      ),
    );
  }
}
