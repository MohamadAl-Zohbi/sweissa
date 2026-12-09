import 'package:intl_phone_field/countries.dart';

/// Shows a stored phone number in one readable form: "+961 71 009 191".
/// Only for display - the stored value is never changed.
///
/// Numbers are read with the same rules as logins on the server
/// (login_phone in supabase/23_account_phones.sql):
///   "+..." or "00..."       -> already international
///   10 digits or more       -> international ("96171009191", "447700900123")
///   leading 0               -> Lebanese ("03 111 222" -> +961 3 111 222)
///   anything else           -> Lebanese ("71000010"  -> +961 71 000 010)
///
/// Too short to be a phone number (under 7 digits), or no digits at all:
/// returned as it was stored.
String formatPhone(Object? stored) {
  final raw = '${stored ?? ''}'.trim();
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length < 7) return raw;

  final String intl;
  if (raw.startsWith('+')) {
    intl = digits;
  } else if (digits.startsWith('00')) {
    intl = digits.substring(2);
  } else if (digits.length >= 10) {
    intl = digits;
  } else if (digits.startsWith('0')) {
    intl = '961${digits.substring(1)}';
  } else {
    intl = '961$digits';
  }

  for (final code in _longestCodeFirst) {
    if (intl.startsWith(code) && intl.length > code.length) {
      final national = intl.substring(code.length);
      return '+$code ${_group(national, lebanon: code == '961')}';
    }
  }
  return '+${_group(intl)}';
}

// "1684" (American Samoa) must be tried before "1" (USA)
final List<String> _longestCodeFirst =
    countries.map((c) => c.dialCode).toSet().toList()
      ..sort((a, b) => b.length.compareTo(a.length));

/// Lebanon: "3 111 222" (7 digits) and "71 009 191" (8 digits).
/// Others: groups of 3, a short group first ("12 345 678") or a group of 4
/// last ("770 090 0123").
String _group(String d, {bool lebanon = false}) {
  if (lebanon && (d.length == 7 || d.length == 8)) {
    final head = d.length - 6;
    return '${d.substring(0, head)} ${d.substring(head, head + 3)} '
        '${d.substring(head + 3)}';
  }
  if (d.length <= 4) return d;
  final parts = <String>[];
  var i = 0;
  if (d.length % 3 == 2) {
    parts.add(d.substring(0, 2));
    i = 2;
  }
  final lastFour = d.length % 3 == 1;
  final end = lastFour ? d.length - 4 : d.length;
  for (; i < end; i += 3) {
    parts.add(d.substring(i, i + 3));
  }
  if (lastFour) parts.add(d.substring(d.length - 4));
  return parts.join(' ');
}
