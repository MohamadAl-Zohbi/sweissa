import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_service.dart';
import '../l10n/app_localizations.dart';
import 'money_service.dart';
import 'my_money_page.dart' show money, date;
import '../widgets/ui.dart';
import '../core/app_theme.dart';

/// "I paid": the citizen paid a bill by OMT / Whish Money / bank transfer
/// and sends a photo of the receipt; the municipality checks it and records
/// the payment (or says why not). Every rule is checked again in the
/// database (supabase/30_payment_proofs.sql).
class ProofService {
  static SupabaseClient get _c => Supabase.instance.client;

  static const methods = ['omt', 'whish', 'bank_transfer', 'other'];

  /// The proofs he sent for one bill, newest first.
  static Future<List<DbRow>> forBill(Object billId) async {
    try {
      return await _c
          .from('payment_proofs')
          .select()
          .eq('invoice_id', billId)
          .order('created_at', ascending: false);
    } catch (_) {
      return const [];
    }
  }

  /// The bill as it is now (after the municipality recorded a payment).
  static Future<DbRow?> bill(Object billId) async {
    try {
      return await _c.from('invoices').select().eq('id', billId).maybeSingle();
    } catch (_) {
      return null;
    }
  }

  static Future<void> send({
    required Object billId,
    required num amount,
    required String method,
    required String reference,
    required DateTime paidOn,
    required Uint8List photo,
    String? note,
  }) async {
    final uid = AuthService.currentUser!.id;
    final name =
        '${DateTime.now().millisecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}.jpg';
    final path = 'payment-proofs/$uid/$name';
    try {
      await _c.storage
          .from('private-files')
          .uploadBinary(
            path,
            photo,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
    } catch (_) {
      throw const ProofFailure(ProofError.upload);
    }
    try {
      await _c.rpc(
        'submit_payment_proof',
        params: {
          'p_invoice': billId,
          'p_amount': amount,
          'p_method': method,
          'p_reference': reference.trim(),
          'p_paid_on': _ymd(paidOn),
          'p_photo': 'private-files/$path',
          'p_note': (note ?? '').trim().isEmpty ? null : note!.trim(),
        },
      );
    } on PostgrestException catch (e) {
      final m = e.message;
      throw ProofFailure(switch (m) {
        _ when m.contains('left to pay') => ProofError.tooMuch,
        _ when m.contains('already waiting') => ProofError.alreadyWaiting,
        _ when m.contains('not waiting for a payment') => ProofError.closed,
        _ when m.contains('60 days') => ProofError.badDay,
        _ when m.contains('Too many') => ProofError.tooMany,
        _ when m.contains('verified') => ProofError.notVerified,
        _ => ProofError.other,
      });
    }
  }

  /// A short-lived link to see the photo he sent.
  static Future<String?> photoLink(String? stored) async {
    if (stored == null || !stored.startsWith('private-files/')) return null;
    try {
      return await _c.storage
          .from('private-files')
          .createSignedUrl(stored.substring('private-files/'.length), 600);
    } catch (_) {
      return null;
    }
  }
}

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

enum ProofError {
  upload,
  tooMuch,
  alreadyWaiting,
  closed,
  badDay,
  tooMany,
  notVerified,
  other,
}

class ProofFailure implements Exception {
  final ProofError code;
  const ProofFailure(this.code);
}

String proofMethodText(AppLocalizations t, Object? m) => switch ('$m') {
  'omt' => 'OMT',
  'whish' => 'Whish Money',
  'bank_transfer' => t.proofBank,
  _ => t.proofOther,
};

// ------------------------------------------------------------ the form
class SendProofPage extends StatefulWidget {
  final DbRow bill;
  const SendProofPage({super.key, required this.bill});

  @override
  State<SendProofPage> createState() => _SendProofPageState();
}

class _SendProofPageState extends State<SendProofPage> {
  static const _maxPhotoBytes = 5 * 1024 * 1024;

  final _formKey = GlobalKey<FormState>();
  late final num _left =
      _num(widget.bill['total_amount']) - _num(widget.bill['paid_amount']);
  late final _amount = TextEditingController(
    text: _left == _left.roundToDouble()
        ? '${_left.round()}'
        : _left.toStringAsFixed(2),
  );
  final _reference = TextEditingController();
  final _note = TextEditingController();
  String _method = 'omt';
  DateTime _day = DateUtils.dateOnly(DateTime.now());
  Uint8List? _photo;
  bool _sending = false;
  String? _error;

  String get _cur => '${widget.bill['currency'] ?? 'USD'}';

  static num _num(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;

  @override
  void dispose() {
    for (final c in [_amount, _reference, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final t = AppLocalizations.of(context);
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > _maxPhotoBytes) {
        setState(() => _error = t.photoTooBig);
        return;
      }
      setState(() {
        _photo = bytes;
        _error = null;
      });
    } catch (_) {
      setState(() => _error = t.photoError);
    }
  }

  Future<void> _pickDay() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final d = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: today.subtract(const Duration(days: 60)),
      lastDate: today,
    );
    if (d != null) setState(() => _day = d);
  }

  Future<void> _send() async {
    final t = AppLocalizations.of(context);
    if (_sending || !_formKey.currentState!.validate()) return;
    if (_photo == null) {
      setState(() => _error = t.proofPhotoNeeded);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ProofService.send(
        billId: widget.bill['id'],
        amount: num.parse(_amount.text.trim()),
        method: _method,
        reference: _reference.text,
        paidOn: _day,
        photo: _photo!,
        note: _note.text,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.check_circle, color: Colors.green, size: 48),
          title: Text(t.proofSentTitle),
          content: Text(t.proofSentBody),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(t.ok),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ProofFailure catch (e) {
      setState(
        () => _error = switch (e.code) {
          ProofError.upload => t.proofUploadError,
          ProofError.tooMuch => t.proofTooMuch(money(context, _left, _cur)),
          ProofError.alreadyWaiting => t.proofAlreadyWaiting,
          ProofError.closed => t.proofBillClosed,
          ProofError.badDay => t.proofBadDay,
          ProofError.tooMany => t.proofTooMany,
          ProofError.notVerified => t.proofNotVerified,
          ProofError.other => t.errorGeneric,
        },
      );
    } catch (_) {
      setState(() => _error = t.errorGeneric);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final b = widget.bill;
    InputDecoration dec(String label, {String? hint, String? suffix}) =>
        InputDecoration(
          labelText: label,
          hintText: hint,
          suffixText: suffix,
          border: const OutlineInputBorder(),
        );
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const AppBarGradient(),
        title: Text(t.proofTitle),
      ),
      body: PageBody(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${b['description'] ?? ''}',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(t.leftToPay),
                      Text(
                        money(context, _left, _cur),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        t.proofHowItWorks,
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                t.proofPaidBy,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in ProofService.methods)
                    ChoiceChip(
                      label: Text(proofMethodText(t, m)),
                      selected: _method == m,
                      onSelected: (_) => setState(() => _method = m),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: dec('${t.proofAmount} *', suffix: _cur),
                validator: (v) {
                  final n = num.tryParse((v ?? '').trim());
                  if (n == null || n <= 0) return t.proofAmountInvalid;
                  if (n > _left) {
                    return t.proofTooMuch(money(context, _left, _cur));
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reference,
                maxLength: 100,
                decoration: dec(t.proofReference, hint: t.proofReferenceHint),
              ),
              const SizedBox(height: 4),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: Text(t.proofPaidOn),
                subtitle: Text(date(context, _ymd(_day))),
                trailing: TextButton(
                  onPressed: _pickDay,
                  child: Text(t.proofChangeDay),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${t.proofPhoto} *',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              if (_photo != null)
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        _photo!,
                        height: 220,
                        width: double.infinity,
                        fit: BoxFit.contain,
                      ),
                    ),
                    PositionedDirectional(
                      top: 4,
                      end: 4,
                      child: IconButton.filledTonal(
                        tooltip: t.removePhoto,
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _photo = null),
                      ),
                    ),
                  ],
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: Text(t.takePhoto),
                      onPressed: () => _pickPhoto(ImageSource.camera),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.photo_library_outlined),
                      label: Text(t.choosePhoto),
                      onPressed: () => _pickPhoto(ImageSource.gallery),
                    ),
                  ],
                ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _note,
                maxLines: 3,
                maxLength: 500,
                decoration: dec(t.proofNote),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
                label: Text(t.proofSend),
                onPressed: _sending ? null : _send,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ on the bill
/// The proofs he sent for this bill, with what the municipality decided.
class ProofsList extends StatelessWidget {
  final List<DbRow> proofs;
  const ProofsList(this.proofs, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Card(
      child: Column(
        children: [
          for (final p in proofs)
            Builder(
              builder: (context) {
                final s = '${p['status']}';
                final (icon, color, label) = switch (s) {
                  'approved' => (
                    Icons.check_circle_outline,
                    Colors.green.shade700,
                    t.proofApproved,
                  ),
                  'rejected' => (
                    Icons.cancel_outlined,
                    Colors.red.shade700,
                    t.proofRejected,
                  ),
                  _ => (
                    Icons.hourglass_top,
                    Colors.orange.shade800,
                    t.proofWaiting,
                  ),
                };
                final note = '${p['admin_note'] ?? ''}'.trim();
                return ListTile(
                  leading: Icon(icon, color: color),
                  title: Text(
                    '${proofMethodText(t, p['method'])} · ${money(context, p['amount'], p['currency'])}',
                  ),
                  subtitle: Text(
                    [
                      label,
                      '${t.proofPaidOn}: ${date(context, p['paid_on'])}',
                      if (note.isNotEmpty)
                        s == 'rejected'
                            ? t.proofReason(note)
                            : t.proofAdminNote(note),
                    ].join('\n'),
                  ),
                  isThreeLine: true,
                  trailing: IconButton(
                    tooltip: t.proofSeePhoto,
                    icon: const Icon(Icons.image_outlined),
                    onPressed: () async {
                      final url = await ProofService.photoLink(
                        '${p['photo_url']}',
                      );
                      if (!context.mounted || url == null) return;
                      await showDialog<void>(
                        context: context,
                        builder: (ctx) => Dialog(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(child: Image.network(url)),
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: Text(t.ok),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
