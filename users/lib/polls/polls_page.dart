import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../auth/auth_guard.dart';
import '../auth/auth_service.dart';
import '../l10n/app_localizations.dart';
import 'poll_service.dart';
import '../widgets/ui.dart';
import '../core/app_theme.dart';

/// Open polls. Everybody sees them; a verified citizen votes once (the
/// vote is final) and then sees the results.
class PollsPage extends StatefulWidget {
  const PollsPage({super.key});

  @override
  State<PollsPage> createState() => _PollsPageState();
}

typedef _Data = (List<Poll>, Map<String, Set<String>>, bool);

class _PollsPageState extends State<PollsPage> {
  late Future<_Data> _future = _load();

  static Future<_Data> _load() async {
    final r = await Future.wait([
      PollService.openPolls(),
      PollService.myVotes(),
      PollService.canVote(),
    ]);
    return (r[0] as List<Poll>, r[1] as Map<String, Set<String>>, r[2] as bool);
  }

  Future<void> _reload() async {
    final f = _load();
    setState(() => _future = f);
    try {
      await f;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const AppBarGradient(),
        title: Text(t.polls),
      ),
      body: PageBody(
        child: RefreshIndicator(
          onRefresh: _reload,
          child: FutureBuilder<_Data>(
            future: _future,
            builder: (context, snap) {
              // after a vote the list stays on screen while it refreshes
              if (snap.connectionState != ConnectionState.done &&
                  !snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError && !snap.hasData) {
                return ListView(
                  children: [
                    const SizedBox(height: 24),
                    ErrorState(message: t.errorGeneric, onRetry: _reload),
                  ],
                );
              }
              final (polls, mine, canVote) = snap.data!;
              if (polls.isEmpty) {
                return ListView(
                  children: [
                    const SizedBox(height: 24),
                    EmptyState(
                      icon: Icons.how_to_vote_outlined,
                      title: t.noPolls,
                      color: AppColors.services[1],
                    ),
                  ],
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                children: [
                  for (final p in polls)
                    _PollCard(
                      key: ValueKey(p.id),
                      poll: p,
                      myVote: mine[p.id],
                      canVote: canVote,
                      onChanged: _reload,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PollCard extends StatefulWidget {
  final Poll poll;
  final Set<String>? myVote; // null = not voted
  final bool canVote;
  final Future<void> Function() onChanged;

  const _PollCard({
    super.key,
    required this.poll,
    required this.myVote,
    required this.canVote,
    required this.onChanged,
  });

  @override
  State<_PollCard> createState() => _PollCardState();
}

class _PollCardState extends State<_PollCard> {
  final _picked = <String>{};
  bool _sending = false;
  Future<PollResults>? _results;

  @override
  void initState() {
    super.initState();
    if (widget.myVote != null) _results = PollService.results(widget.poll.id);
  }

  @override
  void didUpdateWidget(covariant _PollCard old) {
    super.didUpdateWidget(old);
    // just voted (the list was refreshed): load the results
    if (widget.myVote != null && old.myVote == null) {
      _results = PollService.results(widget.poll.id);
    }
  }

  void _toggle(String id) {
    setState(() {
      if (widget.poll.multiple) {
        _picked.contains(id) ? _picked.remove(id) : _picked.add(id);
      } else {
        _picked
          ..clear()
          ..add(id);
      }
    });
  }

  Future<void> _vote() async {
    final t = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.voteConfirm),
        content: Text(t.voteFinal),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(t.vote),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _sending = true);
    String? message;
    try {
      await PollService.vote(widget.poll.id, _picked);
      message = t.voteSent;
    } on PollFailure catch (e) {
      message = switch (e.error) {
        PollError.notVerified => t.onlyVerifiedVote,
        PollError.notOpen => t.pollNotOpen,
        PollError.alreadyVoted => t.alreadyVoted,
        PollError.other => t.errorGeneric,
      };
    } catch (_) {
      message = t.errorGeneric;
    }
    if (mounted) setState(() => _sending = false);
    messenger.showSnackBar(SnackBar(content: Text(message)));
    await widget.onChanged();
  }

  Future<void> _login() async {
    if (await requireLogin(context)) await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final p = widget.poll;
    final locale = Localizations.localeOf(context).languageCode;
    final voted = widget.myVote != null;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              p.title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if ((p.description ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(p.description!.trim()),
            ],
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              children: [
                if (p.endDate != null)
                  _Note(
                    Icons.schedule,
                    t.pollClosesOn(DateFormat.yMMMd(locale).format(p.endDate!)),
                  ),
                if (p.multiple && !voted)
                  _Note(Icons.checklist, t.chooseSeveral),
              ],
            ),
            const SizedBox(height: 8),
            if (voted)
              _ResultsView(poll: p, mine: widget.myVote!, future: _results!)
            else ...[
              if (!widget.canVote)
                for (final o in p.options)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.radio_button_unchecked),
                    title: Text(o.text),
                  )
              else if (p.multiple)
                for (final o in p.options)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _picked.contains(o.id),
                    onChanged: _sending ? null : (_) => _toggle(o.id),
                    title: Text(o.text),
                  )
              else
                RadioGroup<String>(
                  groupValue: _picked.firstOrNull,
                  onChanged: (id) {
                    if (id != null && !_sending) _toggle(id);
                  },
                  child: Column(
                    children: [
                      for (final o in p.options)
                        RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          value: o.id,
                          title: Text(o.text),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              if (widget.canVote)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton.icon(
                    onPressed: _picked.isEmpty || _sending ? null : _vote,
                    icon: _sending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.how_to_vote),
                    label: Text(t.vote),
                  ),
                )
              else if (!AuthService.isLoggedIn)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: OutlinedButton.icon(
                    onPressed: _login,
                    icon: const Icon(Icons.login),
                    label: Text(t.loginToVote),
                  ),
                )
              else
                _Note(Icons.info_outline, t.onlyVerifiedVote),
            ],
          ],
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Note(this.icon, this.text);

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 16, color: Colors.grey.shade700),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          text,
          style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
        ),
      ),
    ],
  );
}

/// Bars with the votes per option; my choice is marked.
class _ResultsView extends StatelessWidget {
  final Poll poll;
  final Set<String> mine;
  final Future<PollResults> future;

  const _ResultsView({
    required this.poll,
    required this.mine,
    required this.future,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return FutureBuilder<PollResults>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        if (snap.hasError) return Text(t.errorGeneric);
        final r = snap.data!;
        // one choice: share of the votes; several choices: share of the
        // people who voted (the bars can add up to more than 100%)
        final total = poll.multiple
            ? r.voters
            : r.votes.values.fold<int>(0, (a, b) => a + b);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final o in poll.options) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      o.text,
                      style: TextStyle(
                        fontWeight: mine.contains(o.id)
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                  if (mine.contains(o.id)) ...[
                    Icon(
                      Icons.check_circle,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    '${total == 0 ? 0 : ((r.votes[o.id] ?? 0) * 100 / total).round()}%',
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  minHeight: 8,
                  value: total == 0 ? 0 : (r.votes[o.id] ?? 0) / total,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                ),
              ),
            ],
            const SizedBox(height: 10),
            _Note(
              Icons.how_to_vote,
              '${t.youVoted} · ${t.pollVoters(r.voters)}',
            ),
          ],
        );
      },
    );
  }
}
