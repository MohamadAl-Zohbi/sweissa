import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';

import 'import_parser.dart';
import 'import_row.dart';

/// Builds and saves the Excel files: the empty template and the results.
class ImportFiles {
  static Future<void> downloadTemplate() async {
    final excel = Excel.createExcel();
    final sheet = excel['Sheet1'];
    sheet.appendRow(ImportParser.columns.map(TextCellValue.new).toList());
    // example rows (phone saved as TEXT so a leading 0 is not lost)
    sheet.appendRow([
      TextCellValue('Ali Hassan'),
      TextCellValue('71111111'),
      TextCellValue('user'),
      TextCellValue(''),
      TextCellValue(''),
    ]);
    sheet.appendRow([
      TextCellValue('Sara Khalil'),
      TextCellValue('03222222'),
      TextCellValue('admin'),
      TextCellValue('MyPass123'),
      TextCellValue('sara@example.com'),
    ]);
    await _save(excel, 'users_import_template');
  }

  /// Excel with username + first password for each created user.
  static Future<void> downloadResults(List<ImportRow> rows) async {
    final excel = Excel.createExcel();
    final sheet = excel['Sheet1'];
    sheet.appendRow([
      TextCellValue('full_name'),
      TextCellValue('username (phone)'),
      TextCellValue('first password'),
      TextCellValue('role'),
      TextCellValue('status'),
    ]);
    for (final r in rows) {
      final ok = r.imported == true;
      sheet.appendRow([
        TextCellValue(r.fullName),
        TextCellValue(r.phone),
        TextCellValue(ok ? r.password : ''),
        TextCellValue(r.role),
        TextCellValue(ok
            ? 'created'
            : 'failed: ${r.importError ?? r.errors.join(', ')}'),
      ]);
    }
    final stamp = DateTime.now().toIso8601String().substring(0, 16).replaceAll(':', '-');
    await _save(excel, 'users_import_results_$stamp');
  }

  static Future<void> _save(Excel excel, String name) async {
    final bytes = excel.encode();
    if (bytes == null) throw 'Could not create the Excel file.';
    await FilePicker.saveFile(
      fileName: '$name.xlsx',
      bytes: Uint8List.fromList(bytes),
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
  }
}
