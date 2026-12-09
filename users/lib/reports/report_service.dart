import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_service.dart';

typedef DbRow = Map<String, dynamic>;

/// Problem categories (stored in English, shown translated).
const reportCategories = ['roads', 'water', 'electricity', 'waste', 'other'];

/// Why a report was refused (shown translated).
enum ReportError {
  tooManyFromConnection,
  tooManyToday,
  tooManyPerDay,
  invalid,
  other,
}

class ReportFailure implements Exception {
  final ReportError code;
  const ReportFailure(this.code);
}

/// Problem reports (complaints) from the users app
/// (supabase/13_citizen_submissions.sql):
///   * a VERIFIED citizen's report is linked to his citizen record and may
///     have one photo; he can read his own reports and their answers
///   * anyone else (guest, or account not verified yet) sends it as an
///     "unregistered person", with an optional phone, text only
/// The database checks all of this and limits the number of reports.
class ReportService {
  static SupabaseClient get _c => Supabase.instance.client;

  /// The verified citizen's record id, or null (guest / not verified).
  static Future<String?> myCitizenId() async {
    if (!AuthService.isLoggedIn) return null;
    try {
      final id = await _c.rpc('my_citizen_id');
      return id is String ? id : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> send({
    required String category,
    required String title,
    required String description,
    String? location,
    String? phone, // guests only
    Uint8List? photo, // verified citizens only (jpeg)
  }) async {
    final citizenId = await myCitizenId();
    final row = <String, dynamic>{
      'category': category,
      'title': title.trim(),
      'description': description.trim(),
      if (location != null && location.trim().isNotEmpty)
        'location': location.trim(),
    };
    try {
      if (citizenId != null) {
        row['citizen_id'] = citizenId;
        if (photo != null) row['attachment_url'] = await _uploadPhoto(photo);
      } else {
        row['from_guest'] = true;
        if (phone != null && phone.trim().isNotEmpty) {
          row['reporter_phone'] = phone.trim();
        }
      }
      // no read-back: a guest may not read reports
      await _c.from('complaints').insert(row);
    } on PostgrestException catch (e) {
      final m = e.message;
      if (m.contains('this connection')) {
        throw const ReportFailure(ReportError.tooManyFromConnection);
      }
      if (m.contains('Too many reports today')) {
        throw const ReportFailure(ReportError.tooManyToday);
      }
      if (m.contains('at most 10 reports')) {
        throw const ReportFailure(ReportError.tooManyPerDay);
      }
      if (e.code == '22023') throw const ReportFailure(ReportError.invalid);
      throw const ReportFailure(ReportError.other);
    }
  }

  /// Uploads the photo into the citizen's own folder; returns the value
  /// stored in the report (`private-files/complaints/c/<user>/<name>.jpg`).
  static Future<String> _uploadPhoto(Uint8List bytes) async {
    final uid = AuthService.currentUser!.id;
    final name =
        '${DateTime.now().millisecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}.jpg';
    final path = 'complaints/c/$uid/$name';
    await _c.storage
        .from('private-files')
        .uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
    return 'private-files/$path';
  }

  /// The verified citizen's own reports, newest first.
  static Future<List<DbRow>> myReports() async {
    final rows = await _c
        .from('complaints')
        .select(
          'id, title, description, category, location, status, resolution, '
          'resolved_at, created_at, attachment_url',
        )
        .order('created_at', ascending: false);
    return rows;
  }

  /// A short-lived link to view the photo of his own report.
  static Future<String?> photoLink(String? stored) async {
    if (stored == null || !stored.startsWith('private-files/')) return null;
    try {
      return await _c.storage
          .from('private-files')
          .createSignedUrl(stored.substring('private-files/'.length), 600);
    } catch (_) {
      return null;
    }
  }
}
