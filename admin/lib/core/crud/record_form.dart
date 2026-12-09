import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_theme.dart';
import '../storage_service.dart';
import '../validators.dart';
import 'crud_service.dart';
import 'field.dart';
import 'file_widgets.dart';
import 'format.dart';
import 'ref_picker.dart';
import 'resource.dart';
import '../i18n.dart';
import '../error_text.dart';

/// Add / edit dialog for any resource. Returns true when saved.
class RecordFormDialog extends StatelessWidget {
  final Resource resource;
  final DbRow? row;

  /// Values for a new record (e.g. the parent's id on a detail page).
  final Map<String, Object?> initial;

  /// Fields that cannot be changed (the link to the parent).
  final Set<String> locked;

  const RecordFormDialog({
    super.key,
    required this.resource,
    this.row,
    this.initial = const {},
    this.locked = const {},
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 820),
        child: Padding(
          padding: EdgeInsets.zero,
          child: RecordForm(
            resource: resource,
            row: row,
            initial: initial,
            locked: locked,
            onSaved: (_) => Navigator.pop(context, true),
            onCancel: () => Navigator.pop(context, false),
          ),
        ),
      ),
    );
  }
}

/// The form itself. In a dialog ([inline] = false) it scrolls inside;
/// [inline] = true is used on the settings page.
class RecordForm extends StatefulWidget {
  final Resource resource;
  final DbRow? row;
  final Map<String, Object?> initial;
  final Set<String> locked;
  final void Function(DbRow saved) onSaved;
  final VoidCallback? onCancel;
  final bool inline;

  const RecordForm({
    super.key,
    required this.resource,
    required this.onSaved,
    this.row,
    this.initial = const {},
    this.locked = const {},
    this.onCancel,
    this.inline = false,
  });

  @override
  State<RecordForm> createState() => _RecordFormState();
}

class _RecordFormState extends State<RecordForm> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _text = {};
  final Map<String, dynamic> _values = {}; // non-text fields
  final Map<String, String> _refLabels = {};
  bool _saving = false;
  String? _error;

  /// File cleanup: files uploaded in this form that are not saved yet, and
  /// the files the record had when it was opened (or last saved).
  final Set<String> _uploaded = {};
  final Map<String, String?> _savedFiles = {};

  Resource get r => widget.resource;
  bool get _isNew => widget.row == null;
  List<Field> get _fields => r.fields.where((f) => f.editable).toList();

  @override
  void initState() {
    super.initState();
    for (final f in _fields) {
      final Object? v;
      if (widget.row != null) {
        v = widget.row![f.name];
      } else if (widget.initial.containsKey(f.name)) {
        v = widget.initial[f.name];
      } else {
        v = _default(f);
      }
      if (f.usesTextInput) {
        _text[f.name] = TextEditingController(text: _toText(f, v));
      } else {
        _values[f.name] = f.type == FieldType.boolean ? (v ?? false) : v;
      }
      if (f.type == FieldType.file && widget.row != null) {
        _savedFiles[f.name] = v as String?;
      }
      if (f.type == FieldType.ref && v != null) {
        final label = widget.row?[f.refKey];
        if (label != null) {
          _refLabels[f.name] = '$label';
        } else {
          _loadRef(f, v, applyFill: _isNew);
        }
      }
    }
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    // Closed without saving (Cancel, Esc, click outside): the files
    // uploaded in this form are not used by anything.
    StorageService.remove(_uploaded);
    super.dispose();
  }

  Object? _default(Field f) {
    switch (f.auto) {
      case Auto.number:
        return CrudService.newNumber(f.prefix ?? 'NO');
      case Auto.today:
        return fmtDate(DateTime.now());
      case Auto.now:
        return DateTime.now().toUtc().toIso8601String();
      default:
        return f.defaultValue;
    }
  }

  String _toText(Field f, Object? v) {
    if (v == null) return '';
    if (f.type == FieldType.decimal) {
      final n = toNum(v);
      if (n == null) return '$v';
      return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
    }
    return '$v';
  }

  /// Loads the label of a foreign key (and fills linked fields if asked).
  Future<void> _loadRef(Field f, Object id, {bool applyFill = false}) async {
    try {
      final row = await CrudService.refRow(f.ref!, id);
      if (row == null || !mounted) return;
      setState(() {
        _refLabels[f.name] = CrudService.refLabel(f.ref!, row);
        if (applyFill) _applyFill(f, row);
      });
    } catch (_) {}
  }

  /// Copies columns of a picked row into empty form fields (RefSpec.fill).
  void _applyFill(Field f, DbRow picked) {
    f.ref!.fill.forEach((target, source) {
      final tf = r.field(target);
      final value = picked[source];
      if (tf == null || value == null || widget.locked.contains(target)) return;
      if (tf.usesTextInput) {
        final c = _text[target];
        if (c != null && c.text.trim().isEmpty) c.text = _toText(tf, value);
      } else if (_values[target] == null ||
          (tf.type == FieldType.choice && target == 'currency')) {
        _values[target] = value;
        if (tf.type == FieldType.ref) _loadRef(tf, value);
      }
    });
  }

  DbRow _collect() {
    final out = <String, dynamic>{};
    for (final f in _fields) {
      if (f.usesTextInput) {
        final t = _text[f.name]!.text.trim();
        if (t.isEmpty) {
          out[f.name] = null;
        } else if (f.type == FieldType.integer) {
          out[f.name] = int.parse(t);
        } else if (f.type == FieldType.decimal) {
          out[f.name] = num.parse(t.replaceAll(',', ''));
        } else {
          out[f.name] = t;
        }
      } else {
        out[f.name] = _values[f.name];
      }
    }
    return out;
  }

  Future<void> _save() async {
    if (_saving) return; // double click
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final data = _collect();
    if (!await _confirmNoDuplicate(data)) {
      if (mounted) setState(() => _saving = false);
      return;
    }
    try {
      final saved = await CrudService.save(r, data, old: widget.row);
      _cleanUpFilesAfterSave(data);
      if (!mounted) return;
      widget.onSaved(saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = CrudService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// After a successful save: deletes files that were replaced or removed,
  /// and files uploaded then replaced again before saving.
  void _cleanUpFilesAfterSave(DbRow data) {
    final kept = <String>{};
    for (final f in _fields.where((f) => f.type == FieldType.file)) {
      final v = data[f.name] as String?;
      if (v != null) kept.add(v);
    }
    // files uploaded in this form, and the record's earlier files that are
    // in that field's own upload folder (never a file stored elsewhere)
    final unused = {
      ..._uploaded,
      for (final e in _savedFiles.entries)
        if (e.value != null &&
            StorageService.storedIn(
              e.value!,
              r.field(e.key)?.folder ?? 'files',
            ))
          e.value!,
    }..removeAll(kept);
    StorageService.remove(unused);
    _uploaded.clear();
    for (final f in _fields.where((f) => f.type == FieldType.file)) {
      _savedFiles[f.name] = data[f.name] as String?;
    }
  }

  /// Runs the resource's duplicate check. Returns true to continue saving.
  /// If the check itself fails (offline, function missing) saving continues:
  /// the database still blocks real duplicates (e.g. national ID).
  Future<bool> _confirmNoDuplicate(DbRow data) async {
    final check = r.duplicateWarning;
    if (check == null) return true;
    String? warning;
    try {
      warning = await check(data, widget.row);
    } catch (_) {
      return true;
    }
    if (warning == null || !mounted) return true;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.warning_amber, color: Colors.orange, size: 36),
        title: Text(tr('Possible duplicate')),
        content: SizedBox(width: 440, child: Text(warning!)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Go back and check')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Save anyway')),
          ),
        ],
      ),
    );
    return go == true;
  }

  // ------------------------------------------------------------ validate
  String? _validateText(Field f, String? raw) {
    final t = (raw ?? '').trim();
    if (t.isEmpty) return f.required ? tr('Required') : null;
    switch (f.type) {
      case FieldType.integer:
        final n = int.tryParse(t);
        if (n == null) return tr('Enter a whole number');
        return _range(f, n);
      case FieldType.decimal:
        final n = num.tryParse(t.replaceAll(',', ''));
        if (n == null) return tr('Enter a number');
        return _range(f, n);
      case FieldType.email:
        return isValidEmail(t) ? null : 'Enter a valid email';
      case FieldType.url:
        return isValidUrl(t) ? null : tr('Enter a full link (https://…)');
      default:
        return null;
    }
  }

  String? _range(Field f, num n) {
    if (f.min != null && n < f.min!) return 'Must be at least ${f.min}';
    if (f.max != null && n > f.max!) return 'Must be at most ${f.max}';
    return null;
  }

  // ----------------------------------------------------------------- UI
  Widget _grid(List<Field> fields) => LayoutBuilder(
    builder: (context, c) {
      final twoCols = c.maxWidth >= 560;
      final half = twoCols ? (c.maxWidth - 16) / 2 : c.maxWidth;
      return Wrap(
        spacing: 16,
        runSpacing: 20,
        children: [
          for (final f in fields)
            SizedBox(
              width: f.type == FieldType.multiline || f.type == FieldType.file
                  ? c.maxWidth
                  : half,
              child: _fieldWidget(f),
            ),
        ],
      );
    },
  );

  Widget _groupTitle(FieldGroup g) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      children: [
        Icon(g.icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 8),
        Text(
          tr(g.title),
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(width: 10),
        const Expanded(child: Divider(color: AppColors.border)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final groups = r.grouped(_fields);
    final form = Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, g) in groups.indexed) ...[
            if (i > 0) const SizedBox(height: 26),
            if (g.group != null) _groupTitle(g.group!),
            _grid(g.fields),
          ],
        ],
      ),
    );

    final actions = Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (widget.onCancel != null)
          OutlinedButton(
            onPressed: _saving ? null : widget.onCancel,
            child: Text(tr('Cancel')),
          ),
        const SizedBox(width: 10),
        FilledButton.icon(
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(_isNew ? Icons.add : Icons.check),
          label: Text(tr(_isNew ? 'Create' : 'Save')),
          onPressed: _saving ? null : _save,
        ),
      ],
    );

    final error = _error == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ErrorText(_error!),
          );

    if (widget.inline) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [form, error, const SizedBox(height: 16), actions],
      );
    }

    final hasRequired = _fields.any((f) => f.required);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // header: icon, title, what * means, close
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(24, 20, 12, 16),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: AppColors.heroGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _isNew ? Icons.add : Icons.edit_outlined,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isNew
                          ? tr('New {item}', {'item': low(tr(r.singular))})
                          : tr('Edit {item}', {'item': low(tr(r.singular))}),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (!_isNew && widget.row != null)
                      Text(
                        r.titleOf(widget.row!),
                        style: const TextStyle(color: AppColors.textMuted),
                      )
                    else if (hasRequired)
                      Text(
                        tr('Fields marked * are required.'),
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: tr('Close'),
                icon: const Icon(Icons.close),
                onPressed: _saving ? null : widget.onCancel,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
            child: form,
          ),
        ),
        // footer: always visible, also on long forms
        Container(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
          decoration: const BoxDecoration(
            color: AppColors.background,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              error,
              if (_error != null) const SizedBox(height: 10),
              actions,
            ],
          ),
        ),
      ],
    );
  }

  InputDecoration _decoration(Field f, {Widget? suffix, String? errorText}) =>
      InputDecoration(
        labelText: f.required ? '${tr(f.label)} *' : tr(f.label),
        helperText: f.hint == null ? null : tr(f.hint!),
        helperMaxLines: 2,
        // the label always sits above the box: every field looks the same
        floatingLabelBehavior: FloatingLabelBehavior.always,
        hintText: f.type == FieldType.choice ? null : '',
        contentPadding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
        suffixIcon: suffix,
        errorText: errorText,
      );

  Widget _fieldWidget(Field f) {
    final locked = widget.locked.contains(f.name);

    if (f.usesTextInput) {
      return TextFormField(
        controller: _text[f.name],
        enabled: !locked,
        minLines: f.type == FieldType.multiline ? 3 : 1,
        maxLines: f.type == FieldType.multiline ? 8 : 1,
        keyboardType: switch (f.type) {
          FieldType.integer => TextInputType.number,
          FieldType.decimal => const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          FieldType.email => TextInputType.emailAddress,
          FieldType.phone => TextInputType.phone,
          FieldType.url => TextInputType.url,
          FieldType.multiline => TextInputType.multiline,
          _ => TextInputType.text,
        },
        inputFormatters: f.type == FieldType.integer
            ? [FilteringTextInputFormatter.allow(RegExp(r'^-?\d*'))]
            : null,
        decoration: _decoration(f),
        validator: (v) => _validateText(f, v),
      );
    }

    switch (f.type) {
      case FieldType.boolean:
        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border, width: 1.3),
          ),
          child: SwitchListTile(
            dense: true,
            contentPadding: const EdgeInsetsDirectional.only(start: 14, end: 6),
            title: Text(tr(f.label)),
            subtitle: f.hint == null ? null : Text(tr(f.hint!)),
            value: _values[f.name] == true,
            onChanged: locked
                ? null
                : (v) => setState(() => _values[f.name] = v),
          ),
        );

      case FieldType.choice:
        final cur = _values[f.name] as String?;
        final options = {...f.choices, ?cur}.toList();
        return DropdownButtonFormField<String>(
          initialValue: cur,
          isExpanded: true,
          decoration: _decoration(f),
          items: [
            if (!f.required)
              const DropdownMenuItem<String>(value: null, child: Text('—')),
            for (final c in options)
              DropdownMenuItem(value: c, child: Text(pretty(c))),
          ],
          onChanged: locked ? null : (v) => setState(() => _values[f.name] = v),
          validator: (v) => (f.required && v == null) ? tr('Required') : null,
        );

      case FieldType.file:
        return FormField<String>(
          validator: (_) =>
              (f.required && _values[f.name] == null) ? tr('Required') : null,
          builder: (state) => FileInput(
            field: f,
            value: _values[f.name] as String?,
            locked: locked,
            errorText: state.errorText,
            onUploaded: _uploaded.add,
            onChanged: (v) {
              setState(() => _values[f.name] = v);
              state.didChange(v);
            },
          ),
        );

      case FieldType.ref:
        return _tapField(
          f,
          locked: locked,
          text: _values[f.name] == null
              ? ''
              : (_refLabels[f.name] ?? 'Loading…'),
          icon: Icons.search,
          onTap: () async {
            final picked = await showDialog<DbRow>(
              context: context,
              builder: (_) => RefPickerDialog(spec: f.ref!, title: tr(f.label)),
            );
            if (picked == null) return;
            setState(() {
              _values[f.name] = picked['id'];
              _refLabels[f.name] = CrudService.refLabel(f.ref!, picked);
              _applyFill(f, picked);
            });
          },
        );

      case FieldType.date:
      case FieldType.time:
      case FieldType.dateTime:
        return _tapField(
          f,
          locked: locked,
          text: display(f, {f.name: _values[f.name]}),
          icon: f.type == FieldType.time ? Icons.schedule : Icons.event,
          onTap: () async {
            final v = await _pickDate(f, _values[f.name]);
            if (v != null) setState(() => _values[f.name] = v);
          },
        );

      default:
        return const SizedBox.shrink();
    }
  }

  /// A read-only box that opens a picker when tapped, with a clear button.
  Widget _tapField(
    Field f, {
    required bool locked,
    required String text,
    required IconData icon,
    required Future<void> Function() onTap,
  }) {
    return FormField<Object?>(
      validator: (_) =>
          (f.required && _values[f.name] == null) ? tr('Required') : null,
      builder: (state) => InkWell(
        onTap: locked
            ? null
            : () async {
                await onTap();
                state.didChange(_values[f.name]);
              },
        child: InputDecorator(
          isEmpty: text.isEmpty,
          decoration: _decoration(
            f,
            errorText: state.errorText,
            suffix: locked
                ? const Icon(Icons.lock_outline, size: 18)
                : (_values[f.name] != null && !f.required)
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    tooltip: tr('Clear'),
                    onPressed: () => setState(() => _values[f.name] = null),
                  )
                : Icon(icon, size: 18),
          ).copyWith(enabled: !locked),
          child: Text(text, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }

  Future<String?> _pickDate(Field f, Object? current) async {
    final cur = current == null ? null : DateTime.tryParse('$current');
    if (f.type == FieldType.time) {
      final parts = '${current ?? ''}'.split(':');
      final init = parts.length >= 2
          ? TimeOfDay(
              hour: int.tryParse(parts[0]) ?? 9,
              minute: int.tryParse(parts[1]) ?? 0,
            )
          : const TimeOfDay(hour: 9, minute: 0);
      final t = await showTimePicker(context: context, initialTime: init);
      return t == null ? null : '${two(t.hour)}:${two(t.minute)}:00';
    }

    final d = await showDatePicker(
      context: context,
      initialDate: cur?.toLocal() ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (d == null) return null;
    if (f.type == FieldType.date) return fmtDate(d);

    if (!mounted) return null;
    final local = cur?.toLocal();
    final t = await showTimePicker(
      context: context,
      initialTime: local == null
          ? TimeOfDay.now()
          : TimeOfDay(hour: local.hour, minute: local.minute),
    );
    final when = DateTime(d.year, d.month, d.day, t?.hour ?? 0, t?.minute ?? 0);
    return when.toUtc().toIso8601String();
  }
}
