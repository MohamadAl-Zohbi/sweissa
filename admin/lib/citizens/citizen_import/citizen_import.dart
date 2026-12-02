import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/crud/crud_service.dart';
import '../../users/users_service.dart';
import '../../core/i18n.dart';

/// One row of an "Import citizens" file.
class CitizenImportRow {
  final int line; // row number in the file
  String fullName;
  String fatherName;
  String motherName;
  String nationalId; // normalized like the database does
  String? dateOfBirth; // yyyy-MM-dd
  String? gender; // male / female
  String phone; // digits only
  String address;
  String neighborhood;
  int? familyMembers;

  /// Problems that stop this row from being imported.
  final List<String> errors = [];

  /// Things to check; the row is still imported.
  final List<String> warnings = [];

  /// Why no app account will be created (null = it will, if requested).
  String? accountProblem;
  final String password = UsersService.generatePassword();

  // ---- results after import
  String? citizenId;
  String? citizenError;
  bool? accountOk;
  String? accountError;
  String? username;

  CitizenImportRow({
    required this.line,
    required this.fullName,
    required this.fatherName,
    required this.motherName,
    required this.nationalId,
    required this.dateOfBirth,
    required this.gender,
    required this.phone,
    required this.address,
    required this.neighborhood,
    required this.familyMembers,
  });

  bool get isValid => errors.isEmpty;

  Map<String, dynamic> toInsert() => {
    'full_name': fullName,
    'father_name': fatherName.isEmpty ? null : fatherName,
    'mother_name': motherName.isEmpty ? null : motherName,
    'national_id': nationalId.isEmpty ? null : nationalId,
    'date_of_birth': dateOfBirth,
    'gender': gender,
    'phone': phone.isEmpty ? null : phone,
    'address': address.isEmpty ? null : address,
    'neighborhood': neighborhood.isEmpty ? null : neighborhood,
    'family_members': familyMembers,
  };
}

/// Turns a table (from Excel / CSV / paste) into [CitizenImportRow]s,
/// checks them against the database, and imports them.
class CitizenImport {
  static const columns = [
    'full_name',
    'father_name',
    'mother_name',
    'national_id',
    'date_of_birth',
    'gender',
    'phone',
    'address',
    'neighborhood',
    'family_members',
  ];

  // header names people may use (English / Arabic)
  static const _aliases = {
    'full_name': [
      'full_name',
      'full name',
      'fullname',
      'name',
      'الاسم',
      'الاسم الكامل',
    ],
    'father_name': [
      'father_name',
      'father name',
      'father',
      'اسم الأب',
      'اسم الاب',
    ],
    'mother_name': [
      'mother_name',
      'mother name',
      'mother',
      'اسم الأم',
      'اسم الام',
    ],
    'national_id': [
      'national_id',
      'national id',
      'id',
      'id number',
      'رقم الهوية',
      'الرقم الوطني',
    ],
    'date_of_birth': [
      'date_of_birth',
      'date of birth',
      'birth date',
      'dob',
      'تاريخ الولادة',
    ],
    'gender': ['gender', 'sex', 'الجنس'],
    'phone': ['phone', 'mobile', 'phone_number', 'الهاتف', 'رقم الهاتف'],
    'address': ['address', 'العنوان'],
    'neighborhood': ['neighborhood', 'neighbourhood', 'area', 'الحي'],
    'family_members': [
      'family_members',
      'family members',
      'family',
      'عدد أفراد العائلة',
      'افراد العائلة',
    ],
  };

  // ------------------------------------------------------------ parsing
  static List<CitizenImportRow> fromTable(List<List<String>> table) {
    if (table.isEmpty) return [];

    var map = <String, int>{};
    var startAt = 0;
    final header = table.first.map((c) => c.trim().toLowerCase()).toList();
    for (final col in columns) {
      final i = header.indexWhere((h) => _aliases[col]!.contains(h));
      if (i >= 0) map[col] = i;
    }
    if (map.containsKey('full_name') || map.containsKey('national_id')) {
      startAt = 1; // first row is a header
    } else {
      map = {for (var i = 0; i < columns.length; i++) columns[i]: i};
    }

    String cell(List<String> row, String col) {
      final i = map[col];
      return (i == null || i >= row.length) ? '' : row[i].trim();
    }

    final rows = <CitizenImportRow>[];
    for (var r = startAt; r < table.length; r++) {
      final row = table[r];
      final errors = <String>[];

      final dobRaw = cell(row, 'date_of_birth');
      final dob = parseDate(dobRaw);
      if (dobRaw.isNotEmpty && dob == null) {
        errors.add(
          tr(
            'Date of birth "{value}" not understood (use yyyy-mm-dd or dd/mm/yyyy)',
            {'value': dobRaw},
          ),
        );
      } else if (dob != null && DateTime.parse(dob).isAfter(DateTime.now())) {
        errors.add(tr('Date of birth is in the future'));
      }

      final genderRaw = cell(row, 'gender');
      final gender = parseGender(genderRaw);
      if (genderRaw.isNotEmpty && gender == null) {
        errors.add(
          tr('Gender "{value}" must be male, female or other', {
            'value': genderRaw,
          }),
        );
      }

      final famRaw = cell(row, 'family_members');
      final fam = famRaw.isEmpty ? null : int.tryParse(normalizeDigits(famRaw));
      if (famRaw.isNotEmpty && (fam == null || fam < 0)) {
        errors.add(tr('Family members must be a whole number'));
      }

      final item = CitizenImportRow(
        line: r + 1,
        fullName: cell(row, 'full_name'),
        fatherName: cell(row, 'father_name'),
        motherName: cell(row, 'mother_name'),
        nationalId: normalizeNationalId(cell(row, 'national_id')),
        dateOfBirth: dob,
        gender: gender,
        phone: normalizeDigits(
          cell(row, 'phone'),
        ).replaceAll(RegExp(r'[^0-9]'), ''),
        address: cell(row, 'address'),
        neighborhood: cell(row, 'neighborhood'),
        familyMembers: fam,
      );
      if (item.fullName.isEmpty) item.errors.add(tr('Full name is missing'));
      item.errors.addAll(errors);
      rows.add(item);
    }
    return rows;
  }

  /// Arabic-Indic digits -> 0-9
  static String normalizeDigits(String s) {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    const fa = '۰۱۲۳۴۵۶۷۸۹';
    final b = StringBuffer();
    for (final ch in s.split('')) {
      var i = ar.indexOf(ch);
      if (i < 0) i = fa.indexOf(ch);
      b.write(i >= 0 ? '$i' : ch);
    }
    return b.toString();
  }

  /// Same rule as public.normalize_national_id (09_citizens.sql):
  /// Arabic digits -> 0-9, all spaces / invisible characters removed,
  /// upper case, other characters kept.
  static String normalizeNationalId(String s) =>
      normalizeDigits(s).replaceAll(RegExp(r'[\s ​-‏⁠﻿]+'), '').toUpperCase();

  /// yyyy-mm-dd, yyyy/mm/dd, dd/mm/yyyy, dd-mm-yyyy, dd.mm.yyyy, or an
  /// Excel date number. Returns yyyy-MM-dd or null.
  static String? parseDate(String raw) {
    final s = normalizeDigits(raw.trim());
    if (s.isEmpty) return null;

    int? y, m, d;
    var match = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})').firstMatch(s);
    if (match != null) {
      y = int.parse(match[1]!);
      m = int.parse(match[2]!);
      d = int.parse(match[3]!);
    } else {
      match = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})$').firstMatch(s);
      if (match != null) {
        d = int.parse(match[1]!);
        m = int.parse(match[2]!);
        y = int.parse(match[3]!);
      } else {
        // Excel stores dates as days since 1899-12-30
        final n = int.tryParse(s);
        if (n != null && n > 1000 && n < 80000) {
          final dt = DateTime.utc(1899, 12, 30).add(Duration(days: n));
          y = dt.year;
          m = dt.month;
          d = dt.day;
        }
      }
    }
    if (y == null || m == null || d == null) return null;
    final dt = DateTime.utc(y, m, d);
    if (dt.year != y || dt.month != m || dt.day != d || y < 1900) return null;
    return '$y-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
  }

  static String? parseGender(String raw) {
    final s = raw.trim().toLowerCase();
    if (const {'m', 'male', 'man', 'ذكر'}.contains(s)) return 'male';
    if (const {'f', 'female', 'woman', 'أنثى', 'انثى'}.contains(s)) {
      return 'female';
    }
    if (const {'other', 'أخرى', 'اخرى'}.contains(s)) return 'other';
    return null;
  }

  // ------------------------------------------------- checks (database)
  /// Checks every row against the file itself and the database.
  /// [withAccounts] = an app account should be created for each citizen.
  static Future<void> check(
    List<CitizenImportRow> rows, {
    required bool withAccounts,
  }) async {
    final c = Supabase.instance.client;

    // national IDs already registered (archived records count too)
    final ids = rows
        .map((r) => r.nationalId)
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();
    final takenIds = <String>{};
    for (var i = 0; i < ids.length; i += 150) {
      final part = ids.sublist(i, min(i + 150, ids.length));
      final res = await c
          .from('citizens')
          .select('national_id')
          .inFilter('national_id', part);
      takenIds.addAll(res.map((r) => '${r['national_id']}'));
    }

    // phones already used as a login
    final takenPhones = withAccounts
        ? await UsersService.existingPhones(
            rows
                .map((r) => r.phone)
                .where((p) => p.isNotEmpty)
                .toSet()
                .toList(),
          )
        : <String>{};

    final seenIds = <String>{};
    final seenPersons = <String, int>{};
    final seenPhones = <String>{};
    for (final r in rows) {
      r.warnings.clear();
      r.accountProblem = null;
      r.errors.removeWhere((e) => e.startsWith('National ID'));

      if (r.nationalId.isNotEmpty) {
        if (takenIds.contains(r.nationalId)) {
          r.errors.add(
            tr('National ID {id} is already registered', {'id': r.nationalId}),
          );
        } else if (!seenIds.add(r.nationalId)) {
          r.errors.add(
            tr('National ID {id} is repeated in the file', {
              'id': r.nationalId,
            }),
          );
        }
      }

      if (r.dateOfBirth != null && r.fullName.isNotEmpty) {
        final key =
            '${r.fullName.toLowerCase()}|${r.fatherName.toLowerCase()}|${r.dateOfBirth}';
        final firstLine = seenPersons[key];
        if (firstLine != null) {
          r.warnings.add(
            tr('Same name, father and birth date as line {n}', {
              'n': firstLine,
            }),
          );
        } else {
          seenPersons[key] = r.line;
        }
      }

      if (r.phone.isNotEmpty && (r.phone.length < 6 || r.phone.length == 7)) {
        r.warnings.add(
          r.phone.length == 7
              ? tr(
                  'Phone has 7 digits – leading 0 lost? (format the column as Text)',
                )
              : tr('Phone looks too short'),
        );
      }

      if (withAccounts) {
        if (r.phone.isEmpty) {
          r.accountProblem = tr('no phone number');
        } else if (r.phone.length < 6 || r.phone.length == 7) {
          r.accountProblem = tr('phone not valid');
        } else if (takenPhones.contains(r.phone)) {
          r.accountProblem = tr('phone already used by another account');
        } else if (!seenPhones.add(r.phone)) {
          r.accountProblem = tr('phone repeated in the file');
        }
      }
    }

    // possible duplicates already in the database (warning only)
    final toAsk = rows
        .where((r) => r.isValid && r.dateOfBirth != null)
        .toList();
    for (var i = 0; i < toAsk.length; i += 10) {
      await Future.wait(
        toAsk.sublist(i, min(i + 10, toAsk.length)).map((r) async {
          try {
            final found = await c.rpc(
              'find_possible_duplicate_citizens',
              params: {
                'p_full_name': r.fullName,
                'p_father_name': r.fatherName.isEmpty ? null : r.fatherName,
                'p_date_of_birth': r.dateOfBirth,
              },
            );
            if (found is List && found.isNotEmpty) {
              final nid = found.first['national_id'];
              r.warnings.add(
                '${tr('Possibly already registered')} (${tr('same name, father and birth date')}${nid == null ? '' : ', ${tr('national ID {id}', {'id': nid})}'})',
              );
            }
          } catch (_) {
            // the check is only a warning: ignore failures
          }
        }),
      );
    }
  }

  // ------------------------------------------------------------- import
  /// Creates the citizen records, then (optionally) their app accounts.
  /// [progress] is called with (done, total) steps.
  static Future<void> run(
    List<CitizenImportRow> rows, {
    required bool withAccounts,
    required void Function(int done, int total) progress,
  }) async {
    final c = Supabase.instance.client;
    final todo = rows.where((r) => r.isValid).toList();
    final accounts = withAccounts
        ? todo.where((r) => r.accountProblem == null).length
        : 0;
    final total = todo.length + accounts;
    var done = 0;

    // 1) citizens, 5 at a time, each row on its own
    for (var i = 0; i < todo.length; i += 5) {
      await Future.wait(
        todo.sublist(i, min(i + 5, todo.length)).map((r) async {
          try {
            final saved = await c
                .from('citizens')
                .insert(r.toInsert())
                .select('id')
                .single();
            r.citizenId = saved['id'] as String;
          } catch (e) {
            r.citizenError = CrudService.friendlyError(e);
          }
        }),
      );
      done += min(5, todo.length - i);
      progress(done, total);
    }

    if (!withAccounts) return;

    // 2) app accounts for the citizens just created
    final forAccounts = todo
        .where((r) => r.citizenId != null && r.accountProblem == null)
        .toList();
    for (var i = 0; i < forAccounts.length; i += 25) {
      final part = forAccounts.sublist(i, min(i + 25, forAccounts.length));
      try {
        final results = await UsersService.bulkCreateAccountsForCitizens([
          for (final r in part)
            {
              'citizen_id': r.citizenId,
              'phone': r.phone,
              'password': r.password,
            },
        ]);
        final byId = {for (final res in results) '${res['citizen_id']}': res};
        for (final r in part) {
          final res = byId[r.citizenId];
          r.accountOk = res?['ok'] == true;
          final err = res?['error'] as String?;
          r.accountError = err == null ? null : tr(err);
          r.username = res?['phone'] as String? ?? r.phone;
        }
      } catch (e) {
        for (final r in part) {
          r.accountOk = false;
          r.accountError = e.toString();
        }
      }
      done += part.length;
      progress(done, total);
    }
  }
}
