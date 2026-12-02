import 'package:flutter/material.dart';

import '../core/crud/format.dart';
import 'attention_service.dart';
import '../core/i18n.dart';

// series colours (categorical slots 1 and 2, same as the Cash flow page);
// text never uses them
const seriesA = Color(0xFF257DE0);
const seriesB = Color(0xFFF47230);

// ------------------------------------------------------------ alerts
class AttentionPanel extends StatelessWidget {
  final List<DashAlert> alerts;
  final void Function(String section) onOpen;
  const AttentionPanel({super.key, required this.alerts, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.notifications_active_outlined),
                const SizedBox(width: 8),
                Text(
                  tr('Needs attention'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(width: 8),
                if (alerts.isNotEmpty)
                  Text(
                    '(${alerts.length})',
                    style: const TextStyle(color: Colors.black54),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            if (alerts.isEmpty)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.check_circle, color: Colors.green.shade700),
                title: Text(tr('All clear. Nothing needs attention now.')),
              ),
            for (final a in alerts)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: _icon(a.level),
                title: Text(
                  tr(a.title),
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                subtitle: Text(tr(a.detail)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onOpen(a.section),
              ),
          ],
        ),
      ),
    );
  }

  /// icon + colour + a word, so the level never depends on colour alone
  Widget _icon(AlertLevel l) {
    final (icon, color, word) = switch (l) {
      AlertLevel.critical => (Icons.error, Colors.red.shade700, 'Urgent'),
      AlertLevel.warning => (
        Icons.warning_amber,
        Colors.orange.shade800,
        'Late',
      ),
      AlertLevel.info => (Icons.info_outline, Colors.blue.shade700, 'To do'),
    };
    return SizedBox(
      width: 48,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 20),
          Text(tr(word), style: TextStyle(fontSize: 10, color: color)),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ chart card
class ChartCard extends StatelessWidget {
  final String title;
  final Widget? legend;
  final Widget chart;
  final VoidCallback? onOpen;
  const ChartCard({
    super.key,
    required this.title,
    required this.chart,
    this.legend,
    this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 420,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr(title),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  if (onOpen != null)
                    IconButton(
                      tooltip: tr('Open'),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      onPressed: onOpen,
                    ),
                ],
              ),
              if (legend != null) ...[legend!, const SizedBox(height: 8)],
              SizedBox(height: 180, child: chart),
            ],
          ),
        ),
      ),
    );
  }
}

class Legend2 extends StatelessWidget {
  final String a, b;
  const Legend2(this.a, this.b, {super.key});

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 16, children: [_dot(seriesA, a), _dot(seriesB, b)]);

  Widget _dot(Color c, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: c,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 6),
      Text(tr(label), style: const TextStyle(fontSize: 12)),
    ],
  );
}

/// Two bars per label on one axis, value tooltip on hover, recessive grid.
class GroupedBars extends StatelessWidget {
  final List<String> labels;
  final List<num> a, b;
  final String nameA, nameB;
  final String Function(num) format;
  const GroupedBars({
    super.key,
    required this.labels,
    required this.a,
    required this.b,
    required this.nameA,
    required this.nameB,
    required this.format,
  });

  @override
  Widget build(BuildContext context) {
    num max = 0;
    for (final v in [...a, ...b]) {
      if (v > max) max = v;
    }
    if (max == 0) {
      return Center(
        child: Text(
          tr('Nothing yet.'),
          style: const TextStyle(color: Colors.grey),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, c) {
        const labelH = 18.0;
        const topPad = 16.0; // room for the scale label
        final plotH = c.maxHeight - labelH - topPad;
        final slot = c.maxWidth / labels.length;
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
                  for (var i = 0; i < labels.length; i++)
                    SizedBox(
                      width: slot,
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              bar(
                                a[i],
                                seriesA,
                                '${tr(labels[i])}: ${tr(nameA)} ${format(a[i])}',
                              ),
                              const SizedBox(width: 2), // surface gap
                              bar(
                                b[i],
                                seriesB,
                                '${tr(labels[i])}: ${tr(nameB)} ${format(b[i])}',
                              ),
                            ],
                          ),
                          SizedBox(
                            height: labelH,
                            child: Center(
                              child: Text(
                                tr(labels[i]),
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

/// One horizontal bar per category (one hue), with its number.
class CountBars extends StatelessWidget {
  final Map<String, int> values;
  const CountBars(this.values, {super.key});

  @override
  Widget build(BuildContext context) {
    final max = values.values.fold<int>(0, (m, v) => v > m ? v : m);
    if (max == 0) {
      return Center(
        child: Text(
          tr('No complaints yet.'),
          style: const TextStyle(color: Colors.grey),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, c) {
        const labelW = 90.0, numberW = 40.0;
        final barMax = c.maxWidth - labelW - numberW - 8;
        return Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final e in values.entries)
              Tooltip(
                message: '${pretty(e.key)}: ${e.value}',
                waitDuration: Duration.zero,
                child: Row(
                  children: [
                    SizedBox(
                      width: labelW,
                      child: Text(
                        pretty(e.key),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    Container(
                      width: e.value == 0
                          ? 0
                          : (e.value / max * barMax).clamp(2.0, barMax),
                      height: 14,
                      decoration: BoxDecoration(
                        color: seriesA,
                        borderRadius: const BorderRadius.horizontal(
                          right: Radius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: numberW,
                      child: Text(
                        '${e.value}',
                        style: const TextStyle(fontSize: 12),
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

/// The charts row of the Overview page.
class OverviewCharts extends StatelessWidget {
  final AttentionData d;
  final void Function(String section) onOpen;
  const OverviewCharts({super.key, required this.d, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final labels = [for (final m in d.months) shortMonth(m.month)];
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        ChartCard(
          title: tr('Money in and out · last 6 months ({cur})', {
            'cur': d.chartCurrency,
          }),
          legend: const Legend2('Money in', 'Money out'),
          onOpen: () => onOpen('cash_flow'),
          chart: GroupedBars(
            labels: labels,
            a: [for (final m in d.months) m.moneyIn],
            b: [for (final m in d.months) m.moneyOut],
            nameA: 'money in',
            nameB: 'money out',
            format: (v) => '${groupDigits(v)} ${d.chartCurrency}',
          ),
        ),
        ChartCard(
          title: tr('New requests per month'),
          legend: const Legend2('Complaints', 'Transactions'),
          chart: GroupedBars(
            labels: labels,
            a: [for (final m in d.months) m.complaints],
            b: [for (final m in d.months) m.transactions],
            nameA: 'complaints',
            nameB: 'transactions',
            format: (v) => '$v',
          ),
        ),
        ChartCard(
          title: tr('Complaints by status (all)'),
          onOpen: () => onOpen('complaints'),
          chart: CountBars(d.complaintsByStatus),
        ),
      ],
    );
  }
}
