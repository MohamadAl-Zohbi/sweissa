import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../push/push_service.dart';

/// Holds the current app language (ar / en) and remembers it on the device.
class LocaleController extends ChangeNotifier {
  static const _key = 'app_language';
  static const supported = [Locale('ar'), Locale('en')];
  static const fallback = Locale('ar'); // first-time language

  Locale _locale = fallback;
  Locale get locale => _locale;
  bool get isArabic => _locale.languageCode == 'ar';

  /// Loads the saved language (call once before runApp).
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString(_key);
      if (code != null && supported.any((l) => l.languageCode == code)) {
        _locale = Locale(code);
      }
    } catch (_) {
      // Storage not available — keep the default language.
    }
  }

  Future<void> setLocale(Locale locale) async {
    if (locale == _locale) return;
    _locale = locale;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, locale.languageCode);
    } catch (_) {}
    // push messages arrive in the new language
    await PushService.sync(locale.languageCode);
  }

  Future<void> toggle() =>
      setLocale(isArabic ? const Locale('en') : const Locale('ar'));
}

/// Makes the LocaleController reachable from any widget:
///   LocaleScope.of(context).toggle();
class LocaleScope extends InheritedNotifier<LocaleController> {
  const LocaleScope({
    super.key,
    required LocaleController controller,
    required super.child,
  }) : super(notifier: controller);

  static LocaleController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LocaleScope>()!.notifier!;
}
