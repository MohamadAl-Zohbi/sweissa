import 'package:flutter/foundation.dart';

/// How a column is shown and edited.
enum FieldType {
  text,
  multiline,
  integer,
  decimal,
  boolean,
  date, // 'yyyy-MM-dd'
  time, // 'HH:mm:ss'
  dateTime, // ISO timestamp (UTC)
  choice, // one of [Field.choices]
  ref, // foreign key to another table
  url,
  email,
  phone,
  file, // uploaded file (Supabase Storage) or a pasted link
}

/// Values filled in automatically.
enum Auto {
  none,
  currentUser, // set to the logged-in admin on insert, not editable
  today, // default = today's date
  now, // default = now
  number, // default = generated number like INV-20261129-4821
}

/// A foreign key target: which table, and which columns describe a row.
@immutable
class RefSpec {
  final String table;

  /// Columns shown as the label, e.g. ['full_name', 'national_id'].
  final List<String> labelColumns;

  /// Columns searched in the picker (default = [labelColumns]).
  final List<String> searchColumns;

  /// Resource key to open when the link is clicked (null = not clickable).
  final String? resourceKey;

  /// When a row is picked, copy its columns into the form:
  /// {formField: sourceColumn}. Only fills fields that are still empty.
  final Map<String, String> fill;

  /// Hide archived rows (archived_at is set) in the picker.
  final bool excludeArchived;

  const RefSpec(
    this.table,
    this.labelColumns, {
    this.searchColumns = const [],
    this.resourceKey,
    this.fill = const {},
    this.excludeArchived = false,
  });

  List<String> get search =>
      searchColumns.isEmpty ? labelColumns : searchColumns;
}

/// One column of a table, as the admin dashboard sees it.
@immutable
class Field {
  final String name;
  final String label;
  final FieldType type;
  final bool required;
  final bool inList; // shown as a column in the table
  final bool filter; // dropdown filter above the table (choice fields)
  final bool searchable; // included in the search box
  final bool computed; // calculated automatically, not editable
  final bool badge; // shown as a coloured status badge
  final bool money; // number shown with the row's currency
  final List<String> choices;
  final RefSpec? ref;
  final Auto auto;
  final String? prefix; // for Auto.number
  final Object? defaultValue;
  final String? hint;
  final num? min;
  final num? max;

  /// FieldType.file: storage folder, public bucket (anyone can see the
  /// file, e.g. news images) or private (administrator only), images only.
  final String? folder;
  final bool publicFile;
  final bool imagesOnly;

  const Field(
    this.name,
    this.label,
    this.type, {
    this.required = false,
    this.inList = false,
    this.filter = false,
    this.searchable = false,
    this.computed = false,
    this.badge = false,
    this.money = false,
    this.choices = const [],
    this.ref,
    this.auto = Auto.none,
    this.prefix,
    this.defaultValue,
    this.hint,
    this.min,
    this.max,
    this.folder,
    this.publicFile = false,
    this.imagesOnly = false,
  });

  bool get editable => !computed && auto != Auto.currentUser;
  bool get isNumber => type == FieldType.integer || type == FieldType.decimal;
  bool get usesTextInput => const {
    FieldType.text,
    FieldType.multiline,
    FieldType.integer,
    FieldType.decimal,
    FieldType.url,
    FieldType.email,
    FieldType.phone,
  }.contains(type);

  /// Key under which the label of a foreign key is stored in a row.
  String get refKey => 'ref__$name';
}

/// Short helpers to declare fields.
class F {
  static Field text(
    String n,
    String l, {
    bool req = false,
    bool list = false,
    bool search = false,
    bool computed = false,
    String? hint,
  }) => Field(
    n,
    l,
    FieldType.text,
    required: req,
    inList: list,
    searchable: search,
    computed: computed,
    hint: hint,
  );

  static Field long(
    String n,
    String l, {
    bool req = false,
    bool search = false,
    String? hint,
  }) => Field(
    n,
    l,
    FieldType.multiline,
    required: req,
    searchable: search,
    hint: hint,
  );

  static Field phone(
    String n,
    String l, {
    bool list = false,
    bool search = true,
    bool computed = false,
    String? hint,
  }) => Field(
    n,
    l,
    FieldType.phone,
    inList: list,
    searchable: search,
    computed: computed,
    hint: hint,
  );

  static Field email(String n, String l, {bool list = false}) =>
      Field(n, l, FieldType.email, inList: list, searchable: true);

  static Field url(String n, String l) => Field(n, l, FieldType.url);

  /// An uploaded file. [public]: anyone may see it (news image, logo);
  /// otherwise only the administrator (documents, contracts...).
  static Field file(
    String n,
    String l, {
    required String folder,
    bool public = false,
    bool images = false,
    bool req = false,
  }) => Field(
    n,
    l,
    FieldType.file,
    folder: folder,
    publicFile: public,
    imagesOnly: images,
    required: req,
  );

  static Field integer(
    String n,
    String l, {
    bool req = false,
    bool list = false,
    num? min,
    num? max,
    Object? def,
    String? hint,
  }) => Field(
    n,
    l,
    FieldType.integer,
    required: req,
    inList: list,
    min: min,
    max: max,
    defaultValue: def,
    hint: hint,
  );

  static Field decimal(
    String n,
    String l, {
    bool req = false,
    bool list = false,
    num? min,
    num? max,
    Object? def,
    String? hint,
  }) => Field(
    n,
    l,
    FieldType.decimal,
    required: req,
    inList: list,
    min: min,
    max: max,
    defaultValue: def,
    hint: hint,
  );

  /// Amount of money (>= 0), shown with the row's currency.
  static Field money(
    String n,
    String l, {
    bool req = false,
    bool list = false,
    bool computed = false,
    Object? def,
    String? hint,
  }) => Field(
    n,
    l,
    FieldType.decimal,
    required: req,
    inList: list,
    computed: computed,
    money: true,
    min: 0,
    defaultValue: def,
    hint: hint,
  );

  static Field boolean(
    String n,
    String l, {
    bool list = false,
    bool def = false,
    bool computed = false,
  }) => Field(
    n,
    l,
    FieldType.boolean,
    inList: list,
    defaultValue: def,
    computed: computed,
  );

  static Field date(
    String n,
    String l, {
    bool req = false,
    bool list = false,
    Auto auto = Auto.none,
  }) => Field(n, l, FieldType.date, required: req, inList: list, auto: auto);

  static Field time(
    String n,
    String l, {
    bool req = false,
    bool list = false,
  }) => Field(n, l, FieldType.time, required: req, inList: list);

  static Field dateTime(
    String n,
    String l, {
    bool req = false,
    bool list = false,
    bool computed = false,
    Auto auto = Auto.none,
  }) => Field(
    n,
    l,
    FieldType.dateTime,
    required: req,
    inList: list,
    computed: computed,
    auto: auto,
  );

  static Field choice(
    String n,
    String l,
    List<String> c, {
    bool req = false,
    bool list = false,
    bool filter = false,
    bool badge = false,
    Object? def,
  }) => Field(
    n,
    l,
    FieldType.choice,
    choices: c,
    required: req,
    inList: list,
    filter: filter,
    badge: badge,
    defaultValue: def,
  );

  /// Workflow status: required, listed, filterable, coloured badge.
  /// [computed]: set by the database / by buttons, not in the form.
  static Field status(
    List<String> c, {
    String name = 'status',
    String label = 'Status',
    String? def,
    bool computed = false,
  }) => Field(
    name,
    label,
    FieldType.choice,
    choices: c,
    required: !computed,
    inList: true,
    filter: true,
    badge: true,
    computed: computed,
    defaultValue: def ?? c.first,
  );

  static Field ref(
    String n,
    String l,
    RefSpec r, {
    bool req = false,
    bool list = false,
    bool computed = false,
    String? hint,
  }) => Field(
    n,
    l,
    FieldType.ref,
    ref: r,
    required: req,
    inList: list,
    computed: computed,
    hint: hint,
  );

  /// Unique document number, generated automatically but editable.
  static Field number(String n, String l, String prefix) => Field(
    n,
    l,
    FieldType.text,
    required: true,
    inList: true,
    searchable: true,
    auto: Auto.number,
    prefix: prefix,
  );

  /// "created_by"-style column: the admin who created the record.
  static Field currentUser(String n, String l, RefSpec profiles) =>
      Field(n, l, FieldType.ref, ref: profiles, auto: Auto.currentUser);

  static Field currency([String n = 'currency', String l = 'Currency']) =>
      Field(
        n,
        l,
        FieldType.choice,
        choices: const ['USD', 'LBP'],
        required: true,
        defaultValue: 'USD',
      );
}
