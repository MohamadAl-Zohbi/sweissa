import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'auth_service.dart';

/// Logs the user out as soon as the admin freezes (or deletes) the account,
/// or if the account is linked to another phone.
///
/// Checks: when the app starts, when it comes back to the foreground,
/// every [interval] while open, and when a login-required feature runs
/// (see requireLogin). If the phone is offline the check is skipped.
class AccountWatcher with WidgetsBindingObserver {
  AccountWatcher._();
  static final instance = AccountWatcher._();

  static const interval = Duration(seconds: 60);

  GlobalKey<NavigatorState>? _navigatorKey;
  Timer? _timer;
  StreamSubscription? _authSub;
  bool _checking = false;

  void start(GlobalKey<NavigatorState> navigatorKey) {
    _navigatorKey = navigatorKey;
    WidgetsBinding.instance.removeObserver(this); // safe if called twice
    WidgetsBinding.instance.addObserver(this);
    _authSub?.cancel();
    _authSub = AuthService.onAuthStateChange.listen((_) => _updateTimer());
    _updateTimer();
    check();
  }

  void _updateTimer() {
    _timer?.cancel();
    _timer = null;
    if (AuthService.isLoggedIn) {
      _timer = Timer.periodic(interval, (_) => check());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }

  /// Returns true if the user is (still) allowed to use the app.
  /// Guests return true (nothing to check).
  Future<bool> check() async {
    if (!AuthService.isLoggedIn) return true;
    if (_checking) return true;
    // a new device waiting for its WhatsApp code (NewDevicePage)
    if (AuthService.deviceMovePending) return true;
    _checking = true;
    try {
      final status = await AuthService.accountStatus();
      if (status == AccountStatus.frozen ||
          status == AccountStatus.otherDevice) {
        try {
          await AuthService.signOutLocal();
        } catch (_) {}
        _showBlockedMessage(otherDevice: status == AccountStatus.otherDevice);
        return false;
      }
      return true;
    } finally {
      _checking = false;
    }
  }

  void _showBlockedMessage({required bool otherDevice}) {
    final context = _navigatorKey?.currentContext;
    if (context == null) return;

    // Go back to the home page, then explain why they were logged out.
    Navigator.of(context).popUntil((route) => route.isFirst);
    final t = AppLocalizations.of(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(
          otherDevice ? Icons.phonelink_lock : Icons.block,
          color: Colors.red,
        ),
        title: Text(otherDevice ? t.otherDeviceTitle : t.accountFrozenTitle),
        content: Text(
          otherDevice ? t.errorOtherDevice : t.accountFrozenMessage,
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(t.ok),
          ),
        ],
      ),
    );
  }
}
