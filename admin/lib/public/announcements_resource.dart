import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/crud/crud_service.dart';
import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../core/i18n.dart';
import '../core/one_at_a_time.dart';
import '../shared/refs.dart';

/// Announcements sent to the users app as notifications
/// (32_announcements.sql). Sent with the "Send announcement" button; a
/// sent announcement cannot be changed or deleted (it is already on the
/// citizens' phones).
final announcements = Resource(
  key: 'announcements',
  table: 'announcements',
  title: 'Announcements',
  singular: 'Announcement',
  icon: Icons.campaign_outlined,
  titleFields: const ['title'],
  canCreate: false,
  canEdit: false,
  canDelete: false,
  toolbarActions: (context, reload) => [
    FilledButton.icon(
      icon: const Icon(Icons.campaign_outlined),
      label: Text(tr('Send announcement')),
      onPressed: () async {
        final sent = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => const SendAnnouncementDialog(),
        );
        if (sent == true) reload();
      },
    ),
  ],
  fields: [
    F.text('title', 'Title', list: true, search: true, computed: true),
    F.long('body', 'Text', search: true),
    F.text(
      'neighborhood',
      'Sent to (neighbourhood)',
      list: true,
      computed: true,
      hint: 'Empty = everybody',
    ),
    F.integer('recipients', 'Accounts that got it', list: true),
    F.ref('sent_by', 'Sent by', profileRef, computed: true),
    F.dateTime('created_at', 'Sent on', list: true, computed: true),
  ],
);

class SendAnnouncementDialog extends StatefulWidget {
  const SendAnnouncementDialog({super.key});

  @override
  State<SendAnnouncementDialog> createState() => _SendAnnouncementDialogState();
}

class _SendAnnouncementDialogState extends State<SendAnnouncementDialog> {
  final _c = Supabase.instance.client;
  final _title = TextEditingController();
  final _body = TextEditingController();
  List<String> _areas = const [];
  String? _area; // null = everybody
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAreas();
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  /// Neighbourhoods where at least one citizen has the app.
  Future<void> _loadAreas() async {
    try {
      final rows = await _c
          .from('citizens')
          .select('neighborhood')
          .not('profile_id', 'is', null)
          .isFilter('archived_at', null);
      final set = <String>{
        for (final r in rows)
          if ('${r['neighborhood'] ?? ''}'.trim().isNotEmpty)
            '${r['neighborhood']}'.trim(),
      };
      if (mounted) setState(() => _areas = set.toList()..sort());
    } catch (_) {}
  }

  bool get _valid {
    final t = _title.text.trim().length, b = _body.text.trim().length;
    return t >= 3 && t <= 120 && b >= 3 && b <= 1000;
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final n = await _c.rpc(
        'send_announcement',
        params: {
          'p_title': _title.text.trim(),
          'p_body': _body.text.trim(),
          'p_neighborhood': _area,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Sent to {n} account(s)', {'n': '$n'}))),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = CrudService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Send announcement')),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(
                  'It arrives as a notification in the users app. It cannot be changed or taken back after sending.',
                ),
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                maxLength: 120,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: '${tr('Title')} *',
                  hintText: tr('Water cut on Monday'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _body,
                maxLength: 1000,
                maxLines: 5,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: '${tr('Text')} *',
                  border: const OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                initialValue: _area,
                decoration: InputDecoration(
                  labelText: tr('Send to'),
                  border: const OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(tr('Everybody with the app')),
                  ),
                  for (final a in _areas)
                    DropdownMenuItem<String?>(
                      value: a,
                      child: Text(tr('Neighbourhood: {name}', {'name': a})),
                    ),
                ],
                onChanged: (v) => setState(() => _area = v),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(tr('Go back')),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.send),
          label: Text(tr('Send')),
          onPressed: _busy || !_valid ? null : () => oneAtATime(_send),
        ),
      ],
    );
  }
}
