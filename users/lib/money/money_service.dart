import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_service.dart';

typedef DbRow = Map<String, dynamic>;

num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;

/// Why the citizen sees no money data.
enum MoneyBlock {
  /// The temporary password from the admin was not changed yet.
  mustChangePassword,

  /// The account is not linked to a citizen record (or the record is
  /// archived / the account is waiting for the admin).
  notLinked,
}

/// Money of ONE currency (USD and LBP are never added together).
class MoneyTotals {
  num billed = 0, paid = 0, owed = 0, overdue = 0;
}

/// The logged-in citizen's bills, payments and fees.
///
/// The database only ever returns the citizen's OWN rows (and the fees of
/// the household they are the head of): see the "Citizens read own ..."
/// rules in supabase/15_finance.sql. Read-only: nothing can be changed here.
/// The totals use the same rules as the admin app's Money box.
class MyMoney {
  final List<DbRow> bills; // newest first
  final List<DbRow> payments; // newest first
  final List<DbRow> fees; // newest first
  final MoneyBlock? blocked;

  MyMoney(this.bills, this.payments, this.fees, {this.blocked});

  static SupabaseClient get _c => Supabase.instance.client;

  static Future<MyMoney> load() async {
    // the database answers "which citizen am I?" (null = not ready)
    final citizenId = await _c.rpc('my_citizen_id');
    if (citizenId == null) {
      final mustChange = await AuthService.mustChangePassword();
      return MyMoney(
        const [],
        const [],
        const [],
        blocked: mustChange
            ? MoneyBlock.mustChangePassword
            : MoneyBlock.notLinked,
      );
    }
    final r = await Future.wait<List<DbRow>>([
      _c
          .from('invoices')
          .select()
          .order('invoice_date', ascending: false)
          .order('created_at', ascending: false),
      _c.from('payments').select().order('payment_date', ascending: false),
      _c
          .from('annual_fees')
          .select()
          .order('fiscal_year', ascending: false)
          .order('fee_month', ascending: false, nullsFirst: true),
    ]);
    return MyMoney(r[0], r[1], r[2]);
  }

  /// Lines and payments of one bill (for its detail page).
  static Future<(List<DbRow>, List<DbRow>)> billDetails(Object billId) async {
    final r = await Future.wait<List<DbRow>>([
      _c.from('invoice_items').select().eq('invoice_id', billId),
      _c
          .from('payments')
          .select()
          .eq('invoice_id', billId)
          .order('payment_date', ascending: false),
    ]);
    return (r[0], r[1]);
  }

  /// Fees still owed that have no open bill yet (they are owed too).
  List<DbRow> get unbilledFees {
    final billed = {
      for (final b in bills)
        if (b['annual_fee_id'] != null && b['status'] != 'cancelled')
          b['annual_fee_id'],
    };
    return fees
        .where(
          (f) =>
              (f['status'] == 'unpaid' || f['status'] == 'partially_paid') &&
              !billed.contains(f['id']),
        )
        .toList();
  }

  /// Per currency, sorted (USD first).
  Map<String, MoneyTotals> get totals {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final out = <String, MoneyTotals>{};
    MoneyTotals t(Object? cur) =>
        out.putIfAbsent('${cur ?? 'USD'}', MoneyTotals.new);
    for (final b in bills.where((b) => b['status'] != 'cancelled')) {
      final x = t(b['currency']);
      final left = _n(b['total_amount']) - _n(b['paid_amount']);
      x.billed += _n(b['total_amount']);
      x.paid += _n(b['paid_amount']);
      x.owed += left;
      if (left > 0 && '${b['due_date'] ?? '9999'}'.compareTo(today) < 0) {
        x.overdue += left;
      }
    }
    for (final f in unbilledFees) {
      final x = t(f['currency']);
      final left = _n(f['amount']) - _n(f['paid_amount']);
      x.owed += left;
      if (left > 0 && '${f['due_date'] ?? '9999'}'.compareTo(today) < 0) {
        x.overdue += left;
      }
    }
    int rank(String c) => c == 'USD' ? 0 : 1;
    return Map.fromEntries(
      out.entries.toList()..sort(
        (a, b) => rank(a.key) != rank(b.key)
            ? rank(a.key).compareTo(rank(b.key))
            : a.key.compareTo(b.key),
      ),
    );
  }
}
