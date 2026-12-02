import 'package:flutter/material.dart';

import 'crud_service.dart';
import 'field.dart';
import 'file_widgets.dart';
import 'format.dart';
import 'record_form.dart';
import 'resource.dart';
import 'resource_page.dart';
import '../i18n.dart';

/// One record: all its fields, links to related records, and the lists
/// of its children (e.g. a citizen's complaints, invoices, documents…).
class RecordDetailPage extends StatefulWidget {
  final Resource resource;
  final Object id;
  const RecordDetailPage({super.key, required this.resource, required this.id});

  @override
  State<RecordDetailPage> createState() => _RecordDetailPageState();
}

class _RecordDetailPageState extends State<RecordDetailPage> {
  DbRow? _row;
  bool _loading = true;
  String? _error;
  int _version = 0; // bumps when children change -> refresh extras
  int _childVersion = 0; // bumps when an extra (button) changed data

  Resource get r => widget.resource;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final row = await CrudService.get(r, widget.id);
      if (!mounted) return;
      setState(() {
        _row = row;
        _version++;
        if (row == null) {
          _error = tr('This {item} no longer exists.', {
            'item': low(tr(r.singular)),
          });
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = CrudService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit() async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RecordFormDialog(resource: r, row: _row),
    );
    if (saved == true) _load(quiet: true);
  }

  Future<void> _archive() async {
    final row = _row;
    if (row == null) return;
    final reason = await askArchiveReason(context, r, row);
    if (reason == null) return;
    await _run(
      () => CrudService.archive(r, row, reason: reason),
      tr('{item} archived', {'item': tr(r.singular)}),
    );
  }

  Future<void> _restore() async {
    final row = _row;
    if (row == null) return;
    await _run(
      () => CrudService.restore(r, row),
      tr('{item} restored', {'item': tr(r.singular)}),
    );
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
      _load(quiet: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(CrudService.friendlyError(e))));
    }
  }

  Future<void> _delete() async {
    final row = _row;
    if (row == null) return;
    if (!await confirmDelete(context, r, row)) return;
    try {
      await CrudService.delete(r, row);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(CrudService.friendlyError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = _row;
    return Scaffold(
      appBar: AppBar(
        title: Text(row == null ? tr(r.singular) : r.titleOf(row)),
        actions: [
          if (row != null && r.canEdit)
            IconButton(
              icon: const Icon(Icons.edit),
              tooltip: tr('Edit'),
              onPressed: _edit,
            ),
          if (row != null && r.archivable && r.canEdit)
            Resource.isArchived(row)
                ? IconButton(
                    icon: const Icon(Icons.unarchive),
                    tooltip: tr('Restore'),
                    onPressed: _restore,
                  )
                : IconButton(
                    icon: const Icon(Icons.archive_outlined),
                    tooltip: tr('Archive'),
                    onPressed: _archive,
                  ),
          if (row != null && r.canDelete)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: tr('Delete'),
              onPressed: _delete,
            ),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading && _row == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null || _row == null) {
      return Center(child: Text(_error ?? 'Not found'));
    }
    final row = _row!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (r.archivable && Resource.isArchived(row)) _archivedBanner(row),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(child: Icon(r.icon)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tr(r.singular),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _fieldsGrid(row),
          ),
        ),
        if (r.detailExtra != null) ...[
          const SizedBox(height: 8),
          KeyedSubtree(
            key: ValueKey(_version),
            child: r.detailExtra!(context, row, () {
              // a button may also have changed the lists below
              setState(() => _childVersion++);
              _load(quiet: true);
            }),
          ),
        ],
        for (final c in r.children) _childSection(c, row),
      ],
    );
  }

  Widget _archivedBanner(DbRow row) {
    const when = Field('archived_at', '', FieldType.dateTime);
    final by = r.field('archived_by');
    final parts = [
      'Archived on ${display(when, row)}',
      if (by != null && row['archived_by'] != null) 'by ${display(by, row)}',
    ];
    final reason = row['archive_reason'];
    return Card(
      color: Colors.blueGrey.shade50,
      child: ListTile(
        leading: const Icon(Icons.archive, color: Colors.blueGrey),
        title: Text(parts.join(' ')),
        subtitle: Text(
          reason == null || '$reason'.isEmpty
              ? 'Hidden from lists and from the citizen app.'
              : 'Reason: $reason',
        ),
        trailing: r.canEdit
            ? OutlinedButton.icon(
                icon: const Icon(Icons.unarchive),
                label: Text(tr('Restore')),
                onPressed: _restore,
              )
            : null,
      ),
    );
  }

  Widget _fieldsGrid(DbRow row) {
    const created = Field('created_at', 'Created', FieldType.dateTime);
    const updated = Field('updated_at', 'Last updated', FieldType.dateTime);
    final fields = [
      ...r.fields,
      if (r.hasCreatedAt) created,
      if (r.hasUpdatedAt) updated,
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth >= 900
            ? (c.maxWidth - 48) / 3
            : c.maxWidth >= 560
            ? (c.maxWidth - 24) / 2
            : c.maxWidth;
        return Wrap(
          spacing: 24,
          runSpacing: 16,
          children: [
            for (final f in fields)
              SizedBox(
                width: f.type == FieldType.multiline ? c.maxWidth : w,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(f.label),
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    const SizedBox(height: 2),
                    _value(f, row),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _value(Field f, DbRow row) {
    final v = row[f.name];
    if (v == null || '$v'.isEmpty) {
      return const Text('—', style: TextStyle(color: Colors.grey));
    }
    if (f.type == FieldType.file) return FileValueView('$v');
    if (f.badge) {
      return Align(alignment: Alignment.centerLeft, child: StatusBadge('$v'));
    }

    final target = f.ref?.resourceKey == null
        ? null
        : ResourceRegistry.byKey[f.ref!.resourceKey];
    if (f.type == FieldType.ref && target != null) {
      return InkWell(
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => RecordDetailPage(resource: target, id: v),
            ),
          );
          _load(quiet: true);
        },
        child: Text(
          display(f, row),
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            decoration: TextDecoration.underline,
          ),
        ),
      );
    }
    return SelectableText(display(f, row));
  }

  Widget _childSection(ChildSpec c, DbRow row) {
    final child = ResourceRegistry.byKey[c.resourceKey];
    if (child == null) return const SizedBox.shrink();
    final parentValue = row[c.parentColumn];
    return Card(
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(child.icon, size: 20),
                const SizedBox(width: 8),
                Text(
                  tr(c.title ?? child.title),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (parentValue == null)
              Text(
                tr('Set "{field}" first to see {items}.', {
                  'field': tr(r.field(c.parentColumn)?.label ?? c.parentColumn),
                  'items': low(tr(c.title ?? child.title)),
                }),
                style: const TextStyle(color: Colors.grey),
              )
            else
              ResourcePage(
                key: ValueKey('${c.resourceKey}-$parentValue-$_childVersion'),
                resource: child,
                fixed: {c.fk: parentValue},
                embedded: true,
                onChanged: () => _load(quiet: true),
              ),
          ],
        ),
      ),
    );
  }
}
