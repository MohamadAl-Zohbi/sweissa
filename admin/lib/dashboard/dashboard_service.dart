import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/crud/format.dart';

typedef _CountFilter =
    PostgrestFilterBuilder<int> Function(PostgrestFilterBuilder<int> q);

/// Everything shown on the Overview page. A number is null when it could
/// not be loaded (table missing, no access…), so one problem does not hide
/// the rest.
class OverviewData {
  final Map<String, int?> counts;

  /// Unpaid invoice money per currency, e.g. {'USD': 1200, 'LBP': 5000000}.
  final Map<String, num> outstanding;
  final List<Map<String, dynamic>> pendingComplaints;
  final List<Map<String, dynamic>> upcomingAppointments;
  final List<Map<String, dynamic>> overdueTasks;

  const OverviewData({
    required this.counts,
    required this.outstanding,
    required this.pendingComplaints,
    required this.upcomingAppointments,
    required this.overdueTasks,
  });
}

class DashboardService {
  static SupabaseClient get _c => Supabase.instance.client;

  static Future<int?> _count(String table, [_CountFilter? filter]) async {
    try {
      var q = _c.from(table).count(CountOption.exact);
      if (filter != null) q = filter(q);
      return await q;
    } catch (_) {
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>> _safe(
    Future<List<Map<String, dynamic>>> f,
  ) async {
    try {
      return await f;
    } catch (_) {
      return const [];
    }
  }

  /// Money still owed on open bills, per currency - added up in the
  /// database (21_overview_summary.sql), so it is right whatever the
  /// number of bills (a request returns at most 1,000 rows).
  static Future<Map<String, num>> _outstanding() async {
    try {
      final rows = await _c.rpc('overview_owed') as List;
      return {
        for (final r in rows)
          '${r['currency'] ?? ''}': toNum(r['amount']) ?? 0,
      };
    } catch (_) {
      return const {};
    }
  }

  static Future<OverviewData> load() async {
    final today = fmtDate(DateTime.now());
    // status values as allowed by the live database
    const openTasks = ['pending', 'in_progress'];
    const unpaid = ['unpaid', 'partially_paid'];
    const upcoming = ['pending', 'confirmed'];

    final keys = <String, Future<int?>>{
      'citizens': _count('citizens', (q) => q.isFilter('archived_at', null)),
      'households': _count('households'),
      'users': _count('profiles'),
      'employees': _count('employees', (q) => q.eq('status', 'active')),
      'complaints': _count('complaints', (q) => q.eq('status', 'pending')),
      'transactions': _count(
        'citizen_transactions',
        (q) => q.inFilter('status', ['pending', 'processing', 'approved']),
      ),
      'appointments': _count(
        'pen_appointments',
        (q) => q.inFilter('status', upcoming).gte('appointment_date', today),
      ),
      'suggestions': _count(
        'citizen_suggestions',
        (q) => q.eq('status', 'open'),
      ),
      'invoices': _count('invoices', (q) => q.inFilter('status', unpaid)),
      'fees': _count('annual_fees', (q) => q.inFilter('status', unpaid)),
      'works': _count('internal_works', (q) => q.eq('status', 'in_progress')),
      'tasks': _count('tasks', (q) => q.inFilter('status', openTasks)),
      'overdue': _count(
        'tasks',
        (q) => q.inFilter('status', openTasks).lt('due_date', today),
      ),
      'polls': _count('polls', (q) => q.eq('status', 'open')),
      'contracts': _count('rental_contracts', (q) => q.eq('status', 'active')),
    };

    final countsF = Future.wait(keys.values);
    final outstandingF = _outstanding();
    final complaintsF = _safe(
      _c
          .from('complaints')
          .select('id, title, category, created_at')
          .eq('status', 'pending')
          .order('created_at', ascending: false)
          .limit(6),
    );
    final appointmentsF = _safe(
      _c
          .from('pen_appointments')
          .select('id, subject, appointment_date, appointment_time')
          .inFilter('status', upcoming)
          .gte('appointment_date', today)
          .order('appointment_date')
          .limit(6),
    );
    final overdueF = _safe(
      _c
          .from('tasks')
          .select('id, title, due_date, priority')
          .inFilter('status', openTasks)
          .lt('due_date', today)
          .order('due_date')
          .limit(6),
    );

    final values = await countsF;
    final counts = Map.fromIterables(keys.keys, values);
    if (values.every((v) => v == null)) throw 'Could not reach the database.';

    return OverviewData(
      counts: counts,
      outstanding: await outstandingF,
      pendingComplaints: await complaintsF,
      upcomingAppointments: await appointmentsF,
      overdueTasks: await overdueF,
    );
  }
}
