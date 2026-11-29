import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'change_password_page.dart';

/// Shows "please change your password" and opens ChangePasswordPage
/// if the user agrees. The user may choose "Later" — they will be
/// reminded again on the next login / app start.
Future<void> showChangePasswordPrompt(BuildContext context) async {
  final t = AppLocalizations.of(context);

  final changeNow = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.lock_reset),
      title: Text(t.changePasswordPromptTitle),
      content: Text(t.changePasswordPromptMessage),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(t.later),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(t.changeNow),
        ),
      ],
    ),
  );

  if (changeNow != true || !context.mounted) return;

  await Navigator.of(
    context,
  ).push<bool>(MaterialPageRoute(builder: (_) => const ChangePasswordPage()));
}
