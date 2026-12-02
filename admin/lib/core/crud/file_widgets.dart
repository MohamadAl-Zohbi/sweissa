import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../storage_service.dart';
import '../validators.dart';
import 'field.dart';
import '../i18n.dart';

/// Shows an image stored in a column (public link, signed private file or
/// pasted link). Falls back to an icon if it cannot be loaded.
class StoredImage extends StatelessWidget {
  final String value;
  final double height;
  const StoredImage(this.value, {super.key, this.height = 160});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: StorageService.openableUrl(value),
      builder: (context, snap) {
        if (!snap.hasData) {
          return SizedBox(
            height: height,
            width: height,
            child: const Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.network(
            snap.data!,
            height: height,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) =>
                Icon(Icons.broken_image, size: height / 2, color: Colors.grey),
          ),
        );
      },
    );
  }
}

/// A file value on a detail page: preview for images + "Open" button.
class FileValueView extends StatelessWidget {
  final String value;
  const FileValueView(this.value, {super.key});

  @override
  Widget build(BuildContext context) {
    final name = StorageService.fileName(value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (StorageService.isImage(value)) ...[
          StoredImage(value),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            Icon(
              StorageService.isPrivate(value)
                  ? Icons.lock_outline
                  : Icons.attach_file,
              size: 16,
              color: Colors.grey,
            ),
            const SizedBox(width: 4),
            Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
            TextButton.icon(
              icon: const Icon(Icons.open_in_new, size: 16),
              label: Text(tr('Open')),
              onPressed: () => openStoredFile(context, value),
            ),
          ],
        ),
      ],
    );
  }
}

Future<void> openStoredFile(BuildContext context, String value) async {
  try {
    await StorageService.open(value);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('Could not open the file: {error}', {'error': e})),
        ),
      );
    }
  }
}

/// The upload control used in forms: upload a file, paste a link instead,
/// open or remove it. [onChanged] receives the new value (or null).
class FileInput extends StatefulWidget {
  final Field field;
  final String? value;
  final bool locked;
  final String? errorText;
  final ValueChanged<String?> onChanged;

  /// Told about every file uploaded here, so the form can delete it again
  /// if it is not saved.
  final ValueChanged<String>? onUploaded;

  const FileInput({
    super.key,
    required this.field,
    required this.value,
    required this.onChanged,
    this.locked = false,
    this.errorText,
    this.onUploaded,
  });

  @override
  State<FileInput> createState() => _FileInputState();
}

class _FileInputState extends State<FileInput> {
  bool _uploading = false;
  String? _error;

  Field get f => widget.field;

  Future<void> _upload() async {
    setState(() => _error = null);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: f.imagesOnly
            ? StorageService.imageExtensions
            : StorageService.fileExtensions,
      );
      if (files.isEmpty) return;
      setState(() => _uploading = true);
      final file = files.first;
      final stored = await StorageService.upload(
        bytes: await file.readAsBytes(),
        fileName: file.name,
        folder: f.folder ?? 'files',
        public: f.publicFile,
      );
      widget.onUploaded?.call(stored);
      widget.onChanged(stored);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _pasteLink() async {
    final c = TextEditingController(
      text: (widget.value != null && !StorageService.isPrivate(widget.value!))
          ? widget.value
          : '',
    );
    final link = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Use a link instead')),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: c,
            autofocus: true,
            decoration: InputDecoration(
              labelText: tr('https://…'),
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: Text(tr('Use link')),
          ),
        ],
      ),
    );
    if (link == null) return;
    if (link.isEmpty) return widget.onChanged(null);
    if (!isValidUrl(link)) {
      setState(() => _error = tr('Enter a full link (https://…)'));
      return;
    }
    setState(() => _error = null);
    widget.onChanged(link);
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    final label = f.required ? '${tr(f.label)} *' : tr(f.label);
    final hint = f.publicFile
        ? tr('Visible to everyone (max 5 MB)')
        : tr('Administrator only (max 10 MB: PDF, image, Word, Excel)');
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        helperText: _error == null ? hint : null,
        errorText: widget.errorText ?? _error,
        border: const OutlineInputBorder(),
        isDense: true,
        enabled: !widget.locked,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (v != null && StorageService.isImage(v)) ...[
            StoredImage(v, height: 90),
            const SizedBox(height: 6),
          ],
          Row(
            children: [
              Expanded(
                child: Text(
                  v == null ? tr('No file') : StorageService.fileName(v),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: v == null ? Colors.grey : null),
                ),
              ),
              if (_uploading)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else if (!widget.locked) ...[
                IconButton(
                  icon: const Icon(Icons.upload_file),
                  tooltip: v == null ? 'Upload' : 'Replace',
                  onPressed: _upload,
                ),
                IconButton(
                  icon: const Icon(Icons.link),
                  tooltip: tr('Use a link instead'),
                  onPressed: _pasteLink,
                ),
              ],
              if (v != null && !_uploading)
                IconButton(
                  icon: const Icon(Icons.open_in_new),
                  tooltip: tr('Open'),
                  onPressed: () => openStoredFile(context, v),
                ),
              if (v != null && !_uploading && !widget.locked)
                IconButton(
                  icon: const Icon(Icons.clear),
                  tooltip: tr('Remove'),
                  onPressed: () => widget.onChanged(null),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
