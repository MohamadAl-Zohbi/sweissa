import 'dart:async';

import 'package:flutter/material.dart';

import 'crud_service.dart';
import 'field.dart';
import 'resource.dart';
import '../i18n.dart';

/// Search dialog to choose a row of another table. Returns the picked row.
class RefPickerDialog extends StatefulWidget {
  final RefSpec spec;
  final String title;
  const RefPickerDialog({super.key, required this.spec, required this.title});

  @override
  State<RefPickerDialog> createState() => _RefPickerDialogState();
}

class _RefPickerDialogState extends State<RefPickerDialog> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<DbRow> _rows = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await CrudService.searchRef(widget.spec, _search.text);
      if (!mounted) return;
      setState(() => _rows = rows);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = CrudService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _load);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Choose {item}', {'item': low(widget.title)})),
      content: SizedBox(
        width: 480,
        height: 420,
        child: Column(
          children: [
            TextField(
              controller: _search,
              autofocus: true,
              decoration: InputDecoration(
                hintText: tr('Search…'),
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: _onChanged,
            ),
            const SizedBox(height: 8),
            Expanded(child: _list()),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
      ],
    );
  }

  Widget _list() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Center(child: Text(_error!));
    if (_rows.isEmpty) return Center(child: Text(tr('Nothing found.')));
    return ListView.separated(
      itemCount: _rows.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) => ListTile(
        dense: true,
        title: Text(CrudService.refLabel(widget.spec, _rows[i])),
        onTap: () => Navigator.pop(context, _rows[i]),
      ),
    );
  }
}
