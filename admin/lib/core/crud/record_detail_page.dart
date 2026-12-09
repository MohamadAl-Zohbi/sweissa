import 'package:flutter/material.dart';

import '../app_theme.dart';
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
      ),
      body: _body(),
    );
  }

  /// Filled by the database (who / when); shown small at the bottom.
  static const _systemFields = {
    'created_by',
    'updated_by',
    'archived_at',
    'archived_by',
    'archive_reason',
  };

  bool _showEmpty = false;

  Widget _body() {
    if (_loading && _row == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null || _row == null) {
      return Center(child: Text(_error ?? 'Not found'));
    }
    final row = _row!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        if (r.archivable && Resource.isArchived(row)) _archivedBanner(row),
        _header(row),
        const SizedBox(height: 16),
        _panel(
          icon: Icons.info_outline,
          title: tr('Details'),
          child: _fieldsGrid(row),
        ),
        if (r.detailExtra != null) ...[
          const SizedBox(height: 16),
          // extra cards (account, money, payment...) look like the panels
          Theme(
            data: Theme.of(context).copyWith(
              cardTheme: Theme.of(context).cardTheme.copyWith(
                margin: const EdgeInsets.only(bottom: 8),
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: AppColors.border),
                ),
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey(_version),
              child: r.detailExtra!(context, row, () {
                // a button may also have changed the lists below
                setState(() => _childVersion++);
                _load(quiet: true);
              }),
            ),
          ),
        ],
        for (final c in r.children) _childSection(c, row),
        _recordInfo(row),
      ],
    );
  }

  /// Name, type, status and the main actions (labelled buttons).
  Widget _header(DbRow row) {
    final theme = Theme.of(context);
    final badge = r.fields.where((f) => f.badge && row[f.name] != null);
    final archived = r.archivable && Resource.isArchived(row);
    final actions = <Widget>[
      if (r.canEdit)
        FilledButton.icon(
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: Text(tr('Edit')),
          onPressed: _edit,
        ),
      if (r.archivable && r.canEdit)
        OutlinedButton.icon(
          icon: Icon(
            archived ? Icons.unarchive_outlined : Icons.archive_outlined,
            size: 18,
          ),
          label: Text(tr(archived ? 'Restore' : 'Archive')),
          onPressed: archived ? _restore : _archive,
        ),
      if (r.canDelete)
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
          icon: const Icon(Icons.delete_outline, size: 18),
          label: Text(tr('Delete')),
          onPressed: _delete,
        ),
    ];
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _box(),
      child: Wrap(
        spacing: 16,
        runSpacing: 16,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: AppColors.heroGradient,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(r.icon, color: Colors.white, size: 26),
              ),
              const SizedBox(width: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(r.singular).toUpperCase(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.textMuted,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      r.titleOf(row),
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (badge.isNotEmpty || archived) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final f in badge) StatusBadge('${row[f.name]}'),
                          if (archived) StatusBadge('archived'),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (actions.isNotEmpty)
            Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
      ),
    );
  }

  BoxDecoration _box() => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: AppColors.border),
    boxShadow: [
      BoxShadow(
        color: AppColors.primaryDark.withValues(alpha: 0.04),
        blurRadius: 16,
        offset: const Offset(0, 4),
      ),
    ],
  );

  /// A white section with a small icon + title.
  Widget _panel({
    required IconData icon,
    required String title,
    Widget? trailing,
    required Widget child,
  }) {
    return Container(
      decoration: _box(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 18, color: AppColors.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  bool _isEmpty(DbRow row, Field f) {
    final v = row[f.name];
    return v == null || '$v'.trim().isEmpty;
  }

  Widget _fieldsGrid(DbRow row) {
    final all = r.fields.where((f) => !_systemFields.contains(f.name)).toList();
    final empty = all.where((f) => _isEmpty(row, f)).toList();
    final fields = _showEmpty
        ? all
        : all.where((f) => !_isEmpty(row, f)).toList();
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth >= 900
            ? (c.maxWidth - 64) / 3
            : c.maxWidth >= 560
            ? (c.maxWidth - 32) / 2
            : c.maxWidth;
        Widget grid(List<Field> list) => Wrap(
          spacing: 32,
          runSpacing: 18,
          children: [
            for (final f in list)
              SizedBox(
                width: f.type == FieldType.multiline ? c.maxWidth : w,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(f.label),
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    DefaultTextStyle.merge(
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                      child: _value(f, row),
                    ),
                  ],
                ),
              ),
          ],
        );
        final groups = r.grouped(fields);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, g) in groups.indexed) ...[
              if (g.group != null)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 22, bottom: 12),
                  child: Row(
                    children: [
                      Icon(g.group!.icon, size: 16, color: AppColors.primary),
                      const SizedBox(width: 6),
                      Text(
                        tr(g.group!.title),
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(child: Divider(color: AppColors.border)),
                    ],
                  ),
                ),
              grid(g.fields),
            ],
            if (empty.isNotEmpty) ...[
              const SizedBox(height: 10),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.textMuted,
                  padding: EdgeInsets.zero,
                ),
                icon: Icon(
                  _showEmpty ? Icons.expand_less : Icons.expand_more,
                  size: 18,
                ),
                label: Text(
                  _showEmpty
                      ? tr('Hide empty fields')
                      : tr('Show empty fields ({n})', {'n': empty.length}),
                ),
                onPressed: () => setState(() => _showEmpty = !_showEmpty),
              ),
            ],
          ],
        );
      },
    );
  }

  /// Who made / changed the record, and when — small, at the bottom.
  Widget _recordInfo(DbRow row) {
    const created = Field('created_at', 'Created', FieldType.dateTime);
    const updated = Field('updated_at', 'Last updated', FieldType.dateTime);
    final items = <String>[
      for (final f in [
        if (r.hasCreatedAt) created,
        ...r.fields.where(
          (f) =>
              (f.name == 'created_by' || f.name == 'updated_by') &&
              !_isEmpty(row, f),
        ),
        if (r.hasUpdatedAt) updated,
      ])
        if (!_isEmpty(row, f)) '${tr(f.label)}: ${display(f, row)}',
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Wrap(
        spacing: 18,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Icon(Icons.history, size: 16, color: AppColors.textMuted),
          for (final t in items)
            Text(
              t,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
        ],
      ),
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

  Widget _value(Field f, DbRow row) {
    final v = row[f.name];
    if (v == null || '$v'.isEmpty) {
      return const Text('—', style: TextStyle(color: AppColors.textMuted));
    }
    if (f.type == FieldType.file) return FileValueView('$v');
    if (f.type == FieldType.boolean) {
      return Text(tr(v == true ? 'Yes' : 'No'));
    }
    if (f.badge) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: StatusBadge('$v'),
      );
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
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: _panel(
        icon: child.icon,
        title: tr(c.title ?? child.title),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
