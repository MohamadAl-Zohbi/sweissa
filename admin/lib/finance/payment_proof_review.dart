import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/crud/crud_service.dart';
import '../core/crud/format.dart';
import '../core/crud/resource.dart';
import '../core/i18n.dart';
import '../core/one_at_a_time.dart';
import '../shared/refs.dart';

/// The admin's decision on one payment proof: approve (a payment is
/// recorded on the bill, with what really arrived) or reject (with a reason
/// the citizen sees). Every rule is checked again in the database
/// (30_payment_proofs.sql); this card only asks for the amount / reason.
class PaymentProofReview extends StatefulWidget {
  final DbRow row;
  final VoidCallback reload;
  const PaymentProofReview({
    super.key,
    required this.row,
    required this.reload,
  });

  @override
  State<PaymentProofReview> createState() => _PaymentProofReviewState();
}

class _PaymentProofReviewState extends State<PaymentProofReview> {
  final _c = Supabase.instance.client;
  DbRow? _bill;
  bool _busy = false;

  DbRow get r => widget.row;
  String get _status => '${r['status'] ?? 'pending'}';
  String get _cur => '${r['currency'] ?? 'USD'}';

  @override
  void initState() {
    super.initState();
    _loadBill();
  }

  Future<void> _loadBill() async {
    try {
      final b = await _c
          .from('invoices')
          .select('invoice_number, status, total_amount, paid_amount')
          .eq('id', r['invoice_id'])
          .maybeSingle();
      if (mounted) setState(() => _bill = b);
    } catch (_) {}
  }

  String _money(Object? v) => '${groupDigits(asNum(v))} $_cur';

  Future<void> _run(String done, Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(tr(done))));
      widget.reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(CrudService.friendlyError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve() async {
    final amount = TextEditingController(text: '${asNum(r['amount'])}');
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final v = num.tryParse(amount.text.trim());
          return AlertDialog(
            title: Text(tr('Approve the payment')),
            content: SizedBox(
              width: 460,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(
                      'A payment will be recorded on the bill with a receipt number, and the citizen is notified.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amount,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: '${tr('Amount that arrived')} ($_cur) *',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: note,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: tr('Note for the citizen'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(tr('Go back')),
              ),
              FilledButton.icon(
                icon: const Icon(Icons.check),
                onPressed: v == null || v <= 0
                    ? null
                    : () => Navigator.pop(ctx, true),
                label: Text(tr('Approve')),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true) return;
    await _run(
      'Approved: the payment is recorded',
      () => _c.rpc(
        'approve_payment_proof',
        params: {
          'p_id': r['id'],
          'p_amount': num.parse(amount.text.trim()),
          'p_note': note.text.trim().isEmpty ? null : note.text.trim(),
        },
      ),
    );
  }

  Future<void> _reject() async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(tr('Reject')),
          content: SizedBox(
            width: 460,
            child: TextField(
              controller: reason,
              autofocus: true,
              maxLines: 4,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText:
                    '${tr('Why it is rejected (the citizen will see this)')} *',
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('Go back')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
              ),
              onPressed: reason.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: Text(tr('Reject')),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _run(
      'The payment proof is rejected',
      () => _c.rpc(
        'reject_payment_proof',
        params: {'p_id': r['id'], 'p_reason': reason.text.trim()},
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = _bill;
    final left = b == null
        ? null
        : asNum(b['total_amount']) - asNum(b['paid_amount']);
    VoidCallback? guard(Future<void> Function() f) =>
        _busy ? null : () => oneAtATime(f);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.fact_check_outlined),
                const SizedBox(width: 8),
                Text(
                  tr('Check the payment'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (b != null)
              Text(
                tr('Bill {no}: total {total} · paid {paid} · left {left}', {
                  'no': b['invoice_number'],
                  'total': _money(b['total_amount']),
                  'paid': _money(b['paid_amount']),
                  'left': _money(left),
                }),
              ),
            if (_status == 'pending') ...[
              const SizedBox(height: 4),
              Text(
                tr(
                  'Compare the photo with the money that arrived (OMT / Whish Money / bank), then approve or reject.',
                ),
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.check),
                    label: Text(tr('Approve the payment')),
                    onPressed: guard(_approve),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                    ),
                    icon: const Icon(Icons.close),
                    label: Text(tr('Reject')),
                    onPressed: guard(_reject),
                  ),
                ],
              ),
            ] else ...[
              const SizedBox(height: 8),
              Text(
                _status == 'approved'
                    ? tr('Approved: the payment is recorded on the bill.')
                    : tr('Rejected: the citizen was told why.'),
                style: TextStyle(
                  color: _status == 'approved'
                      ? Colors.green.shade700
                      : Colors.red.shade700,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
