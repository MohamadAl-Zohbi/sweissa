import 'package:flutter/material.dart';

import 'crud_service.dart';
import 'record_form.dart';
import 'resource.dart';
import '../i18n.dart';
import '../branding.dart';

/// For tables with exactly one row (municipality settings): a form page.
class SingletonPage extends StatefulWidget {
  final Resource resource;
  const SingletonPage({super.key, required this.resource});

  @override
  State<SingletonPage> createState() => _SingletonPageState();
}

class _SingletonPageState extends State<SingletonPage> {
  DbRow? _row;
  bool _loading = true;
  String? _error;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final row = await CrudService.first(widget.resource);
      if (!mounted) return;
      setState(() {
        _row = row;
        _version++;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = CrudService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _load, child: Text(tr('Retry'))),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: RecordForm(
                  key: ValueKey(_version),
                  resource: widget.resource,
                  row: _row,
                  inline: true,
                  onSaved: (saved) {
                    // a new logo shows in the menu at once
                    if (widget.resource.table == 'municipality_settings') {
                      Branding.load();
                    }
                    setState(() {
                      _row = saved;
                      _version++;
                    });
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(tr('Settings saved'))),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        // extra cards under the form (settings: "Export all data")
        if (widget.resource.detailExtra != null && _row != null) ...[
          const SizedBox(height: 16),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: widget.resource.detailExtra!(context, _row!, _load),
            ),
          ),
        ],
      ],
    );
  }
}
