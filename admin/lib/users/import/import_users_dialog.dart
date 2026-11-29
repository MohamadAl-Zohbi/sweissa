import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../users_service.dart';
import 'import_files.dart';
import 'import_parser.dart';
import 'import_row.dart';

enum _Step { input, preview, importing, done }

/// Import many users at once: upload Excel/CSV or paste from Excel,
/// check the rows, import, then download the passwords.
/// Returns true if at least one user was created.
class ImportUsersDialog extends StatefulWidget {
  const ImportUsersDialog({super.key});

  @override
  State<ImportUsersDialog> createState() => _ImportUsersDialogState();
}

class _ImportUsersDialogState extends State<ImportUsersDialog> {
  _Step _step = _Step.input;
  final _pasteController = TextEditingController();
  List<ImportRow> _rows = [];
  String? _error;
  bool _busy = false;
  int _done = 0;

  int get _validCount => _rows.where((r) => r.isValid).length;
  int get _createdCount => _rows.where((r) => r.imported == true).length;
  int get _failedCount => _rows.where((r) => r.imported == false).length;

  @override
  void dispose() {
    _pasteController.dispose();
    super.dispose();
  }

  // -------------------------------------------------------------- input
  Future<void> _pickFile() async {
    setState(() => _error = null);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'csv'],
      );
      if (files.isEmpty) return;
      setState(() => _busy = true);
      final f = files.first;
      final bytes = await f.readAsBytes();
      await _check(ImportParser.fromBytes(bytes, f.name));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _readPaste() async {
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await _check(ImportParser.fromPastedText(_pasteController.text));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check(List<ImportRow> rows) async {
    if (rows.isEmpty) throw 'No rows found.';
    final existing = await UsersService.existingPhones(
        rows.map((r) => r.phone).where((p) => p.isNotEmpty).toList());
    ImportRow.validateAll(rows, existing);
    setState(() {
      _rows = rows;
      _step = _Step.preview;
    });
  }

  // ------------------------------------------------------------- import
  Future<void> _import() async {
    final toImport = _rows.where((r) => r.isValid).toList();
    setState(() {
      _step = _Step.importing;
      _done = 0;
      _error = null;
    });

    const batch = 25;
    for (var i = 0; i < toImport.length; i += batch) {
      final part = toImport.sublist(
          i, i + batch > toImport.length ? toImport.length : i + batch);
      try {
        final results = await UsersService.bulkCreate(
            part.map((r) => r.toJson()).toList());
        for (var j = 0; j < part.length; j++) {
          final res = j < results.length ? results[j] : null;
          part[j].imported = res?['ok'] == true;
          part[j].importError = res?['error'] as String?;
        }
      } catch (e) {
        for (final r in part) {
          r.imported = false;
          r.importError = e.toString();
        }
      }
      if (!mounted) return;
      setState(() => _done += part.length);
    }
    setState(() => _step = _Step.done);
  }

  Future<void> _download(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Download failed: $e')));
      }
    }
  }

  // ---------------------------------------------------------------- UI
  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900, maxHeight: 700),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.upload_file),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('Import users',
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold)),
                  ),
                  if (_step != _Step.importing)
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () =>
                          Navigator.pop(context, _createdCount > 0),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(child: _body()),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, style: const TextStyle(color: Colors.red)),
                ),
              const SizedBox(height: 12),
              _actions(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() {
    switch (_step) {
      case _Step.input:
        return _inputView();
      case _Step.preview:
      case _Step.done:
        return _table();
      case _Step.importing:
        final total = _rows.where((r) => r.isValid).length;
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 300,
                child: LinearProgressIndicator(
                    value: total == 0 ? null : _done / total),
              ),
              const SizedBox(height: 12),
              Text('Creating users... $_done / $total'),
              const SizedBox(height: 4),
              const Text('Please do not close this window.',
                  style: TextStyle(color: Colors.grey)),
            ],
          ),
        );
    }
  }

  Widget _inputView() {
    return DefaultTabController(
      length: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Columns: ${ImportParser.columns.join(', ')}\n'
            'Required: full_name, phone. Empty role = user. '
            'Empty password = generated automatically.',
            style: const TextStyle(color: Colors.grey),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              icon: const Icon(Icons.download),
              label: const Text('Download Excel template'),
              onPressed: () => _download(ImportFiles.downloadTemplate),
            ),
          ),
          const TabBar(tabs: [
            Tab(icon: Icon(Icons.attach_file), text: 'Upload file'),
            Tab(icon: Icon(Icons.content_paste), text: 'Paste from Excel'),
          ]),
          const SizedBox(height: 12),
          Expanded(
            child: TabBarView(
              children: [
                // ---- upload ----
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.table_view, size: 64, color: Colors.green),
                      const SizedBox(height: 12),
                      const Text('Choose an .xlsx or .csv file'),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        icon: const Icon(Icons.folder_open),
                        label: const Text('Choose file'),
                        onPressed: _busy ? null : _pickFile,
                      ),
                    ],
                  ),
                ),
                // ---- paste ----
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                        'Select the rows in Excel, press Ctrl+C, then paste here (Ctrl+V).',
                        style: TextStyle(color: Colors.grey)),
                    const SizedBox(height: 8),
                    Expanded(
                      child: TextField(
                        controller: _pasteController,
                        maxLines: null,
                        expands: true,
                        textAlignVertical: TextAlignVertical.top,
                        style: const TextStyle(fontFamily: 'monospace'),
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          hintText:
                              'full_name\tphone\trole\tpassword\temail\nAli Hassan\t71111111\tuser',
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: FilledButton(
                        onPressed: _busy ? null : _readPaste,
                        child: const Text('Check rows'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _table() {
    final done = _step == _Step.done;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 16,
          children: done
              ? [
                  Text('✅ Created: $_createdCount',
                      style: const TextStyle(color: Colors.green)),
                  Text('❌ Failed: $_failedCount',
                      style: const TextStyle(color: Colors.red)),
                  Text('Skipped (invalid): ${_rows.length - _validCount}'),
                ]
              : [
                  Text('Rows: ${_rows.length}'),
                  Text('Ready: $_validCount',
                      style: const TextStyle(color: Colors.green)),
                  Text('With problems: ${_rows.length - _validCount}',
                      style: const TextStyle(color: Colors.red)),
                ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: SingleChildScrollView(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 40,
                dataRowMinHeight: 36,
                dataRowMaxHeight: 56,
                columns: const [
                  DataColumn(label: Text('#')),
                  DataColumn(label: Text('Status')),
                  DataColumn(label: Text('Full name')),
                  DataColumn(label: Text('Phone')),
                  DataColumn(label: Text('Role')),
                  DataColumn(label: Text('Password')),
                  DataColumn(label: Text('Email')),
                ],
                rows: [
                  for (final r in _rows)
                    DataRow(
                      color: WidgetStatePropertyAll(_rowColor(r)),
                      cells: [
                        DataCell(Text('${r.line}')),
                        DataCell(_status(r)),
                        DataCell(Text(r.fullName)),
                        DataCell(Text(r.phone)),
                        DataCell(Text(r.role)),
                        DataCell(Text(r.passwordGenerated ? '(auto)' : '••••••')),
                        DataCell(Text(r.email ?? '')),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Color? _rowColor(ImportRow r) {
    if (r.imported == true) return Colors.green.withValues(alpha: 0.08);
    if (r.imported == false || !r.isValid) return Colors.red.withValues(alpha: 0.08);
    return null;
  }

  Widget _status(ImportRow r) {
    if (r.imported == true) {
      return const Text('Created', style: TextStyle(color: Colors.green));
    }
    if (r.imported == false) {
      return Text(r.importError ?? 'Failed',
          style: const TextStyle(color: Colors.red));
    }
    if (!r.isValid) {
      return Text(r.errors.join(', '), style: const TextStyle(color: Colors.red));
    }
    return const Text('Ready', style: TextStyle(color: Colors.green));
  }

  Widget _actions() {
    switch (_step) {
      case _Step.input:
        return Align(
          alignment: AlignmentDirectional.centerEnd,
          child: _busy
              ? const CircularProgressIndicator()
              : TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel')),
        );
      case _Step.preview:
        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () => setState(() {
                _step = _Step.input;
                _rows = [];
              }),
              child: const Text('Back'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              icon: const Icon(Icons.group_add),
              label: Text('Import $_validCount users'),
              onPressed: _validCount == 0 ? null : _import,
            ),
          ],
        );
      case _Step.importing:
        return const SizedBox.shrink();
      case _Step.done:
        return Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            const Text(
              'Download the results now — passwords cannot be seen again.',
              style: TextStyle(color: Colors.orange),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.copy),
              label: const Text('Copy'),
              onPressed: _copyResults,
            ),
            FilledButton.icon(
              icon: const Icon(Icons.download),
              label: const Text('Download results (Excel)'),
              onPressed: () =>
                  _download(() => ImportFiles.downloadResults(_rows)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, _createdCount > 0),
              child: const Text('Close'),
            ),
          ],
        );
    }
  }

  void _copyResults() {
    final lines = ['full_name\tusername\tpassword\tstatus'];
    for (final r in _rows) {
      final ok = r.imported == true;
      lines.add([
        r.fullName,
        r.phone,
        ok ? r.password : '',
        ok ? 'created' : 'failed: ${r.importError ?? r.errors.join(', ')}',
      ].join('\t'));
    }
    Clipboard.setData(ClipboardData(text: lines.join('\n')));
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Copied — paste it into Excel')));
  }
}
