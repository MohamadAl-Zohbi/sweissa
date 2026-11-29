import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'account_watcher.dart';
import 'auth_service.dart';
import 'login_page.dart';

/// Call this before any feature that needs an account.
///
///   onPressed: () async {
///     if (!await requireLogin(context)) return;
///     // ...feature code for logged-in users...
///   }
///
/// - Logged in  -> returns true right away.
/// - Guest      -> asks "Log in?"; opens LoginPage if they agree.
///                 Returns true only if the login succeeded.
Future<bool> requireLogin(BuildContext context) async {
  if (AuthService.isLoggedIn) {
    // Make sure the account was not frozen meanwhile.
    return AccountWatcher.instance.check();
  }

  final t = AppLocalizations.of(context);

  final wantsLogin = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.lock_outline),
      title: Text(t.loginRequiredTitle),
      content: Text(t.loginRequiredMessage),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(t.notNow),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(t.login),
        ),
      ],
    ),
  );

  if (wantsLogin != true || !context.mounted) return false;

  final loggedIn = await Navigator.of(
    context,
  ).push<bool>(MaterialPageRoute(builder: (_) => const LoginPage()));

  return loggedIn == true && AuthService.isLoggedIn;
}
