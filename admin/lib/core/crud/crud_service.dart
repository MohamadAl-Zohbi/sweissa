import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../phone_format.dart';
import '../storage_service.dart';
import 'field.dart';
import 'format.dart';
import 'resource.dart';
import '../i18n.dart';

/// Which records of an archivable resource to show.
enum ArchiveFilter { active, archived, all }

class PageResult {
  final List<DbRow> rows;
  final int total;
  const PageResult(this.rows, this.total);
}

/// Generic Supabase calls used by every table page.
class CrudService {
  static SupabaseClient get _c => Supabase.instance.client;
  static String? get currentUserId => _c.auth.currentUser?.id;

  /// Removes characters that would break a PostgREST "or" filter.
  static String cleanSearch(String s) =>
      s.trim().replaceAll(RegExp(r'[,()%*"\\]'), '');

  static PostgrestFilterBuilder<List<Map<String, dynamic>>> _query(
    Resource r, {
    String search = '',
    Map<String, Object?> filters = const {},
    ArchiveFilter archive = ArchiveFilter.active,
  }) {
    var q = _c.from(r.table).select();
    filters.forEach((k, v) {
      if (v != null) q = q.eq(k, v);
    });
    if (r.archivable && archive == ArchiveFilter.active) {
      q = q.isFilter('archived_at', null);
    } else if (r.archivable && archive == ArchiveFilter.archived) {
      q = q.not('archived_at', 'is', null);
    }
    final s = cleanSearch(search);
    if (s.isNotEmpty) {
      final cols = r.fields.where((f) => f.searchable).map((f) => f.name);
      if (cols.isNotEmpty) {
        q = q.or(cols.map((c) => '$c.ilike.%$s%').join(','));
      }
    }
    return q;
  }

  // ---------------------------------------------------------------- read
  static Future<PageResult> list(
    Resource r, {
    String search = '',
    Map<String, Object?> filters = const {},
    int page = 0,
    int pageSize = 25,
    String? sort,
    bool? ascending,
    ArchiveFilter archive = ArchiveFilter.active,
  }) async {
    final from = page * pageSize;
    final res =
        await _query(r, search: search, filters: filters, archive: archive)
            .order(sort ?? r.orderBy, ascending: ascending ?? r.ascending)
            .range(from, from + pageSize - 1)
            .count(CountOption.exact);
    final rows = res.data.map(Map<String, dynamic>.from).toList();
    await attachRefLabels(r, rows);
    return PageResult(rows, res.count);
  }

  /// Every matching row (for Excel export), up to [max].
  static Future<List<DbRow>> all(
    Resource r, {
    String search = '',
    Map<String, Object?> filters = const {},
    String? sort,
    bool? ascending,
    int max = 20000,
    ArchiveFilter archive = ArchiveFilter.active,
  }) async {
    const chunk = 1000;
    final out = <DbRow>[];
    while (out.length < max) {
      final part =
          await _query(r, search: search, filters: filters, archive: archive)
              .order(sort ?? r.orderBy, ascending: ascending ?? r.ascending)
              .range(out.length, out.length + chunk - 1);
      out.addAll(part.map(Map<String, dynamic>.from));
      if (part.length < chunk) break;
    }
    await attachRefLabels(r, out);
    return out;
  }

  static Future<DbRow?> get(Resource r, Object id) async {
    final m = await _c.from(r.table).select().eq('id', id).maybeSingle();
    if (m == null) return null;
    final row = Map<String, dynamic>.from(m);
    await attachRefLabels(r, [row]);
    return row;
  }

  /// First row of a table (for singleton resources such as settings).
  static Future<DbRow?> first(Resource r) async {
    final rows = await _c.from(r.table).select().limit(1);
    return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
  }

  /// Adds the label of every foreign key, e.g. row['ref__citizen_id'] =
  /// "Ali Hassan · 123456". Done with separate queries so it works even if
  /// the foreign key constraints are missing in the database.
  static Future<void> attachRefLabels(Resource r, List<DbRow> rows) async {
    if (rows.isEmpty) return;
    final refFields = r.fields.where((f) => f.type == FieldType.ref);
    await Future.wait(
      refFields.map((f) async {
        final spec = f.ref!;
        final ids = rows
            .map((x) => x[f.name])
            .where((v) => v != null)
            .map((v) => '$v')
            .toSet()
            .toList();
        if (ids.isEmpty) return;
        final labels = <String, String>{};
        try {
          for (var i = 0; i < ids.length; i += 150) {
            final part = ids.sublist(i, min(i + 150, ids.length));
            final res = await _c
                .from(spec.table)
                .select(['id', ...spec.labelColumns].join(','))
                .inFilter('id', part);
            for (final m in res) {
              labels['${m['id']}'] = refLabel(spec, m);
            }
          }
        } catch (_) {
          // labels are optional: the short id is shown instead
        }
        for (final row in rows) {
          final v = row[f.name];
          if (v != null && labels.containsKey('$v')) {
            row[f.refKey] = labels['$v'];
          }
        }
      }),
    );
  }

  static String refLabel(RefSpec spec, Map<String, dynamic> m) {
    final parts = [
      for (final c in spec.labelColumns)
        if (m[c] != null && '${m[c]}'.trim().isNotEmpty)
          c == 'phone' ? ltr(formatPhone(m[c])) : '${m[c]}',
    ];
    return parts.isEmpty ? '(no name)' : parts.join(' · ');
  }

  static String _refColumns(RefSpec spec) =>
      {'id', ...spec.labelColumns, ...spec.fill.values}.join(',');

  /// Rows for the foreign key picker.
  static Future<List<DbRow>> searchRef(
    RefSpec spec,
    String text, {
    int limit = 20,
  }) async {
    var q = _c.from(spec.table).select(_refColumns(spec));
    if (spec.excludeArchived) q = q.isFilter('archived_at', null);
    final s = cleanSearch(text);
    if (s.isNotEmpty) {
      q = q.or(spec.search.map((c) => '$c.ilike.%$s%').join(','));
    }
    final rows = await q.order(spec.labelColumns.first).limit(limit);
    return rows.map(Map<String, dynamic>.from).toList();
  }

  static Future<DbRow?> refRow(RefSpec spec, Object id) async {
    final m = await _c
        .from(spec.table)
        .select(_refColumns(spec))
        .eq('id', id)
        .maybeSingle();
    return m == null ? null : Map<String, dynamic>.from(m);
  }

  // --------------------------------------------------------------- write
  /// Insert ([old] == null) or update. Returns the saved row.
  static Future<DbRow> save(Resource r, DbRow values, {DbRow? old}) async {
    final data = <String, dynamic>{...values};
    if (old == null) {
      for (final f in r.fields.where((f) => f.auto == Auto.currentUser)) {
        data[f.name] ??= currentUserId;
      }
    } else if (r.hasUpdatedAt) {
      data['updated_at'] = DateTime.now().toUtc().toIso8601String();
    }
    r.beforeSave?.call(data, old);
    data.removeWhere(
      (k, _) => k == 'id' || k == 'created_at' || k.startsWith('ref__'),
    );

    final Map<String, dynamic> saved;
    if (old == null) {
      saved = await _c.from(r.table).insert(data).select().single();
    } else {
      saved = await _c
          .from(r.table)
          .update(data)
          .eq('id', old['id'])
          .select()
          .single();
    }
    final row = Map<String, dynamic>.from(saved);
    await r.afterChange?.call(row);
    return row;
  }

  /// Archive (hide) a record instead of deleting it. The database sets
  /// archived_by automatically.
  static Future<DbRow> archive(Resource r, DbRow row, {String? reason}) =>
      save(r, {
        'archived_at': DateTime.now().toUtc().toIso8601String(),
        'archive_reason': (reason == null || reason.trim().isEmpty)
            ? null
            : reason.trim(),
      }, old: row);

  /// Bring an archived record back.
  static Future<DbRow> restore(Resource r, DbRow row) =>
      save(r, {'archived_at': null}, old: row);

  static Future<void> delete(Resource r, DbRow row) async {
    final res = await _c.from(r.table).delete().eq('id', row['id']).select();
    if (res.isEmpty) {
      throw 'Not deleted: the record was not found or you have no permission.';
    }
    // its uploaded files are not needed any more
    final deleted = res.first;
    StorageService.remove(
      // only files in that field's own upload folder
      r.fields.where((f) => f.type == FieldType.file).map((f) {
        final v = deleted[f.name] as String?;
        return v != null && StorageService.storedIn(v, f.folder ?? 'files')
            ? v
            : null;
      }),
    );
    await r.afterChange?.call(row);
  }

  /// e.g. INV-20261129-4821
  static String newNumber(String prefix) {
    final d = DateTime.now();
    final rand = 1000 + Random().nextInt(9000);
    return '$prefix-${d.year}${two(d.month)}${two(d.day)}-$rand';
  }

  /// Turns database errors into a sentence an admin understands.
  static String friendlyError(Object e) {
    if (e is PostgrestException) {
      const noAccess =
          'You do not have permission for this action. '
          '(Is your admin account active? Were the database access rules applied?)';
      switch (e.code) {
        case '23505':
          return duplicateMessage(e.message);
        case '23503':
          return 'This record is linked to other records. '
              'Remove or change those first.';
        case '23502':
          return 'A required value is missing. (${e.message})';
        case '23514':
          return 'The database does not accept one of the values. (${e.message})';
        case '22P02':
        case '22007':
        case '22008':
          return 'A value has the wrong format. (${e.message})';
        case '42501':
          return noAccess;
        case '42P01':
        case 'PGRST205':
          return tr('This table does not exist in the database yet.');
        case '42703':
        case 'PGRST204':
          return 'A column is missing in the database. (${e.message})';
        case 'PGRST116':
          return tr(
            'Not saved: the record was not found or you have no permission.',
          );
      }
      if (e.message.toLowerCase().contains('row-level security')) {
        return noAccess;
      }
      return translateDbMessage(e.message);
    }
    return e.toString();
  }
}

/// A "must be unique" refusal, saying which value is taken.
/// The database names the broken rule, e.g. citizens_national_id_key.
String duplicateMessage(String dbMessage) {
  final rule =
      RegExp(r'constraint "([^"]+)"').firstMatch(dbMessage)?.group(1) ?? '';
  const special = {
    'citizens_national_id_key': 'This national ID is already registered.',
    'citizens_profile_id_key':
        'This app account is already linked to another citizen.',
    'invoices_one_open_bill_per_fee':
        'This yearly fee already has an open bill.',
    'invoices_one_open_rent_bill_per_month':
        'This contract already has a rent bill for that month.',
    'monthly_salaries_employee_ref_month_key':
        'This employee already has a salary for that month.',
    'monthly_salaries_employee_id_salary_month_salary_year_key':
        'This employee already has a salary for that month.',
    'profiles_single_admin': 'There can be only one administrator.',
  };
  final known = special[rule];
  if (known != null) return tr(known);
  // <table>_<column>_key -> the label of that column on the screen
  for (final r in ResourceRegistry.byKey.values) {
    if (!rule.startsWith('${r.table}_') || !rule.endsWith('_key')) continue;
    final column = rule.substring(r.table.length + 1, rule.length - 4);
    final label = r.field(column)?.label;
    if (label != null) {
      return tr('{field} is already used. Choose another one.', {
        'field': tr(label),
      });
    }
  }
  return tr('This value already exists and must be unique.');
}
