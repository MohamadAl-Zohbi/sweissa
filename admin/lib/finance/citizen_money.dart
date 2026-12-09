import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/crud/crud_service.dart';
import '../core/crud/format.dart';
import '../core/crud/record_detail_page.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';
import 'finance_actions.dart';
import 'finance_pdf.dart';
import '../core/i18n.dart';
import '../core/one_at_a_time.dart';
import '../core/error_text.dart';
import '../core/app_theme.dart';

/// "Money" box on a citizen's page: what the citizen owes (per currency),
/// the open bills with "Receive payment", yearly fees not billed yet, the
/// latest payments, and the account statement PDF.
///
/// Bills of the citizen = invoices.citizen_id. Yearly fees = the citizen's
/// own fees and the fees of households the citizen is head of (the same
/// rule the citizen app uses to show fees).
class CitizenMoneyCard extends StatefulWidget {
  final DbRow citizen;
  final VoidCallback onChanged;
  const CitizenMoneyCard({
    super.key,
    required this.citizen,
    required this.onChanged,
  });

  @override
  State<CitizenMoneyCard> createState() => _CitizenMoneyCardState();
}

/// Money of one currency.
class MoneyTotals {
  num billed = 0, paid = 0, owed = 0, overdue = 0, notBilled = 0;
}

class _CitizenMoneyCardState extends State<CitizenMoneyCard> {
  CitizenAccount? _a;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final a = await CitizenAccount.load(widget.citizen['id']);
      if (mounted) setState(() => _a = a);
    } catch (e) {
      if (mounted) setState(() => _error = CrudService.friendlyError(e));
    }
  }

  Future<void> _open(String resourceKey, Object id) async {
    final r = ResourceRegistry.byKey[resourceKey];
    if (r == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RecordDetailPage(resource: r, id: id),
      ),
    );
    widget.onChanged();
  }

  Future<void> _pay(DbRow bill) async {
    final p = await receivePayment(context, bill);
    if (p == null || !mounted) return;
    widget.onChanged();
    await showPaymentRecorded(context, p);
  }

  @override
  Widget build(BuildContext context) {
    final a = _a;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 18,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  tr('Money'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                PdfButtons(
                  printLabel: 'Print statement',
                  makePdf: () => buildStatementPdf(widget.citizen['id']),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_error != null)
              ErrorText(_error!)
            else if (a == null)
              const LinearProgressIndicator()
            else ...[
              _summary(a),
              const SizedBox(height: 16),
              _openBills(a),
              if (a.unbilledFees.isNotEmpty) ...[
                const SizedBox(height: 16),
                _unbilledFees(a),
              ],
              const SizedBox(height: 16),
              _lastPayments(a),
            ],
          ],
        ),
      ),
    );
  }

  Widget _summary(CitizenAccount a) {
    if (a.totals.isEmpty) {
      return Text(
        tr('No bills or fees for this citizen.'),
        style: TextStyle(color: Colors.grey),
      );
    }
    Widget figure(String label, String value, {Color? color}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr(label),
          style: const TextStyle(color: Colors.grey, fontSize: 12),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
    return Column(
      children: [
        for (final e in a.totals.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              spacing: 32,
              runSpacing: 8,
              children: [
                figure(
                  tr('Owes ({cur})', {'cur': e.key}),
                  money(e.value.owed, e.key),
                  color: e.value.owed > 0
                      ? Colors.orange.shade800
                      : Colors.green.shade700,
                ),
                figure(
                  'Overdue',
                  money(e.value.overdue, e.key),
                  color: e.value.overdue > 0 ? Colors.red.shade700 : null,
                ),
                figure('Billed', money(e.value.billed, e.key)),
                figure(
                  'Paid',
                  money(e.value.paid, e.key),
                  color: Colors.green.shade700,
                ),
                if (e.value.notBilled > 0)
                  figure(
                    'Fees not billed yet',
                    money(e.value.notBilled, e.key),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(tr(text), style: const TextStyle(fontWeight: FontWeight.w600)),
  );

  Widget _openBills(CitizenAccount a) {
    final today = fmtDate(DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(tr('Open bills ({n})', {'n': a.openBills.length})),
        if (a.openBills.isEmpty)
          const Text('Nothing to pay.', style: TextStyle(color: Colors.grey)),
        for (final b in a.openBills)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.receipt_long),
            title: Text(
              '${b['invoice_number']}'
              '${b['description'] != null ? ' · ${b['description']}' : ''}',
            ),
            subtitle: Text(
              '${tr('Left {left} of {total}', {'left': money(asNum(b['total_amount']) - asNum(b['paid_amount']), b['currency']), 'total': money(b['total_amount'], b['currency'])})}'
              '${b['due_date'] != null ? ' · ${tr('due {date}', {'date': ltr('${b['due_date']}')})}' : ''}'
              '${b['due_date'] != null && '${b['due_date']}'.compareTo(today) < 0 ? ' · ${tr('OVERDUE')}' : ''}',
              style: TextStyle(
                color:
                    b['due_date'] != null &&
                        '${b['due_date']}'.compareTo(today) < 0
                    ? Colors.red.shade700
                    : null,
              ),
            ),
            onTap: () => _open('invoices', b['id']),
            trailing: FilledButton.tonalIcon(
              icon: const Icon(Icons.payments, size: 18),
              label: Text(tr('Receive payment')),
              onPressed: () => oneAtATime(() => _pay(b)),
            ),
          ),
      ],
    );
  }

  Widget _unbilledFees(CitizenAccount a) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(tr('Fees without a bill ({n})', {'n': a.unbilledFees.length})),
        for (final f in a.unbilledFees)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_month),
            title: Text(feeTitle(f)),
            subtitle: Text(
              '${tr('Left {left}', {'left': money(asNum(f['amount']) - asNum(f['paid_amount']), f['currency'])})}'
              '${f['due_date'] != null ? ' · ${tr('due {date}', {'date': ltr('${f['due_date']}')})}' : ''}',
            ),
            trailing: OutlinedButton(
              onPressed: () => _open('annual_fees', f['id']),
              child: Text(tr('Open fee')),
            ),
          ),
      ],
    );
  }

  Widget _lastPayments(CitizenAccount a) {
    final shown = a.payments.take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(
          a.payments.length > 5
              ? tr('Latest payments (5 of {n})', {'n': a.payments.length})
              : tr('Latest payments'),
        ),
        if (shown.isEmpty)
          const Text('No payments yet.', style: TextStyle(color: Colors.grey)),
        for (final p in shown)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              p['cancelled_at'] != null ? Icons.block : Icons.check_circle,
              color: p['cancelled_at'] != null
                  ? Colors.red.shade700
                  : Colors.green.shade700,
            ),
            title: Text(
              '${p['receipt_number']} · ${money(p['amount'], p['currency'])}'
              '${p['cancelled_at'] != null ? ' · ${tr('cancelled')}' : ''}',
              style: TextStyle(
                decoration: p['cancelled_at'] != null
                    ? TextDecoration.lineThrough
                    : null,
              ),
            ),
            subtitle: Text(
              '${p['payment_date'] == null ? '' : fmtDateTime(DateTime.parse('${p['payment_date']}'))}'
              ' · ${pretty('${p['payment_method'] ?? ''}')}',
            ),
            onTap: () => _open('payments', p['id']),
            trailing: IconButton(
              tooltip: tr('Print receipt'),
              icon: const Icon(Icons.print),
              onPressed: () =>
                  printPdf(context, () => buildReceiptPdf(p['id'])),
            ),
          ),
      ],
    );
  }
}

/// Everything about a citizen's money, loaded once (also used by the PDF).
class CitizenAccount {
  final List<DbRow> bills; // all bills, newest first
  final List<DbRow> payments; // all payments, newest first
  final List<DbRow> fees; // own fees + fees of households they head
  CitizenAccount(this.bills, this.payments, this.fees);

  static SupabaseClient get _c => Supabase.instance.client;

  static Future<CitizenAccount> load(Object citizenId) async {
    final households = await _c
        .from('households')
        .select('id')
        .eq('head_of_household', citizenId);
    final hh = [for (final h in households) h['id']];
    final results = await Future.wait<List<Map<String, dynamic>>>([
      _c
          .from('invoices')
          .select()
          .eq('citizen_id', citizenId)
          .order('invoice_date', ascending: false),
      _c
          .from('payments')
          .select()
          .eq('citizen_id', citizenId)
          .order('payment_date', ascending: false),
      hh.isEmpty
          ? _c.from('annual_fees').select().eq('citizen_id', citizenId)
          : _c
                .from('annual_fees')
                .select()
                .or(
                  'citizen_id.eq.$citizenId,household_id.in.(${hh.join(',')})',
                ),
    ]);
    return CitizenAccount(
      [for (final r in results[0]) Map<String, dynamic>.from(r)],
      [for (final r in results[1]) Map<String, dynamic>.from(r)],
      [for (final r in results[2]) Map<String, dynamic>.from(r)],
    );
  }

  List<DbRow> get openBills => bills
      .where((b) => b['status'] == 'unpaid' || b['status'] == 'partially_paid')
      .toList();

  /// Yearly fees still owed that have no open bill (counted as owed too).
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

  /// Per currency (USD and LBP are never added together).
  Map<String, MoneyTotals> get totals {
    final today = fmtDate(DateTime.now());
    final out = <String, MoneyTotals>{};
    MoneyTotals t(Object? cur) =>
        out.putIfAbsent('${cur ?? 'USD'}', MoneyTotals.new);
    for (final b in bills.where((b) => b['status'] != 'cancelled')) {
      final x = t(b['currency']);
      final left = asNum(b['total_amount']) - asNum(b['paid_amount']);
      x.billed += asNum(b['total_amount']);
      x.paid += asNum(b['paid_amount']);
      x.owed += left;
      if (b['due_date'] != null && '${b['due_date']}'.compareTo(today) < 0) {
        x.overdue += left;
      }
    }
    for (final f in unbilledFees) {
      final x = t(f['currency']);
      final left = asNum(f['amount']) - asNum(f['paid_amount']);
      x.notBilled += left;
      x.owed += left;
      if (f['due_date'] != null && '${f['due_date']}'.compareTo(today) < 0) {
        x.overdue += left;
      }
    }
    return out;
  }
}
