import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_service.dart';
import '../reports/report_service.dart' show ReportService;

class PollOption {
  final String id;
  final String text;
  const PollOption(this.id, this.text);
}

class Poll {
  final String id;
  final String title;
  final String? description;
  final DateTime? endDate;
  final bool multiple; // "allow more than one vote": several options
  final List<PollOption> options;

  const Poll({
    required this.id,
    required this.title,
    this.description,
    this.endDate,
    required this.multiple,
    required this.options,
  });
}

class PollResults {
  final Map<String, int> votes; // option id -> votes
  final int voters;
  const PollResults(this.votes, this.voters);
}

enum PollError { notVerified, notOpen, alreadyVoted, other }

class PollFailure implements Exception {
  final PollError error;
  const PollFailure(this.error);
}

/// Polls (28_poll_voting.sql): everybody sees the open polls; only a
/// verified citizen votes, once; the results are shown after voting.
class PollService {
  static SupabaseClient get _c => Supabase.instance.client;

  /// Open polls that have started, newest first, with their options.
  static Future<List<Poll>> openPolls() async {
    final rows = await _c
        .from('polls')
        .select(
          'id, title, description, start_date, end_date, allow_multiple_votes, '
          'poll_options(id, option_text, display_order)',
        )
        .order('created_at', ascending: false);
    final now = DateTime.now();
    final list = <Poll>[];
    for (final r in rows) {
      final start = DateTime.tryParse('${r['start_date'] ?? ''}');
      if (start != null && start.isAfter(now)) continue;
      final opts = List<Map<String, dynamic>>.from(r['poll_options'] ?? [])
        ..sort(
          (a, b) => ((a['display_order'] ?? 0) as int).compareTo(
            (b['display_order'] ?? 0) as int,
          ),
        );
      if (opts.isEmpty) continue;
      list.add(
        Poll(
          id: '${r['id']}',
          title: '${r['title'] ?? ''}',
          description: r['description'] as String?,
          endDate: DateTime.tryParse('${r['end_date'] ?? ''}')?.toLocal(),
          multiple: r['allow_multiple_votes'] == true,
          options: [
            for (final o in opts)
              PollOption('${o['id']}', '${o['option_text'] ?? ''}'),
          ],
        ),
      );
    }
    return list;
  }

  /// Verified citizen? (only they can vote)
  static Future<bool> canVote() async =>
      await ReportService.myCitizenId() != null;

  /// poll id -> the options I voted (empty map for guests / not verified).
  static Future<Map<String, Set<String>>> myVotes() async {
    if (!AuthService.isLoggedIn) return {};
    final rows = await _c.rpc('my_poll_votes') as List;
    final map = <String, Set<String>>{};
    for (final r in rows) {
      map.putIfAbsent('${r['poll_id']}', () => {}).add('${r['option_id']}');
    }
    return map;
  }

  static Future<PollResults> results(String pollId) async {
    final rows =
        await _c.rpc('poll_results', params: {'p_poll': pollId}) as List;
    return PollResults({
      for (final r in rows) '${r['option_id']}': (r['votes'] as num).toInt(),
    }, rows.isEmpty ? 0 : (rows.first['voters'] as num).toInt());
  }

  static Future<void> vote(String pollId, Set<String> options) async {
    try {
      await _c.rpc(
        'cast_poll_vote',
        params: {'p_poll': pollId, 'p_options': options.toList()},
      );
    } on PostgrestException catch (e) {
      final m = e.message;
      if (m.contains('verified')) {
        throw const PollFailure(PollError.notVerified);
      }
      if (m.contains('not open')) throw const PollFailure(PollError.notOpen);
      if (m.contains('already voted')) {
        throw const PollFailure(PollError.alreadyVoted);
      }
      throw const PollFailure(PollError.other);
    }
  }
}
