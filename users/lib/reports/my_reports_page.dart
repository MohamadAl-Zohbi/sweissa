import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'report_page.dart';
import 'report_service.dart';
import '../widgets/ui.dart';
import '../core/app_theme.dart';

String _statusText(AppLocalizations t, Object? s) => switch ('$s') {
  'pending' => t.reportPending,
  'reviewing' => t.reportReviewing,
  'in_progress' => t.reportInProgress,
  'resolved' => t.reportResolved,
  'rejected' => t.reportRejected,
  _ => '${s ?? ''}',
};

Color _statusColor(Object? s) => switch ('$s') {
  'resolved' => StatusColors.good,
  'rejected' => StatusColors.bad,
  'reviewing' || 'in_progress' => StatusColors.info,
  _ => StatusColors.waiting,
};

/// The verified citizen's own reports, with status and answer.
class MyReportsPage extends StatefulWidget {
  const MyReportsPage({super.key});

  @override
  State<MyReportsPage> createState() => _MyReportsPageState();
}

class _MyReportsPageState extends State<MyReportsPage> {
  late Future<(String?, List<DbRow>)> _future = _load();

  static Future<(String?, List<DbRow>)> _load() async {
    final citizen = await ReportService.myCitizenId();
    if (citizen == null) return (null, const <DbRow>[]);
    return (citizen, await ReportService.myReports());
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
        title: Text(t.myReports),
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: Text(t.reportProblem),
        onPressed: () async {
          final sent = await Navigator.of(
            context,
          ).push<bool>(MaterialPageRoute(builder: (_) => const ReportPage()));
          if (sent == true) _reload();
        },
      ),
      body: PageBody(
        child: FutureBuilder<(String?, List<DbRow>)>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ErrorState(message: t.errorGeneric, onRetry: _reload);
            }
            final (citizen, rows) = snap.data!;
            if (citizen == null) {
              return Center(
                child: EmptyState(
                  icon: Icons.verified_user_outlined,
                  title: t.myReportsNotVerified,
                  color: StatusColors.waiting,
                ),
              );
            }
            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                children: [
                  if (rows.isEmpty)
                    EmptyState(
                      icon: Icons.assignment_outlined,
                      title: t.noReports,
                      message: t.noReportsHint,
                    ),
                  for (final r in rows) _ReportCard(r),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  final DbRow r;
  const _ReportCard(this.r);

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final color = _statusColor(r['status']);
    final answer = '${r['resolution'] ?? ''}'.trim();
    final date = '${r['created_at'] ?? ''}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${r['title'] ?? ''}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusBadge(_statusText(t, r['status']), color),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${categoryText(t, r['category'])} · '
              '${date.length >= 10 ? date.substring(0, 10) : ''}',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 6),
            Text('${r['description'] ?? ''}'),
            if ('${r['location'] ?? ''}'.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.place_outlined, size: 16),
                  const SizedBox(width: 4),
                  Expanded(child: Text('${r['location']}')),
                ],
              ),
            ],
            if (r['attachment_url'] != null)
              FutureBuilder<String?>(
                future: ReportService.photoLink(r['attachment_url'] as String?),
                builder: (context, s) => s.data == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            s.data!,
                            height: 160,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
              ),
            if (answer.isNotEmpty) ...[
              const Divider(height: 20),
              Text(
                t.municipalityAnswer,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                ),
              ),
              Text(answer),
            ],
          ],
        ),
      ),
    );
  }
}
