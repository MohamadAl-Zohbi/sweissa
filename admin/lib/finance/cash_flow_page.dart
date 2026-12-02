import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/crud/crud_service.dart';
import '../core/crud/format.dart';
import '../shared/refs.dart';
import '../core/i18n.dart';
import '../core/error_text.dart';

/// Cash flow: money in (payments that are not cancelled) and money out
/// (salaries marked paid + supplier bills marked paid), per month and
/// currency, plus what is still to collect. The numbers come from the
/// database views finance_cash_flow / finance_receivables (15_finance.sql);
/// USD and LBP are never added together.
class CashFlowPage extends StatefulWidget {
  const CashFlowPage({super.key});

  @override
  State<CashFlowPage> createState() => _CashFlowPageState();
}

// series colours (categorical slots 1 and 2); text never uses them
const _inColor = Color(0xFF257DE0);
const _outColor = Color(0xFFF47230);

class _Month {
  num moneyIn = 0, salaries = 0, suppliers = 0;
  num get out => salaries + suppliers;
  num get net => moneyIn - out;
}

class _CashFlowPageState extends State<CashFlowPage> {
  List<Map<String, dynamic>> _flow = [];
  List<Map<String, dynamic>> _due = [];
  bool _loading = true;
  String? _error;
  int _year = DateTime.now().year;
  String _currency = 'USD';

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
      final c = Supabase.instance.client;
      final r = await Future.wait<List<Map<String, dynamic>>>([
        c.from('finance_cash_flow').select().order('month'),
        c.from('finance_receivables').select(),
      ]);
      if (!mounted) return;
      setState(() {
        _flow = r[0];
        _due = r[1];
        if (!_currencies.contains(_currency) && _currencies.isNotEmpty) {
          _currency = _currencies.first;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = CrudService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<String> get _currencies {
    final s = <String>{
      'USD',
      for (final r in _flow) '${r['currency']}',
      for (final r in _due) '${r['currency']}',
    };
    return s.toList()
      ..sort((a, b) => a == 'USD' ? -1 : (b == 'USD' ? 1 : a.compareTo(b)));
  }

  List<int> get _years {
    final s = <int>{
      DateTime.now().year,
      for (final r in _flow) int.parse('${r['month']}'.substring(0, 4)),
    };
    return s.toList()..sort((a, b) => b.compareTo(a));
  }

  /// 12 months of the selected year and currency.
  List<_Month> get _months {
    final m = List.generate(12, (_) => _Month());
    for (final r in _flow) {
      final s = '${r['month']}';
      if (r['currency'] != _currency || !s.startsWith('$_year-')) continue;
      final i = int.parse(s.substring(5, 7)) - 1;
      m[i].moneyIn += asNum(r['money_in']);
      m[i].salaries += asNum(r['salaries_out']);
      m[i].suppliers += asNum(r['suppliers_out']);
    }
    return m;
  }

  String _m(num v) => ltr('${groupDigits(v)} $_currency');

  @override
  Widget build(BuildContext context) {
    if (_loading && _flow.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final months = _months;
    final total = _Month();
    for (final m in months) {
      total
        ..moneyIn += m.moneyIn
        ..salaries += m.salaries
        ..suppliers += m.suppliers;
    }
    final due = _due.firstWhere(
      (r) => r['currency'] == _currency,
      orElse: () => const {},
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // ---------------------------------------------------- filters (one row)
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DropdownButton<int>(
              value: _year,
              items: [
                for (final y in _years)
                  DropdownMenuItem(
                    value: y,
                    child: Text(tr('Year {y}', {'y': y})),
                  ),
              ],
              onChanged: (v) => setState(() => _year = v ?? _year),
            ),
            SegmentedButton<String>(
              segments: [
                for (final c in _currencies)
                  ButtonSegment(value: c, label: Text(c)),
              ],
              selected: {_currency},
              onSelectionChanged: (s) => setState(() => _currency = s.first),
            ),
            IconButton(
              tooltip: tr('Refresh'),
              icon: const Icon(Icons.refresh),
              onPressed: _load,
            ),
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ErrorText(_error!),
          ),
        const SizedBox(height: 12),

        // ---------------------------------------------------- headline numbers
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _Tile(
              '${tr('Money in')} · $_year',
              _m(total.moneyIn),
              swatch: _inColor,
            ),
            _Tile(
              '${tr('Money out')} · $_year',
              _m(total.out),
              swatch: _outColor,
              note: tr('Salaries {a} · Suppliers {b}', {
                'a': _m(total.salaries),
                'b': _m(total.suppliers),
              }),
            ),
            _Tile(
              '${tr('Net')} · $_year',
              _m(total.net),
              note: total.net < 0 ? 'More went out than came in' : null,
            ),
            _Tile(
              'Still to collect (now)',
              _m(asNum(due['to_collect'])),
              note: asNum(due['open_bills']) == 1
                  ? tr('1 open bill or fee')
                  : tr('{n} open bills or fees', {'n': due['open_bills'] ?? 0}),
            ),
            _Tile(
              'Overdue (now)',
              _m(asNum(due['overdue'])),
              icon: asNum(due['overdue']) > 0 ? Icons.warning_amber : null,
            ),
          ],
        ),
        const SizedBox(height: 16),

        // ---------------------------------------------------- chart
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      tr('Money in and out per month ({cur}, {year})', {
                        'cur': _currency,
                        'year': _year,
                      }),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const Spacer(),
                    const _Legend(_inColor, 'Money in'),
                    const SizedBox(width: 16),
                    _Legend(_outColor, 'Money out'),
                  ],
                ),
                SizedBox(height: 16),
                SizedBox(
                  height: 240,
                  child: _Bars(months: months, format: _m),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 16),

        // ---------------------------------------------------- table view
        Card(
          child: Padding(
            padding: EdgeInsets.all(8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: [
                  DataColumn(label: Text(tr('Month'))),
                  DataColumn(label: Text(tr('Money in')), numeric: true),
                  DataColumn(label: Text(tr('Salaries')), numeric: true),
                  DataColumn(label: Text(tr('Suppliers')), numeric: true),
                  DataColumn(label: Text(tr('Net')), numeric: true),
                ],
                rows: [
                  for (var i = 0; i < 12; i++)
                    DataRow(
                      cells: [
                        DataCell(Text('${tr(_monthNames[i])} $_year')),
                        DataCell(Text(groupDigits(months[i].moneyIn))),
                        DataCell(Text(groupDigits(months[i].salaries))),
                        DataCell(Text(groupDigits(months[i].suppliers))),
                        DataCell(Text(groupDigits(months[i].net))),
                      ],
                    ),
                  DataRow(
                    color: WidgetStatePropertyAll(Colors.grey.shade100),
                    cells: [
                      DataCell(
                        Text(
                          tr('Total'),
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      for (final v in [
                        total.moneyIn,
                        total.salaries,
                        total.suppliers,
                        total.net,
                      ])
                        DataCell(
                          Text(
                            groupDigits(v),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            tr(
              'Money in = payments received (cancelled payments are not counted). '
              'Money out = salaries with status "paid" (by payment date) and '
              'supplier bills with status "paid" (by expense date). '
              'Still to collect = unpaid bills plus yearly fees without a bill. '
              'USD and LBP are never added together.',
            ),
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ),
      ],
    );
  }
}

const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

class _Tile extends StatelessWidget {
  final String label;
  final String value;
  final String? note;
  final Color? swatch;
  final IconData? icon;
  const _Tile(this.label, this.value, {this.note, this.swatch, this.icon});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 230,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (swatch != null) ...[
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: swatch,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: Colors.orange.shade800),
                    const SizedBox(width: 4),
                  ],
                  Expanded(
                    child: Text(
                      tr(label),
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (note != null)
                Text(
                  tr(note!),
                  style: const TextStyle(color: Colors.black54, fontSize: 11),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  const _Legend(this.color, this.label);

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 6),
      Text(tr(label), style: const TextStyle(fontSize: 12)),
    ],
  );
}

/// Grouped bars: per month one "in" and one "out" bar on one axis, with a
/// value tooltip on hover and a recessive grid.
class _Bars extends StatelessWidget {
  final List<_Month> months;
  final String Function(num) format;
  const _Bars({required this.months, required this.format});

  @override
  Widget build(BuildContext context) {
    num max = 0;
    for (final m in months) {
      if (m.moneyIn > max) max = m.moneyIn;
      if (m.out > max) max = m.out;
    }
    if (max == 0) {
      return Center(
        child: Text(
          tr('No money in or out this year.'),
          style: const TextStyle(color: Colors.grey),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, c) {
        const labelH = 20.0;
        const topPad = 16.0; // room for the scale label
        final plotH = c.maxHeight - labelH - topPad;
        final slot = c.maxWidth / 12;
        final barW = ((slot - 14) / 2).clamp(4.0, 22.0);

        Widget bar(num v, Color color, String tip) {
          final h = v <= 0
              ? 0.0
              : (v / max * plotH).clamp(2.0, plotH).toDouble();
          return Tooltip(
            message: tip,
            waitDuration: Duration.zero,
            child: Container(
              width: barW,
              height: plotH, // the whole column is the hover target
              alignment: Alignment.bottomCenter,
              child: Container(
                width: barW,
                height: h,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                ),
              ),
            ),
          );
        }

        return Stack(
          children: [
            // grid: baseline + half + top, recessive
            for (final f in [0.0, 0.5, 1.0])
              Positioned(
                left: 0,
                right: 0,
                top: topPad + plotH - plotH * f,
                child: Container(height: 1, color: Colors.grey.shade200),
              ),
            Positioned(
              right: 0,
              top: 0,
              child: Text(
                format(max),
                style: const TextStyle(fontSize: 10, color: Colors.black54),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: topPad),
              child: Row(
                children: [
                  for (var i = 0; i < 12; i++)
                    SizedBox(
                      width: slot,
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              bar(
                                months[i].moneyIn,
                                _inColor,
                                tr('{m}: money in {v}', {
                                  'm': tr(_monthNames[i]),
                                  'v': format(months[i].moneyIn),
                                }),
                              ),
                              const SizedBox(width: 2), // surface gap
                              bar(
                                months[i].out,
                                _outColor,
                                tr(
                                  '{m}: money out {v} (salaries {s}, suppliers {x})',
                                  {
                                    'm': tr(_monthNames[i]),
                                    'v': format(months[i].out),
                                    's': format(months[i].salaries),
                                    'x': format(months[i].suppliers),
                                  },
                                ),
                              ),
                            ],
                          ),
                          SizedBox(
                            height: labelH,
                            child: Center(
                              child: Text(
                                tr(_monthNames[i]),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.black54,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
