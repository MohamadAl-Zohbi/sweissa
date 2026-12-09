import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/crud/crud_service.dart';
import '../core/crud/record_detail_page.dart';
import '../core/crud/record_form.dart';
import '../core/crud/resource.dart';
import '../core/i18n.dart';
import '../core/one_at_a_time.dart';
import '../core/phone_format.dart';
import '../requests/request_workflow.dart';

/// Review of one account request: the citizens that may be this person
/// (with warnings), and the admin's buttons. Every rule is checked again
/// in the database (22_account_requests.sql); this card only shows the
/// sensible choices and asks for the note when one is needed.

const accountRequestWorkflow = Workflow(
  table: 'account_requests',
  path: ['pending', 'approved'],
  noteColumn: 'status_note',
  noteTitle: 'Note for the person',
  next: {},
);

/// One citizen that may be the person of the request.
class _Match {
  final DbRow m;
  _Match(this.m);
  String get id => '${m['citizen_id']}';
  String get name => '${m['full_name'] ?? ''}';
  bool get archived => m['archived'] == true;
  bool get hasAccount => m['has_account'] == true;
  bool get sameId => m['same_national_id'] == true;
  bool get samePhone => m['same_phone'] == true;
  bool get similarName => m['similar_name'] == true;
  bool get linkable => !archived && !hasAccount;
}

class AccountRequestReview extends StatefulWidget {
  final DbRow row;
  final VoidCallback reload;
  const AccountRequestReview({
    super.key,
    required this.row,
    required this.reload,
  });

  @override
  State<AccountRequestReview> createState() => _AccountRequestReviewState();
}

class _AccountRequestReviewState extends State<AccountRequestReview> {
  final _c = Supabase.instance.client;
  List<_Match>? _matches;
  String? _loadError;
  bool _busy = false;

  DbRow get r => widget.row;
  String get _status => '${r['status'] ?? 'pending'}';
  bool get _open => _status == 'pending' || _status == 'needs_info';

  @override
  void initState() {
    super.initState();
    _loadMatches();
  }

  Future<void> _loadMatches() async {
    try {
      final rows =
          await _c.rpc(
                'account_request_matches',
                params: {'p_request': r['id']},
              )
              as List;
      if (mounted) {
        setState(
          () => _matches = [for (final x in rows) _Match(DbRow.from(x))],
        );
      }
    } catch (e) {
      if (mounted) setState(() => _loadError = CrudService.friendlyError(e));
    }
  }

  // ------------------------------------------------------------- actions
  Future<void> _run(String doneMessage, Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(tr(doneMessage))));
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

  Future<void> _link(String citizenId, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Link the account')),
        content: SizedBox(
          width: 460,
          child: Text(
            tr(
              'Link this account to {name}? The person will see this citizen\'s bills, payments and fees.',
              {'name': name},
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Go back')),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.link),
            onPressed: () => Navigator.pop(ctx, true),
            label: Text(tr('Link')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(
      'The account is linked',
      () => _c.rpc(
        'account_request_link',
        params: {'p_request': r['id'], 'p_citizen': citizenId},
      ),
    );
  }

  /// The normal citizen form, filled from the request; then link.
  Future<void> _createCitizen() async {
    final citizens = ResourceRegistry.byKey['citizens']!;
    final saved = await showDialog<DbRow>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720, maxHeight: 780),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: RecordForm(
              resource: citizens,
              initial: {
                for (final k in const [
                  'full_name',
                  'father_name',
                  'mother_name',
                  'national_id',
                  'date_of_birth',
                  'gender',
                  'phone',
                  'address',
                  'neighborhood',
                ])
                  if (r[k] != null && '${r[k]}'.trim().isNotEmpty) k: r[k],
              },
              onSaved: (row) => Navigator.pop(ctx, row),
              onCancel: () => Navigator.pop(ctx),
            ),
          ),
        ),
      ),
    );
    if (saved == null || saved['id'] == null) return;
    await _run(
      'Citizen created and the account is linked',
      () => _c.rpc(
        'account_request_link',
        params: {'p_request': r['id'], 'p_citizen': saved['id']},
      ),
    );
  }

  /// Returns the text or null when cancelled.
  Future<String?> _askText(String title, String label, {bool danger = false}) {
    final t = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(tr(title)),
          content: SizedBox(
            width: 460,
            child: TextField(
              controller: t,
              autofocus: true,
              maxLines: 4,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: '${tr(label)} *',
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
              style: danger
                  ? FilledButton.styleFrom(backgroundColor: Colors.red.shade700)
                  : null,
              onPressed: t.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(ctx, t.text.trim()),
              child: Text(tr(title)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _askInfo() async {
    final note = await _askText(
      'Ask for more information',
      'What is missing (the person will see this)',
    );
    if (note == null) return;
    await _run(
      'The person was asked for more information',
      () => _c.rpc(
        'account_request_ask_info',
        params: {'p_request': r['id'], 'p_note': note},
      ),
    );
  }

  Future<void> _refuse() async {
    final reason = await _askText(
      'Refuse',
      'Why it is refused (the person will see this)',
      danger: true,
    );
    if (reason == null) return;
    await _run(
      'The request is refused',
      () => _c.rpc(
        'account_request_refuse',
        params: {'p_request': r['id'], 'p_reason': reason},
      ),
    );
  }

  Future<void> _reopen() => _run(
    'The request is open again',
    () => _c.rpc('account_request_reopen', params: {'p_request': r['id']}),
  );

  Future<void> _unlink() async {
    final reason = await _askText(
      'Unlink',
      'Why the link is removed',
      danger: true,
    );
    if (reason == null) return;
    await _run(
      'The link is removed; the request waits for review again',
      () => _c.rpc(
        'account_request_unlink',
        params: {'p_request': r['id'], 'p_reason': reason},
      ),
    );
  }

  Future<void> _openCitizen(String id) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RecordDetailPage(
          resource: ResourceRegistry.byKey['citizens']!,
          id: id,
        ),
      ),
    );
    _loadMatches();
  }

  // ------------------------------------------------------------ widgets
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_open) ...[_matchesCard(), const SizedBox(height: 8)],
        WorkflowCard(
          flow: accountRequestWorkflow,
          row: r,
          reload: widget.reload,
          actions: _buttons(),
        ),
      ],
    );
  }

  Widget _buttons() {
    VoidCallback? guard(Future<void> Function() f) =>
        _busy ? null : () => oneAtATime(f);
    final red = TextButton.styleFrom(foregroundColor: Colors.red.shade700);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (_open) ...[
          FilledButton.icon(
            icon: const Icon(Icons.person_add),
            label: Text(tr('Create citizen from this request')),
            onPressed: guard(_createCitizen),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.help_outline),
            label: Text(tr('Ask for more information')),
            onPressed: guard(_askInfo),
          ),
          TextButton.icon(
            icon: const Icon(Icons.block),
            label: Text(tr('Refuse')),
            style: red,
            onPressed: guard(_refuse),
          ),
        ],
        if (_status == 'refused')
          OutlinedButton.icon(
            icon: const Icon(Icons.undo),
            label: Text(tr('Reopen')),
            onPressed: guard(_reopen),
          ),
        if (_status == 'approved')
          TextButton.icon(
            icon: const Icon(Icons.link_off),
            label: Text(tr('Unlink')),
            style: red,
            onPressed: guard(_unlink),
          ),
      ],
    );
  }

  Widget _matchesCard() {
    final ms = _matches;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Is this person already a citizen?'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              tr(
                'Compare with the citizen records below. Link only when you are sure it is the same person.',
              ),
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 12),
            if (_loadError != null)
              Text(_loadError!, style: TextStyle(color: Colors.red.shade700))
            else if (ms == null)
              const LinearProgressIndicator()
            else ...[
              ..._warnings(ms),
              if (ms.isEmpty)
                Text(
                  tr(
                    'No matching citizen found. Check the person, then create a new citizen from this request.',
                  ),
                )
              else
                for (final m in ms) _matchTile(m),
            ],
          ],
        ),
      ),
    );
  }

  /// The cases where the admin must look twice (e.g. a son who signed up
  /// on his father's phone).
  List<Widget> _warnings(List<_Match> ms) {
    final out = <String>[];
    for (final m in ms) {
      if (m.samePhone && !m.sameId && !m.similarName) {
        out.add(
          tr(
            'This phone belongs to {name} in the citizen records, but the request is for {request}. Check who is really asking.',
            {'name': m.name, 'request': '${r['full_name'] ?? ''}'},
          ),
        );
      }
      if (m.sameId && m.hasAccount) {
        out.add(
          tr(
            'The national ID belongs to {name}, who already has an app account.',
            {'name': m.name},
          ),
        );
      }
      if (m.sameId && m.archived) {
        out.add(
          tr('The national ID belongs to {name}, whose record is archived.', {
            'name': m.name,
          }),
        );
      }
      if (m.sameId && !m.similarName) {
        out.add(
          tr(
            'The national ID belongs to {name}, but the request is for {request}.',
            {'name': m.name, 'request': '${r['full_name'] ?? ''}'},
          ),
        );
      }
    }
    return [
      for (final w in out)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.orange.withValues(alpha: 0.10),
            border: Border.all(color: Colors.orange.shade700),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.warning_amber, color: Colors.orange.shade800),
              const SizedBox(width: 8),
              Expanded(child: Text(w)),
            ],
          ),
        ),
    ];
  }

  Widget _matchTile(_Match m) {
    String v(String k) => '${m.m[k] ?? '—'}';
    Widget chip(String text, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(tr(text), style: TextStyle(fontSize: 12, color: color)),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 220, maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  '${tr('Father name')}: ${v('father_name')} · '
                  '${tr('National ID')}: ${ltr(v('national_id'))} · '
                  '${tr('Date of birth')}: ${ltr(v('date_of_birth'))} · '
                  '${tr('Phone')}: ${ltr(m.m['phone'] == null ? '—' : formatPhone(m.m['phone']))}',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (m.sameId)
                      chip('Same national ID', Colors.green.shade700),
                    if (m.samePhone) chip('Same phone', Colors.blue.shade700),
                    if (m.similarName) chip('Similar name', Colors.blueGrey),
                    if (m.archived) chip('Archived', Colors.red.shade700),
                    if (m.hasAccount)
                      chip('Already has an account', Colors.red.shade700),
                  ],
                ),
              ],
            ),
          ),
          TextButton.icon(
            icon: const Icon(Icons.open_in_new, size: 18),
            label: Text(tr('Open')),
            onPressed: () => _openCitizen(m.id),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.link),
            label: Text(tr('Link')),
            onPressed: _busy || !m.linkable
                ? null
                : () => oneAtATime(() => _link(m.id, m.name)),
          ),
        ],
      ),
    );
  }
}
