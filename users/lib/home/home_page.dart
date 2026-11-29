import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_service.dart';
import '../auth/change_password_page.dart';
import '../auth/login_page.dart';
import '../auth/password_prompt.dart';
import '../l10n/app_localizations.dart';
import '../news/news_model.dart';
import '../news/news_service.dart';
import '../widgets/app_header.dart';
import 'news_slider.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<List<News>> _newsFuture;
  late final StreamSubscription<AuthState> _authSub;

  @override
  void initState() {
    super.initState();
    _newsFuture = NewsService.latest(limit: 3);
    // Rebuild the header when the user logs in / out.
    _authSub = AuthService.onAuthStateChange.listen((_) {
      if (mounted) setState(() {});
    });
    // Already logged in from a previous session? Remind them if needed.
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPassword());
  }

  @override
  void dispose() {
    _authSub.cancel();
    super.dispose();
  }

  Future<void> _checkPassword() async {
    if (!AuthService.isLoggedIn) return;
    if (await AuthService.mustChangePassword() && mounted) {
      await showChangePasswordPrompt(context);
    }
  }

  Future<void> _reload() async {
    final future = NewsService.latest(limit: 3);
    setState(() => _newsFuture = future);
    try {
      await future;
    } catch (_) {
      // Error is shown by the FutureBuilder.
    }
  }

  void _openLogin() {
    Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const LoginPage()));
  }

  void _openChangePassword() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ChangePasswordPage()));
  }

  Future<void> _logout() async {
    final t = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.logoutConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(t.logout),
          ),
        ],
      ),
    );
    if (ok == true) await AuthService.signOut();
  }

  Widget _accountAction(AppLocalizations t) {
    final onPrimary = Theme.of(context).colorScheme.onPrimary;

    if (!AuthService.isLoggedIn) {
      return IconButton(
        tooltip: t.login,
        color: onPrimary,
        icon: const Icon(Icons.login),
        onPressed: _openLogin,
      );
    }

    return PopupMenuButton<String>(
      tooltip: t.account,
      iconColor: onPrimary,
      icon: const Icon(Icons.account_circle),
      onSelected: (v) {
        if (v == 'password') _openChangePassword();
        if (v == 'logout') _logout();
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'password',
          child: ListTile(
            leading: const Icon(Icons.lock_reset),
            title: Text(t.changePassword),
          ),
        ),
        PopupMenuItem(
          value: 'logout',
          child: ListTile(
            leading: const Icon(Icons.logout),
            title: Text(t.logout),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppHeader(
        // logoAsset: 'assets/images/logo.png', // enable when the logo is added
        actions: [_accountAction(t)],
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 20),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 22,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    t.latestNews,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            FutureBuilder<List<News>>(
              future: _newsFuture,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const _SliderBox(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return _SliderBox(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.wifi_off, size: 40),
                        const SizedBox(height: 8),
                        Text(t.newsLoadError),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _reload,
                          icon: const Icon(Icons.refresh),
                          label: Text(t.retry),
                        ),
                      ],
                    ),
                  );
                }
                final items = snap.data ?? const [];
                if (items.isEmpty) {
                  return _SliderBox(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.newspaper, size: 40),
                        const SizedBox(height: 8),
                        Text(t.noNews),
                      ],
                    ),
                  );
                }
                return NewsSlider(items: items);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Keeps loading / error / empty states the same height as the slider.
class _SliderBox extends StatelessWidget {
  final Widget child;

  const _SliderBox({required this.child});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: AspectRatio(
        aspectRatio: 16 / 10,
        child: Card(child: Center(child: child)),
      ),
    );
  }
}
