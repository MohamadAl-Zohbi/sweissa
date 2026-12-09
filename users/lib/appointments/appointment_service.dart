import 'package:supabase_flutter/supabase_flutter.dart';

typedef DbRow = Map<String, dynamic>;

enum AppointmentError {
  notVerified,
  tooMany,
  tooManyToday,
  badDay,
  badTime,
  cannotCancel,
  other,
}

class AppointmentFailure implements Exception {
  final AppointmentError error;
  const AppointmentFailure(this.error);
}

/// The verified citizen's appointments (29_citizen_appointments.sql). He
/// asks, the municipality confirms / moves / cancels, he may cancel his own.
/// Everything goes through database functions; the database checks the
/// rules (day, time, at most 3 upcoming, 5 requests a day).
class AppointmentService {
  static SupabaseClient get _c => Supabase.instance.client;

  /// Newest day first.
  static Future<List<DbRow>> mine() async {
    final rows = await _c.rpc('my_appointments') as List;
    return [for (final r in rows) Map<String, dynamic>.from(r as Map)];
  }

  static Future<void> request({
    required String subject,
    String? details,
    required DateTime day,
    required int hour,
    required int minute,
  }) => _run(
    () => _c.rpc(
      'request_appointment',
      params: {
        'p_subject': subject.trim(),
        'p_description': (details ?? '').trim().isEmpty
            ? null
            : details!.trim(),
        'p_date':
            '${day.year}-${'${day.month}'.padLeft(2, '0')}-${'${day.day}'.padLeft(2, '0')}',
        'p_time': '${'$hour'.padLeft(2, '0')}:${'$minute'.padLeft(2, '0')}',
      },
    ),
  );

  static Future<void> cancel(String id, String? reason) => _run(
    () => _c.rpc(
      'cancel_my_appointment',
      params: {
        'p_id': id,
        'p_reason': (reason ?? '').trim().isEmpty ? null : reason!.trim(),
      },
    ),
  );

  static Future<void> _run(Future<dynamic> Function() call) async {
    try {
      await call();
    } on PostgrestException catch (e) {
      final m = e.message;
      final err = m.contains('verified')
          ? AppointmentError.notVerified
          : m.contains('3 upcoming')
          ? AppointmentError.tooMany
          : m.contains('Too many appointment')
          ? AppointmentError.tooManyToday
          : m.contains('from tomorrow')
          ? AppointmentError.badDay
          : m.contains('07:00')
          ? AppointmentError.badTime
          : m.contains('cannot be cancelled')
          ? AppointmentError.cannotCancel
          : AppointmentError.other;
      throw AppointmentFailure(err);
    }
  }
}
