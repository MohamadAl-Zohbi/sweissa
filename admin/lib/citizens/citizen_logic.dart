import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/crud/resource.dart';
import '../core/i18n.dart';

/// Before saving a citizen: is there already someone with the same full
/// name, father's name and date of birth? (SQL function
/// find_possible_duplicate_citizens, 09_citizens.sql.)
/// Two real people can match, so this only WARNS; the admin decides.
/// The national ID is checked by the database itself (unique).
Future<String?> citizenDuplicateWarning(DbRow data, DbRow? old) async {
  final name = (data['full_name'] as String?)?.trim() ?? '';
  final dob = data['date_of_birth'];
  if (name.isEmpty || dob == null) return null;

  final rows = await Supabase.instance.client.rpc(
    'find_possible_duplicate_citizens',
    params: {
      'p_full_name': name,
      'p_father_name': data['father_name'],
      'p_date_of_birth': dob,
      'p_exclude_id': old?['id'],
    },
  );
  if (rows is! List || rows.isEmpty) return null;

  final list = rows
      .map((r) {
        final nid = r['national_id'];
        return '•  ${r['full_name']}'
            '${r['father_name'] == null ? '' : ', ${tr('son/daughter of {name}', {'name': r['father_name']})}'}'
            ' – ${tr('national ID {id}', {'id': nid ?? tr('none')})}';
      })
      .join('\n');
  return tr(
    'A citizen with the same full name, father\'s name and date of '
    'birth ({dob}) is already registered:\n\n{list}\n\n'
    'It may be the same person. Check before creating a second record.',
    {'dob': dob, 'list': list},
  );
}
