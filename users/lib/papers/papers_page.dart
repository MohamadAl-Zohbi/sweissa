import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../money/my_money_page.dart' show BillPage, money, statusText;
import '../reports/report_service.dart' show ReportService;
import 'paper_service.dart';
import '../widgets/ui.dart';
import '../core/app_theme.dart';

String _errorText(AppLocalizations t, PaperError e) => switch (e) {
  PaperError.notVerified => t.paperOnlyVerified,
  PaperError.notAvailable => t.paperNotAvailable,
  PaperError.alreadyOpen => t.paperAlreadyOpen,
  PaperError.tooMany => t.paperTooMany,
  PaperError.cannotCancel => t.paperCannotCancel,
  PaperError.notInHousehold => t.paperNotInHousehold,
  PaperError.forWho => t.paperForWhoMissing,
  PaperError.fileMissing => t.paperFileMissing,
  PaperError.upload => t.paperUploadError,
  PaperError.other => t.errorGeneric,
};

/// Text typed by the municipality (Arabic or English) keeps its own
/// direction inside the other language.
String _own(String s) =>
    RegExp(r'[؀-ۿ]').hasMatch(s) ? '\u2067$s\u2069' : '\u2066$s\u2069';

/// A household role code ('child'...) in the app language; text the
/// citizen typed himself (someone else: "cousin") stays as it is.
String _relation(AppLocalizations t, String r) => switch (r) {
  'head' => t.roleHead,
  'spouse' => t.roleSpouse,
  'child' => t.roleChild,
  'parent' => t.roleParent,
  'sibling' => t.roleSibling,
  'other' => t.roleOther,
  _ => _own(r),
};

num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;

String _price(BuildContext c, AppLocalizations t, DbRow s) =>
    _n(s['price']) > 0 ? money(c, s['price'], s['currency']) : t.paperFree;

/// Numbers / codes stay left-to-right inside Arabic text.
Widget _ltrText(String s, {TextStyle? style}) =>
    Text(s, textDirection: TextDirection.ltr, style: style);

Widget _message(IconData icon, String text, [Widget? action, String? hint]) =>
    ListView(
      children: [
        const SizedBox(height: 24),
        EmptyState(icon: icon, title: text, message: hint, action: action),
      ],
    );

/// "Papers & certificates": his requests, and a button to request one.
class PapersPage extends StatefulWidget {
  const PapersPage({super.key});

  @override
  State<PapersPage> createState() => _PapersPageState();
}

class _PapersPageState extends State<PapersPage> {
  late Future<List<DbRow>?> _future = _load();

  /// null = not a verified citizen
  static Future<List<DbRow>?> _load() async {
    if (await ReportService.myCitizenId() == null) return null;
    return PaperService.mine();
  }

  Future<void> _reload() async {
    final f = _load();
    setState(() => _future = f);
    try {
      await f;
    } catch (_) {}
  }

  Future<void> _request() async {
    final sent = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const ChoosePaperPage()));
    if (sent == true) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const AppBarGradient(),
        title: Text(t.papers),
      ),
      floatingActionButton: FutureBuilder<List<DbRow>?>(
        future: _future,
        builder: (context, snap) => snap.data == null
            ? const SizedBox.shrink()
            : FloatingActionButton.extended(
                icon: const Icon(Icons.add),
                label: Text(t.requestPaper),
                onPressed: _request,
              ),
      ),
      body: PageBody(
        child: RefreshIndicator(
          onRefresh: _reload,
          child: FutureBuilder<List<DbRow>?>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done &&
                  !snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) {
                return _message(
                  Icons.wifi_off,
                  t.errorGeneric,
                  OutlinedButton.icon(
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh),
                    label: Text(t.retry),
                  ),
                );
              }
              final rows = snap.data;
              if (rows == null) {
                return _message(Icons.lock_outline, t.paperOnlyVerified);
              }
              if (rows.isEmpty) {
                return _message(
                  Icons.description_outlined,
                  t.noPaperRequests,
                  null,
                  t.noPaperRequestsHint,
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                children: [
                  for (final r in rows) _RequestCard(r, onChanged: _reload),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  final DbRow r;
  final Future<void> Function() onChanged;
  const _RequestCard(this.r, {required this.onChanged});

  Future<void> _cancel(BuildContext context) async {
    final t = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.paperCancel),
        content: Text(t.paperCancelConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t.paperKeep),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(t.paperCancel),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await PaperService.cancel('${r['id']}');
      messenger.showSnackBar(SnackBar(content: Text(t.paperCancelDone)));
    } on PaperFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(_errorText(t, e.error))));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(t.errorGeneric)));
    }
    await onChanged();
  }

  Future<void> _openFile(BuildContext context, String value) async {
    final t = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final url = await PaperService.fileUrl(value);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(t.errorGeneric)));
    }
  }

  Future<void> _openBill(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BillPage(
          bill: {
            'id': r['invoice_id'],
            'invoice_number': r['invoice_number'],
            'status': r['invoice_status'],
            'total_amount': r['total_amount'],
            'paid_amount': r['paid_amount'],
            'currency': r['currency'],
            'description': r['title'],
          },
        ),
      ),
    );
    await onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final status = '${r['status']}';
    final byMe = r['cancelled_by_citizen'] == true;
    final (label, color) = switch (status) {
      _ when byMe => (t.statusCancelled, StatusColors.neutral),
      'processing' => (t.paperProcessing, StatusColors.info),
      'approved' => (t.paperApproved, StatusColors.good),
      'completed' => (t.paperCompleted, StatusColors.neutral),
      'rejected' => (t.paperRejected, StatusColors.bad),
      _ => (t.paperPending, StatusColors.waiting),
    };
    var note = '${r['status_note'] ?? ''}'.trim();
    if (byMe && note == 'Cancelled by the citizen.') note = '';
    final details = '${r['description'] ?? ''}'.trim();
    final hasBill = r['invoice_id'] != null;
    final when = '${r['requested_at'] ?? ''}';
    final forName = '${r['for_name'] ?? ''}'.trim();
    final forRelation = '${r['for_relation'] ?? ''}'.trim();
    final files = [
      for (final f in (r['attachments'] as List? ?? const [])) '$f',
    ];

    return Card(
      // the bill and "Cancel" stay separate buttons for screen readers
      semanticContainer: false,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _own('${r['title'] ?? ''}'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusBadge(label, color),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.tag, size: 16, color: AppColors.textMuted),
                const SizedBox(width: 4),
                _ltrText(
                  '${r['transaction_number'] ?? ''}'
                  '${when.length >= 10 ? '  ${when.substring(0, 10)}' : ''}',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
            if (forName.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(
                    Icons.person_outline,
                    size: 16,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      t.paperForLabel(
                        forRelation.isEmpty
                            ? _own(forName)
                            : '${_own(forName)} (${_relation(t, forRelation)})',
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (files.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < files.length; i++)
                    ActionChip(
                      avatar: Icon(
                        files[i].toLowerCase().endsWith('.pdf')
                            ? Icons.picture_as_pdf
                            : Icons.image_outlined,
                        size: 18,
                      ),
                      label: Text(t.paperFileN(i + 1)),
                      onPressed: () => _openFile(context, files[i]),
                    ),
                ],
              ),
            ],
            if (details.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                _own(details),
                style: const TextStyle(color: AppColors.textMuted),
              ),
            ],
            if (status == 'approved') ...[
              const SizedBox(height: 6),
              Text(
                t.paperApprovedHint,
                style: TextStyle(color: Colors.green.shade800),
              ),
            ],
            if (byMe || note.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  [
                    if (byMe) t.paperYouCancelled,
                    if (note.isNotEmpty) _own(note),
                  ].join(': '),
                ),
              ),
            ],
            if (hasBill) ...[
              const SizedBox(height: 4),
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text(t.paperBill('${r['invoice_number'] ?? ''}')),
                subtitle: Text(
                  '${money(context, r['total_amount'], r['currency'])}'
                  ' · ${statusText(t, r['invoice_status'])}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openBill(context),
              ),
            ],
            if (status == 'pending')
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.red.shade700,
                  ),
                  onPressed: () => _cancel(context),
                  icon: const Icon(Icons.close),
                  label: Text(t.paperCancel),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The list of papers the municipality opened for the app.
class ChoosePaperPage extends StatefulWidget {
  const ChoosePaperPage({super.key});

  @override
  State<ChoosePaperPage> createState() => _ChoosePaperPageState();
}

class _ChoosePaperPageState extends State<ChoosePaperPage> {
  late Future<List<DbRow>> _future = PaperService.available();

  Future<void> _reload() async {
    final f = PaperService.available();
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
        title: Text(t.paperChoose),
      ),
      body: PageBody(
        child: RefreshIndicator(
          onRefresh: _reload,
          child: FutureBuilder<List<DbRow>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) {
                return _message(
                  Icons.wifi_off,
                  t.errorGeneric,
                  OutlinedButton.icon(
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh),
                    label: Text(t.retry),
                  ),
                );
              }
              final rows = snap.data ?? const [];
              if (rows.isEmpty) {
                return _message(Icons.storefront_outlined, t.noPapersAvailable);
              }
              return ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  for (final s in rows)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.description_outlined),
                        title: Text(
                          _own('${s['name'] ?? ''}'),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: '${s['description'] ?? ''}'.trim().isEmpty
                            ? null
                            : Text(
                                _own('${s['description']}'),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                        trailing: Text(
                          _price(context, t, s),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        onTap: () async {
                          final sent = await Navigator.of(context).push<bool>(
                            MaterialPageRoute(
                              builder: (_) => RequestPaperPage(service: s),
                            ),
                          );
                          if (sent == true && context.mounted) {
                            Navigator.of(context).pop(true);
                          }
                        },
                      ),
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

/// One paper: what it is, its price, what to bring, and the request
/// (for whom, files, details).
class RequestPaperPage extends StatefulWidget {
  final DbRow service;
  const RequestPaperPage({super.key, required this.service});

  @override
  State<RequestPaperPage> createState() => _RequestPaperPageState();
}

enum _Who { me, household, other }

class _RequestPaperPageState extends State<RequestPaperPage> {
  final _details = TextEditingController();
  final _otherName = TextEditingController();
  final _otherRelation = TextEditingController();
  final _files = <PaperFile>[];
  List<DbRow> _household = const [];
  _Who _who = _Who.me;
  String? _member;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    PaperService.householdChoices().then((rows) {
      if (mounted) setState(() => _household = rows);
    });
  }

  @override
  void dispose() {
    _details.dispose();
    _otherName.dispose();
    _otherRelation.dispose();
    super.dispose();
  }

  void _addFile(PaperFile f) {
    final t = AppLocalizations.of(context);
    setState(() {
      if (f.bytes.length > PaperService.maxFileBytes) {
        _error = t.paperFileTooBig;
      } else if (!PaperService.fileTypes.contains(f.ext)) {
        _error = t.paperFileType;
      } else if (_files.length < PaperService.maxFiles) {
        _files.add(f);
        _error = null;
      }
    });
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final t = AppLocalizations.of(context);
    try {
      final x = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2000,
        maxHeight: 2000,
        imageQuality: 85,
      );
      if (x == null) return;
      final name = x.name.contains('.') ? x.name : '${x.name}.jpg';
      _addFile(PaperFile(name, await x.readAsBytes()));
    } catch (_) {
      setState(() => _error = t.photoError);
    }
  }

  Future<void> _pickFile() async {
    final t = AppLocalizations.of(context);
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: PaperService.fileTypes,
      );
      for (final f in picked) {
        if (_files.length >= PaperService.maxFiles) break;
        _addFile(PaperFile(f.name, await f.readAsBytes()));
      }
    } catch (_) {
      setState(() => _error = t.photoError);
    }
  }

  PaperFor? _forWhom(AppLocalizations t) {
    switch (_who) {
      case _Who.me:
        return const PaperFor.me();
      case _Who.household:
        if (_member == null) {
          _error = t.paperChooseMember;
          return null;
        }
        return PaperFor.household(_member!);
      case _Who.other:
        final n = _otherName.text.trim();
        final r = _otherRelation.text.trim();
        if (n.length < 3 || r.length < 2) {
          _error = t.paperForWhoMissing;
          return null;
        }
        return PaperFor.other(n, r);
    }
  }

  Future<void> _send() async {
    final t = AppLocalizations.of(context);
    setState(() => _error = null);
    final who = _forWhom(t);
    if (who == null) return setState(() {});
    setState(() => _sending = true);
    try {
      await PaperService.request(
        '${widget.service['id']}',
        details: _details.text,
        files: _files,
        forWhom: who,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t.paperSent)));
      Navigator.of(context).pop(true);
    } on PaperFailure catch (e) {
      setState(() => _error = _errorText(t, e.error));
    } catch (_) {
      setState(() => _error = t.errorGeneric);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _whoSection(AppLocalizations t, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t.paperForWho, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        SegmentedButton<_Who>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: _Who.me, label: Text(t.paperForMe)),
            if (_household.isNotEmpty)
              ButtonSegment(
                value: _Who.household,
                label: Text(t.paperForHousehold),
              ),
            ButtonSegment(value: _Who.other, label: Text(t.paperForOther)),
          ],
          selected: {_who},
          onSelectionChanged: (s) => setState(() {
            _who = s.first;
            _error = null;
          }),
        ),
        if (_who == _Who.household) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _member,
            decoration: InputDecoration(
              labelText: t.paperChooseMember,
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final m in _household)
                DropdownMenuItem(
                  value: '${m['id']}',
                  child: Text(
                    [
                      _own('${m['full_name'] ?? ''}'),
                      if ('${m['household_role'] ?? ''}'.trim().isNotEmpty)
                        '(${_relation(t, '${m['household_role']}')})',
                    ].join(' '),
                  ),
                ),
            ],
            onChanged: (v) => setState(() {
              _member = v;
              _error = null;
            }),
          ),
        ],
        if (_who == _Who.other) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _otherName,
            maxLength: 100,
            decoration: InputDecoration(
              labelText: t.paperOtherName,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: _otherRelation,
            maxLength: 50,
            decoration: InputDecoration(
              labelText: t.paperOtherRelation,
              hintText: t.paperOtherRelationHint,
              border: const OutlineInputBorder(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _filesSection(AppLocalizations t, ThemeData theme) {
    final full = _files.length >= PaperService.maxFiles;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t.paperFiles, style: theme.textTheme.titleSmall),
        const SizedBox(height: 2),
        Text(
          t.paperFilesHint,
          style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < _files.length; i++)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              dense: true,
              leading: _files[i].isPdf
                  ? Icon(Icons.picture_as_pdf, color: Colors.red.shade700)
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Image.memory(
                        _files[i].bytes,
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(Icons.image),
                      ),
                    ),
              title: _ltrText(_files[i].name),
              subtitle: _ltrText(
                '${(_files[i].bytes.length / 1024).ceil()} KB',
              ),
              trailing: IconButton(
                tooltip: t.paperRemoveFile,
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _files.removeAt(i)),
              ),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: full ? null : () => _pickPhoto(ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(t.paperTakePhoto),
            ),
            OutlinedButton.icon(
              onPressed: full ? null : _pickFile,
              icon: const Icon(Icons.attach_file),
              label: Text(t.paperAddFile),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final s = widget.service;
    final paid = _n(s['price']) > 0;
    final description = '${s['description'] ?? ''}'.trim();
    final requirements = '${s['requirements'] ?? ''}'.trim();
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const AppBarGradient(),
        title: Text(t.requestPaper),
      ),
      body: PageBody(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _own('${s['name'] ?? ''}'),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _price(context, t, s),
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            if (description.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(_own(description)),
            ],
            if (requirements.isNotEmpty) ...[
              const SizedBox(height: 16),
              Card(
                color: Colors.amber.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.checklist, color: Colors.amber.shade900),
                          const SizedBox(width: 8),
                          Text(
                            t.paperRequirements,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(_own(requirements)),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            _whoSection(t, theme),
            const SizedBox(height: 20),
            _filesSection(t, theme),
            const SizedBox(height: 20),
            TextField(
              controller: _details,
              maxLength: 1000,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                labelText: t.paperDetails,
                hintText: t.paperDetailsHint,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  paid
                      ? Icons.receipt_long_outlined
                      : Icons.check_circle_outline,
                  size: 20,
                  color: Colors.grey.shade700,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    paid
                        ? t.paperBillNote(
                            money(context, s['price'], s['currency']),
                          )
                        : t.paperFreeNote,
                    style: TextStyle(color: Colors.grey.shade800),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: Colors.red.shade700)),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
              label: Text(t.paperSend),
            ),
          ],
        ),
      ),
    );
  }
}
