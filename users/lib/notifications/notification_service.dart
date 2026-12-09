import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_service.dart';

typedef DbRow = Map<String, dynamic>;

/// In-app notifications (supabase/26_notifications.sql). The database
/// writes them; the app only reads the person's own and marks them read.
class NotificationService {
  static SupabaseClient get _c => Supabase.instance.client;

  /// Number of unread notifications (the red counter on the bell).
  /// Refreshed by [refreshUnread].
  static final unread = ValueNotifier<int>(0);

  static Future<void> refreshUnread() async {
    if (!AuthService.isLoggedIn) {
      unread.value = 0;
      return;
    }
    try {
      final rows = await _c
          .from('notifications')
          .select('id')
          .isFilter('read_at', null)
          .limit(100);
      unread.value = rows.length;
    } catch (_) {
      // offline: keep the last value
    }
  }

  /// Newest first (the last 100).
  static Future<List<DbRow>> latest() async => await _c
      .from('notifications')
      .select()
      .order('created_at', ascending: false)
      .order('id', ascending: false) // same moment: newest first
      .limit(100);

  static Future<void> markAllRead() async {
    try {
      await _c.rpc('mark_notifications_read');
    } catch (_) {}
    unread.value = 0;
  }
}
