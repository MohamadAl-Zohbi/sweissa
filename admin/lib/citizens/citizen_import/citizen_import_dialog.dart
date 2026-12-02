import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/table_import.dart';
import 'citizen_import.dart';
import 'citizen_import_files.dart';
import '../../core/i18n.dart';

enum _Step { input, preview, importing, done }

/// "Import citizens": upload Excel/CSV or paste from Excel, check every row,
/// import the citizen records and (optionally) create their app accounts,
/// then download the login details. Returns true if anything was created.
class CitizenImportDialog extends StatefulWidget {
  const CitizenImportDialog({super.key});

  @override
  State<CitizenImportDialog> createState() => _CitizenImportDialogState();
}

class _CitizenImportDialogState extends State<CitizenImportDialog> {
  _Step _step = _Step.input;
  final _paste = TextEditingController();
  List<CitizenImportRow> _rows = [];
  bool _withAccounts = true;
  bool _busy = false;
  String? _error;
  int _done = 0;
  int _total = 0;

  List<CitizenImportRow> get _valid => _rows.where((r) => r.isValid).toList();
  int get _errorCount => _rows.length - _valid.length;
  int get _warningCount => _valid.where((r) => r.warnings.isNotEmpty).length;
  int get _accountCount =>
      _withAccounts ? _valid.where((r) => r.accountProblem == null).length : 0;
  int get _citizensCreated => _rows.where((r) => r.citizenId != null).length;
  int get _citizensFailed => _rows.where((r) => r.citizenError != null).length;
  int get _accountsCreated => _rows.where((r) => r.accountOk == true).length;
  int get _accountsFailed => _rows.where((r) => r.accountOk == false).length;

  @override
  void dispose() {
    _paste.dispose();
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
      await _check(
        CitizenImport.fromTable(
          TableImport.fromBytes(await f.readAsBytes(), f.name),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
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
      await _check(CitizenImport.fromTable(TableImport.fromText(_paste.text)));
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check(List<CitizenImportRow> rows) async {
    if (rows.isEmpty) throw tr('No rows found.');
    await CitizenImport.check(rows, withAccounts: _withAccounts);
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _step = _Step.preview;
    });
  }

  Future<void> _toggleAccounts(bool v) async {
    setState(() {
      _withAccounts = v;
      _busy = true;
    });
    try {
      if (_rows.isNotEmpty) await CitizenImport.check(_rows, withAccounts: v);
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ------------------------------------------------------------- import
  Future<void> _import() async {
    setState(() {
      _step = _Step.importing;
      _done = 0;
      _total = 1;
      _error = null;
    });
    try {
      await CitizenImport.run(
        _rows,
        withAccounts: _withAccounts,
        progress: (d, t) {
          if (mounted) {
            setState(() {
              _done = d;
              _total = t;
            });
          }
        },
      );
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _step = _Step.done);
  }

  Future<void> _download(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Download failed: {error}', {'error': e}))),
        );
      }
    }
  }

  void _close() => Navigator.pop(context, _citizensCreated > 0);

  // ---------------------------------------------------------------- UI
  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.upload_file),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('Import citizens'),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (_step != _Step.importing)
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: _close,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (_step == _Step.input || _step == _Step.preview)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _withAccounts,
                  onChanged: _busy ? null : (v) => _toggleAccounts(v ?? false),
                  title: Text(tr('Also create app accounts')),
                  subtitle: Text(
                    tr(
                      'Username = phone number. A temporary password is generated for '
                      'each citizen, who must change it at the first login.',
                    ),
                  ),
                ),
              Expanded(child: _body()),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.red),
                  ),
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
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 320,
                child: LinearProgressIndicator(
                  value: _total == 0 ? null : _done / _total,
                ),
              ),
              const SizedBox(height: 12),
              Text('Importing… $_done / $_total'),
              const SizedBox(height: 4),
              Text(
                tr('Please do not close this window.'),
                style: TextStyle(color: Colors.grey),
              ),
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
            '${tr('Columns: {list}', {'list': CitizenImport.columns.join(', ')})}\n${tr('Required: full_name. Dates as yyyy-mm-dd or dd/mm/yyyy. '
            'Gender: male / female / other. Arabic headers are understood too.')}',
            style: const TextStyle(color: Colors.grey),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              icon: const Icon(Icons.download),
              label: Text(tr('Download Excel template')),
              onPressed: () => _download(CitizenImportFiles.downloadTemplate),
            ),
          ),
          TabBar(
            tabs: [
              Tab(icon: Icon(Icons.attach_file), text: tr('Upload file')),
              Tab(
                icon: const Icon(Icons.content_paste),
                text: tr('Paste from Excel'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: TabBarView(
              children: [
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.table_view,
                        size: 64,
                        color: Colors.green,
                      ),
                      const SizedBox(height: 12),
                      Text(tr('Choose an .xlsx or .csv file')),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        icon: const Icon(Icons.folder_open),
                        label: Text(tr('Choose file')),
                        onPressed: _busy ? null : _pickFile,
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      tr(
                        'Select the rows in Excel (with the header row), press Ctrl+C, '
                        'then paste here (Ctrl+V).',
                      ),
                      style: TextStyle(color: Colors.grey),
                    ),
                    SizedBox(height: 8),
                    Expanded(
                      child: TextField(
                        controller: _paste,
                        maxLines: null,
                        expands: true,
                        textAlignVertical: TextAlignVertical.top,
                        style: TextStyle(fontFamily: 'monospace'),
                        decoration: InputDecoration(
                          labelText: tr('Pasted rows'),
                          alignLabelWithHint: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: FilledButton(
                        onPressed: _busy ? null : _readPaste,
                        child: Text(tr('Check rows')),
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
    TextStyle c(Color col) =>
        TextStyle(color: col, fontWeight: FontWeight.w600);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: done
              ? [
                  Text(
                    tr('Citizens created: {n}', {'n': _citizensCreated}),
                    style: c(Colors.green),
                  ),
                  if (_citizensFailed > 0)
                    Text(
                      tr('Citizens failed: {n}', {'n': _citizensFailed}),
                      style: c(Colors.red),
                    ),
                  if (_withAccounts)
                    Text(
                      tr('Accounts created: {n}', {'n': _accountsCreated}),
                      style: c(Colors.green),
                    ),
                  if (_accountsFailed > 0)
                    Text(
                      tr('Accounts failed: {n}', {'n': _accountsFailed}),
                      style: c(Colors.red),
                    ),
                  Text(tr('Skipped (errors): {n}', {'n': _errorCount})),
                ]
              : [
                  Text(tr('Rows: {n}', {'n': _rows.length})),
                  Text(
                    tr('Will be imported: {n}', {'n': _valid.length}),
                    style: c(Colors.green),
                  ),
                  if (_warningCount > 0)
                    Text(
                      tr('With warnings: {n}', {'n': _warningCount}),
                      style: c(Colors.orange.shade800),
                    ),
                  Text(
                    tr('With errors (skipped): {n}', {'n': _errorCount}),
                    style: c(Colors.red),
                  ),
                  if (_withAccounts)
                    Text(
                      tr('App accounts to create: {n}', {'n': _accountCount}),
                    ),
                  if (_busy)
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
        ),
        SizedBox(height: 8),
        Expanded(
          child: SingleChildScrollView(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 40,
                dataRowMinHeight: 36,
                dataRowMaxHeight: 64,
                columns: [
                  DataColumn(label: Text(tr('#'))),
                  DataColumn(label: Text(tr('Status'))),
                  DataColumn(label: Text(tr('Full name'))),
                  DataColumn(label: Text(tr("Father's name"))),
                  DataColumn(label: Text(tr('National ID'))),
                  DataColumn(label: Text(tr('Date of birth'))),
                  DataColumn(label: Text(tr('Phone'))),
                  DataColumn(label: Text(tr('App account'))),
                ],
                rows: [
                  for (final r in _rows)
                    DataRow(
                      color: WidgetStatePropertyAll(_rowColor(r)),
                      cells: [
                        DataCell(Text('${r.line}')),
                        DataCell(
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 320),
                            child: _status(r),
                          ),
                        ),
                        DataCell(Text(r.fullName)),
                        DataCell(Text(r.fatherName)),
                        DataCell(Text(r.nationalId)),
                        DataCell(Text(r.dateOfBirth ?? '')),
                        DataCell(Text(r.phone)),
                        DataCell(_account(r)),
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

  Color? _rowColor(CitizenImportRow r) {
    if (r.citizenError != null || !r.isValid) {
      return Colors.red.withValues(alpha: 0.07);
    }
    if (r.citizenId != null) return Colors.green.withValues(alpha: 0.07);
    if (r.warnings.isNotEmpty) return Colors.orange.withValues(alpha: 0.08);
    return null;
  }

  Widget _status(CitizenImportRow r) {
    if (r.citizenId != null) {
      return const Text('Created', style: TextStyle(color: Colors.green));
    }
    if (r.citizenError != null) {
      return Text(r.citizenError!, style: const TextStyle(color: Colors.red));
    }
    if (!r.isValid) {
      return Text(
        r.errors.join('\n'),
        style: const TextStyle(color: Colors.red),
      );
    }
    if (r.warnings.isNotEmpty) {
      return Text(
        '⚠ ${r.warnings.join('\n⚠ ')}',
        style: TextStyle(color: Colors.orange.shade900, fontSize: 12),
      );
    }
    return const Text('Ready', style: TextStyle(color: Colors.green));
  }

  Widget _account(CitizenImportRow r) {
    if (!_withAccounts || !r.isValid) return const Text('—');
    if (r.accountOk == true) {
      return const Text('Created', style: TextStyle(color: Colors.green));
    }
    if (r.accountOk == false) {
      return Text(
        r.accountError ?? 'Failed',
        style: const TextStyle(color: Colors.red),
      );
    }
    if (r.accountProblem != null) {
      return Text(
        'No account: ${r.accountProblem}',
        style: TextStyle(color: Colors.orange.shade900, fontSize: 12),
      );
    }
    return Text(_step == _Step.done ? '—' : tr('Will be created'));
  }

  Widget _actions() {
    switch (_step) {
      case _Step.input:
        return Align(
          alignment: AlignmentDirectional.centerEnd,
          child: _busy
              ? const CircularProgressIndicator()
              : TextButton(onPressed: _close, child: Text(tr('Cancel'))),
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
              child: Text(tr('Back')),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              icon: const Icon(Icons.group_add),
              label: Text('Import ${_valid.length} citizens'),
              onPressed: _valid.isEmpty || _busy ? null : _import,
            ),
          ],
        );
      case _Step.importing:
        return const SizedBox.shrink();
      case _Step.done:
        return Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            if (_accountsCreated > 0)
              Text(
                tr(
                  'Download the results now – passwords cannot be seen again.',
                ),
                style: TextStyle(color: Colors.orange),
              ),
            OutlinedButton.icon(
              icon: const Icon(Icons.copy),
              label: Text(tr('Copy')),
              onPressed: _copyResults,
            ),
            FilledButton.icon(
              icon: const Icon(Icons.download),
              label: Text(tr('Download results (Excel)')),
              onPressed: () =>
                  _download(() => CitizenImportFiles.downloadResults(_rows)),
            ),
            TextButton(onPressed: _close, child: Text(tr('Close'))),
          ],
        );
    }
  }

  void _copyResults() {
    final lines = [
      'full_name\tnational_id\tusername\ttemporary password\tresult',
    ];
    for (final r in _rows) {
      lines.add(
        [
          r.fullName,
          r.nationalId,
          r.accountOk == true ? (r.username ?? r.phone) : '',
          r.accountOk == true ? r.password : '',
          r.citizenId != null
              ? (r.accountOk == true
                    ? 'citizen + account created'
                    : 'citizen created')
              : 'not imported: ${r.citizenError ?? r.errors.join('; ')}',
        ].join('\t'),
      );
    }
    Clipboard.setData(ClipboardData(text: lines.join('\n')));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(tr('Copied – paste it into Excel'))));
  }
}
