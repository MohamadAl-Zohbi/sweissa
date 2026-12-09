import 'package:flutter/material.dart';

import '../core/crud/format.dart';
import '../core/crud/record_detail_page.dart';
import '../core/crud/resource.dart';
import 'attention_service.dart';
import 'attention_widgets.dart';
import 'dashboard_service.dart';
import '../core/i18n.dart';
import '../core/app_theme.dart';

/// First page: key numbers of every area + what needs attention today.
/// Tapping a number opens that section; tapping a row opens the record.
class OverviewPage extends StatefulWidget {
  final void Function(String sectionKey) onOpen;
  const OverviewPage({super.key, required this.onOpen});

  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends State<OverviewPage> {
  late Future<OverviewData> _future = DashboardService.load();
  late Future<AttentionData> _attention = AttentionService.load();

  void _reload() => setState(() {
    _future = DashboardService.load();
    _attention = AttentionService.load();
  });

  /// Alerts (top) or charts (below the numbers), loaded separately so a
  /// slow chart never hides the numbers.
  Widget _attentionPart({required bool charts}) {
    return FutureBuilder<AttentionData>(
      future: _attention,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return charts
              ? const SizedBox.shrink()
              : const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: LinearProgressIndicator(),
                );
        }
        final d = snap.data;
        if (d == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: charts
              ? OverviewCharts(d: d, onOpen: widget.onOpen)
              : AttentionPanel(alerts: d.alerts, onOpen: widget.onOpen),
        );
      },
    );
  }

  Future<void> _openRecord(String resourceKey, Object id) async {
    final r = ResourceRegistry.byKey[resourceKey];
    if (r == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RecordDetailPage(resource: r, id: id),
      ),
    );
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<OverviewData>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tr('Could not load the overview:\n{error}', {
                    'error': snap.error,
                  }),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                ElevatedButton(onPressed: _reload, child: Text(tr('Retry'))),
              ],
            ),
          );
        }
        final d = snap.data!;
        final c = d.counts;
        final owed = d.outstanding.entries
            .map((e) => ltr('${groupDigits(e.value)} ${e.key}'))
            .join('\n');

        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              _attentionPart(charts: false),
              _section('Citizens & requests', [
                _Stat(
                  'Citizens',
                  c['citizens'],
                  Icons.badge,
                  Colors.teal,
                  'citizens',
                ),
                _Stat(
                  'Households',
                  c['households'],
                  Icons.home_work,
                  Colors.brown,
                  'households',
                ),
                _Stat(
                  'Pending complaints',
                  c['complaints'],
                  Icons.report_problem,
                  Colors.orange,
                  'complaints',
                  alert: true,
                ),
                _Stat(
                  'Open transactions',
                  c['transactions'],
                  Icons.description,
                  Colors.purple,
                  'citizen_transactions',
                  alert: true,
                ),
                _Stat(
                  'Upcoming appointments',
                  c['appointments'],
                  Icons.event_available,
                  Colors.blue,
                  'pen_appointments',
                ),
                _Stat(
                  'New suggestions',
                  c['suggestions'],
                  Icons.lightbulb,
                  Colors.amber.shade800,
                  'citizen_suggestions',
                ),
              ]),
              _section('Finance', [
                _Stat(
                  'Unpaid invoices',
                  c['invoices'],
                  Icons.receipt_long,
                  Colors.red,
                  'invoices',
                  alert: true,
                ),
                _Stat(
                  'Outstanding amount',
                  null,
                  Icons.account_balance_wallet,
                  Colors.red.shade900,
                  'invoices',
                  text: owed.isEmpty ? '0' : owed,
                ),
                _Stat(
                  'Unpaid fees',
                  c['fees'],
                  Icons.calendar_month,
                  Colors.deepOrange,
                  'annual_fees',
                ),
                _Stat(
                  'Active rentals',
                  c['contracts'],
                  Icons.handshake,
                  Colors.indigo,
                  'rental_contracts',
                ),
              ]),
              _section('Administration', [
                _Stat(
                  'Projects in progress',
                  c['works'],
                  Icons.construction,
                  Colors.blueGrey,
                  'internal_works',
                ),
                _Stat(
                  'Open tasks',
                  c['tasks'],
                  Icons.task_alt,
                  Colors.cyan.shade700,
                  'tasks',
                ),
                _Stat(
                  'Overdue tasks',
                  c['overdue'],
                  Icons.alarm,
                  Colors.red,
                  'tasks',
                  alert: true,
                ),
                _Stat(
                  'Active employees',
                  c['employees'],
                  Icons.work,
                  Colors.green,
                  'employees',
                ),
                _Stat(
                  'App users',
                  c['users'],
                  Icons.manage_accounts,
                  Colors.blue,
                  'users',
                ),
                _Stat(
                  'Active polls',
                  c['polls'],
                  Icons.how_to_vote,
                  Colors.pink,
                  'polls',
                ),
              ]),
              _attentionPart(charts: true),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  _list(
                    'Latest pending complaints',
                    Icons.report_problem,
                    d.pendingComplaints,
                    'complaints',
                    (r) => '${r['title'] ?? ''}',
                    (r) => [
                      if (r['category'] != null) '${r['category']}',
                      if (r['created_at'] != null)
                        fmtDateTime(DateTime.parse('${r['created_at']}')),
                    ].join(' · '),
                  ),
                  _list(
                    'Upcoming appointments',
                    Icons.event,
                    d.upcomingAppointments,
                    'pen_appointments',
                    (r) => '${r['subject'] ?? ''}',
                    (r) => [
                      '${r['appointment_date'] ?? ''}',
                      if (r['appointment_time'] != null)
                        '${r['appointment_time']}'.padRight(5).substring(0, 5),
                    ].join(' '),
                  ),
                  _list(
                    'Overdue tasks',
                    Icons.alarm,
                    d.overdueTasks,
                    'tasks',
                    (r) => '${r['title'] ?? ''}',
                    (r) =>
                        '${tr('Due {date}', {'date': ltr('${r['due_date']}')})} · ${pretty('${r['priority'] ?? ''}')}',
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _section(String title, List<_Stat> stats) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 20,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                tr(title),
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final s in stats)
                _StatCard(s, () => widget.onOpen(s.section)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _list(
    String title,
    IconData icon,
    List<Map<String, dynamic>> rows,
    String resourceKey,
    String Function(Map<String, dynamic>) titleOf,
    String Function(Map<String, dynamic>) subtitleOf,
  ) {
    return SizedBox(
      width: 380,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                leading: Icon(icon, color: AppColors.primary),
                title: Text(
                  tr(title),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                trailing: TextButton(
                  onPressed: () => widget.onOpen(resourceKey),
                  child: Text(tr('See all')),
                ),
              ),
              if (rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(
                    tr('Nothing here 🎉'),
                    style: TextStyle(color: AppColors.textMuted),
                  ),
                ),
              for (final r in rows)
                ListTile(
                  dense: true,
                  title: Text(titleOf(r), overflow: TextOverflow.ellipsis),
                  subtitle: Text(subtitleOf(r)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openRecord(resourceKey, r['id']),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat {
  final String label;
  final int? value;
  final IconData icon;
  final Color color;
  final String section;
  final String? text; // shown instead of [value]
  final bool alert; // highlight when > 0
  const _Stat(
    this.label,
    this.value,
    this.icon,
    this.color,
    this.section, {
    this.text,
    this.alert = false,
  });
}

class _StatCard extends StatefulWidget {
  final _Stat s;
  final VoidCallback onTap;
  const _StatCard(this.s, this.onTap);

  @override
  State<_StatCard> createState() => _StatCardState();
}

class _StatCardState extends State<_StatCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final shown = s.text ?? (s.value?.toString() ?? '—');
    final hot = s.alert && (s.value ?? 0) > 0;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 236,
        transform: Matrix4.translationValues(0, _hover ? -2 : 0, 0),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: hot
                ? s.color.withValues(alpha: 0.6)
                : _hover
                ? s.color.withValues(alpha: 0.35)
                : AppColors.border,
            width: hot ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: s.color.withValues(alpha: _hover ? 0.16 : 0.05),
              blurRadius: _hover ? 18 : 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: AlignmentDirectional.topStart,
                        end: AlignmentDirectional.bottomEnd,
                        colors: [
                          s.color,
                          Color.lerp(s.color, Colors.black, 0.25)!,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(s.icon, color: Colors.white, size: 23),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          shown,
                          style: TextStyle(
                            fontSize: s.text != null && shown.contains('\n')
                                ? 16
                                : 26,
                            fontWeight: FontWeight.bold,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr(s.label),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (hot)
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: s.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
