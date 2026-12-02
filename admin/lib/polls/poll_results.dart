import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/i18n.dart';

/// Live results of a poll: votes per option with percentage bars.
class PollResults extends StatefulWidget {
  final Object pollId;
  const PollResults({super.key, required this.pollId});

  @override
  State<PollResults> createState() => _PollResultsState();
}

class _PollResultsState extends State<PollResults> {
  late Future<_Results> _future = _load();

  Future<_Results> _load() async {
    final c = Supabase.instance.client;
    final res = await Future.wait([
      c
          .from('poll_options')
          .select('id, option_text, display_order')
          .eq('poll_id', widget.pollId)
          .order('display_order'),
      c.from('poll_votes').select('option_id').eq('poll_id', widget.pollId),
    ]);
    final counts = <String, int>{};
    for (final v in res[1]) {
      final id = '${v['option_id']}';
      counts[id] = (counts[id] ?? 0) + 1;
    }
    return _Results(res[0], counts, res[1].length);
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<_Results>(
          future: _future,
          builder: (context, snap) {
            final header = Row(
              children: [
                const Icon(Icons.bar_chart),
                const SizedBox(width: 8),
                Text('Results', style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  tooltip: tr('Refresh'),
                  onPressed: () => setState(() => _future = _load()),
                ),
              ],
            );
            if (snap.connectionState != ConnectionState.done) {
              return Column(
                children: [header, const LinearProgressIndicator()],
              );
            }
            if (snap.hasError) {
              return Column(
                children: [header, Text('Could not load: ${snap.error}')],
              );
            }
            final r = snap.data!;
            final maxCount = r.counts.values.fold<int>(
              0,
              (m, c) => c > m ? c : m,
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                Text(
                  'Total votes: ${r.total}',
                  style: const TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 12),
                if (r.options.isEmpty)
                  Text(tr('Add options to this poll first.')),
                for (final o in r.options) ...[
                  _bar(
                    context,
                    '${o['option_text'] ?? ''}',
                    r.counts['${o['id']}'] ?? 0,
                    r.total,
                    maxCount,
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _bar(
    BuildContext context,
    String label,
    int count,
    int total,
    int maxCount,
  ) {
    final pct = total == 0 ? 0.0 : count / total;
    final leading = count > 0 && count == maxCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: leading ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ),
            Text('$count  (${(pct * 100).toStringAsFixed(1)}%)'),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: pct, minHeight: 10),
        ),
      ],
    );
  }
}

class _Results {
  final List<Map<String, dynamic>> options;
  final Map<String, int> counts;
  final int total;
  const _Results(this.options, this.counts, this.total);
}
