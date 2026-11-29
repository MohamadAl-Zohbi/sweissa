import 'package:flutter/material.dart';

import '../auth/auth_service.dart';
import '../core/app_routes.dart';
import '../users/users_page.dart';
import 'overview_page.dart';

/// One section of the dashboard menu.
class _Section {
  final String title;
  final IconData icon;
  final Widget page;
  const _Section(this.title, this.icon, this.page);
}

/// The admin "shell": side menu + the selected section.
/// To add a new feature: create its folder, then add one line to [_sections].
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _index = 0;

  static const _sections = [
    _Section('Overview', Icons.dashboard, OverviewPage()),
    _Section('Users', Icons.people, UsersPage()),
  ];

  Future<void> _logout() async {
    await AuthService.signOut();
    if (!mounted) return;
    Navigator.of(context).pushReplacementNamed(AppRoutes.login);
  }

  void _select(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final section = _sections[_index];

    return Scaffold(
      appBar: AppBar(
        title: Text(section.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: _logout,
          ),
        ],
      ),
      // Phone / small screen: menu in a drawer
      drawer: wide
          ? null
          : Drawer(
              child: ListView(
                children: [
                  const DrawerHeader(
                    child: Center(
                      child: Text('Sweissa Admin',
                          style: TextStyle(
                              fontSize: 22, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  for (var i = 0; i < _sections.length; i++)
                    ListTile(
                      leading: Icon(_sections[i].icon),
                      title: Text(_sections[i].title),
                      selected: i == _index,
                      onTap: () {
                        _select(i);
                        Navigator.pop(context);
                      },
                    ),
                ],
              ),
            ),
      body: Row(
        children: [
          // Big screen: menu always visible on the side
          if (wide) ...[
            NavigationRail(
              extended: true,
              selectedIndex: _index,
              onDestinationSelected: _select,
              destinations: [
                for (final s in _sections)
                  NavigationRailDestination(
                    icon: Icon(s.icon),
                    label: Text(s.title),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
          ],
          Expanded(child: section.page),
        ],
      ),
    );
  }
}
