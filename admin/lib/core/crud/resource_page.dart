import 'dart:async';

import 'package:excel/excel.dart' hide Border;
import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../excel_save.dart';
import 'crud_service.dart';
import 'field.dart';
import 'format.dart';
import 'record_detail_page.dart';
import 'record_form.dart';
import 'resource.dart';
import '../i18n.dart';

/// Table page for any resource: search, filters, sort, pages, add, edit,
/// delete, open details, export to Excel.
///
/// [fixed] limits the rows (e.g. {'citizen_id': id} on a citizen's page);
/// those columns are hidden and pre-filled when adding.
class ResourcePage extends StatefulWidget {
  final Resource resource;
  final Map<String, Object?> fixed;

  /// Compact version shown inside a detail page.
  final bool embedded;
  final VoidCallback? onChanged;

  const ResourcePage({
    super.key,
    required this.resource,
    this.fixed = const {},
    this.embedded = false,
    this.onChanged,
  });

  @override
  State<ResourcePage> createState() => _ResourcePageState();
}

class _ResourcePageState extends State<ResourcePage> {
  final _search = TextEditingController();
  final _hScroll = ScrollController(); // wide tables scroll sideways
  Timer? _searchDelay; // search while typing, after a short pause
  final Map<String, String?> _filters = {};
  int _page = 0;
  String? _sort;
  bool _asc = false;
  bool _loading = true;
  bool _exporting = false;
  ArchiveFilter _archive = ArchiveFilter.active;
  String? _error;
  PageResult _data = const PageResult([], 0);

  Resource get r => widget.resource;
  int get _pageSize => widget.embedded ? 10 : 25;
  List<Field> get _cols => r.fields
      .where((f) => f.inList && !widget.fixed.containsKey(f.name))
      .toList();
  Map<String, Object?> get _allFilters => {...widget.fixed, ..._filters};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchDelay?.cancel();
    _search.dispose();
    _hScroll.dispose();
    super.dispose();
  }

  int _loadNo = 0; // only the newest request may update the list

  Future<void> _load() async {
    final no = ++_loadNo;
    setState(() {
      _loading = true;
      _error = null;
    });
    var goBack = false;
    try {
      final d = await CrudService.list(
        r,
        search: _search.text,
        filters: _allFilters,
        page: _page,
        pageSize: _pageSize,
        sort: _sort,
        ascending: _sort == null ? null : _asc,
        archive: _archive,
      );
      if (!mounted || no != _loadNo) return;
      // deleted the last row of the last page -> go one page back
      goBack = d.rows.isEmpty && _page > 0;
      if (!goBack) setState(() => _data = d);
    } catch (e) {
      if (!mounted) return;
      if (no != _loadNo) return;
      setState(() => _error = CrudService.friendlyError(e));
    } finally {
      if (mounted && no == _loadNo) setState(() => _loading = false);
    }
    if (goBack && mounted && no == _loadNo) {
      _page--;
      await _load();
    }
  }

  void _reloadFromStart() {
    _page = 0;
    _load();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _changed() {
    _load();
    widget.onChanged?.call();
  }

  // ------------------------------------------------------------ actions
  Future<void> _openForm([DbRow? row]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RecordFormDialog(
        resource: r,
        row: row,
        initial: widget.fixed,
        locked: widget.fixed.keys.toSet(),
      ),
    );
    if (saved == true) {
      _toast(
        tr(row == null ? '{item} created' : '{item} updated', {
          'item': tr(r.singular),
        }),
      );
      _changed();
    }
  }

  Future<void> _openDetail(DbRow row) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RecordDetailPage(resource: r, id: row['id']),
      ),
    );
    _changed();
  }

  Future<void> _delete(DbRow row) async {
    final ok = await confirmDelete(context, r, row);
    if (!ok) return;
    try {
      await CrudService.delete(r, row);
      _toast(tr('{item} deleted', {'item': tr(r.singular)}));
      _changed();
    } catch (e) {
      _toast(CrudService.friendlyError(e));
    }
  }

  Future<void> _archiveRow(DbRow row) async {
    final reason = await askArchiveReason(context, r, row);
    if (reason == null) return;
    try {
      await CrudService.archive(r, row, reason: reason);
      _toast(tr('{item} archived', {'item': tr(r.singular)}));
      _changed();
    } catch (e) {
      _toast(CrudService.friendlyError(e));
    }
  }

  Future<void> _restoreRow(DbRow row) async {
    try {
      await CrudService.restore(r, row);
      _toast(tr('{item} restored', {'item': tr(r.singular)}));
      _changed();
    } catch (e) {
      _toast(CrudService.friendlyError(e));
    }
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final rows = await CrudService.all(
        r,
        search: _search.text,
        filters: _allFilters,
        sort: _sort,
        ascending: _sort == null ? null : _asc,
        archive: _archive,
      );
      final excel = Excel.createExcel();
      final sheet = excel['Sheet1'];
      const created = Field('created_at', 'Created at', FieldType.dateTime);
      final fields = [...r.fields, if (r.hasCreatedAt) created];
      sheet.appendRow([for (final f in fields) TextCellValue(tr(f.label))]);
      for (final row in rows) {
        sheet.appendRow([for (final f in fields) _excelCell(f, row)]);
      }
      await saveExcel(excel, '${r.table}_${fmtDate(DateTime.now())}');
      _toast('Exported ${rows.length} rows');
    } catch (e) {
      _toast(
        tr('Export failed: {error}', {'error': CrudService.friendlyError(e)}),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  CellValue _excelCell(Field f, DbRow row) {
    final v = row[f.name];
    if (v == null) return TextCellValue('');
    if (f.type == FieldType.phone) return TextCellValue('$v'); // as stored
    if (f.isNumber) {
      final n = toNum(v);
      if (n is int) return IntCellValue(n);
      if (n != null) return DoubleCellValue(n.toDouble());
    }
    return TextCellValue(display(f, row));
  }

  // ---------------------------------------------------------------- UI
  @override
  Widget build(BuildContext context) {
    final searchCols = r.fields
        .where((f) => f.searchable)
        .map((f) => low(tr(f.label)));

    final filters = <Widget>[
      if (searchCols.isNotEmpty)
        SizedBox(
          width: widget.embedded ? 240 : 300,
          child: TextField(
            controller: _search,
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              hintText: tr('Search {what}', {
                'what': searchCols.take(3).join(', '),
              }),
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              isDense: true,
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      icon: Icon(Icons.clear, size: 18),
                      tooltip: tr('Clear'),
                      onPressed: () {
                        _searchDelay?.cancel();
                        _search.clear();
                        _reloadFromStart();
                      },
                    ),
            ),
            onChanged: (_) {
              setState(() {}); // shows / hides the clear button
              _searchDelay?.cancel();
              _searchDelay = Timer(
                const Duration(milliseconds: 400),
                _reloadFromStart,
              );
            },
            onSubmitted: (_) {
              _searchDelay?.cancel();
              _reloadFromStart();
            },
          ),
        ),
      for (final f in r.fields.where(
        (f) =>
            f.filter &&
            f.type == FieldType.choice &&
            !widget.fixed.containsKey(f.name),
      ))
        _filterDropdown(f),
      if (r.archivable)
        _pill(
          active: _archive != ArchiveFilter.active,
          child: DropdownButton<ArchiveFilter>(
            value: _archive,
            items: [
              DropdownMenuItem(
                value: ArchiveFilter.active,
                child: Text(tr('Show: active')),
              ),
              DropdownMenuItem(
                value: ArchiveFilter.archived,
                child: Text(tr('Show: archived')),
              ),
              DropdownMenuItem(
                value: ArchiveFilter.all,
                child: Text(tr('Show: all')),
              ),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _archive = v);
              _reloadFromStart();
            },
          ),
        ),
      IconButton(
        icon: const Icon(Icons.refresh),
        tooltip: tr('Refresh'),
        onPressed: _load,
      ),
    ];
    final actions = <Widget>[
      if (r.canCreate)
        FilledButton.icon(
          icon: const Icon(Icons.add),
          label: Text(tr('Add {item}', {'item': low(tr(r.singular))})),
          onPressed: () => _openForm(),
        ),
      if (!widget.embedded && r.toolbarActions != null)
        ...r.toolbarActions!(context, _reloadFromStart),
      if (!widget.embedded)
        OutlinedButton.icon(
          icon: _exporting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.download),
          label: Text(tr('Export Excel')),
          onPressed: _exporting ? null : _export,
        ),
    ];
    final toolbar = Wrap(
      spacing: 12,
      runSpacing: 12,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: filters,
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: actions,
        ),
      ],
    );

    if (widget.embedded) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          toolbar,
          const SizedBox(height: 8),
          _content(embedded: true),
          _pager(),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
          child: toolbar,
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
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
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 3,
                    child: _loading && _data.rows.isNotEmpty
                        ? const LinearProgressIndicator(minHeight: 3)
                        : null,
                  ),
                  Expanded(child: _content(embedded: false)),
                  if (_data.total > 0) ...[
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                      child: _pager(),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// A filter that looks like the search box (white, rounded, outlined);
  /// tinted when it is not on its default value.
  Widget _pill({required bool active, required Widget child}) => Container(
    height: 42,
    padding: const EdgeInsetsDirectional.only(start: 12, end: 6),
    decoration: BoxDecoration(
      color: active ? AppColors.primary.withValues(alpha: 0.08) : Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: active ? AppColors.primary : AppColors.border),
    ),
    child: DropdownButtonHideUnderline(child: child),
  );

  Widget _filterDropdown(Field f) {
    final value = _filters[f.name];
    return _pill(
      active: value != null,
      child: DropdownButton<String?>(
        value: value,
        hint: Text(tr('{field}: all', {'field': tr(f.label)})),
        items: [
          DropdownMenuItem<String?>(
            value: null,
            child: Text(tr('{field}: all', {'field': tr(f.label)})),
          ),
          for (final c in f.choices)
            DropdownMenuItem<String?>(value: c, child: Text(pretty(c))),
        ],
        onChanged: (v) {
          setState(() => _filters[f.name] = v);
          _reloadFromStart();
        },
      ),
    );
  }

  Widget _content({required bool embedded}) {
    Widget centered(Widget child) => embedded
        ? Padding(
            padding: const EdgeInsets.all(16),
            child: Center(child: child),
          )
        : Center(child: child);

    if (_loading && _data.rows.isEmpty) {
      return centered(const CircularProgressIndicator());
    }
    if (_error != null) {
      return centered(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _load, child: Text(tr('Retry'))),
          ],
        ),
      );
    }
    if (_data.rows.isEmpty) {
      final searching =
          _search.text.isNotEmpty || _filters.values.any((v) => v != null);
      return centered(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: embedded ? 48 : 72,
              height: embedded ? 48 : 72,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                searching ? Icons.search_off : r.icon,
                size: embedded ? 24 : 34,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _archive == ArchiveFilter.archived
                  ? tr('No archived {items}.', {'items': low(tr(r.title))})
                  : !searching
                  ? tr('No {items} yet.', {'items': low(tr(r.title))})
                  : tr('Nothing matches your search.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted),
            ),
            if (searching) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                icon: const Icon(Icons.filter_alt_off_outlined),
                label: Text(tr('Clear search and filters')),
                onPressed: () {
                  _search.clear();
                  setState(() => _filters.clear());
                  _reloadFromStart();
                },
              ),
            ] else if (r.canCreate &&
                _archive != ArchiveFilter.archived &&
                !embedded) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.add),
                label: Text(tr('Add {item}', {'item': low(tr(r.singular))})),
                onPressed: () => _openForm(),
              ),
            ],
          ],
        ),
      );
    }

    final cols = _cols;
    final showArchived = r.archivable && _archive != ArchiveFilter.active;
    final sortIndex = _sort == null
        ? null
        : cols.indexWhere((f) => f.name == _sort);

    final table = DataTable(
      showCheckboxColumn: false,
      columnSpacing: 28,
      horizontalMargin: 20,
      headingRowHeight: 44,
      dataRowMinHeight: 40,
      dataRowMaxHeight: 52,
      sortColumnIndex: (sortIndex == null || sortIndex < 0) ? null : sortIndex,
      sortAscending: _asc,
      columns: [
        for (final f in cols)
          DataColumn(
            label: Text(
              tr(f.label),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            numeric: f.isNumber,
            onSort: f.type == FieldType.ref
                ? null
                : (_, asc) {
                    setState(() {
                      _sort = f.name;
                      _asc = asc;
                    });
                    _reloadFromStart();
                  },
          ),
        if (showArchived) DataColumn(label: Text(tr('Archived'))),
        const DataColumn(label: Text('')),
      ],
      rows: [
        for (final row in _data.rows)
          DataRow(
            onSelectChanged: (_) => _openDetail(row),
            cells: [
              for (final f in cols) DataCell(_cell(f, row)),
              if (showArchived)
                DataCell(
                  Resource.isArchived(row)
                      ? Tooltip(
                          message: row['archive_reason'] ?? '',
                          child: Text(
                            display(
                              const Field(
                                'archived_at',
                                '',
                                FieldType.dateTime,
                              ),
                              row,
                            ),
                            style: const TextStyle(color: Colors.grey),
                          ),
                        )
                      : const Text('—'),
                ),
              DataCell(_rowMenu(row)),
            ],
          ),
      ],
    );

    final horizontal = LayoutBuilder(
      builder: (context, box) => Scrollbar(
        controller: _hScroll,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _hScroll,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 10),
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth),
            child: table,
          ),
        ),
      ),
    );
    if (embedded) return horizontal;
    return SingleChildScrollView(child: horizontal);
  }

  Widget _cell(Field f, DbRow row) {
    final v = row[f.name];
    if (f.badge && v != null) return StatusBadge('$v');
    if (f.type == FieldType.file) {
      return v == null || '$v'.isEmpty
          ? const SizedBox.shrink()
          : const Icon(Icons.attach_file, size: 18, color: Colors.grey);
    }
    if (f.type == FieldType.boolean) {
      return Icon(
        v == true ? Icons.check_circle : Icons.remove_circle_outline,
        size: 18,
        color: v == true ? Colors.green : Colors.grey,
      );
    }
    final text = display(f, row);
    if (text.isEmpty) {
      return const Text('—', style: TextStyle(color: AppColors.border));
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 260),
      child: Text(text, overflow: TextOverflow.ellipsis),
    );
  }

  Widget _rowMenu(DbRow row) {
    return PopupMenuButton<String>(
      tooltip: tr('Actions'),
      onSelected: (a) {
        switch (a) {
          case 'open':
            _openDetail(row);
          case 'edit':
            _openForm(row);
          case 'delete':
            _delete(row);
          case 'archive':
            _archiveRow(row);
          case 'restore':
            _restoreRow(row);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'open',
          child: ListTile(
            leading: Icon(Icons.open_in_new),
            title: Text(tr('Open')),
          ),
        ),
        if (r.canEdit)
          PopupMenuItem(
            value: 'edit',
            child: ListTile(leading: Icon(Icons.edit), title: Text(tr('Edit'))),
          ),
        if (r.archivable && r.canEdit)
          Resource.isArchived(row)
              ? PopupMenuItem(
                  value: 'restore',
                  child: ListTile(
                    leading: Icon(Icons.unarchive),
                    title: Text(tr('Restore')),
                  ),
                )
              : PopupMenuItem(
                  value: 'archive',
                  child: ListTile(
                    leading: Icon(Icons.archive_outlined),
                    title: Text(tr('Archive')),
                  ),
                ),
        if (r.canDelete)
          const PopupMenuItem(
            value: 'delete',
            child: ListTile(
              leading: Icon(Icons.delete_outline, color: Colors.red),
              title: Text('Delete', style: TextStyle(color: Colors.red)),
            ),
          ),
      ],
    );
  }

  Widget _pager() {
    final total = _data.total;
    if (total == 0) return const SizedBox.shrink();
    final from = _page * _pageSize + 1;
    final to = (from + _data.rows.length - 1);
    final last = to >= total;
    return Row(
      children: [
        Text(
          tr('{from}–{to} of {total}', {
            'from': from,
            'to': to,
            'total': total,
          }),
          style: const TextStyle(color: AppColors.textMuted),
        ),
        const Spacer(),
        IconButton(
          icon: const Icon(Icons.chevron_left),
          tooltip: tr('Previous'),
          onPressed: _page == 0 || _loading
              ? null
              : () {
                  _page--;
                  _load();
                },
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          tooltip: tr('Next'),
          onPressed: last || _loading
              ? null
              : () {
                  _page++;
                  _load();
                },
        ),
      ],
    );
  }
}

/// "Archive X?" dialog with an optional reason.
/// Returns the reason ('' when none was given), or null when cancelled.
Future<String?> askArchiveReason(BuildContext context, Resource r, DbRow row) {
  final reason = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('Archive {item}?', {'item': low(tr(r.singular))})),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                '"{name}" will be hidden from the lists and from the citizen '
                'app. Nothing is deleted and it can be restored at any time.',
                {'name': r.titleOf(row)},
              ),
            ),
            if (row['profile_id'] != null) ...[
              const SizedBox(height: 8),
              Text(
                tr(
                  'Their app account will be frozen: they cannot log in any more. '
                  'Restoring the record does not unfreeze it automatically.',
                ),
                style: TextStyle(color: Colors.deepOrange),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: reason,
              autofocus: true,
              decoration: InputDecoration(
                labelText: tr('Reason (optional)'),
                hintText: tr('e.g. moved away, duplicate record'),
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(tr('Cancel')),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.archive_outlined),
          label: Text(tr('Archive')),
          onPressed: () => Navigator.pop(ctx, reason.text),
        ),
      ],
    ),
  );
}

/// "Delete X?" confirmation. Returns true when confirmed.
Future<bool> confirmDelete(BuildContext context, Resource r, DbRow row) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('Delete {item}?', {'item': low(tr(r.singular))})),
      content: Text(
        tr('"{name}" will be deleted permanently.', {'name': r.titleOf(row)}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(tr('Cancel')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(tr('Delete')),
        ),
      ],
    ),
  );
  return ok == true;
}
