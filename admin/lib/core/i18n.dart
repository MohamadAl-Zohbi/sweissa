import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n_ar.dart';

/// App language: English (default) or Arabic (right-to-left).
///
///   tr('Save')                         -> 'حفظ' when Arabic is on
///   tr('Add {item}', {'item': 'Fee'})  -> 'إضافة رسم'
///
/// The English text is the key, so a missing translation simply shows the
/// English text - it never breaks a screen. {values} are inserted as given
/// (translate words yourself: tr('Add {item}', {'item': tr('Fee')})).
class AppLanguage {
  static final locale = ValueNotifier<Locale>(const Locale('en'));
  static const _key = 'app_language';

  static bool get isArabic => locale.value.languageCode == 'ar';

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getString(_key) == 'ar') locale.value = const Locale('ar');
    } catch (_) {
      // private window / blocked storage: stay in English
    }
  }

  static Future<void> set(String code) async {
    locale.value = Locale(code);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, code);
    } catch (_) {}
  }
}

String tr(String en, [Map<String, Object?> args = const {}]) {
  var s = AppLanguage.isArabic ? (arabic[en] ?? en) : en;
  args.forEach((k, v) {
    s = s.replaceAll('{$k}', '$v');
  });
  return s;
}

/// Messages written by the database rules (raise exception ...) in
/// Arabic. "%" marks a value the database fills in; it is carried over.
String translateDbMessage(String message) {
  if (!AppLanguage.isArabic) return message;
  for (final (en, ar) in dbMessages) {
    if (!en.contains('%')) {
      if (en == message) return ar;
      continue;
    }
    final pattern = RegExp(
      '^${en.split('%').map(RegExp.escape).join('(.*?)')}\$',
    );
    final m = pattern.firstMatch(message);
    if (m == null) continue;
    var i = 0;
    return ar.replaceAllMapped('%', (_) => m.group(++i) ?? '');
  }
  return message;
}

/// An amount such as "-7,970 USD" keeps its order inside right-to-left
/// text (a left-to-right isolate around it; English unchanged).
String ltr(String s) => AppLanguage.isArabic ? '\u2066$s\u2069' : s;

/// A word inside an English sentence is written in lower case ("Add fee");
/// Arabic has no capitals, so the translated word is kept as it is.
String low(String translated) =>
    AppLanguage.isArabic ? translated : translated.toLowerCase();

/// The English / العربية switch for the top bar.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key});

  @override
  Widget build(BuildContext context) {
    final ar = AppLanguage.isArabic;
    return TextButton.icon(
      icon: const Icon(Icons.translate),
      label: Text(ar ? 'English' : 'العربية'),
      onPressed: () => AppLanguage.set(ar ? 'en' : 'ar'),
    );
  }
}
