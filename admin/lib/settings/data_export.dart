import 'package:excel/excel.dart' hide Border;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_theme.dart';
import '../core/crud/crud_service.dart';
import '../core/crud/field.dart';
import '../core/crud/format.dart';
import '../core/crud/resource.dart';
import '../core/excel_save.dart';
import '../core/i18n.dart';
import '../registry.dart';

/// "Export all data": one Excel file, a summary sheet, then one sheet per
/// table (archived records included and marked) and one for the app
/// accounts. A copy people can read and keep (e.g. monthly on a USB drive);
/// the full restorable backup is the nightly encrypted one (backup/).
class DataExportCard extends StatefulWidget {
  const DataExportCard({super.key});

  @override
  State<DataExportCard> createState() => _DataExportCardState();
}

class _DataExportCardState extends State<DataExportCard> {
  bool _busy = false;
  String? _progress;

  Future<void> _export() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final result = await exportAllData(
        onProgress: (done, total, name) {
          if (mounted) {
            setState(
              () => _progress = tr('Reading {done} of {total}: {name}', {
                'done': '$done',
                'total': '$total',
                'name': name,
              }),
            );
          }
        },
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.failed.isEmpty
                ? tr('Exported {rows} rows from {tables} tables', {
                    'rows': '${result.rows}',
                    'tables': '${result.tables}',
                  })
                : tr('Exported, but these could not be read: {names}', {
                    'names': result.failed.join(', '),
                  }),
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            tr('Export failed: {error}', {
              'error': CrudService.friendlyError(e),
            }),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
                  child: const Icon(
                    Icons.inventory_2_outlined,
                    size: 18,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  tr('Export all data'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              tr(
                'Downloads one Excel file with every table (archived records '
                'included) and the app accounts. Keep a copy every month in a '
                'safe place, e.g. a USB drive at the municipality. It holds '
                'personal data - do not share it.',
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textMuted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : _export,
                  icon: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download),
                  label: Text(tr('Export all data')),
                ),
                if (_progress != null)
                  Text(
                    _progress!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ExportResult {
  final int tables;
  final int rows;
  final List<String> failed;
  const ExportResult(this.tables, this.rows, this.failed);
}

/// Excel sheet names: at most 31 characters, none of : \ / ? * [ ],
/// and unique.
String sheetName(String name, Set<String> used) {
  var base = name.replaceAll(RegExp(r'[:\\/?*\[\]]'), ' ').trim();
  if (base.isEmpty) base = 'Sheet';
  if (base.length > 31) base = base.substring(0, 31).trim();
  var out = base;
  var i = 2;
  while (used.contains(out.toLowerCase())) {
    final suffix = ' ($i)';
    final cut = base.length + suffix.length > 31
        ? 31 - suffix.length
        : base.length;
    out = '${base.substring(0, cut).trim()}$suffix';
    i++;
  }
  used.add(out.toLowerCase());
  return out;
}

const _createdAt = Field('created_at', 'Created at', FieldType.dateTime);

CellValue _cell(Field f, DbRow row) {
  final v = row[f.name];
  if (v == null) return TextCellValue('');
  if (f.type == FieldType.phone) return TextCellValue('$v'); // as stored
  if (f.isNumber) {
    final n = toNum(v);
    if (n is int) return IntCellValue(n);
    if (n != null) return DoubleCellValue(n.toDouble());
  }
  if (f.type == FieldType.boolean) {
    return TextCellValue(v == true ? tr('Yes') : tr('No'));
  }
  return TextCellValue(display(f, row));
}

Future<ExportResult> exportAllData({
  void Function(int done, int total, String name)? onProgress,
}) async {
  final excel = Excel.createExcel();
  final used = <String>{};
  final summary = sheetName(tr('Summary'), used);
  excel.rename('Sheet1', summary);
  excel.setDefaultSheet(summary);

  final counts = <(String, String)>[]; // (sheet, rows or error)
  final failed = <String>[];
  var rows = 0;
  final total = allResources.length + 1;
  var done = 0;

  for (final r in allResources) {
    final title = tr(r.title);
    onProgress?.call(++done, total, title);
    try {
      final data = await CrudService.all(
        r,
        archive: r.archivable ? ArchiveFilter.all : ArchiveFilter.active,
        max: 1000000,
      );
      final sheet = excel[sheetName(title, used)];
      final fields = [...r.fields, if (r.hasCreatedAt) _createdAt];
      sheet.appendRow([
        for (final f in fields) TextCellValue(tr(f.label)),
        if (r.archivable) TextCellValue(tr('Archived')),
      ]);
      for (final row in data) {
        sheet.appendRow([
          for (final f in fields) _cell(f, row),
          if (r.archivable)
            TextCellValue(Resource.isArchived(row) ? tr('Yes') : ''),
        ]);
      }
      counts.add((title, '${data.length}'));
      rows += data.length;
    } catch (e) {
      failed.add(title);
      counts.add((title, tr('could not be read')));
    }
  }

  // app accounts (managed on the custom Users page, not a Resource)
  final accounts = tr('Users & accounts');
  onProgress?.call(++done, total, accounts);
  try {
    final data = await Supabase.instance.client
        .from('profiles')
        .select(
          'full_name, phone, email, role, is_active, awaiting_approval, '
          'device_name, created_at',
        )
        .order('created_at');
    final sheet = excel[sheetName(accounts, used)];
    sheet.appendRow([
      for (final h in [
        'Full name',
        'Phone',
        'Email',
        'Role',
        'Active',
        'Waiting for approval',
        'Device',
        'Created at',
      ])
        TextCellValue(tr(h)),
    ]);
    for (final p in data) {
      String yn(Object? v) => v == true ? tr('Yes') : tr('No');
      sheet.appendRow([
        TextCellValue('${p['full_name'] ?? ''}'),
        TextCellValue('${p['phone'] ?? ''}'),
        TextCellValue('${p['email'] ?? ''}'),
        TextCellValue(tr('${p['role'] ?? ''}')),
        TextCellValue(yn(p['is_active'])),
        TextCellValue(yn(p['awaiting_approval'])),
        TextCellValue('${p['device_name'] ?? ''}'),
        TextCellValue(display(_createdAt, p)),
      ]);
    }
    counts.add((accounts, '${data.length}'));
    rows += data.length;
  } catch (e) {
    failed.add(accounts);
    counts.add((accounts, tr('could not be read')));
  }

  // summary first: when, what, how many
  final s = excel[summary];
  s.appendRow([TextCellValue(tr('Sweissa municipality - all data'))]);
  s.appendRow([
    TextCellValue(tr('Exported at')),
    TextCellValue(fmtDateTime(DateTime.now())),
  ]);
  s.appendRow([
    TextCellValue(tr('Exported by')),
    TextCellValue(Supabase.instance.client.auth.currentUser?.phone ?? ''),
  ]);
  s.appendRow([TextCellValue('')]);
  s.appendRow([TextCellValue(tr('Sheet')), TextCellValue(tr('Rows'))]);
  for (final (name, n) in counts) {
    final asInt = int.tryParse(n);
    s.appendRow([
      TextCellValue(name),
      asInt != null ? IntCellValue(asInt) : TextCellValue(n),
    ]);
  }

  await saveExcel(excel, 'sweissa_all_data_${fmtDate(DateTime.now())}');
  return ExportResult(allResources.length + 1 - failed.length, rows, failed);
}
