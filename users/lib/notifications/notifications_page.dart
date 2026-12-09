import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/auth_service.dart';
import '../appointments/appointments_page.dart';
import '../l10n/app_localizations.dart';
import '../money/my_money_page.dart';
import '../papers/papers_page.dart';
import '../push/push_card.dart';
import '../reports/my_reports_page.dart';
import 'notification_service.dart';
import '../widgets/ui.dart';
import '../core/app_theme.dart';

/// Keeps numbers, dates and codes left-to-right inside Arabic text.
String _ltr(BuildContext c, String s) =>
    Directionality.of(c) == TextDirection.rtl ? '\u2066$s\u2069' : s;

/// Text typed by the municipality (announcement, reason): keeps its own
/// direction, so an English sentence in the Arabic app (or the other way
/// round) shows its full stop and numbers in the right place.
String _own(String s) =>
    RegExp(r'[؀-ۿ]').hasMatch(s) ? '\u2067$s\u2069' : '\u2066$s\u2069';

num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;

String _amount(BuildContext c, Object? a, Object? cur) {
  final v = _n(a);
  final s = v == v.roundToDouble()
      ? v.round().toString()
      : v.toStringAsFixed(2);
  final grouped = s.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );
  return _ltr(c, '$grouped ${cur ?? 'USD'}');
}

/// The bell in the top bar: only for logged-in people, with the number
/// of unread notifications. Refreshes on start, when the app comes back
/// to the foreground and every minute.
class NotificationBell extends StatefulWidget {
  final Color? color;
  const NotificationBell({super.key, this.color});

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.refreshUnread();
    _timer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => NotificationService.refreshUnread(),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) NotificationService.refreshUnread();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return ValueListenableBuilder<int>(
      valueListenable: NotificationService.unread,
      builder: (context, n, _) => IconButton(
        tooltip: t.notifications,
        color: widget.color,
        icon: Badge(
          isLabelVisible: n > 0,
          label: Text(n > 99 ? '99+' : '$n'),
          child: Icon(n > 0 ? Icons.notifications_active : Icons.notifications),
        ),
        onPressed: () async {
          await Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const NotificationsPage()));
          NotificationService.refreshUnread();
        },
      ),
    );
  }
}

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  late Future<List<DbRow>> _future = _load();

  Future<List<DbRow>> _load() async {
    final rows = await NotificationService.latest();
    // opening the list = they have been seen
    if (rows.any((r) => r['read_at'] == null)) {
      await NotificationService.markAllRead();
    }
    return rows;
  }

  Future<void> _reload() async {
    final f = _load();
    setState(() => _future = f);
    try {
      await f;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const AppBarGradient(),
        title: Text(t.notifications),
      ),
      body: PageBody(
        child: !AuthService.isLoggedIn
            ? Center(
                child: EmptyState(
                  icon: Icons.lock_outline,
                  title: t.loginRequiredMessage,
                ),
              )
            : Column(
                children: [
                  const PushCard(),
                  Expanded(
                    child: FutureBuilder<List<DbRow>>(
                      future: _future,
                      builder: (context, snap) {
                        if (snap.connectionState != ConnectionState.done) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        if (snap.hasError) {
                          return ErrorState(
                            message: t.errorGeneric,
                            onRetry: _reload,
                          );
                        }
                        final rows = snap.data!;
                        return RefreshIndicator(
                          onRefresh: _reload,
                          child: rows.isEmpty
                              ? ListView(
                                  children: [
                                    const SizedBox(height: 24),
                                    EmptyState(
                                      icon: Icons.notifications_none_rounded,
                                      title: t.noNotifications,
                                    ),
                                  ],
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    4,
                                    12,
                                    24,
                                  ),
                                  itemCount: rows.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox.shrink(),
                                  itemBuilder: (context, i) =>
                                      _tile(context, rows[i]),
                                ),
                        );
                      },
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _tile(BuildContext context, DbRow r) {
    final t = AppLocalizations.of(context);
    final d = Map<String, dynamic>.from(r['data'] as Map? ?? {});
    final unread = r['read_at'] == null;
    late final IconData icon;
    late final Color color;
    late final String title;
    String? body;
    Widget? page;

    switch ('${r['kind']}') {
      case 'report_status':
        icon = Icons.assignment_turned_in_outlined;
        color = Colors.blue.shade700;
        title = t.notifReportStatus(
          '${d['title'] ?? ''}',
          _reportStatus(t, d['status']),
        );
        body = '${d['answer'] ?? ''}'.trim().isEmpty ? null : '${d['answer']}';
        page = const MyReportsPage();
      case 'new_bill':
        icon = Icons.receipt_long_outlined;
        color = Colors.orange.shade800;
        title = t.notifNewBill(_ltr(context, '${d['invoice_number'] ?? ''}'));
        body = '${d['description'] ?? ''}'.trim().isEmpty
            ? null
            : '${d['description']}';
        page = const MyMoneyPage();
      case 'payment':
        icon = Icons.payments_outlined;
        color = Colors.green.shade700;
        title = t.notifPayment(_amount(context, d['amount'], d['currency']));
        body = t.notifReceipt(_ltr(context, '${d['receipt_number'] ?? ''}'));
        page = const MyMoneyPage();
      case 'new_fee':
        icon = Icons.home_work_outlined;
        color = Colors.orange.shade800;
        title = t.notifNewFee(
          '${d['fee_name'] ?? ''}',
          _amount(context, d['amount'], d['currency']),
        );
        page = const MyMoneyPage();
      case 'request_status':
        icon = Icons.how_to_reg_outlined;
        color = Colors.purple.shade700;
        title = switch ('${d['status']}') {
          'approved' => t.notifRequestApproved,
          'needs_info' => t.notifRequestNeedsInfo,
          'refused' => t.notifRequestRefused,
          _ => t.notifRequestUpdated,
        };
        body = '${d['note'] ?? ''}'.trim().isEmpty ? null : '${d['note']}';
      case 'bill_cancelled':
        icon = Icons.receipt_long_outlined;
        color = Colors.blueGrey;
        title = t.notifBillCancelled(
          _ltr(context, '${d['invoice_number'] ?? ''}'),
        );
        body = _reason(t, d['reason']);
        page = const MyMoneyPage();
      case 'payment_cancelled':
        icon = Icons.money_off_outlined;
        color = Colors.red.shade700;
        title = t.notifPaymentCancelled(
          _amount(context, d['amount'], d['currency']),
        );
        body = [
          t.notifReceipt(_ltr(context, '${d['receipt_number'] ?? ''}')),
          ?_reason(t, d['reason']),
        ].join('\n');
        page = const MyMoneyPage();
      case 'fee_exempted':
        icon = Icons.volunteer_activism_outlined;
        color = Colors.green.shade700;
        title = t.notifFeeExempted('${d['fee_name'] ?? ''}');
        body = _reason(t, d['reason']);
        page = const MyMoneyPage();
      case 'bill_due_soon':
        final days = d['days'] is num ? (d['days'] as num).toInt() : 0;
        final no = _ltr(context, '${d['invoice_number'] ?? ''}');
        icon = Icons.alarm;
        color = Colors.orange.shade800;
        title = switch (days) {
          <= 0 => t.notifDueToday(no),
          1 => t.notifDueTomorrow(no),
          _ => t.notifDueInDays(no, days),
        };
        body = t.notifDueBody(
          _amount(context, d['amount'], d['currency']),
          _ltr(context, '${d['due_date'] ?? ''}'),
        );
        page = const MyMoneyPage();
      case 'bill_overdue':
        icon = Icons.warning_amber_rounded;
        color = Colors.red.shade700;
        title = t.notifOverdue(_ltr(context, '${d['invoice_number'] ?? ''}'));
        body = t.notifOverdueBody(
          _amount(context, d['amount'], d['currency']),
          _ltr(context, '${d['due_date'] ?? ''}'),
        );
        page = const MyMoneyPage();
      case 'fee_due_soon' || 'fee_overdue':
        final days = d['days'] is num ? (d['days'] as num).toInt() : 0;
        final month = d['month'];
        final fee = _ltr(
          context,
          '${d['fee_name'] ?? ''} ${month == null ? '' : '$month/'}${d['year'] ?? ''}',
        );
        final overdue = r['kind'] == 'fee_overdue';
        icon = overdue ? Icons.warning_amber_rounded : Icons.alarm;
        color = overdue ? Colors.red.shade700 : Colors.orange.shade800;
        title = overdue
            ? t.notifFeeOverdue(fee)
            : switch (days) {
                <= 0 => t.notifFeeDueToday(fee),
                1 => t.notifFeeDueTomorrow(fee),
                _ => t.notifFeeDueInDays(fee, days),
              };
        final amount = _amount(context, d['amount'], d['currency']);
        final due = _ltr(context, '${d['due_date'] ?? ''}');
        body = [
          overdue
              ? t.notifOverdueBody(amount, due)
              : t.notifDueBody(amount, due),
          if (d['household'] == true) t.notifHouseholdFee,
        ].join('\n');
        page = const MyMoneyPage();
      case 'announcement':
        icon = Icons.campaign_outlined;
        color = Colors.teal.shade700;
        title = _own('${d['title'] ?? ''}');
        body = '${d['body'] ?? ''}'.trim().isEmpty
            ? null
            : _own('${d['body']}');
      case 'proof_rejected':
        icon = Icons.receipt_outlined;
        color = Colors.red.shade700;
        title = t.notifProofRejected(
          _ltr(context, '${d['invoice_number'] ?? ''}'),
        );
        body = _reason(t, d['reason']);
        page = const MyMoneyPage();
      case 'appointment':
        final subject = '${d['subject'] ?? ''}';
        final status = '${d['status']}';
        icon = status == 'cancelled' ? Icons.event_busy : Icons.event_available;
        color = switch (status) {
          'cancelled' => Colors.red.shade700,
          'confirmed' => Colors.green.shade700,
          _ => Colors.blue.shade700,
        };
        title = d['moved'] == true
            ? t.notifApptMoved(subject)
            : switch (status) {
                'confirmed' => t.notifApptConfirmed(subject),
                'cancelled' => t.notifApptCancelled(subject),
                'completed' => t.notifApptCompleted(subject),
                _ => t.notifApptNew(subject),
              };
        body = [
          _ltr(context, '${d['date'] ?? ''} ${d['time'] ?? ''}'),
          if (status == 'cancelled') ?_reason(t, d['note']),
        ].join('\n');
        page = const AppointmentsPage();
      case 'service_request':
        final paper = '${d['title'] ?? ''}';
        final status = '${d['status']}';
        icon = Icons.description_outlined;
        color = switch (status) {
          'rejected' => Colors.red.shade700,
          'approved' => Colors.green.shade700,
          'completed' => Colors.blueGrey,
          _ => Colors.blue.shade700,
        };
        title = switch (status) {
          'processing' => t.notifPaperProcessing(paper),
          'approved' => t.notifPaperApproved(paper),
          'rejected' => t.notifPaperRejected(paper),
          'completed' => t.notifPaperCompleted(paper),
          _ => t.notifPaperPending(paper),
        };
        final forName = '${d['for'] ?? ''}'.trim();
        final paperNote = status == 'rejected'
            ? _reason(t, d['note'])
            : ('${d['note'] ?? ''}'.trim().isEmpty
                  ? null
                  : _own('${d['note']}'));
        body = [
          if (forName.isNotEmpty) t.paperForLabel(_own(forName)),
          ?paperNote,
        ].join('\n');
        if (body.isEmpty) body = null;
        page = const PapersPage();
      default:
        icon = Icons.notifications_outlined;
        color = Colors.grey;
        title = '${r['kind']}';
    }

    final at = DateTime.tryParse('${r['created_at'] ?? ''}')?.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    final when = at == null
        ? ''
        : '${at.year}-${two(at.month)}-${two(at.day)}T${two(at.hour)}:${two(at.minute)}';
    // unread: light teal card with a gold edge
    return Card(
      color: unread ? Color.lerp(Colors.white, AppColors.primary, 0.06) : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: unread
              ? AppColors.primary.withValues(alpha: 0.25)
              : AppColors.border,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: color),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: unread ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        subtitle: Text(
          [
            ?body,
            if (when.length >= 16)
              _ltr(
                context,
                '${when.substring(0, 10)} ${when.substring(11, 16)}',
              ),
          ].join('\n'),
        ),
        isThreeLine: body != null,
        trailing: page == null ? null : const Icon(Icons.chevron_right),
        onTap: page == null
            ? null
            : () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => page!)),
      ),
    );
  }

  String? _reason(AppLocalizations t, Object? r) {
    final s = '${r ?? ''}'.trim();
    return s.isEmpty ? null : t.notifReason(_own(s));
  }

  String _reportStatus(AppLocalizations t, Object? s) => switch ('$s') {
    'pending' => t.reportPending,
    'reviewing' => t.reportReviewing,
    'in_progress' => t.reportInProgress,
    'resolved' => t.reportResolved,
    'rejected' => t.reportRejected,
    _ => '${s ?? ''}',
  };
}
