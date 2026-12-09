import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'money_service.dart';
import 'money_pdf.dart';
import 'payment_proof.dart';
import '../widgets/ui.dart';
import '../core/app_theme.dart';

// ------------------------------------------------------------ formatting
num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;

/// Keeps numbers, dates and codes left-to-right inside Arabic text.
String _ltr(BuildContext c, String s) =>
    Directionality.of(c) == TextDirection.rtl ? '\u2066$s\u2069' : s;

/// 1234567.5 -> "1,234,567.50 USD" (no decimals when whole).
String money(BuildContext c, Object? amount, Object? currency) {
  final v = _n(amount);
  final whole = v == v.roundToDouble();
  final s = whole ? v.round().toString() : v.toStringAsFixed(2);
  final parts = s.split('.');
  final digits = parts[0].replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  final text =
      '$digits${parts.length > 1 ? '.${parts[1]}' : ''} ${currency ?? 'USD'}';
  return _ltr(c, text);
}

String date(BuildContext c, Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? _ltr(c, s.substring(0, 10)) : '—';
}

String statusText(AppLocalizations t, Object? s) => switch ('$s') {
  'unpaid' => t.statusUnpaid,
  'partially_paid' => t.statusPartiallyPaid,
  'paid' => t.statusPaid,
  'cancelled' => t.statusCancelled,
  'exempted' => t.statusExempted,
  _ => '$s',
};

Color statusColor(Object? s) => switch ('$s') {
  'paid' => StatusColors.good,
  'partially_paid' => StatusColors.info,
  'unpaid' => StatusColors.waiting,
  _ => StatusColors.neutral,
};

class _StatusChip extends StatelessWidget {
  final Object? status;
  const _StatusChip(this.status);

  @override
  Widget build(BuildContext context) {
    return StatusBadge(
      statusText(AppLocalizations.of(context), status),
      statusColor(status),
    );
  }
}

// ------------------------------------------------------------ page
/// "My money": the citizen's bills, payments and fees. Read-only.
class MyMoneyPage extends StatefulWidget {
  const MyMoneyPage({super.key});

  @override
  State<MyMoneyPage> createState() => _MyMoneyPageState();
}

class _MyMoneyPageState extends State<MyMoneyPage> {
  late Future<MyMoney> _future = MyMoney.load();

  Future<void> _reload() async {
    final f = MyMoney.load();
    setState(() => _future = f);
    try {
      await f;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          flexibleSpace: const AppBarGradient(),
          title: Text(t.myMoney),
          actions: [
            // only for a verified citizen whose money loaded
            FutureBuilder<MyMoney>(
              future: _future,
              builder: (context, snap) =>
                  snap.hasData && snap.data!.blocked == null
                  ? IconButton(
                      tooltip: t.downloadStatement,
                      icon: const Icon(Icons.summarize_outlined),
                      onPressed: () => downloadStatement(context),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(text: t.myBills),
              Tab(text: t.myPayments),
              Tab(text: t.myFees),
            ],
          ),
        ),
        body: PageBody(
          child: FutureBuilder<MyMoney>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) {
                return _Message(
                  icon: Icons.wifi_off,
                  text: t.moneyLoadError,
                  action: OutlinedButton.icon(
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh),
                    label: Text(t.retry),
                  ),
                );
              }
              final m = snap.data!;
              if (m.blocked != null) {
                return _Message(
                  icon: Icons.lock_outline,
                  text: m.blocked == MoneyBlock.mustChangePassword
                      ? t.moneyNeedsPasswordChange
                      : t.moneyNotLinked,
                );
              }
              Widget tab(List<Widget> items, String empty) => RefreshIndicator(
                onRefresh: _reload,
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    _Summary(m.totals),
                    const SizedBox(height: 8),
                    if (items.isEmpty)
                      EmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: empty,
                      )
                    else
                      ...items,
                  ],
                ),
              );
              return TabBarView(
                children: [
                  tab([for (final b in m.bills) _BillTile(b)], t.noBills),
                  tab([
                    for (final p in m.payments) _PaymentTile(p),
                  ], t.noPayments),
                  tab([for (final f in m.fees) _FeeTile(f)], t.noFees),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;
  const _Message({required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: EmptyState(
        icon: icon,
        title: text,
        action: action,
        color: StatusColors.waiting,
      ),
    ),
  );
}

/// Still owed / overdue / paid, one row per currency.
class _Summary extends StatelessWidget {
  final Map<String, MoneyTotals> totals;
  const _Summary(this.totals);

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    if (totals.isEmpty) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.check_circle, color: StatusColors.good),
          title: Text(
            t.nothingOwed,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      );
    }
    // Teal card: the money still to pay is the first thing he sees.
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final e in totals.entries) ...[
                Text(switch (e.key) {
                  'USD' => t.stillToPayUsd,
                  'LBP' => t.stillToPayLbp,
                  _ => t.stillToPay,
                }, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                Text(
                  money(context, e.value.owed, e.key),
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                    color: e.value.owed > 0
                        ? Colors.white
                        : const Color(0xFF9BE8C4),
                  ),
                ),
                Wrap(
                  spacing: 16,
                  children: [
                    if (e.value.overdue > 0)
                      Text(
                        '${t.overdue}: ${money(context, e.value.overdue, e.key)}',
                        style: const TextStyle(
                          color: Color(0xFFFFC2B8),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    Text(
                      '${t.alreadyPaid}: ${money(context, e.value.paid, e.key)}',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
                if (e.key != totals.keys.last)
                  const Divider(height: 24, color: Colors.white24),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BillTile extends StatelessWidget {
  final DbRow b;
  const _BillTile(this.b);

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final left = _n(b['total_amount']) - _n(b['paid_amount']);
    return Card(
      child: ListTile(
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => BillPage(bill: b))),
        title: Text(
          '${b['description'] ?? ''}'.trim().isEmpty
              ? _ltr(context, '${b['invoice_number'] ?? ''}')
              : '${b['description']}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${_ltr(context, '${b['invoice_number'] ?? ''}')} · '
          '${t.dueDate}: ${date(context, b['due_date'])}'
          '${left > 0 && b['status'] != 'cancelled' ? '\n${t.leftToPay}: ${money(context, left, b['currency'])}' : ''}',
        ),
        isThreeLine: left > 0 && b['status'] != 'cancelled',
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              money(context, b['total_amount'], b['currency']),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            _StatusChip(b['status']),
          ],
        ),
      ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  final DbRow p;
  const _PaymentTile(this.p);

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final cancelled = p['cancelled_at'] != null;
    return Card(
      child: ListTile(
        leading: Icon(
          cancelled ? Icons.block : Icons.receipt_long,
          color: cancelled ? Colors.grey : Colors.green.shade700,
        ),
        title: Text(
          money(context, p['amount'], p['currency']),
          style: TextStyle(
            fontWeight: FontWeight.w600,
            decoration: cancelled ? TextDecoration.lineThrough : null,
          ),
        ),
        subtitle: Text(
          '${t.receipt} ${_ltr(context, '${p['receipt_number'] ?? ''}')} · '
          '${date(context, p['payment_date'])}'
          '${cancelled ? '\n${t.paymentCancelled}${p['cancel_reason'] != null ? ': ${p['cancel_reason']}' : ''}' : ''}',
        ),
        isThreeLine: cancelled,
        trailing: IconButton(
          tooltip: t.downloadReceipt,
          icon: const Icon(Icons.picture_as_pdf_outlined),
          onPressed: () => downloadReceipt(context, p),
        ),
      ),
    );
  }
}

class _FeeTile extends StatelessWidget {
  final DbRow f;
  const _FeeTile(this.f);

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final month = f['fee_month'];
    final period = month == null
        ? _ltr(context, '${f['fiscal_year'] ?? ''}')
        : _ltr(context, '${f['fiscal_year']}-${'$month'.padLeft(2, '0')}');
    return Card(
      child: ListTile(
        leading: Icon(
          f['household_id'] != null ? Icons.home_work_outlined : Icons.person,
        ),
        title: Text('${f['fee_name'] ?? ''}'),
        subtitle: Text(
          '${month == null ? t.yearlyFee : t.monthlyFee} · $period'
          '${f['household_id'] != null ? ' · ${t.householdFee}' : ''}'
          '${f['due_date'] != null ? '\n${t.dueDate}: ${date(context, f['due_date'])}' : ''}',
        ),
        isThreeLine: f['due_date'] != null,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              money(context, f['amount'], f['currency']),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            _StatusChip(f['status']),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ one bill
class BillPage extends StatefulWidget {
  final DbRow bill;
  const BillPage({super.key, required this.bill});

  @override
  State<BillPage> createState() => _BillPageState();
}

class _BillPageState extends State<BillPage> {
  late DbRow _bill = widget.bill;
  late Future<(List<DbRow>, List<DbRow>, List<DbRow>)> _future = _load();

  Future<(List<DbRow>, List<DbRow>, List<DbRow>)> _load() async {
    final id = widget.bill['id'];
    final r = await Future.wait<Object?>([
      MyMoney.billDetails(id),
      ProofService.forBill(id),
      ProofService.bill(id),
    ]);
    final d = r[0] as (List<DbRow>, List<DbRow>);
    final fresh = r[2] as DbRow?;
    if (fresh != null && mounted) setState(() => _bill = fresh);
    return (d.$1, d.$2, r[1] as List<DbRow>);
  }

  Future<void> _sendProof() async {
    final sent = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => SendProofPage(bill: _bill)));
    if (sent == true && mounted) setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final b = _bill;
    final cur = b['currency'];
    final left = _n(b['total_amount']) - _n(b['paid_amount']);
    Widget line(String label, String value, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textMuted),
            ),
          ),
          Text(
            value,
            style: TextStyle(fontWeight: bold ? FontWeight.bold : null),
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const AppBarGradient(),
        title: Text(_ltr(context, '${b['invoice_number'] ?? ''}')),
        actions: [
          IconButton(
            tooltip: t.downloadBill,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () => downloadBill(context, b),
          ),
        ],
      ),
      body: PageBody(
        child: FutureBuilder<(List<DbRow>, List<DbRow>, List<DbRow>)>(
          future: _future,
          builder: (context, snap) {
            final items = snap.data?.$1 ?? const <DbRow>[];
            final pays = snap.data?.$2 ?? const <DbRow>[];
            final proofs = snap.data?.$3 ?? const <DbRow>[];
            final waiting = proofs.any((p) => p['status'] == 'pending');
            final open =
                b['status'] == 'unpaid' || b['status'] == 'partially_paid';
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${b['description'] ?? ''}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            _StatusChip(b['status']),
                          ],
                        ),
                        const SizedBox(height: 8),
                        line(t.billDate, date(context, b['invoice_date'])),
                        line(t.dueDate, date(context, b['due_date'])),
                        const Divider(),
                        line(t.subtotal, money(context, b['subtotal'], cur)),
                        if (_n(b['discount']) > 0)
                          line(t.discount, money(context, b['discount'], cur)),
                        line(
                          t.total,
                          money(context, b['total_amount'], cur),
                          bold: true,
                        ),
                        line(
                          t.alreadyPaid,
                          money(context, b['paid_amount'], cur),
                        ),
                        if (b['status'] != 'cancelled')
                          line(
                            t.leftToPay,
                            money(context, left, cur),
                            bold: true,
                          ),
                        if (b['status'] == 'cancelled' &&
                            b['cancel_reason'] != null)
                          line(t.cancelReason, '${b['cancel_reason']}'),
                      ],
                    ),
                  ),
                ),
                if (snap.connectionState != ConnectionState.done)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else ...[
                  if (open && !waiting)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: FilledButton.icon(
                        icon: const Icon(Icons.upload_file),
                        label: Text(t.proofButton),
                        onPressed: _sendProof,
                      ),
                    ),
                  if (open && !waiting)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                      child: Text(
                        t.proofButtonHint,
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                    ),
                  if (waiting)
                    Card(
                      color: Colors.orange.shade50,
                      child: ListTile(
                        leading: Icon(
                          Icons.hourglass_top,
                          color: Colors.orange.shade800,
                        ),
                        title: Text(t.proofWaitingTitle),
                        subtitle: Text(t.proofWaitingBody),
                      ),
                    ),
                  if (proofs.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
                      child: Text(
                        t.proofsSent,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    ProofsList(proofs),
                  ],
                  if (items.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
                      child: Text(
                        t.billLines,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    Card(
                      child: Column(
                        children: [
                          for (final it in items)
                            ListTile(
                              dense: true,
                              title: Text('${it['description'] ?? ''}'),
                              subtitle: Text(
                                _ltr(
                                  context,
                                  '${_n(it['quantity'])} × ${money(context, it['unit_price'], cur)}',
                                ),
                              ),
                              trailing: Text(
                                money(context, it['total_price'], cur),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
                    child: Text(
                      t.myPayments,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  if (pays.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(t.noPayments),
                    )
                  else
                    for (final p in pays) _PaymentTile(p),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
