import 'package:supabase_flutter/supabase_flutter.dart';

class DashboardStats {
  final int users;
  final int citizens;
  final int pendingComplaints;
  final int pendingTransactions;

  const DashboardStats({
    required this.users,
    required this.citizens,
    required this.pendingComplaints,
    required this.pendingTransactions,
  });
}

class DashboardService {
  static SupabaseClient get _client => Supabase.instance.client;

  static Future<int> _count(String table, {String? column, Object? value}) {
    var query = _client.from(table).count(CountOption.exact);
    if (column != null) query = query.eq(column, value!);
    return query;
  }

  static Future<DashboardStats> loadStats() async {
    final results = await Future.wait([
      _count('profiles'),
      _count('citizens'),
      _count('complaints', column: 'status', value: 'pending'),
      _count('citizen_transactions', column: 'status', value: 'pending'),
    ]);
    return DashboardStats(
      users: results[0],
      citizens: results[1],
      pendingComplaints: results[2],
      pendingTransactions: results[3],
    );
  }
}
