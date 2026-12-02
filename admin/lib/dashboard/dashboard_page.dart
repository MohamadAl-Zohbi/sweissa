import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/auth_service.dart';
import '../auth/change_password_dialog.dart';
import '../core/supabase_config.dart';
import '../core/app_routes.dart';
import '../core/crud/resource.dart';
import '../core/crud/resource_page.dart';
import '../core/crud/singleton_page.dart';
import '../users/users_page.dart';
import '../finance/cash_flow_page.dart';
import 'overview_page.dart';
import '../core/i18n.dart';

/// The admin "shell": grouped side menu + the selected section.
/// Sections come from ResourceRegistry (resources/resources.dart), plus
/// the two custom pages 'overview' and 'users'.
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  String _current = 'overview';
  late final StreamSubscription<void> _signedOutSub;

  @override
  void initState() {
    super.initState();
    // Logout button, logout in another tab, or expired session:
    // in every case go back to the login page.
    _signedOutSub = AuthService.onSignedOut.listen((_) {
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
    });
    // after a password recovery the administrator must choose a new one
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (await AuthService.mustChangePassword() && mounted) {
        await _changePassword(forced: true);
      }
    });
  }

  Future<void> _changePassword({bool forced = false}) => showDialog<bool>(
    context: context,
    barrierDismissible: !forced,
    builder: (_) => ChangePasswordDialog(forced: forced),
  );

  @override
  void dispose() {
    _signedOutSub.cancel();
    super.dispose();
  }

  Future<void> _logout() => AuthService.signOut();

  void _select(String key) => setState(() => _current = key);

  String _title(String key) => tr(_titleEn(key));

  String _titleEn(String key) => switch (key) {
    'overview' => 'Overview',
    'users' => 'Users & accounts',
    'cash_flow' => 'Cash flow',
    _ => ResourceRegistry.byKey[key]?.title ?? key,
  };

  IconData _icon(String key) => switch (key) {
    'overview' => Icons.dashboard,
    'users' => Icons.manage_accounts,
    'cash_flow' => Icons.query_stats,
    _ => ResourceRegistry.byKey[key]?.icon ?? Icons.table_rows,
  };

  Widget _page(String key) {
    if (key == 'overview') return OverviewPage(onOpen: _select);
    if (key == 'users') return const UsersPage();
    if (key == 'cash_flow') return const CashFlowPage();
    final r = ResourceRegistry.byKey[key];
    if (r == null) return Center(child: Text('Unknown section: $key'));
    return r.singleton
        ? SingletonPage(key: ValueKey(key), resource: r)
        : ResourcePage(key: ValueKey(key), resource: r);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;

    return Scaffold(
      appBar: AppBar(
        title: Text(_title(_current)),
        actions: [
          if (SupabaseConfig.isLocal)
            Padding(
              padding: EdgeInsetsDirectional.only(end: 8),
              child: Chip(
                label: Text(tr('LOCAL TEST DATABASE')),
                backgroundColor: Colors.amber,
              ),
            ),
          const LanguageButton(),
          PopupMenuButton<String>(
            tooltip: tr('Account'),
            icon: Icon(Icons.account_circle),
            onSelected: (v) {
              if (v == 'password') _changePassword();
              if (v == 'logout') _logout();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'password',
                child: ListTile(
                  leading: Icon(Icons.password),
                  title: Text(tr('Change password')),
                ),
              ),
              PopupMenuItem(
                value: 'logout',
                child: ListTile(
                  leading: Icon(Icons.logout),
                  title: Text(tr('Logout')),
                ),
              ),
            ],
          ),
        ],
      ),
      drawer: wide ? null : Drawer(child: _menu(inDrawer: true)),
      body: Row(
        children: [
          if (wide) ...[
            SizedBox(width: 250, child: _menu(inDrawer: false)),
            const VerticalDivider(width: 1),
          ],
          Expanded(child: _page(_current)),
        ],
      ),
    );
  }

  Widget _menu({required bool inDrawer}) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Icon(Icons.account_balance, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  tr('Sweissa Admin'),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          for (final g in ResourceRegistry.groups) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Text(
                tr(g.title).toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            for (final k in g.keys)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  leading: Icon(_icon(k), size: 20),
                  title: Text(_title(k)),
                  selected: k == _current,
                  selectedTileColor: scheme.primaryContainer.withValues(
                    alpha: 0.6,
                  ),
                  onTap: () {
                    _select(k);
                    if (inDrawer) Navigator.pop(context);
                  },
                ),
              ),
          ],
        ],
      ),
    );
  }
}
