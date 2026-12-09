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
import '../core/app_theme.dart';
import '../core/branding.dart';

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
  final _scaffold = GlobalKey<ScaffoldState>();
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

    // Side menu runs full height; the top bar only covers the content.
    final appBar = AppBar(
      automaticallyImplyLeading: false,
      leading: wide
          ? null
          : IconButton(
              icon: const Icon(Icons.menu),
              onPressed: () => _scaffold.currentState?.openDrawer(),
            ),
      titleSpacing: wide ? 20 : 4,
      title: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(_icon(_current), size: 19, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              _title(_current),
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      actions: [
        if (SupabaseConfig.isLocal)
          Padding(
            padding: EdgeInsetsDirectional.only(end: 8),
            child: Chip(
              avatar: const Icon(Icons.science_outlined, size: 16),
              label: Text(
                tr('LOCAL TEST DATABASE'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              backgroundColor: AppColors.accent.withValues(alpha: 0.2),
              side: BorderSide(color: AppColors.accent),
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
    );

    return Scaffold(
      key: _scaffold,
      drawer: wide ? null : Drawer(child: _menu(inDrawer: true)),
      body: Row(
        children: [
          if (wide) SizedBox(width: 256, child: _menu(inDrawer: false)),
          Expanded(
            child: Scaffold(appBar: appBar, body: _page(_current)),
          ),
        ],
      ),
    );
  }

  Widget _menu({required bool inDrawer}) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AppColors.sidebarGradient),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            // brand
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
              child: Row(
                children: [
                  const BrandLogo(size: 60),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Sweissa Admin'),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          tr('Municipality dashboard'),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: Colors.white.withValues(alpha: 0.1),
            ),
            for (final g in ResourceRegistry.groups) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 16, 6),
                child: Text(
                  tr(g.title).toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1,
                    fontWeight: FontWeight.bold,
                    color: AppColors.accent.withValues(alpha: 0.85),
                  ),
                ),
              ),
              for (final k in g.keys)
                _MenuItem(
                  icon: _icon(k),
                  title: _title(k),
                  selected: k == _current,
                  onTap: () {
                    _select(k);
                    if (inDrawer) Navigator.pop(context);
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One side-menu row; the open section is white with a gold bar.
class _MenuItem extends StatefulWidget {
  final IconData icon;
  final String title;
  final bool selected;
  final VoidCallback onTap;

  const _MenuItem({
    required this.icon,
    required this.title,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_MenuItem> createState() => _MenuItemState();
}

class _MenuItemState extends State<_MenuItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final sel = widget.selected;
    final fg = sel ? Colors.white : Colors.white.withValues(alpha: 0.75);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: Material(
        color: sel
            ? Colors.white.withValues(alpha: 0.14)
            : _hover
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: widget.onTap,
          onHover: (h) => setState(() => _hover = h),
          child: SizedBox(
            height: 40,
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 3,
                  height: sel ? 22 : 0,
                  margin: const EdgeInsetsDirectional.only(end: 9),
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Icon(widget.icon, size: 19, color: sel ? AppColors.accent : fg),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: 13.5,
                      fontWeight: sel ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
