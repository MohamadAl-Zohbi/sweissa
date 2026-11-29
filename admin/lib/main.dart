import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth/auth_service.dart';
import 'auth/login_page.dart';
import 'core/app_routes.dart';
import 'core/supabase_config.dart';
import 'dashboard/dashboard_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );
  runApp(const AdminApp());
}

class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sweissa Admin',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.blue, useMaterial3: true),
      // On the web Flutter opens the URL in the address bar (/, /login, ...)
      // instead of initialRoute. So EVERY route decides by login state:
      // logged in -> dashboard, otherwise -> login.
      onGenerateInitialRoutes: (_) => [_route(null)],
      onGenerateRoute: (settings) => _route(settings),
    );
  }

  static Route<void> _route(RouteSettings? settings) {
    final loggedIn = AuthService.isLoggedIn;
    return MaterialPageRoute(
      settings: RouteSettings(
        name: loggedIn ? AppRoutes.dashboard : AppRoutes.login,
        arguments: settings?.arguments,
      ),
      builder: (_) => loggedIn ? const DashboardPage() : const LoginPage(),
    );
  }
}
