import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_service.dart';

typedef DbRow = Map<String, dynamic>;

enum PaperError {
  notVerified,
  notAvailable,
  alreadyOpen,
  tooMany,
  cannotCancel,
  notInHousehold,
  forWho,
  fileMissing,
  upload,
  other,
}

class PaperFailure implements Exception {
  final PaperError error;
  const PaperFailure(this.error);
}

/// A file the citizen attaches (photo of the ID card, an old paper...).
class PaperFile {
  final String name;
  final Uint8List bytes;
  const PaperFile(this.name, this.bytes);

  String get ext {
    final i = name.lastIndexOf('.');
    return i < 0 ? '' : name.substring(i + 1).toLowerCase();
  }

  bool get isPdf => ext == 'pdf';

  String get contentType => switch (ext) {
    'pdf' => 'application/pdf',
    'png' => 'image/png',
    'webp' => 'image/webp',
    _ => 'image/jpeg',
  };
}

/// Who the paper is for: [citizenId] = a member of his household,
/// [name] + [relation] = someone else, nothing = himself.
class PaperFor {
  final String? citizenId;
  final String? name;
  final String? relation;
  const PaperFor.me() : citizenId = null, name = null, relation = null;
  const PaperFor.household(String id)
    : citizenId = id,
      name = null,
      relation = null;
  const PaperFor.other(String this.name, String this.relation)
    : citizenId = null;
}

/// Papers / certificates the citizen requests in the app
/// (34_service_requests.sql). The admin chooses which services can be
/// requested and their price; a request becomes a transaction for the
/// office and, when the paper has a price, a bill in "My money".
class PaperService {
  static SupabaseClient get _c => Supabase.instance.client;

  static const maxFiles = 5;
  static const maxFileBytes = 5 * 1024 * 1024;
  static const fileTypes = ['jpg', 'jpeg', 'png', 'webp', 'pdf'];

  /// The papers that can be requested now (anyone can read the services).
  static Future<List<DbRow>> available() async {
    final rows = await _c
        .from('services')
        .select(
          'id, name, description, category, price, currency, requirements',
        )
        .eq('is_active', true)
        .eq('can_request', true)
        .order('category')
        .order('name');
    return [for (final r in rows) Map<String, dynamic>.from(r)];
  }

  /// His requests, newest first, with their bill.
  static Future<List<DbRow>> mine() async {
    final rows = await _c.rpc('my_service_requests') as List;
    return [for (final r in rows) Map<String, dynamic>.from(r as Map)];
  }

  /// The other members of his household (to request a paper for them).
  static Future<List<DbRow>> householdChoices() async {
    try {
      final rows = await _c.rpc('my_household_choices') as List;
      return [for (final r in rows) Map<String, dynamic>.from(r as Map)];
    } catch (_) {
      return const [];
    }
  }

  /// Uploads the files to his private folder, then sends the request.
  static Future<void> request(
    String serviceId, {
    String? details,
    List<PaperFile> files = const [],
    PaperFor forWhom = const PaperFor.me(),
  }) async {
    final uid = AuthService.currentUser!.id;
    final paths = <String>[];
    for (final f in files) {
      final path =
          'paper-requests/$uid/${DateTime.now().millisecondsSinceEpoch}-'
          '${Random.secure().nextInt(1 << 30)}.${f.ext == 'jpeg' ? 'jpg' : f.ext}';
      try {
        await _c.storage
            .from('private-files')
            .uploadBinary(
              path,
              f.bytes,
              fileOptions: FileOptions(contentType: f.contentType),
            );
      } catch (_) {
        throw const PaperFailure(PaperError.upload);
      }
      paths.add('private-files/$path');
    }
    await _run(
      () => _c.rpc(
        'request_service',
        params: {
          'p_service': serviceId,
          'p_details': (details ?? '').trim().isEmpty ? null : details!.trim(),
          'p_files': paths,
          'p_for_citizen': forWhom.citizenId,
          'p_for_name': forWhom.name?.trim(),
          'p_for_relation': forWhom.relation?.trim(),
        },
      ),
    );
  }

  /// A link to open one of his files (valid 10 minutes).
  static Future<String> fileUrl(String value) => _c.storage
      .from('private-files')
      .createSignedUrl(value.replaceFirst('private-files/', ''), 600);

  static Future<void> cancel(String id) =>
      _run(() => _c.rpc('cancel_my_service_request', params: {'p_id': id}));

  static Future<void> _run(Future<dynamic> Function() call) async {
    try {
      await call();
    } on PostgrestException catch (e) {
      final m = e.message;
      throw PaperFailure(
        m.contains('verified')
            ? PaperError.notVerified
            : m.contains('cannot be requested')
            ? PaperError.notAvailable
            : m.contains('already have an open request')
            ? PaperError.alreadyOpen
            : m.contains('Too many requests')
            ? PaperError.tooMany
            : m.contains('cannot be cancelled')
            ? PaperError.cannotCancel
            : m.contains('not in your household')
            ? PaperError.notInHousehold
            : m.contains('related') || m.contains('Choose who')
            ? PaperError.forWho
            : m.contains('file') || m.contains('attach')
            ? PaperError.fileMissing
            : PaperError.other,
      );
    }
  }
}
