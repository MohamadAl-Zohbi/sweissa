import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';

/// Saves [excel] as "`name`.xlsx" (download on web, save dialog elsewhere).
Future<void> saveExcel(Excel excel, String name) async {
  final bytes = excel.encode();
  if (bytes == null) throw 'Could not create the Excel file.';
  await FilePicker.saveFile(
    fileName: '$name.xlsx',
    bytes: Uint8List.fromList(bytes),
    mimeType:
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  );
}
