import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/crud/crud_service.dart';
import '../core/crud/format.dart';
import '../core/i18n.dart';

/// "Generate ..." buttons: yearly fees, rent bills, salaries.
/// The work is done by database functions (16_bulk_generation.sql): first
/// a PREVIEW (nothing is written), then Generate. Running it twice never
/// creates doubles: what already exists is skipped.

enum BulkKind { fees, monthlyFees, rent, salaries }

/// Toolbar button for a list page. Calls [reload] when something was made.
Widget bulkButton(BuildContext context, BulkKind kind, VoidCallback reload) {
  final label = switch (kind) {
    BulkKind.fees => 'Generate yearly fees',
    BulkKind.monthlyFees => 'Generate monthly fees',
    BulkKind.rent => 'Generate rent bills',
    BulkKind.salaries => 'Generate salaries',
  };
  return OutlinedButton.icon(
    icon: const Icon(Icons.auto_awesome_motion),
    label: Text(tr(label)),
    onPressed: () async {
      final made = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _BulkDialog(kind),
      );
      if (made == true) reload();
    },
  );
}

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

class _BulkDialog extends StatefulWidget {
  final BulkKind kind;
  const _BulkDialog(this.kind);

  @override
  State<_BulkDialog> createState() => _BulkDialogState();
}

class _BulkDialogState extends State<_BulkDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(text: tr('Municipal fee'));
  final _amount = TextEditingController();
  final _now = DateTime.now();
  late int _year = _now.year;
  late int _month = _now.month;
  String _currency = 'USD';
  String _target = 'households';
  DateTime? _due;

  Map<String, dynamic>? _preview; // result of the preview
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  String get _title => switch (widget.kind) {
    BulkKind.fees => 'Generate yearly fees',
    BulkKind.monthlyFees => 'Generate monthly fees',
    BulkKind.rent => 'Generate rent bills',
    BulkKind.salaries => 'Generate salaries',
  };

  String get _explain => switch (widget.kind) {
    BulkKind.fees =>
      'Creates the same yearly fee for every household (billed to its head) '
          'or for every citizen. A household or citizen that already has a fee '
          'with this name for this year is skipped.',
    BulkKind.monthlyFees =>
      'Creates the same fee for the chosen month for every household (billed '
          'to its head) or for every citizen, e.g. waste collection. A household '
          'or citizen that already has this fee for this month is skipped.',
    BulkKind.rent =>
      'Creates one bill for every ACTIVE rent contract that runs in the chosen '
          'month: amount = monthly rent, due on the contract\'s payment day. '
          'Contracts that already have a bill for that month are skipped.',
    BulkKind.salaries =>
      'Creates one salary row (status "pending") for every ACTIVE employee, '
          'from the salary on the employee\'s record. Employees without a salary '
          'are listed below. Allowances and deductions can be changed per row '
          'afterwards.',
  };

  Future<void> _run(bool preview) async {
    if (_busy) return; // double click
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final c = Supabase.instance.client;
    try {
      final Object? r = switch (widget.kind) {
        BulkKind.fees => await c.rpc(
          'generate_yearly_fees',
          params: {
            'p_fee_name': _name.text.trim(),
            'p_year': _year,
            'p_amount': num.parse(_amount.text.trim().replaceAll(',', '')),
            'p_currency': _currency,
            'p_due_date': _due == null ? null : fmtDate(_due!),
            'p_target': _target,
            'p_preview': preview,
          },
        ),
        BulkKind.monthlyFees => await c.rpc(
          'generate_monthly_fees',
          params: {
            'p_fee_name': _name.text.trim(),
            'p_year': _year,
            'p_month': _month,
            'p_amount': num.parse(_amount.text.trim().replaceAll(',', '')),
            'p_currency': _currency,
            'p_due_date': _due == null ? null : fmtDate(_due!),
            'p_target': _target,
            'p_preview': preview,
          },
        ),
        BulkKind.rent => await c.rpc(
          'generate_rent_bills',
          params: {
            'p_month': fmtDate(DateTime(_year, _month)),
            'p_preview': preview,
          },
        ),
        BulkKind.salaries => await c.rpc(
          'generate_monthly_salaries',
          params: {'p_year': _year, 'p_month': _month, 'p_preview': preview},
        ),
      };
      final res = Map<String, dynamic>.from(r as Map);
      if (!mounted) return;
      if (preview) {
        setState(() => _preview = res);
      } else {
        Navigator.pop(context, (res['created'] ?? 0) > 0);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${tr('Created {n}', {'n': res['created']})}'
              '${(res['skipped_existing'] ?? 0) > 0 ? ' · ${tr('{n} already existed', {'n': res['skipped_existing']})}' : ''}'
              '${(res['skipped'] ?? 0) > 0 ? ' · ${tr('{n} skipped', {'n': res['skipped']})}' : ''}',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = CrudService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Any change to the inputs makes the old preview invalid.
  void _changed(VoidCallback f) => setState(() {
    f();
    _preview = null;
  });

  Widget _yearField() => DropdownButtonFormField<int>(
    initialValue: _year,
    decoration: InputDecoration(
      labelText: tr('Year'),
      border: OutlineInputBorder(),
    ),
    items: [
      for (var y = _now.year - 2; y <= _now.year + 2; y++)
        DropdownMenuItem(value: y, child: Text('$y')),
    ],
    onChanged: (v) => _changed(() => _year = v ?? _year),
  );

  Widget _monthField() => DropdownButtonFormField<int>(
    initialValue: _month,
    decoration: InputDecoration(
      labelText: tr('Month'),
      border: OutlineInputBorder(),
    ),
    items: [
      for (var m = 1; m <= 12; m++)
        DropdownMenuItem(value: m, child: Text(tr(_months[m - 1]))),
    ],
    onChanged: (v) => _changed(() => _month = v ?? _month),
  );

  List<Widget> _fields() {
    switch (widget.kind) {
      case BulkKind.fees:
      case BulkKind.monthlyFees:
        return [
          if (widget.kind == BulkKind.monthlyFees) _monthField(),
          TextFormField(
            controller: _name,
            decoration: InputDecoration(
              labelText: tr('Fee name *'),
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => _changed(() {}),
            validator: (v) =>
                (v ?? '').trim().isEmpty ? tr('Give the fee a name') : null,
          ),
          Row(
            children: [
              Expanded(child: _yearField()),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _amount,
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  decoration: InputDecoration(
                    labelText: tr('Amount *'),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => _changed(() {}),
                  validator: (v) {
                    final n = num.tryParse(
                      (v ?? '').trim().replaceAll(',', ''),
                    );
                    return (n == null || n <= 0) ? tr('More than 0') : null;
                  },
                ),
              ),
              SizedBox(width: 12),
              SizedBox(
                width: 110,
                child: DropdownButtonFormField<String>(
                  initialValue: _currency,
                  decoration: InputDecoration(
                    labelText: tr('Currency'),
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem(value: 'USD', child: Text(tr('USD'))),
                    DropdownMenuItem(value: 'LBP', child: Text(tr('LBP'))),
                  ],
                  onChanged: (v) => _changed(() => _currency = v ?? 'USD'),
                ),
              ),
            ],
          ),
          InputDecorator(
            decoration: InputDecoration(
              labelText: tr('Due date'),
              border: OutlineInputBorder(),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _due == null
                        ? tr(
                            widget.kind == BulkKind.monthlyFees
                                ? 'End of the month'
                                : 'No due date',
                          )
                        : fmtDate(_due!),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _due ?? DateTime(_year, 3, 31),
                      firstDate: DateTime(_now.year - 3),
                      lastDate: DateTime(_now.year + 5),
                    );
                    if (d != null) _changed(() => _due = d);
                  },
                  child: Text(tr('Choose')),
                ),
              ],
            ),
          ),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(
                value: 'households',
                label: Text(tr('Every household')),
                icon: Icon(Icons.home_work),
              ),
              ButtonSegment(
                value: 'citizens',
                label: Text(tr('Every citizen')),
                icon: Icon(Icons.person),
              ),
            ],
            selected: {_target},
            onSelectionChanged: (s) => _changed(() => _target = s.first),
          ),
        ];
      case BulkKind.rent:
      case BulkKind.salaries:
        return [
          Row(
            children: [
              Expanded(child: _monthField()),
              const SizedBox(width: 12),
              Expanded(child: _yearField()),
            ],
          ),
        ];
    }
  }

  Widget _previewBox(Map<String, dynamic> p) {
    final created = p['created'] ?? 0;
    final notes = [for (final n in (p['notes'] as List? ?? const [])) '$n'];
    final what = switch (widget.kind) {
      BulkKind.fees => 'fees',
      BulkKind.monthlyFees => 'fees',
      BulkKind.rent => 'rent bills',
      BulkKind.salaries => 'salary rows',
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: created > 0 ? Colors.blue.shade50 : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Will create {n} {what}', {'n': created, 'what': tr(what)}),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          if ((p['skipped_existing'] ?? 0) > 0)
            Text(
              tr('{n} already exist (skipped)', {'n': p['skipped_existing']}),
            ),
          if ((p['skipped'] ?? 0) > 0)
            Text(
              tr('{n} cannot be created:', {'n': p['skipped']}),
              style: TextStyle(color: Colors.orange.shade900),
            ),
          for (final n in notes.take(12))
            Text('• $n', style: const TextStyle(fontSize: 12)),
          if (notes.length > 12)
            Text(
              tr('… and {n} more', {'n': notes.length - 12}),
              style: const TextStyle(fontSize: 12),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    final canGenerate = p != null && (p['created'] ?? 0) > 0 && !_busy;
    return AlertDialog(
      title: Text(tr(_title)),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(_explain),
                  style: const TextStyle(color: Colors.black54),
                ),
                const SizedBox(height: 16),
                for (final f in _fields()) ...[f, const SizedBox(height: 12)],
                if (p != null) _previewBox(p),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: Text(tr('Cancel')),
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.visibility),
          label: Text(tr('Preview')),
          onPressed: _busy ? null : () => _run(true),
        ),
        FilledButton.icon(
          icon: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.auto_awesome_motion),
          label: Text(
            p == null
                ? tr('Generate')
                : tr('Generate {n}', {'n': p['created'] ?? 0}),
          ),
          // only after a preview, so the admin always sees what will happen
          onPressed: canGenerate ? () => _run(false) : null,
        ),
      ],
    );
  }
}
