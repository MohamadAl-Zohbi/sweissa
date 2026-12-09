import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../l10n/app_localizations.dart';
import 'report_service.dart';
import '../widgets/phone_field.dart';
import '../widgets/ui.dart';
import '../core/app_theme.dart';

String categoryText(AppLocalizations t, Object? c) => switch ('$c') {
  'roads' => t.categoryRoads,
  'water' => t.categoryWater,
  'electricity' => t.categoryElectricity,
  'waste' => t.categoryWaste,
  'other' => t.categoryOther,
  _ => '${c ?? ''}',
};

/// "Report a problem": open to everyone.
///   * verified citizen: linked to his record, optional photo
///   * anyone else: sent as an unregistered person, optional phone
class ReportPage extends StatefulWidget {
  const ReportPage({super.key});

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  static const _maxPhotoBytes = 5 * 1024 * 1024;

  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _location = TextEditingController();
  final _phone = PhoneInput();
  String _category = reportCategories.first;
  Uint8List? _photo;
  bool _sending = false;
  String? _error;
  late final Future<String?> _citizen = ReportService.myCitizenId();

  @override
  void dispose() {
    _phone.dispose();
    for (final c in [_title, _description, _location]) {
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

  Future<void> _send() async {
    if (_sending || !_formKey.currentState!.validate()) return;
    final t = AppLocalizations.of(context);
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ReportService.send(
        category: _category,
        title: _title.text,
        description: _description.text,
        location: _location.text,
        // "+" and country code, so staff can call it from anywhere
        phone: _phone.international.isEmpty ? null : '+${_phone.international}',
        photo: _photo,
      );
      final verified = (await _citizen) != null;
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.check_circle, color: Colors.green, size: 48),
          title: Text(t.reportSentTitle),
          content: Text(verified ? t.reportSentCitizen : t.reportSentGuest),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(t.ok),
            ),
          ],
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ReportFailure catch (e) {
      setState(
        () => _error = switch (e.code) {
          ReportError.tooManyFromConnection => t.reportTooManyConnection,
          ReportError.tooManyToday => t.reportTooManyToday,
          ReportError.tooManyPerDay => t.reportTooManyPerDay,
          ReportError.invalid => t.reportInvalid,
          ReportError.other => t.errorGeneric,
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
    InputDecoration dec(String label, {String? hint}) => InputDecoration(
      labelText: label,
      hintText: hint,
      border: const OutlineInputBorder(),
      alignLabelWithHint: true,
    );

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const AppBarGradient(),
        title: Text(t.reportProblem),
      ),
      body: PageBody(
        child: FutureBuilder<String?>(
          future: _citizen,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final verified = snap.data != null;
            return Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: ListTile(
                      leading: Icon(
                        verified ? Icons.verified : Icons.person_outline,
                        color: verified ? Colors.green.shade700 : null,
                      ),
                      title: Text(
                        verified ? t.reportAsCitizen : t.reportAsGuest,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _category,
                    decoration: dec(t.category),
                    items: [
                      for (final c in reportCategories)
                        DropdownMenuItem(
                          value: c,
                          child: Text(categoryText(t, c)),
                        ),
                    ],
                    onChanged: (v) =>
                        setState(() => _category = v ?? _category),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _title,
                    maxLength: 150,
                    decoration: dec(t.reportTitle, hint: t.reportTitleHint),
                    validator: (v) =>
                        (v ?? '').trim().length < 3 ? t.reportTitleShort : null,
                  ),
                  const SizedBox(height: 4),
                  TextFormField(
                    controller: _description,
                    maxLength: 2000,
                    minLines: 4,
                    maxLines: 8,
                    decoration: dec(t.reportDescription),
                    validator: (v) => (v ?? '').trim().length < 5
                        ? t.reportDescriptionShort
                        : null,
                  ),
                  const SizedBox(height: 4),
                  TextFormField(
                    controller: _location,
                    maxLength: 200,
                    decoration: dec(
                      t.reportLocation,
                      hint: t.reportLocationHint,
                    ),
                  ),
                  if (!verified) ...[
                    const SizedBox(height: 4),
                    PhoneField(
                      input: _phone,
                      required: false,
                      label: t.reportPhoneOptional,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      t.reportGuestNote,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 8),
                    if (_photo != null)
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.memory(
                              _photo!,
                              height: 180,
                              width: double.infinity,
                              fit: BoxFit.cover,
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
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      icon: _sending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send),
                      label: Text(t.sendReport),
                      onPressed: _sending ? null : _send,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
