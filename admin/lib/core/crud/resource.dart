import 'package:flutter/material.dart';

import 'field.dart';
import 'format.dart';

typedef DbRow = Map<String, dynamic>;

/// A list of related records shown on a record's detail page,
/// e.g. the complaints of a citizen: ChildSpec('complaints', 'citizen_id').
@immutable
class ChildSpec {
  final String resourceKey;

  /// Column in the CHILD table that points to the parent.
  final String fk;

  /// Column in the PARENT row whose value [fk] must equal (usually 'id').
  final String parentColumn;
  final String? title;

  const ChildSpec(
    this.resourceKey,
    this.fk, {
    this.parentColumn = 'id',
    this.title,
  });
}

/// A titled group of fields on the form and the detail page
/// ("Identity", "Contact"...). Fields not in any group come last.
@immutable
class FieldGroup {
  final String title;
  final IconData icon;
  final List<String> fields;
  const FieldGroup(this.title, this.icon, this.fields);
}

/// One database table, described for the admin dashboard.
/// The generic pages (list, form, detail, export) are built from this.
class Resource {
  final String key;
  final String table;
  final String title; // plural, for the menu: "Complaints"
  final String singular; // "Complaint"
  final IconData icon;
  final List<Field> fields;

  /// Optional groups of fields for the form and the detail page.
  final List<FieldGroup> groups;

  /// Fields that make up the record's title on its detail page.
  final List<String> titleFields;
  final String orderBy;
  final bool ascending;
  final List<ChildSpec> children;
  final bool hasCreatedAt;
  final bool hasUpdatedAt;

  /// Only one row (settings): shown as a form instead of a table.
  final bool singleton;
  final bool canCreate;
  final bool canEdit;
  final bool canDelete;

  /// Records are archived instead of deleted (columns archived_at,
  /// archive_reason). Lists show active records by default.
  final bool archivable;

  /// Checked before saving. Returns a warning to confirm (e.g. "this
  /// person may already exist"), or null when everything is fine.
  final Future<String?> Function(DbRow data, DbRow? old)? duplicateWarning;

  /// Change the values before they are saved (computed fields etc.).
  /// [old] is null for a new record.
  final void Function(DbRow data, DbRow? old)? beforeSave;

  /// Runs after a record is created, updated or deleted.
  final Future<void> Function(DbRow row)? afterChange;

  /// Extra widget on the detail page (e.g. poll results). Call [reload]
  /// after it changed the record.
  final Widget Function(BuildContext context, DbRow row, VoidCallback reload)?
  detailExtra;

  /// Extra buttons in the list page toolbar (e.g. "Import citizens").
  /// Call [reload] after they changed data.
  final List<Widget> Function(BuildContext context, VoidCallback reload)?
  toolbarActions;

  const Resource({
    required this.key,
    required this.table,
    required this.title,
    required this.singular,
    required this.icon,
    required this.fields,
    this.groups = const [],
    this.titleFields = const [],
    this.orderBy = 'created_at',
    this.ascending = false,
    this.children = const [],
    this.hasCreatedAt = true,
    this.hasUpdatedAt = false,
    this.singleton = false,
    this.canCreate = true,
    this.canEdit = true,
    this.canDelete = true,
    this.archivable = false,
    this.duplicateWarning,
    this.beforeSave,
    this.afterChange,
    this.detailExtra,
    this.toolbarActions,
  });

  static bool isArchived(DbRow row) => row['archived_at'] != null;

  Field? field(String name) {
    for (final f in fields) {
      if (f.name == name) return f;
    }
    return null;
  }

  /// [list] split into the resource's groups, in the groups' order; the
  /// fields of no group come last (title null when there are no groups).
  List<({FieldGroup? group, List<Field> fields})> grouped(List<Field> list) {
    if (groups.isEmpty) return [(group: null, fields: list)];
    final out = <({FieldGroup? group, List<Field> fields})>[];
    final used = <String>{};
    for (final g in groups) {
      final fs = [for (final n in g.fields) ...list.where((f) => f.name == n)];
      used.addAll(g.fields);
      if (fs.isNotEmpty) out.add((group: g, fields: fs));
    }
    final rest = list.where((f) => !used.contains(f.name)).toList();
    if (rest.isNotEmpty) {
      out.add((
        group: const FieldGroup('More', Icons.more_horiz, []),
        fields: rest,
      ));
    }
    return out;
  }

  String titleOf(DbRow row) {
    final names = titleFields.isEmpty ? [fields.first.name] : titleFields;
    final parts = <String>[];
    for (final n in names) {
      final f = field(n);
      if (f == null) continue;
      final v = display(f, row);
      if (v.trim().isNotEmpty) parts.add(v);
    }
    return parts.isEmpty ? singular : parts.join(' · ');
  }
}

/// A titled group of menu entries.
@immutable
class NavGroup {
  final String title;
  final List<String> keys;
  const NavGroup(this.title, this.keys);
}

/// All resources, filled once at start-up (see resources/resources.dart).
class ResourceRegistry {
  static final Map<String, Resource> byKey = {};
  static List<NavGroup> groups = const [];

  static void register(List<Resource> resources, List<NavGroup> navGroups) {
    for (final r in resources) {
      byKey[r.key] = r;
    }
    groups = navGroups;
  }
}
