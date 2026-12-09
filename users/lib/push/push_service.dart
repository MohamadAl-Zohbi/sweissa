import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../notifications/notification_service.dart';

/// Firebase web settings. These values are PUBLIC (they are in every
/// Firebase web app); give them when building:
///   --dart-define=FIREBASE_API_KEY=... --dart-define=FIREBASE_APP_ID=...
///   --dart-define=FIREBASE_SENDER_ID=... --dart-define=FIREBASE_PROJECT_ID=...
///   --dart-define=FIREBASE_VAPID_KEY=...
/// The same values go into web/firebase-config.js (for the service worker).
/// Not given = push is off and the app works as before.
class FirebaseConfig {
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const vapidKey = String.fromEnvironment('FIREBASE_VAPID_KEY');

  static bool get isSet =>
      apiKey.isNotEmpty &&
      appId.isNotEmpty &&
      senderId.isNotEmpty &&
      projectId.isNotEmpty &&
      (!kIsWeb || vapidKey.isNotEmpty);
}

/// What the "notifications on this phone" switch can show.
enum PushState {
  /// Firebase is not set up in this build: the switch is hidden.
  off,

  /// This browser cannot get notifications (e.g. iPhone Safari without
  /// "Add to Home Screen").
  unsupported,

  /// The person blocked notifications for this site in the browser.
  blocked,

  /// Can be turned on.
  available,

  /// Turned on: this device gets notifications.
  enabled,
}

// The token API (getToken / deleteToken / onTokenRefresh) is marked
// deprecated in firebase_messaging 17 in favour of register() (Firebase
// Installation IDs, "direct send"). It still works and is what the Edge
// Function send-push sends to (FCM HTTP v1 "token"); move together later.
// ignore_for_file: deprecated_member_use

/// Push notifications on this device (supabase/33_push.sql + the Edge
/// Function send-push). The device's Firebase token is saved for the
/// logged-in account with the app language, so the text arrives in Arabic
/// or English.
class PushService {
  static const _prefToken = 'push_token';
  static bool _ready = false;
  static final state = ValueNotifier<PushState>(PushState.off);

  static SupabaseClient get _c => Supabase.instance.client;

  static String get _platform => kIsWeb
      ? 'web'
      : switch (defaultTargetPlatform) {
          TargetPlatform.iOS => 'ios',
          _ => 'android',
        };

  /// Call once at start. Never throws.
  static Future<void> init() async {
    if (!FirebaseConfig.isSet) return;
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: FirebaseConfig.apiKey,
          appId: FirebaseConfig.appId,
          messagingSenderId: FirebaseConfig.senderId,
          projectId: FirebaseConfig.projectId,
        ),
      );
      _ready = true;
      // the app is open: the list / the red counter update
      FirebaseMessaging.onMessage.listen(
        (_) => NotificationService.refreshUnread(),
      );
      FirebaseMessaging.instance.onTokenRefresh.listen((t) async {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getString(_prefToken) == null) return;
        await prefs.setString(_prefToken, t);
        await _register(t, prefs.getString('app_language') ?? 'ar');
      });
    } catch (_) {
      _ready = false;
    }
    await refreshState();
  }

  /// Works out what the switch shows.
  static Future<void> refreshState() async {
    if (!_ready) {
      state.value = PushState.off;
      return;
    }
    try {
      if (!await FirebaseMessaging.instance.isSupported()) {
        state.value = PushState.unsupported;
        return;
      }
      final settings = await FirebaseMessaging.instance
          .getNotificationSettings();
      final prefs = await SharedPreferences.getInstance();
      final on = prefs.getString(_prefToken) != null;
      state.value = settings.authorizationStatus == AuthorizationStatus.denied
          ? PushState.blocked
          : on && _c.auth.currentUser != null
          ? PushState.enabled
          : PushState.available;
    } catch (_) {
      state.value = PushState.unsupported;
    }
  }

  static Future<void> _register(String token, String lang) => _c.rpc(
    'register_push_device',
    params: {'p_token': token, 'p_platform': _platform, 'p_lang': lang},
  );

  /// Asks the browser / phone for permission and saves this device.
  /// Returns false when it could not be turned on.
  static Future<bool> enable(String lang) async {
    if (!_ready || _c.auth.currentUser == null) return false;
    try {
      final perm = await FirebaseMessaging.instance.requestPermission();
      if (perm.authorizationStatus == AuthorizationStatus.denied) {
        state.value = PushState.blocked;
        return false;
      }
      final token = await FirebaseMessaging.instance.getToken(
        vapidKey: kIsWeb ? FirebaseConfig.vapidKey : null,
      );
      if (token == null) return false;
      await _register(token, lang);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefToken, token);
      state.value = PushState.enabled;
      return true;
    } catch (_) {
      await refreshState();
      return false;
    }
  }

  /// Stops notifications on this device (switch off, or logout).
  static Future<void> disable() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(_prefToken);
      await prefs.remove(_prefToken);
      if (token != null && _c.auth.currentUser != null) {
        await _c.rpc('unregister_push_device', params: {'p_token': token});
      }
      if (_ready) await FirebaseMessaging.instance.deleteToken();
    } catch (_) {
      // offline: the server forgets the device when Firebase says it is gone
    }
    await refreshState();
  }

  /// After login / app start / language change: keeps the saved device
  /// up to date (new token, app language).
  static Future<void> sync(String lang) async {
    if (!_ready || _c.auth.currentUser == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_prefToken) == null) return;
      final token = await FirebaseMessaging.instance.getToken(
        vapidKey: kIsWeb ? FirebaseConfig.vapidKey : null,
      );
      if (token == null) return;
      await prefs.setString(_prefToken, token);
      await _register(token, lang);
    } catch (_) {}
    await refreshState();
  }
}
