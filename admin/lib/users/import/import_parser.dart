import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';

import '../users_service.dart';
import 'import_row.dart';

/// Turns an Excel file, a CSV file or pasted text into [ImportRow]s.
///
/// The first row may be a header (full_name, phone, role, password, email).
/// Without a header, columns are read in that same order.
class ImportParser {
  static const columns = ['full_name', 'phone', 'role', 'password', 'email'];

  // other header names people may use
  static const _aliases = {
    'full_name': ['full_name', 'fullname', 'full name', 'name', 'الاسم'],
    'phone': ['phone', 'phone_number', 'mobile', 'username', 'الهاتف', 'رقم الهاتف'],
    'role': ['role', 'الدور'],
    'password': ['password', 'pass', 'كلمة المرور'],
    'email': ['email', 'e-mail', 'mail', 'البريد'],
  };

  // ------------------------------------------------------------ inputs
  static List<ImportRow> fromPastedText(String text) {
    final lines = const LineSplitter()
        .convert(text)
        .where((l) => l.trim().isNotEmpty)
        .toList();
    // Excel copies cells separated by TAB; also accept ; or ,
    final sep = text.contains('\t') ? '\t' : (text.contains(';') ? ';' : ',');
    final table = sep == ','
        ? lines.map(_parseCsvLine).toList()
        : lines.map((l) => l.split(sep)).toList();
    return _fromTable(table);
  }

  static List<ImportRow> fromBytes(Uint8List bytes, String fileName) {
    final name = fileName.toLowerCase();
    if (name.endsWith('.csv')) {
      var text = utf8.decode(bytes, allowMalformed: true);
      if (text.startsWith('﻿')) text = text.substring(1); // Excel BOM
      return fromPastedText(text);
    }
    if (name.endsWith('.xlsx')) return _fromXlsx(bytes);
    throw 'Unsupported file. Please use .xlsx or .csv';
  }

  static List<ImportRow> _fromXlsx(Uint8List bytes) {
    final excel = Excel.decodeBytes(bytes);
    if (excel.tables.isEmpty) throw 'The Excel file has no sheets.';
    final sheet = excel.tables.values.first;
    final table = sheet.rows
        .map((row) => row.map((cell) => _cellToString(cell?.value)).toList())
        .where((row) => row.any((c) => c.trim().isNotEmpty))
        .toList();
    return _fromTable(table);
  }

  static String _cellToString(CellValue? v) {
    if (v == null) return '';
    // phone numbers saved as numbers: 71111111.0 -> 71111111
    if (v is DoubleCellValue && v.value == v.value.roundToDouble()) {
      return v.value.toInt().toString();
    }
    return v.toString();
  }

  // -------------------------------------------------------- table -> rows
  static List<ImportRow> _fromTable(List<List<String>> table) {
    if (table.isEmpty) return [];

    // find columns from the header, or use the default order
    var map = <String, int>{};
    var startAt = 0;
    final header = table.first.map((c) => c.trim().toLowerCase()).toList();
    for (final col in columns) {
      final i = header.indexWhere((h) => _aliases[col]!.contains(h));
      if (i >= 0) map[col] = i;
    }
    if (map.containsKey('phone') || map.containsKey('full_name')) {
      startAt = 1; // first row is a header
    } else {
      map = {for (var i = 0; i < columns.length; i++) columns[i]: i};
    }

    String cell(List<String> row, String col) {
      final i = map[col];
      return (i == null || i >= row.length) ? '' : row[i].trim();
    }

    final rows = <ImportRow>[];
    for (var r = startAt; r < table.length; r++) {
      final row = table[r];
      var password = cell(row, 'password');
      final generated = password.isEmpty;
      if (generated) password = UsersService.generatePassword();
      final role = cell(row, 'role').toLowerCase();

      rows.add(ImportRow(
        line: r + 1,
        fullName: cell(row, 'full_name'),
        phone: cell(row, 'phone').replaceAll(RegExp(r'[^0-9]'), ''),
        role: role.isEmpty ? 'user' : role,
        password: password,
        passwordGenerated: generated,
        email: cell(row, 'email'),
      ));
    }
    return rows;
  }

  /// Very small CSV line parser (handles "quoted, values").
  static List<String> _parseCsvLine(String line) {
    final out = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == ',' && !inQuotes) {
        out.add(buf.toString());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    out.add(buf.toString());
    return out;
  }
}
