import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth/auth_service.dart';
import 'auth/login_page.dart';
import 'core/app_routes.dart';
import 'core/i18n.dart';
import 'core/supabase_config.dart';
import 'dashboard/dashboard_page.dart';
import 'registry.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerResources();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );
  await AuthService.verifySavedSession();
  await AppLanguage.load();
  runApp(const AdminApp());
}

class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Arabic: the whole app is right-to-left, Flutter's own texts (date
    // picker, OK / Cancel...) are Arabic and the Arabic font is used.
    // Switching rebuilds the app (the open section starts again).
    return ValueListenableBuilder<Locale>(
      valueListenable: AppLanguage.locale,
      builder: (context, locale, _) => _app(locale),
    );
  }

  Widget _app(Locale locale) {
    final base = ThemeData(colorSchemeSeed: Colors.blue, useMaterial3: true);
    return MaterialApp(
      key: ValueKey(locale.languageCode),
      title: 'Sweissa Admin',
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: base.copyWith(
        textTheme: base.textTheme.apply(fontFamilyFallback: ['NotoSansArabic']),
        primaryTextTheme: base.primaryTextTheme.apply(
          fontFamilyFallback: ['NotoSansArabic'],
        ),
      ),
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
