import 'package:intl_phone_field/countries.dart';

export 'package:intl_phone_field/countries.dart' show Country;

/// Phone numbers typed with a country picker -> one international form:
/// digits only, country code first, no "+" or "00" (e.g. "96170123456").
/// This is the same form the database uses for logins (login_phone in
/// supabase/23_account_phones.sql), so Lebanese numbers give exactly the
/// same account as before the picker existed.
class PhoneNumbers {
  PhoneNumbers._();

  /// Lebanon is the default country.
  static const defaultCode = 'LB';

  /// All countries, Lebanon first, then by English name.
  static final List<Country> all = () {
    final list = [...countries]..sort((a, b) => a.name.compareTo(b.name));
    final lb = list.indexWhere((c) => c.code == defaultCode);
    if (lb > 0) list.insert(0, list.removeAt(lb));
    return list;
  }();

  // "1684" (American Samoa) must be tried before "1" (USA)
  static final List<Country> _longestCodeFirst = [...all]
    ..sort((a, b) => b.dialCode.length.compareTo(a.dialCode.length));

  static Country byCode(String? code) => all.firstWhere(
    (c) => c.code == code,
    orElse: () => all.firstWhere((c) => c.code == defaultCode),
  );

  static Country get lebanon => byCode(defaultCode);

  /// Usual length of a number without the country code and without the
  /// leading 0. The package's numbers are used, except where they are wrong
  /// for us (Lebanon: 3 123 456 has 7 digits, 70 123 456 has 8).
  static (int, int) nationalLength(Country c) =>
      c.code == 'LB' ? (7, 8) : (c.minLength, c.maxLength);

  /// What the person typed + the chosen country -> international digits.
  /// Returns '' when nothing was typed.
  ///
  ///   "03 123 456", Lebanon        -> 9613123456
  ///   "06 12 34 56 78", France     -> 33612345678   (leading 0 dropped)
  ///   "+44 7700 900123", any       -> 447700900123  (typed + wins)
  ///   "0044 7700 900123", any      -> 447700900123  (typed 00 wins)
  ///   "961 70 123 456", Lebanon    -> 96170123456   (code typed again)
  static String international(String typed, Country country) {
    final t = typed.trim();
    final digits = t.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    if (t.startsWith('+')) return digits;
    if (digits.startsWith('00')) return digits.substring(2);

    final national = digits.replaceFirst(RegExp(r'^0+'), '');
    final code = country.dialCode;
    // The country code typed again without "+": only when the number is too
    // long to be a local one AND what follows the code has a local length.
    final (min, max) = nationalLength(country);
    if (national.length > max && national.startsWith(code)) {
      final rest = national
          .substring(code.length)
          .replaceFirst(RegExp(r'^0+'), '');
      if (rest.length >= min && rest.length <= max) return '$code$rest';
    }
    return '$code$national';
  }

  /// The server accepts 10 to 15 digits (supabase/functions/signup).
  static bool looksValid(String international) =>
      international.length >= 10 && international.length <= 15;

  /// "33612345678" -> (France, "612345678"). Several countries share a code
  /// ("1": USA, Canada...): [preferred] wins when its code matches.
  static (Country, String) split(String international, {Country? preferred}) {
    final d = international.replaceAll(RegExp(r'[^0-9]'), '');
    if (preferred != null && d.startsWith(preferred.dialCode)) {
      return (preferred, d.substring(preferred.dialCode.length));
    }
    for (final c in _longestCodeFirst) {
      if (d.startsWith(c.dialCode)) return (c, d.substring(c.dialCode.length));
    }
    return (preferred ?? lebanon, d);
  }

  /// "96170123456" -> "+961 70123456" (for showing a number back).
  static String pretty(String international) {
    for (final c in _longestCodeFirst) {
      if (international.startsWith(c.dialCode)) {
        return '+${c.dialCode} ${international.substring(c.dialCode.length)}';
      }
    }
    return '+$international';
  }
}
