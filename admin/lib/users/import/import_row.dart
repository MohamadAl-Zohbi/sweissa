import '../user_model.dart';

/// One row read from Excel / CSV / paste, before it is imported.
class ImportRow {
  final int line; // row number in the file (for the admin to find it)
  String fullName;
  String phone;
  String role;
  String password; // filled automatically when empty
  bool passwordGenerated;
  String? email;

  /// Problems found while checking. Empty = ready to import.
  final List<String> errors = [];

  /// After import: null = not imported yet, true = created, false = failed.
  bool? imported;
  String? importError;

  ImportRow({
    required this.line,
    required this.fullName,
    required this.phone,
    required this.role,
    required this.password,
    this.passwordGenerated = false,
    this.email,
  });

  bool get isValid => errors.isEmpty;

  Map<String, dynamic> toJson() => {
        'full_name': fullName,
        'phone': phone,
        'password': password,
        'role': role,
        'email': (email == null || email!.isEmpty) ? null : email,
      };

  /// Checks every row. [existingPhones] = phones already in the database.
  static void validateAll(List<ImportRow> rows, Set<String> existingPhones) {
    final seen = <String>{};
    for (final r in rows) {
      r.errors.clear();
      if (r.fullName.isEmpty) r.errors.add('Name is missing');
      if (r.phone.length < 6) {
        r.errors.add('Phone is not valid');
      } else if (existingPhones.contains(r.phone)) {
        r.errors.add('Phone already exists');
      } else if (!seen.add(r.phone)) {
        r.errors.add('Phone repeated in the file');
      }
      if (!kUserRoles.contains(r.role)) {
        r.errors.add('Role must be ${kUserRoles.join(' or ')}');
      }
      if (r.password.length < 6) r.errors.add('Password under 6 characters');
      final e = r.email;
      if (e != null && e.isNotEmpty && !e.contains('@')) {
        r.errors.add('Email is not valid');
      }
    }
  }
}
