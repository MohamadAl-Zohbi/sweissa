import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/crud/crud_service.dart';
import '../core/crud/format.dart';
import '../core/crud/resource.dart';
import '../core/i18n.dart';
import '../core/one_at_a_time.dart';

/// Status buttons + progress + history for requests (complaints,
/// transactions). The rules (answer required, completed only after
/// approved, timestamps, history) are in the database
/// (17_request_workflows.sql); these buttons only offer the sensible next
/// steps and ask for the note when one is needed.

class WorkflowStep {
  final String to;
  final String label;
  final IconData icon;

  /// Column that receives the text typed by the admin (null: no text).
  final String? noteColumn;
  final String? noteLabel;
  final bool noteRequired;
  final bool danger;
  final bool primary;
  const WorkflowStep(
    this.to,
    this.label,
    this.icon, {
    this.noteColumn,
    this.noteLabel,
    this.noteRequired = false,
    this.danger = false,
    this.primary = false,
  });
}

class Workflow {
  final String table;

  /// The normal path, shown as progress (side exits like "rejected" are
  /// shown as a badge).
  final List<String> path;
  final Map<String, List<WorkflowStep>> next;

  /// Column shown as "Answer / note" under the progress.
  final String noteColumn;
  final String noteTitle;
  const Workflow({
    required this.table,
    required this.path,
    required this.next,
    required this.noteColumn,
    required this.noteTitle,
  });
}

// ------------------------------------------------------------ definitions
const complaintWorkflow = Workflow(
  table: 'complaints',
  path: ['pending', 'reviewing', 'in_progress', 'resolved'],
  noteColumn: 'resolution',
  noteTitle: 'Answer to the citizen',
  next: {
    'pending': [
      WorkflowStep(
        'reviewing',
        'Start review',
        Icons.visibility,
        primary: true,
      ),
      WorkflowStep('in_progress', 'Start work', Icons.construction),
      _rejectComplaint,
    ],
    'reviewing': [
      WorkflowStep(
        'in_progress',
        'Start work',
        Icons.construction,
        primary: true,
      ),
      _resolveComplaint,
      _rejectComplaint,
    ],
    'in_progress': [_resolveComplaint, _rejectComplaint],
    'resolved': [WorkflowStep('in_progress', 'Reopen', Icons.undo)],
    'rejected': [WorkflowStep('reviewing', 'Reopen', Icons.undo)],
  },
);

const _resolveComplaint = WorkflowStep(
  'resolved',
  'Resolve',
  Icons.task_alt,
  noteColumn: 'resolution',
  noteLabel: 'What was done (the citizen will see this)',
  noteRequired: true,
  primary: true,
);
const _rejectComplaint = WorkflowStep(
  'rejected',
  'Reject',
  Icons.block,
  noteColumn: 'resolution',
  noteLabel: 'Why it is rejected (the citizen will see this)',
  noteRequired: true,
  danger: true,
);

const suggestionWorkflow = Workflow(
  table: 'citizen_suggestions',
  path: ['open', 'reviewing', 'accepted', 'implemented'],
  noteColumn: 'admin_response',
  noteTitle: 'Response to the citizen',
  next: {
    'open': [
      WorkflowStep(
        'reviewing',
        'Start review',
        Icons.visibility,
        primary: true,
      ),
      _acceptSuggestion,
      _rejectSuggestion,
    ],
    'reviewing': [_acceptSuggestion, _rejectSuggestion],
    'accepted': [
      WorkflowStep(
        'implemented',
        'Mark implemented',
        Icons.celebration,
        primary: true,
      ),
      _rejectSuggestion,
    ],
    'rejected': [WorkflowStep('reviewing', 'Reopen', Icons.undo)],
    'implemented': [],
  },
);

const _acceptSuggestion = WorkflowStep(
  'accepted',
  'Accept',
  Icons.thumb_up,
  noteColumn: 'admin_response',
  noteLabel: 'Response to the citizen (optional), e.g. "planned for spring"',
  primary: true,
);
const _rejectSuggestion = WorkflowStep(
  'rejected',
  'Reject',
  Icons.block,
  noteColumn: 'admin_response',
  noteLabel: 'Why it is not taken (the citizen will see this)',
  noteRequired: true,
  danger: true,
);

const appointmentWorkflow = Workflow(
  table: 'pen_appointments',
  path: ['pending', 'confirmed', 'completed'],
  noteColumn: 'status_note',
  noteTitle: 'Note for the citizen',
  next: {
    'pending': [
      WorkflowStep(
        'confirmed',
        'Confirm',
        Icons.event_available,
        noteColumn: 'status_note',
        noteLabel: 'Note for the citizen (optional), e.g. "bring your ID"',
        primary: true,
      ),
      _cancelAppointment,
    ],
    'confirmed': [
      WorkflowStep(
        'completed',
        'Mark completed (it took place)',
        Icons.task_alt,
        primary: true,
      ),
      _cancelAppointment,
    ],
    'cancelled': [WorkflowStep('pending', 'Reopen', Icons.undo)],
    'completed': [],
  },
);

const _cancelAppointment = WorkflowStep(
  'cancelled',
  'Cancel appointment',
  Icons.event_busy,
  noteColumn: 'status_note',
  noteLabel: 'Why it is cancelled (the citizen will see this)',
  noteRequired: true,
  danger: true,
);

const transactionWorkflow = Workflow(
  table: 'citizen_transactions',
  path: ['pending', 'processing', 'approved', 'completed'],
  noteColumn: 'status_note',
  noteTitle: 'Note for the citizen',
  next: {
    'pending': [
      WorkflowStep(
        'processing',
        'Start processing',
        Icons.play_arrow,
        primary: true,
      ),
      _approve,
      _rejectTransaction,
    ],
    'processing': [_approve, _rejectTransaction],
    'approved': [
      WorkflowStep(
        'completed',
        'Mark completed (handed over)',
        Icons.inventory,
        primary: true,
      ),
      _rejectTransaction,
    ],
    'rejected': [WorkflowStep('processing', 'Reopen', Icons.undo)],
    'completed': [],
  },
);

const _approve = WorkflowStep(
  'approved',
  'Approve',
  Icons.check_circle,
  noteColumn: 'status_note',
  noteLabel: 'Note for the citizen (optional), e.g. "ready at the counter"',
  primary: true,
);
const _rejectTransaction = WorkflowStep(
  'rejected',
  'Reject',
  Icons.block,
  noteColumn: 'status_note',
  noteLabel: 'Why it is rejected (the citizen will see this)',
  noteRequired: true,
  danger: true,
);

// ------------------------------------------------------------ widget
class WorkflowCard extends StatefulWidget {
  final Workflow flow;
  final DbRow row;
  final VoidCallback reload;

  /// Own buttons instead of the status steps (account requests use
  /// database functions, not a status change).
  final Widget? actions;
  const WorkflowCard({
    super.key,
    required this.flow,
    required this.row,
    required this.reload,
    this.actions,
  });

  @override
  State<WorkflowCard> createState() => _WorkflowCardState();
}

class _WorkflowCardState extends State<WorkflowCard> {
  List<Map<String, dynamic>> _history = [];
  Map<String, String> _names = {};
  bool _busy = false;

  Workflow get f => widget.flow;
  String get _status => '${widget.row['status'] ?? 'pending'}';

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final c = Supabase.instance.client;
      final rows = await c
          .from('status_history')
          .select()
          .eq('table_name', f.table)
          .eq('record_id', widget.row['id'])
          .order('id', ascending: false);
      final ids = {
        for (final r in rows)
          if (r['changed_by'] != null) '${r['changed_by']}',
      };
      final names = <String, String>{};
      if (ids.isNotEmpty) {
        final ps = await c
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', ids.toList());
        for (final p in ps) {
          names['${p['id']}'] = '${p['full_name'] ?? ''}';
        }
      }
      if (mounted) {
        setState(() {
          _history = rows;
          _names = names;
        });
      }
    } catch (_) {
      // the history is extra information; the buttons still work
    }
  }

  Future<void> _go(WorkflowStep step) async {
    String? note;
    if (step.noteColumn != null) {
      note = await _askNote(step);
      if (note == null) return; // went back
    }
    setState(() => _busy = true);
    try {
      await Supabase.instance.client
          .from(f.table)
          .update({
            'status': step.to,
            if (step.noteColumn != null && note!.isNotEmpty)
              step.noteColumn!: note,
          })
          .eq('id', widget.row['id']);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('Status: {status}', {'status': pretty(step.to)})),
        ),
      );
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

  /// Returns the text ('' when optional and empty) or null when cancelled.
  Future<String?> _askNote(WorkflowStep step) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(tr(step.label)),
          content: SizedBox(
            width: 460,
            child: TextField(
              controller: c,
              autofocus: true,
              maxLines: 4,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText:
                    '${tr(step.noteLabel ?? 'Note')}${step.noteRequired ? ' *' : ''}',
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Go back')),
            ),
            FilledButton(
              style: step.danger
                  ? FilledButton.styleFrom(backgroundColor: Colors.red.shade700)
                  : null,
              onPressed: step.noteRequired && c.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(ctx, c.text.trim()),
              child: Text(tr(step.label)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final steps = f.next[_status] ?? const <WorkflowStep>[];
    final note = widget.row[f.noteColumn];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _progress(),
            if (note != null && '$note'.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                tr(f.noteTitle),
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
              SelectableText('$note'),
            ],
            const SizedBox(height: 16),
            if (widget.actions != null)
              widget.actions!
            else if (steps.isEmpty)
              Text(
                tr('Finished. No further steps.'),
                style: TextStyle(color: Colors.grey),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in steps)
                    if (s.danger)
                      TextButton.icon(
                        icon: Icon(s.icon),
                        label: Text(tr(s.label)),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.red.shade700,
                        ),
                        onPressed: _busy
                            ? null
                            : () => oneAtATime(() => _go(s)),
                      )
                    else if (s.primary)
                      FilledButton.icon(
                        icon: Icon(s.icon),
                        label: Text(tr(s.label)),
                        onPressed: _busy
                            ? null
                            : () => oneAtATime(() => _go(s)),
                      )
                    else
                      OutlinedButton.icon(
                        icon: Icon(s.icon),
                        label: Text(tr(s.label)),
                        onPressed: _busy
                            ? null
                            : () => oneAtATime(() => _go(s)),
                      ),
                ],
              ),
            if (_history.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Divider(),
              Text(
                tr('History'),
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              for (final h in _history) _historyLine(h),
            ],
          ],
        ),
      ),
    );
  }

  /// pending ● ── reviewing ● ── in progress ○ ── resolved ○
  Widget _progress() {
    final sideExit = !f.path.contains(_status);
    final reached = sideExit ? -1 : f.path.indexOf(_status);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var i = 0; i < f.path.length; i++) ...[
          if (i > 0)
            Container(
              width: 24,
              height: 2,
              color: i <= reached
                  ? statusColor(f.path[i])
                  : Colors.grey.shade300,
            ),
          _stepChip(f.path[i], done: i <= reached, current: i == reached),
        ],
        if (sideExit) ...[const SizedBox(width: 12), StatusBadge(_status)],
      ],
    );
  }

  Widget _stepChip(String s, {required bool done, required bool current}) {
    final c = done ? statusColor(s) : Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: current ? c.withValues(alpha: 0.12) : null,
        border: Border.all(color: done ? c : Colors.grey.shade300),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            done ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 14,
            color: c,
          ),
          const SizedBox(width: 4),
          Text(
            pretty(s),
            style: TextStyle(
              fontSize: 12,
              fontWeight: current ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyLine(Map<String, dynamic> h) {
    final when = DateTime.tryParse('${h['changed_at']}');
    final who = _names['${h['changed_by']}'];
    final from = h['old_status'];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              when == null ? '' : fmtDateTime(when),
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  from == null
                      ? tr('Created as {status}', {
                          'status': pretty('${h['new_status']}'),
                        })
                      : '${pretty('$from')} → ${pretty('${h['new_status']}')}'
                            '${who != null && who.isNotEmpty ? '  ·  $who' : ''}',
                  style: const TextStyle(fontSize: 13),
                ),
                if (h['note'] != null)
                  Text(
                    '“${h['note']}”',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
