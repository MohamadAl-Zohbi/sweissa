import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/crud/crud_service.dart';
import '../core/crud/format.dart';
import '../core/crud/record_detail_page.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';
import 'finance_pdf.dart';
import '../core/i18n.dart';
import '../core/one_at_a_time.dart';
import '../core/error_text.dart';

/// The money buttons on the detail pages of bills, payments and yearly
/// fees. All calculations and rules are in the database (15_finance.sql):
/// these screens only ask it to record a payment, cancel, reopen or exempt,
/// and show the database's error message if it refuses.

SupabaseClient get _c => Supabase.instance.client;

String money(Object? v, Object? currency) =>
    ltr('${groupDigits(asNum(v))} ${currency ?? 'USD'}');

const paymentMethods = [
  'cash',
  'omt',
  'whish',
  'bank_transfer',
  'check',
  'card',
  'other',
];

void _toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(text))));
}

/// Runs [action]; shows [done] or the database's reason for refusing.
Future<bool> _run(
  BuildContext context,
  Future<void> Function() action,
  String done,
) async {
  try {
    await action();
    if (context.mounted) _toast(context, done);
    return true;
  } catch (e) {
    if (context.mounted) _toast(context, CrudService.friendlyError(e));
    return false;
  }
}

/// Asks for a (required) reason. Returns null when the admin goes back.
Future<String?> askReason(
  BuildContext context, {
  required String title,
  required String message,
  required String confirm,
  String label = 'Reason',
}) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(tr(title)),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(message)),
              const SizedBox(height: 12),
              TextField(
                controller: c,
                autofocus: true,
                maxLines: 2,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: '${tr(label)} *',
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Go back')),
          ),
          FilledButton(
            onPressed: c.text.trim().isEmpty
                ? null
                : () => Navigator.pop(ctx, c.text.trim()),
            child: Text(tr(confirm)),
          ),
        ],
      ),
    ),
  );
}

// ===================================================================
// Receive payment / Mark as paid
// ===================================================================

/// Records a payment on [invoice]. With [payAll] the amount is fixed to
/// what is left ("Mark as paid"). Returns the new payment, or null.
Future<DbRow?> receivePayment(
  BuildContext context,
  DbRow invoice, {
  bool payAll = false,
}) {
  return showDialog<DbRow>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PaymentDialog(invoice: invoice, payAll: payAll),
  );
}

class _PaymentDialog extends StatefulWidget {
  final DbRow invoice;
  final bool payAll;
  const _PaymentDialog({required this.invoice, required this.payAll});

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _amount;
  final _reference = TextEditingController();
  final _notes = TextEditingController();
  String _method = 'cash';
  bool _saving = false;
  String? _error;

  DbRow get inv => widget.invoice;
  num get _left => asNum(inv['total_amount']) - asNum(inv['paid_amount']);
  String get _cur => '${inv['currency'] ?? 'USD'}';

  @override
  void initState() {
    super.initState();
    final l = _left;
    _amount = TextEditingController(
      text: l == l.roundToDouble() ? '${l.toInt()}' : '$l',
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return; // double click
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final row = await _c
          .from('payments')
          .insert({
            'invoice_id': inv['id'],
            'amount': num.parse(_amount.text.trim().replaceAll(',', '')),
            'currency': _cur,
            'payment_method': _method,
            'reference_number': _reference.text.trim().isEmpty
                ? null
                : _reference.text.trim(),
            'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
          })
          .select()
          .single();
      if (mounted) Navigator.pop(context, Map<String, dynamic>.from(row));
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = CrudService.friendlyError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr(widget.payAll ? 'Mark as paid' : 'Receive payment')),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${tr('Bill {no}', {'no': inv['invoice_number']})}'
                '${inv['ref__citizen_id'] != null ? ' · ${inv['ref__citizen_id']}' : ''}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                tr('Total {total} · paid {paid} · left {left}', {
                  'total': money(inv['total_amount'], _cur),
                  'paid': money(inv['paid_amount'], _cur),
                  'left': money(_left, _cur),
                }),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amount,
                enabled: !widget.payAll,
                autofocus: !widget.payAll,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: InputDecoration(
                  labelText: tr('Amount *'),
                  suffixText: _cur,
                  helperText: tr('At most {amount}', {
                    'amount': money(_left, _cur),
                  }),
                  border: const OutlineInputBorder(),
                ),
                validator: (v) {
                  final n = num.tryParse((v ?? '').trim().replaceAll(',', ''));
                  if (n == null) return tr('Enter an amount');
                  if (n <= 0) return tr('Must be more than 0');
                  if (n > _left) {
                    return tr('Only {amount} is left', {
                      'amount': money(_left, _cur),
                    });
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _method,
                decoration: InputDecoration(
                  labelText: tr('Method *'),
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final m in paymentMethods)
                    DropdownMenuItem(value: m, child: Text(pretty(m))),
                ],
                onChanged: (v) => setState(() => _method = v ?? 'cash'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _reference,
                decoration: InputDecoration(
                  labelText: tr('Reference no. (cheque / transfer)'),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notes,
                decoration: InputDecoration(
                  labelText: tr('Notes'),
                  border: OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                ErrorText(_error!),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        FilledButton.icon(
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.payments),
          label: Text(
            tr(widget.payAll ? 'Record full payment' : 'Record payment'),
          ),
          onPressed: _saving ? null : _save,
        ),
      ],
    );
  }
}

/// "Payment recorded" window with Print receipt / Download PDF.
Future<void> showPaymentRecorded(BuildContext context, DbRow payment) {
  final id = payment['id'];
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(Icons.check_circle, color: Colors.green.shade700, size: 40),
      title: Text(tr('Payment recorded')),
      content: Text(
        tr('Receipt {no} · {amount}', {
          'no': payment['receipt_number'],
          'amount': money(payment['amount'], payment['currency']),
        }),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(tr('Close')),
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.download),
          label: Text(tr('Download PDF')),
          onPressed: () => downloadPdf(ctx, () => buildReceiptPdf(id)),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.print),
          label: Text(tr('Print receipt')),
          onPressed: () => printPdf(ctx, () => buildReceiptPdf(id)),
        ),
      ],
    ),
  );
}

/// Print + Download buttons for one PDF.
class PdfButtons extends StatelessWidget {
  final String printLabel;
  final Future<(Uint8List, String)> Function() makePdf;
  const PdfButtons({
    super.key,
    required this.printLabel,
    required this.makePdf,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.print),
          label: Text(tr(printLabel)),
          onPressed: () => printPdf(context, makePdf),
        ),
        TextButton.icon(
          icon: const Icon(Icons.download),
          label: Text(tr('Download PDF')),
          onPressed: () => downloadPdf(context, makePdf),
        ),
      ],
    );
  }
}

// ===================================================================
// small building blocks
// ===================================================================

class _Amounts extends StatelessWidget {
  final List<(String, String, Color?)> items;
  const _Amounts(this.items);

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 32,
      runSpacing: 8,
      children: [
        for (final (label, value, color) in items)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(label),
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final Widget? action;
  const _Banner({
    required this.icon,
    required this.color,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(title), style: TextStyle(color: color)),
                if (subtitle != null)
                  Text(
                    tr(subtitle!),
                    style: const TextStyle(color: Colors.black87),
                  ),
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

// ===================================================================
// Bill (invoice) page
// ===================================================================

class InvoiceActions extends StatelessWidget {
  final DbRow row;
  final VoidCallback reload;
  const InvoiceActions({super.key, required this.row, required this.reload});

  @override
  Widget build(BuildContext context) {
    final cur = row['currency'];
    final total = asNum(row['total_amount']);
    final paid = asNum(row['paid_amount']);
    final left = total - paid;
    final cancelled = row['status'] == 'cancelled';

    Future<void> pay(bool all) async {
      final p = await receivePayment(context, row, payAll: all);
      if (p == null || !context.mounted) return;
      reload();
      await showPaymentRecorded(context, p);
    }

    Future<void> cancel() async {
      final reason = await askReason(
        context,
        title: tr('Cancel bill {no}?', {'no': row['invoice_number']}),
        message:
            'The citizen will no longer owe this bill. It stays in the '
            'history and can be reopened later.',
        confirm: 'Cancel bill',
      );
      if (reason == null || !context.mounted) return;
      final ok = await _run(
        context,
        () => _c
            .from('invoices')
            .update({'status': 'cancelled', 'cancel_reason': reason})
            .eq('id', row['id']),
        'Bill cancelled',
      );
      if (ok) reload();
    }

    Future<void> reopen() async {
      final ok = await _run(
        context,
        () => _c
            .from('invoices')
            .update({'status': 'unpaid'})
            .eq('id', row['id']),
        'Bill reopened',
      );
      if (ok) reload();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _Amounts([
                    ('Total', money(total, cur), null),
                    ('Paid', money(paid, cur), Colors.green.shade700),
                    (
                      'Left to pay',
                      cancelled ? '—' : money(left, cur),
                      left > 0 && !cancelled ? Colors.orange.shade800 : null,
                    ),
                  ]),
                ),
                PdfButtons(
                  printLabel: 'Print bill',
                  makePdf: () => buildBillPdf(row['id']),
                ),
              ],
            ),
            if (cancelled)
              _Banner(
                icon: Icons.block,
                color: Colors.red.shade700,
                title: tr('This bill is cancelled'),
                subtitle: row['cancel_reason'] == null
                    ? null
                    : tr('Reason: {reason}', {'reason': row['cancel_reason']}),
                action: OutlinedButton.icon(
                  icon: const Icon(Icons.undo),
                  label: Text(tr('Reopen')),
                  onPressed: () => oneAtATime(reopen),
                ),
              )
            else ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (left > 0) ...[
                    FilledButton.icon(
                      icon: const Icon(Icons.payments),
                      label: Text(tr('Receive payment')),
                      onPressed: () => oneAtATime(() => pay(false)),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.done_all),
                      label: Text(tr('Mark as paid')),
                      onPressed: () => oneAtATime(() => pay(true)),
                    ),
                  ],
                  if (paid == 0)
                    TextButton.icon(
                      icon: const Icon(Icons.block),
                      label: Text(tr('Cancel bill')),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.red.shade700,
                      ),
                      onPressed: () => oneAtATime(cancel),
                    ),
                ],
              ),
              if (paid > 0 && left > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    tr('To cancel this bill, cancel its payments first.'),
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

// ===================================================================
// Payment page
// ===================================================================

class PaymentActions extends StatelessWidget {
  final DbRow row;
  final VoidCallback reload;
  const PaymentActions({super.key, required this.row, required this.reload});

  @override
  Widget build(BuildContext context) {
    final cancelled = row['cancelled_at'] != null;

    Future<void> cancel() async {
      final reason = await askReason(
        context,
        title: tr('Cancel payment {no}?', {'no': row['receipt_number']}),
        message: tr(
          'Use this for a payment recorded by mistake. The receipt stays in '
          'the history marked "cancelled", and the bill is owed again for '
          '{amount}. This cannot be undone.',
          {'amount': money(row['amount'], row['currency'])},
        ),
        confirm: 'Cancel payment',
      );
      if (reason == null || !context.mounted) return;
      final ok = await _run(
        context,
        () => _c
            .from('payments')
            .update({
              'cancelled_at': DateTime.now().toUtc().toIso8601String(),
              'cancel_reason': reason,
            })
            .eq('id', row['id']),
        'Payment cancelled',
      );
      if (ok) reload();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _Amounts([
                    (
                      'Amount',
                      money(row['amount'], row['currency']),
                      cancelled ? Colors.grey : Colors.green.shade700,
                    ),
                  ]),
                ),
                PdfButtons(
                  printLabel: 'Print receipt',
                  makePdf: () => buildReceiptPdf(row['id']),
                ),
              ],
            ),
            if (cancelled)
              _Banner(
                icon: Icons.block,
                color: Colors.red.shade700,
                title: tr(
                  row['ref__cancelled_by'] != null
                      ? 'Cancelled on {date} by {who}'
                      : 'Cancelled on {date}',
                  {
                    'date': fmtDateTime(
                      DateTime.parse('${row['cancelled_at']}'),
                    ),
                    'who': row['ref__cancelled_by'],
                  },
                ),
                subtitle: tr('Reason: {reason}', {
                  'reason': row['cancel_reason'] ?? '—',
                }),
              )
            else ...[
              const SizedBox(height: 16),
              TextButton.icon(
                icon: const Icon(Icons.block),
                label: Text(tr('Cancel payment')),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.red.shade700,
                ),
                onPressed: () => oneAtATime(cancel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ===================================================================
// Yearly fee page
// ===================================================================

class FeeActions extends StatefulWidget {
  final DbRow row;
  final VoidCallback reload;
  const FeeActions({super.key, required this.row, required this.reload});

  @override
  State<FeeActions> createState() => _FeeActionsState();
}

class _FeeActionsState extends State<FeeActions> {
  DbRow? _bill; // the open (not cancelled) bill of this fee
  bool _loading = true;
  bool _busy = false;

  DbRow get f => widget.row;

  @override
  void initState() {
    super.initState();
    _loadBill();
  }

  Future<void> _loadBill() async {
    try {
      final rows = await _c
          .from('invoices')
          .select()
          .eq('annual_fee_id', f['id'])
          .neq('status', 'cancelled')
          .limit(1);
      if (mounted) {
        setState(() => _bill = rows.isEmpty ? null : rows.first);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Creates the bill of this fee (one line: the fee) and returns it.
  Future<DbRow?> _createBill() async {
    setState(() => _busy = true);
    DbRow? bill;
    try {
      final left = asNum(f['amount']) - asNum(f['paid_amount']);
      final name = feeTitle(f);
      bill = Map<String, dynamic>.from(
        await _c
            .from('invoices')
            .insert({
              'invoice_number': CrudService.newNumber('INV'),
              'annual_fee_id': f['id'],
              'currency': f['currency'] ?? 'USD',
              'invoice_date': todayDate(),
              'due_date': f['due_date'],
              'description': name,
              'created_by': CrudService.currentUserId,
            })
            .select()
            .single(),
      );
      await _c.from('invoice_items').insert({
        'invoice_id': bill['id'],
        'description': name,
        'quantity': 1,
        'unit_price': left,
        'total_price': left,
      });
      bill = Map<String, dynamic>.from(
        await _c.from('invoices').select().eq('id', bill['id']).single(),
      );
      if (mounted) {
        _toast(
          context,
          tr('Bill {no} created', {'no': bill['invoice_number']}),
        );
      }
      return bill;
    } catch (e) {
      // do not leave an empty bill behind
      if (bill != null) {
        try {
          await _c.from('invoices').delete().eq('id', bill['id']);
        } catch (_) {}
      }
      if (mounted) _toast(context, CrudService.friendlyError(e));
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
      await _loadBill();
      widget.reload();
    }
  }

  Future<void> _pay() async {
    final bill = _bill ?? await _createBill();
    if (bill == null || !mounted) return;
    final p = await receivePayment(context, bill);
    if (p == null || !mounted) return;
    await _loadBill();
    widget.reload();
    if (mounted) await showPaymentRecorded(context, p);
  }

  Future<void> _openBill() async {
    final r = ResourceRegistry.byKey['invoices'];
    final bill = _bill;
    if (r == null || bill == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RecordDetailPage(resource: r, id: bill['id']),
      ),
    );
    await _loadBill();
    widget.reload();
  }

  Future<void> _exempt() async {
    final reason = await askReason(
      context,
      title: tr('Exempt this fee?'),
      message: tr(
        'The citizen will not have to pay "{fee}". Its open bill is '
        'cancelled automatically.',
        {'fee': feeTitle(f)},
      ),
      confirm: 'Exempt',
      label: 'Reason (e.g. family in need)',
    );
    if (reason == null || !mounted) return;
    final ok = await _run(
      context,
      () => _c
          .from('annual_fees')
          .update({'status': 'exempted', 'exempt_reason': reason})
          .eq('id', f['id']),
      'Fee exempted',
    );
    if (ok) {
      await _loadBill();
      widget.reload();
    }
  }

  Future<void> _removeExemption() async {
    final ok = await _run(
      context,
      () =>
          _c.from('annual_fees').update({'status': 'unpaid'}).eq('id', f['id']),
      'Exemption removed',
    );
    if (ok) widget.reload();
  }

  @override
  Widget build(BuildContext context) {
    final cur = f['currency'];
    final amount = asNum(f['amount']);
    final paid = asNum(f['paid_amount']);
    final left = amount - paid;
    final exempted = f['status'] == 'exempted';
    final bill = _bill;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Amounts([
              ('Fee', money(amount, cur), null),
              ('Paid', money(paid, cur), Colors.green.shade700),
              (
                'Left to pay',
                exempted ? '—' : money(left, cur),
                left > 0 && !exempted ? Colors.orange.shade800 : null,
              ),
            ]),
            if (exempted)
              _Banner(
                icon: Icons.volunteer_activism,
                color: Colors.blueGrey,
                title: tr('Exempted'),
                subtitle: f['exempt_reason'] == null
                    ? null
                    : tr('Reason: {reason}', {'reason': f['exempt_reason']}),
                action: OutlinedButton.icon(
                  icon: const Icon(Icons.undo),
                  label: Text(tr('Remove exemption')),
                  onPressed: () => oneAtATime(_removeExemption),
                ),
              )
            else if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: LinearProgressIndicator(),
              )
            else ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (left > 0)
                    FilledButton.icon(
                      icon: const Icon(Icons.payments),
                      label: Text(tr('Receive payment')),
                      onPressed: _busy ? null : () => oneAtATime(_pay),
                    ),
                  if (bill != null)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.receipt_long),
                      label: Text(
                        tr('Open bill {no}', {'no': bill['invoice_number']}),
                      ),
                      onPressed: () => oneAtATime(_openBill),
                    )
                  else if (left > 0)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.note_add),
                      label: Text(tr('Create bill')),
                      onPressed: _busy ? null : () => oneAtATime(_createBill),
                    ),
                  if (paid == 0)
                    TextButton.icon(
                      icon: const Icon(Icons.volunteer_activism),
                      label: Text(tr('Exempt')),
                      onPressed: _busy ? null : () => oneAtATime(_exempt),
                    ),
                ],
              ),
              if (bill == null && left > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    tr(
                      'No bill yet: "Receive payment" creates it automatically.',
                    ),
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
