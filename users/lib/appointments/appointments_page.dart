import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../reports/report_service.dart' show ReportService;
import 'appointment_service.dart';
import '../widgets/ui.dart';
import '../core/app_theme.dart';

/// Keeps dates and times left-to-right inside Arabic text.
String _ltr(BuildContext c, String s) =>
    Directionality.of(c) == TextDirection.rtl ? '\u2066$s\u2069' : s;

String _two(int v) => '$v'.padLeft(2, '0');

String _ymd(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

String _errorText(AppLocalizations t, AppointmentError e) => switch (e) {
  AppointmentError.notVerified => t.apptOnlyVerified,
  AppointmentError.tooMany => t.apptTooMany,
  AppointmentError.tooManyToday => t.apptTooManyToday,
  AppointmentError.badDay => t.apptBadDay,
  AppointmentError.badTime => t.apptBadTime,
  AppointmentError.cannotCancel => t.apptCannotCancel,
  AppointmentError.other => t.errorGeneric,
};

/// The verified citizen's appointments: upcoming first, then past ones.
class AppointmentsPage extends StatefulWidget {
  const AppointmentsPage({super.key});

  @override
  State<AppointmentsPage> createState() => _AppointmentsPageState();
}

class _AppointmentsPageState extends State<AppointmentsPage> {
  late Future<List<DbRow>?> _future = _load();

  /// null = not a verified citizen
  static Future<List<DbRow>?> _load() async {
    if (await ReportService.myCitizenId() == null) return null;
    return AppointmentService.mine();
  }

  Future<void> _reload() async {
    final f = _load();
    setState(() => _future = f);
    try {
      await f;
    } catch (_) {}
  }

  Future<void> _request() async {
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const RequestAppointmentPage()),
    );
    if (sent == true) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const AppBarGradient(),
        title: Text(t.appointments),
      ),
      floatingActionButton: FutureBuilder<List<DbRow>?>(
        future: _future,
        builder: (context, snap) => snap.data == null
            ? const SizedBox.shrink()
            : FloatingActionButton.extended(
                icon: const Icon(Icons.add),
                label: Text(t.requestAppointment),
                onPressed: _request,
              ),
      ),
      body: PageBody(
        child: RefreshIndicator(
          onRefresh: _reload,
          child: FutureBuilder<List<DbRow>?>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done &&
                  !snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              Widget message(
                IconData icon,
                String text, [
                Widget? action,
                String? hint,
              ]) => ListView(
                children: [
                  const SizedBox(height: 24),
                  EmptyState(
                    icon: icon,
                    title: text,
                    message: hint,
                    action: action,
                  ),
                ],
              );
              if (snap.hasError) {
                return message(
                  Icons.wifi_off,
                  t.errorGeneric,
                  OutlinedButton.icon(
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh),
                    label: Text(t.retry),
                  ),
                );
              }
              final rows = snap.data;
              if (rows == null) {
                return message(Icons.lock_outline, t.apptOnlyVerified);
              }
              if (rows.isEmpty) {
                return message(
                  Icons.event_available,
                  t.noAppointments,
                  null,
                  t.noAppointmentsHint,
                );
              }
              final today = _ymd(DateTime.now());
              bool upcoming(DbRow r) =>
                  (r['status'] == 'pending' || r['status'] == 'confirmed') &&
                  '${r['appointment_date']}'.compareTo(today) >= 0;
              // upcoming: soonest first; past: newest first
              final next = rows.where(upcoming).toList().reversed.toList();
              final past = rows.where((r) => !upcoming(r)).toList();
              Widget title(String s) => Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
                child: Text(
                  s,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              );
              return ListView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
                children: [
                  if (next.isNotEmpty) title(t.apptUpcoming),
                  for (final r in next)
                    _AppointmentCard(r, canCancel: true, onChanged: _reload),
                  if (past.isNotEmpty) title(t.apptPast),
                  for (final r in past)
                    _AppointmentCard(r, canCancel: false, onChanged: _reload),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _AppointmentCard extends StatelessWidget {
  final DbRow r;
  final bool canCancel;
  final Future<void> Function() onChanged;
  const _AppointmentCard(
    this.r, {
    required this.canCancel,
    required this.onChanged,
  });

  Future<void> _cancel(BuildContext context) async {
    final t = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.apptCancel),
        content: TextField(
          controller: reason,
          maxLength: 500,
          decoration: InputDecoration(labelText: t.apptCancelReason),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t.apptKeep),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(t.apptCancel),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await AppointmentService.cancel('${r['id']}', reason.text);
      messenger.showSnackBar(SnackBar(content: Text(t.apptCancelDone)));
    } on AppointmentFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(_errorText(t, e.error))));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(t.errorGeneric)));
    }
    await onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final status = '${r['status']}';
    final (label, color) = switch (status) {
      'confirmed' => (t.apptConfirmed, StatusColors.good),
      'completed' => (t.apptCompleted, StatusColors.neutral),
      'cancelled' => (t.apptCancelled, StatusColors.bad),
      _ => (t.apptPending, StatusColors.waiting),
    };
    final time = '${r['appointment_time'] ?? ''}';
    final when =
        '${r['appointment_date'] ?? ''} ${time.length >= 5 ? time.substring(0, 5) : time}';
    final byMe = r['cancelled_by_citizen'] == true;
    var note = '${r['status_note'] ?? ''}'.trim();
    if (note == 'Cancelled by the citizen.') note = '';
    final withName = '${r['with_name'] ?? ''}'.trim();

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
                    '${r['subject'] ?? ''}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusBadge(label, color),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.event, size: 18, color: AppColors.textMuted),
                const SizedBox(width: 6),
                Text(_ltr(context, when)),
              ],
            ),
            if (withName.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(
                    Icons.person_outline,
                    size: 18,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 6),
                  Text(t.apptWith(withName)),
                ],
              ),
            ],
            if ('${r['description'] ?? ''}'.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '${r['description']}',
                style: const TextStyle(color: AppColors.textMuted),
              ),
            ],
            if (byMe || note.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  [
                    if (byMe) t.apptYouCancelled,
                    if (note.isNotEmpty) note,
                  ].join(': '),
                ),
              ),
            ],
            if (canCancel)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.red.shade700,
                  ),
                  onPressed: () => _cancel(context),
                  icon: const Icon(Icons.event_busy),
                  label: Text(t.apptCancel),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The request form: subject, details, preferred day and time.
class RequestAppointmentPage extends StatefulWidget {
  const RequestAppointmentPage({super.key});

  @override
  State<RequestAppointmentPage> createState() => _RequestAppointmentPageState();
}

class _RequestAppointmentPageState extends State<RequestAppointmentPage> {
  final _form = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _details = TextEditingController();
  DateTime? _day;
  TimeOfDay? _time;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _subject.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = await showDatePicker(
      context: context,
      firstDate: today.add(const Duration(days: 1)),
      lastDate: today.add(const Duration(days: 60)),
      initialDate: _day ?? today.add(const Duration(days: 1)),
    );
    if (d != null) {
      setState(() {
        _day = d;
        _error = null;
      });
    }
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: _time ?? const TimeOfDay(hour: 9, minute: 0),
    );
    if (t != null) {
      setState(() {
        _time = t;
        _error = null;
      });
    }
  }

  bool get _timeOk {
    final t = _time;
    if (t == null) return false;
    final m = t.hour * 60 + t.minute;
    return m >= 7 * 60 && m <= 18 * 60;
  }

  Future<void> _send() async {
    final t = AppLocalizations.of(context);
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    if (_day == null) return setState(() => _error = t.apptBadDay);
    if (!_timeOk) return setState(() => _error = t.apptBadTime);
    setState(() => _sending = true);
    try {
      await AppointmentService.request(
        subject: _subject.text,
        details: _details.text,
        day: _day!,
        hour: _time!.hour,
        minute: _time!.minute,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t.apptSent)));
      Navigator.of(context).pop(true);
    } on AppointmentFailure catch (e) {
      setState(() => _error = _errorText(t, e.error));
    } catch (_) {
      setState(() => _error = t.errorGeneric);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const AppBarGradient(),
        title: Text(t.requestAppointment),
      ),
      body: PageBody(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextFormField(
                controller: _subject,
                maxLength: 150,
                decoration: InputDecoration(
                  labelText: t.apptSubject,
                  hintText: t.apptSubjectHint,
                  border: const OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v ?? '').trim().length < 3 ? t.apptSubjectShort : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _details,
                maxLength: 1000,
                minLines: 3,
                maxLines: 6,
                decoration: InputDecoration(
                  labelText: t.apptDetails,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickDay,
                      icon: const Icon(Icons.calendar_month),
                      label: Text(
                        _day == null ? t.apptDay : _ltr(context, _ymd(_day!)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickTime,
                      icon: const Icon(Icons.schedule),
                      label: Text(
                        _time == null
                            ? t.apptTime
                            : _ltr(
                                context,
                                '${_two(_time!.hour)}:${_two(_time!.minute)}',
                              ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                t.apptTimeHint,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: Colors.red.shade700)),
              ],
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _sending ? null : _send,
                icon: _sending
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
                label: Text(t.apptSend),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
