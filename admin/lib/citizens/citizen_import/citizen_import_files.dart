import 'package:excel/excel.dart';

import '../../core/excel_save.dart';
import 'citizen_import.dart';

/// The Excel template and the results file of "Import citizens".
class CitizenImportFiles {
  static Future<void> downloadTemplate() async {
    final excel = Excel.createExcel();
    final sheet = excel['Sheet1'];
    sheet.appendRow(CitizenImport.columns.map(TextCellValue.new).toList());
    // example rows - everything as TEXT so a leading 0 is not lost
    sheet.appendRow([
      for (final v in [
        'Ali Hassan',
        'Mahmoud',
        'Fatima',
        '100200300',
        '1985-03-12',
        'male',
        '71111111',
        'Main road 4',
        'Centre',
        '5',
      ])
        TextCellValue(v),
    ]);
    sheet.appendRow([
      for (final v in [
        'Sara Khalil',
        'Omar',
        'Layla',
        '100200301',
        '01/05/1990',
        'female',
        '03222222',
        'Church street',
        'North',
        '3',
      ])
        TextCellValue(v),
    ]);
    await saveExcel(excel, 'citizens_import_template');
  }

  /// One line per row of the file: what happened, and the login details
  /// (temporary password) of every account that was created.
  static Future<void> downloadResults(List<CitizenImportRow> rows) async {
    final excel = Excel.createExcel();
    final sheet = excel['Sheet1'];
    sheet.appendRow([
      for (final h in [
        'line',
        'full_name',
        'national_id',
        'citizen record',
        'username (phone)',
        'temporary password',
        'app account',
      ])
        TextCellValue(h),
    ]);
    for (final r in rows) {
      final citizen = r.citizenId != null
          ? 'created'
          : 'NOT imported: ${r.citizenError ?? r.errors.join('; ')}';
      final account = r.accountOk == true
          ? 'created – must change password at first login'
          : r.accountOk == false
          ? 'failed: ${r.accountError ?? ''}'
          : (r.accountProblem != null && r.citizenId != null
                ? 'not created: ${r.accountProblem}'
                : '');
      sheet.appendRow([
        TextCellValue('${r.line}'),
        TextCellValue(r.fullName),
        TextCellValue(r.nationalId),
        TextCellValue(citizen),
        TextCellValue(r.accountOk == true ? (r.username ?? r.phone) : ''),
        TextCellValue(r.accountOk == true ? r.password : ''),
        TextCellValue(account),
      ]);
    }
    final stamp = DateTime.now()
        .toIso8601String()
        .substring(0, 16)
        .replaceAll(':', '-');
    await saveExcel(excel, 'citizens_import_results_$stamp');
  }
}
