import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth/account_watcher.dart';
import 'core/app_theme.dart';
import 'core/locale_controller.dart';
import 'core/supabase_config.dart';
import 'home/home_page.dart';
import 'l10n/app_localizations.dart';
import 'push/push_service.dart';
import 'core/branding.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );
  final localeController = LocaleController();
  await localeController.load();
  await PushService.init();
  Branding.load(); // municipality logo, shown when it arrives
  // keeps this device's push token / language up to date
  PushService.sync(localeController.locale.languageCode);
  runApp(MyApp(localeController: localeController));
  // Logs the user out if the admin freezes the account.
  AccountWatcher.instance.start(navigatorKey);
}

/// Lets non-widget code (AccountWatcher) show dialogs.
final navigatorKey = GlobalKey<NavigatorState>();

final supabase = Supabase.instance.client;

class MyApp extends StatelessWidget {
  final LocaleController localeController;

  const MyApp({super.key, required this.localeController});

  @override
  Widget build(BuildContext context) {
    return LocaleScope(
      controller: localeController,
      child: ListenableBuilder(
        listenable: localeController,
        builder: (context, _) => MaterialApp(
          navigatorKey: navigatorKey,
          onGenerateTitle: (context) => AppLocalizations.of(context).appName,
          debugShowCheckedModeBanner: false,
          locale: localeController.locale,
          supportedLocales: LocaleController.supported,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.light(localeController.locale),
          // App opens as guest; login is asked only when a feature needs it
          // (see lib/auth/auth_guard.dart).
          home: const HomePage(),
        ),
      ),
    );
  }
}
