import 'dart:math';

import 'package:android_id/android_id.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A stable ID for this phone, used to lock an account to one device.
///
/// - Android: system Android ID (survives app reinstall).
/// - iOS:     identifierForVendor (changes only if the app is deleted
///            and no other app from you is installed).
/// - Web/other: random ID kept in local storage (per browser).
class DeviceIdentity {
  static const _key = 'device_id';
  static String? _cachedId;
  static String? _cachedName;

  static Future<String> id() async {
    if (_cachedId != null) return _cachedId!;

    String? id;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final androidId = await const AndroidId().getId();
        if (androidId != null && androidId.isNotEmpty) {
          id = 'android:$androidId';
        }
      } catch (_) {}
    }

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        final vendorId = (await DeviceInfoPlugin().iosInfo).identifierForVendor;
        if (vendorId != null && vendorId.isNotEmpty) id = 'ios:$vendorId';
      } catch (_) {}
    }

    id ??= await _storedRandomId();
    return _cachedId = id;
  }

  /// Readable name shown in the admin app, e.g. "Samsung SM-A515F".
  static Future<String> name() async {
    if (_cachedName != null) return _cachedName!;
    String name = 'Unknown device';
    try {
      final info = DeviceInfoPlugin();
      if (kIsWeb) {
        final web = await info.webBrowserInfo;
        name = 'Browser (${web.browserName.name})';
      } else {
        switch (defaultTargetPlatform) {
          case TargetPlatform.android:
            final a = await info.androidInfo;
            name = '${a.manufacturer} ${a.model}';
          case TargetPlatform.iOS:
            final i = await info.iosInfo;
            name = 'iPhone (${i.utsname.machine})';
          default:
            name = defaultTargetPlatform.name;
        }
      }
    } catch (_) {}
    return _cachedName = name;
  }

  static Future<String> _storedRandomId() async {
    final prefix = kIsWeb ? 'web' : defaultTargetPlatform.name;

    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_key);
    if (existing != null) return existing;
    final created = '$prefix:${_randomHex()}';
    await prefs.setString(_key, created);
    return created;
  }

  static String _randomHex([int bytes = 16]) {
    final r = Random.secure();
    return List.generate(
      bytes,
      (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}
