import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';

/// Reads an Excel file, a CSV file or text pasted from Excel into a table
/// of strings (first sheet only; empty rows are skipped).
class TableImport {
  static List<List<String>> fromBytes(Uint8List bytes, String fileName) {
    final name = fileName.toLowerCase();
    if (name.endsWith('.csv')) {
      var text = utf8.decode(bytes, allowMalformed: true);
      if (text.startsWith('﻿')) text = text.substring(1); // Excel BOM
      return fromText(text);
    }
    if (name.endsWith('.xlsx')) return _fromXlsx(bytes);
    throw 'Unsupported file. Please use .xlsx or .csv';
  }

  /// Text copied from Excel (TAB separated) or CSV (; or ,).
  static List<List<String>> fromText(String text) {
    final lines = const LineSplitter()
        .convert(text)
        .where((l) => l.trim().isNotEmpty)
        .toList();
    if (lines.isEmpty) return [];
    // separator decided by the FIRST line only
    final first = lines.first;
    final sep = first.contains('\t')
        ? '\t'
        : (';'.allMatches(first).length > ','.allMatches(first).length
              ? ';'
              : ',');
    return sep == ','
        ? lines.map(_parseCsvLine).toList()
        : lines.map((l) => l.split(sep)).toList();
  }

  static List<List<String>> _fromXlsx(Uint8List bytes) {
    final excel = Excel.decodeBytes(bytes);
    if (excel.tables.isEmpty) throw 'The Excel file has no sheets.';
    final sheet = excel.tables.values.first;
    return sheet.rows
        .map((row) => row.map((cell) => cellToString(cell?.value)).toList())
        .where((row) => row.any((c) => c.trim().isNotEmpty))
        .toList();
  }

  /// Excel cell -> text. Whole numbers lose ".0" (phones stored as numbers),
  /// date cells become yyyy-MM-dd.
  static String cellToString(CellValue? v) {
    if (v == null) return '';
    if (v is DoubleCellValue && v.value == v.value.roundToDouble()) {
      return v.value.toInt().toString();
    }
    if (v is DateCellValue) return _ymd(v.year, v.month, v.day);
    if (v is DateTimeCellValue) return _ymd(v.year, v.month, v.day);
    return v.toString();
  }

  static String _ymd(int y, int m, int d) =>
      '$y-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';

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
