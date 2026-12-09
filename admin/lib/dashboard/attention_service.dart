import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/crud/format.dart';
import '../core/i18n.dart';

/// "Needs attention" alerts and the small charts of the Overview page.
/// Everything is read-only. A query that fails (table missing, no access)
/// just drops its alert or chart; the rest still shows.

enum AlertLevel { critical, warning, info }

class DashAlert {
  final AlertLevel level;
  final String title;
  final String detail;

  /// Section to open (a key of the side menu).
  final String section;
  const DashAlert(this.level, this.title, this.detail, this.section);
}

/// One month bucket for the charts.
class MonthPoint {
  final DateTime month;
  num moneyIn = 0, moneyOut = 0;
  int complaints = 0, transactions = 0;
  MonthPoint(this.month);
}

class AttentionData {
  final List<DashAlert> alerts;
  final List<MonthPoint> months; // last 6 months, oldest first
  final Map<String, int> complaintsByStatus;
  final String chartCurrency;
  const AttentionData(
    this.alerts,
    this.months,
    this.complaintsByStatus,
    this.chartCurrency,
  );
}

/// Arabic template when Arabic is on; otherwise the English sentence
/// (which keeps its proper plural: "1 bill" / "3 bills").
String ar(String key, Map<String, Object?> args, String english) =>
    AppLanguage.isArabic ? tr(key, args) : english;

class AttentionService {
  static SupabaseClient get _c => Supabase.instance.client;

  static Future<T?> _try<T>(Future<T> f) async {
    try {
      return await f;
    } catch (_) {
      return null;
    }
  }

  static String _plural(int n, String one, [String? many]) =>
      '$n ${n == 1 ? one : (many ?? '${one}s')}';

  static String _money(Map<String, num> m) => m.entries
      .where((e) => e.value > 0)
      .map((e) => ltr('${groupDigits(e.value)} ${e.key}'))
      .join(' · ');

  static Future<AttentionData> load() async {
    final now = DateTime.now();
    final today = fmtDate(now);
    final in30 = fmtDate(now.add(const Duration(days: 30)));
    final weekAgo = now
        .subtract(const Duration(days: 7))
        .toUtc()
        .toIso8601String();
    final monthStart = DateTime(now.year, now.month);
    final monthEnd = DateTime(now.year, now.month + 1, 0);
    final chartStart = DateTime(now.year, now.month - 5);

    Future<int?> count(
      String table,
      PostgrestFilterBuilder<int> Function(PostgrestFilterBuilder<int>) f,
    ) => _try(f(_c.from(table).count(CountOption.exact)));

    final r = await Future.wait<Object?>([
      // 0 money still owed that is overdue (bills + yearly fees without a bill)
      _try(_c.from('finance_receivables').select()),
      // 1 overdue bills
      count(
        'invoices',
        (q) => q
            .inFilter('status', ['unpaid', 'partially_paid'])
            .lt('due_date', today),
      ),
      // 2 complaints waiting > 7 days
      count(
        'complaints',
        (q) => q
            .inFilter('status', ['pending', 'reviewing'])
            .lt('created_at', weekAgo),
      ),
      // 3 transactions waiting > 7 days
      count(
        'citizen_transactions',
        (q) => q
            .inFilter('status', ['pending', 'processing'])
            .lt('created_at', weekAgo),
      ),
      // 4 approved papers not handed over
      count('citizen_transactions', (q) => q.eq('status', 'approved')),
      // 5 contracts ending within 30 days
      count(
        'rental_contracts',
        (q) => q
            .eq('status', 'active')
            .gte('end_date', today)
            .lte('end_date', in30),
      ),
      // 6 contracts past their end date, still "active"
      count(
        'rental_contracts',
        (q) => q.eq('status', 'active').lt('end_date', today),
      ),
      // 7 active contracts running this month
      _try(
        _c
            .from('rental_contracts')
            .select('id')
            .eq('status', 'active')
            .lte('start_date', fmtDate(monthEnd))
            .gte('end_date', fmtDate(monthStart)),
      ),
      // 8 rent bills of this month
      _try(
        _c
            .from('invoices')
            .select('rental_contract_id')
            .not('rental_contract_id', 'is', null)
            .neq('status', 'cancelled')
            .gte('due_date', fmtDate(monthStart))
            .lte('due_date', fmtDate(monthEnd)),
      ),
      // 9 active employees with a salary
      _try(
        _c
            .from('employees')
            .select('id')
            .eq('status', 'active')
            .gt('salary', 0),
      ),
      // 10 salary rows of this month
      _try(
        _c
            .from('monthly_salaries')
            .select('employee_ref')
            .eq('salary_year', now.year)
            .eq('salary_month', now.month),
      ),
      // 11 unpaid salaries of earlier months
      count(
        'monthly_salaries',
        (q) => q
            .eq('payment_status', 'pending')
            .or(
              'salary_year.lt.${now.year},'
              'and(salary_year.eq.${now.year},salary_month.lt.${now.month})',
            ),
      ),
      // 12 appointments today
      count(
        'pen_appointments',
        (q) => q.eq('appointment_date', today).inFilter('status', [
          'pending',
          'confirmed',
        ]),
      ),
      // 13 overdue tasks
      count(
        'tasks',
        (q) => q
            .inFilter('status', ['pending', 'in_progress'])
            .lt('due_date', today),
      ),
      // 14 money in / out per month
      _try(
        _c.from('finance_cash_flow').select().gte('month', fmtDate(chartStart)),
      ),
      // 15 new complaints / transactions per month (last 6 months) and all
      // complaints by status - counted in the database
      // (21_overview_summary.sql), so they are right whatever the number
      // of rows (a request returns at most 1,000 rows)
      _try(
        _c.rpc(
          'overview_activity',
          params: {
            'p_from': fmtDate(chartStart),
            'p_utc_offset_minutes': now.timeZoneOffset.inMinutes,
          },
        ),
      ),
      // 16 account requests waiting for the admin
      count('account_requests', (q) => q.eq('status', 'pending')),
      // 17 payment proofs (OMT / Whish receipts) waiting for the admin
      count('payment_proofs', (q) => q.eq('status', 'pending')),
      // 18 papers requested in the app, not started yet
      count(
        'citizen_transactions',
        (q) => q.eq('status', 'pending').eq('requested_in_app', true),
      ),
    ]);

    int n(int i) => (r[i] as int?) ?? 0;
    List<Map<String, dynamic>> rows(int i) =>
        (r[i] as List?)?.cast<Map<String, dynamic>>() ?? const [];

    // ------------------------------------------------------------ alerts
    final alerts = <DashAlert>[];
    final overdueMoney = <String, num>{
      for (final x in rows(0)) '${x['currency']}': toNum(x['overdue']) ?? 0,
    };
    if (n(1) > 0 || _money(overdueMoney).isNotEmpty) {
      alerts.add(
        DashAlert(
          AlertLevel.critical,
          ar(
            'Overdue money: {amount}',
            {
              'amount': _money(overdueMoney).isEmpty
                  ? '—'
                  : _money(overdueMoney),
            },
            'Overdue money: ${_money(overdueMoney).isEmpty ? '—' : _money(overdueMoney)}',
          ),
          ar(
            '{n} bill(s) past the due date (plus yearly fees without a bill)',
            {'n': n(1)},
            '${_plural(n(1), 'bill')} past the due date (plus yearly fees without a bill)',
          ),
          'invoices',
        ),
      );
    }
    if (n(2) > 0) {
      alerts.add(
        DashAlert(
          AlertLevel.warning,
          ar(
            '{n} complaint(s) waiting more than 7 days',
            {'n': n(2)},
            '${_plural(n(2), 'complaint')} waiting more than 7 days',
          ),
          'Still pending or under review',
          'complaints',
        ),
      );
    }
    if (n(3) > 0) {
      alerts.add(
        DashAlert(
          AlertLevel.warning,
          ar(
            '{n} transaction(s) waiting more than 7 days',
            {'n': n(3)},
            '${_plural(n(3), 'transaction')} waiting more than 7 days',
          ),
          'Still pending or being processed',
          'citizen_transactions',
        ),
      );
    }
    if (n(6) > 0) {
      alerts.add(
        DashAlert(
          AlertLevel.warning,
          ar(
            '{n} rent contract(s) past the end date but still active',
            {'n': n(6)},
            '${_plural(n(6), 'rent contract')} past the end date but still active',
          ),
          'Renew them or mark them expired',
          'rental_contracts',
        ),
      );
    }
    if (n(11) > 0) {
      alerts.add(
        DashAlert(
          AlertLevel.warning,
          ar(
            '{n} salary(ies) of earlier months not paid',
            {'n': n(11)},
            '${_plural(n(11), 'salary', 'salaries')} of earlier months not paid',
          ),
          'Status still "pending"',
          'monthly_salaries',
        ),
      );
    }
    if (n(13) > 0) {
      alerts.add(
        DashAlert(
          AlertLevel.warning,
          ar('{n} task(s) overdue', {
            'n': n(13),
          }, '${_plural(n(13), 'task')} overdue'),
          'Past the due date and not completed',
          'tasks',
        ),
      );
    }
    if (n(5) > 0) {
      alerts.add(
        DashAlert(
          AlertLevel.info,
          ar(
            '{n} rent contract(s) ending within 30 days',
            {'n': n(5)},
            '${_plural(n(5), 'rent contract')} ending within 30 days',
          ),
          'Plan the renewal with the tenant',
          'rental_contracts',
        ),
      );
    }
    final running = {for (final x in rows(7)) x['id']};
    final billed = {for (final x in rows(8)) x['rental_contract_id']};
    final missingRent = running.difference(billed).length;
    if (r[7] != null && r[8] != null && missingRent > 0) {
      alerts.add(
        DashAlert(
          AlertLevel.info,
          ar(
            'Rent bills of {month}: {n} contract(s) not billed yet',
            {'month': _monthName(now.month), 'n': missingRent},
            'Rent bills of ${_monthName(now.month)}: ${_plural(missingRent, 'contract')} not billed yet',
          ),
          'Use "Generate rent bills" on Rental contracts',
          'rental_contracts',
        ),
      );
    }
    final emps = {for (final x in rows(9)) x['id']};
    final paidRows = {for (final x in rows(10)) x['employee_ref']};
    final missingSal = emps.difference(paidRows).length;
    if (r[9] != null && r[10] != null && missingSal > 0) {
      alerts.add(
        DashAlert(
          AlertLevel.info,
          ar(
            'Salaries of {month}: {n} employee(s) without a salary row',
            {'month': _monthName(now.month), 'n': missingSal},
            'Salaries of ${_monthName(now.month)}: ${_plural(missingSal, 'employee')} without a salary row',
          ),
          'Use "Generate salaries" on Salaries',
          'monthly_salaries',
        ),
      );
    }
    if (n(4) > 0) {
      alerts.add(
        DashAlert(
          AlertLevel.info,
          ar(
            '{n} approved paper(s) ready to hand over',
            {'n': n(4)},
            '${_plural(n(4), 'approved paper')} ready to hand over',
          ),
          'Mark them completed when the citizen collects them',
          'citizen_transactions',
        ),
      );
    }
    if (n(16) > 0) {
      alerts.add(
        DashAlert(
          AlertLevel.info,
          ar(
            '{n} account request(s) waiting for review',
            {'n': n(16)},
            '${_plural(n(16), 'account request')} waiting for review',
          ),
          'Check who they are, then link them to their citizen record',
          'account_requests',
        ),
      );
    }
    if (n(17) > 0) {
      alerts.add(
        DashAlert(
          AlertLevel.warning,
          ar(
            '{n} payment proof(s) waiting for review',
            {'n': n(17)},
            '${_plural(n(17), 'payment proof')} waiting for review',
          ),
          'Compare each receipt photo with the money that arrived',
          'payment_proofs',
        ),
      );
    }
    if (n(18) > 0) {
      alerts.add(
        DashAlert(
          AlertLevel.warning,
          ar(
            '{n} paper request(s) from the app waiting',
            {'n': n(18)},
            '${_plural(n(18), 'paper request')} from the app waiting',
          ),
          'Start them (Processing) or reject them with a reason',
          'citizen_transactions',
        ),
      );
    }
    if (n(12) > 0) {
      alerts.add(
        DashAlert(
          AlertLevel.info,
          ar('{n} appointment(s) today', {
            'n': n(12),
          }, '${_plural(n(12), 'appointment')} today'),
          'Pending or confirmed',
          'pen_appointments',
        ),
      );
    }

    // ------------------------------------------------------------ charts
    final months = [
      for (var i = 0; i < 6; i++)
        MonthPoint(DateTime(now.year, now.month - 5 + i)),
    ];
    MonthPoint? bucket(DateTime d) {
      for (final m in months) {
        if (m.month.year == d.year && m.month.month == d.month) return m;
      }
      return null;
    }

    // the chart shows one currency: USD unless there is only LBP
    final flow = rows(14);
    final currencies = {for (final x in flow) '${x['currency']}'};
    final cur = currencies.contains('USD') || currencies.isEmpty
        ? 'USD'
        : currencies.first;
    for (final x in flow.where((x) => x['currency'] == cur)) {
      final d = DateTime.tryParse('${x['month']}');
      final m = d == null ? null : bucket(d);
      if (m == null) continue;
      m.moneyIn += toNum(x['money_in']) ?? 0;
      m.moneyOut +=
          (toNum(x['salaries_out']) ?? 0) + (toNum(x['suppliers_out']) ?? 0);
    }
    final activity = r[15] is Map
        ? Map<String, dynamic>.from(r[15] as Map)
        : const <String, dynamic>{};
    List<Map> perMonth(String key) =>
        (activity[key] as List?)?.whereType<Map>().toList() ?? const [];
    for (final x in perMonth('complaints_by_month')) {
      final d = DateTime.tryParse('${x['month']}');
      final m = d == null ? null : bucket(d);
      if (m != null) m.complaints += (toNum(x['n']) ?? 0).toInt();
    }
    for (final x in perMonth('transactions_by_month')) {
      final d = DateTime.tryParse('${x['month']}');
      final m = d == null ? null : bucket(d);
      if (m != null) m.transactions += (toNum(x['n']) ?? 0).toInt();
    }
    final byStatus = <String, int>{
      for (final s in const [
        'pending',
        'reviewing',
        'in_progress',
        'resolved',
        'rejected',
      ])
        s: 0,
    };
    final statusCounts = activity['complaints_by_status'];
    if (statusCounts is Map) {
      for (final e in statusCounts.entries) {
        final s = '${e.key}';
        byStatus[s] = (byStatus[s] ?? 0) + (toNum(e.value) ?? 0).toInt();
      }
    }

    return AttentionData(alerts, months, byStatus, cur);
  }
}

String _monthName(int m) => tr(
  const [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ][m - 1],
);

String shortMonth(DateTime d) => tr(
  const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ][d.month - 1],
);
