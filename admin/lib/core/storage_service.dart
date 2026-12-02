import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'supabase_config.dart';

/// File uploads (Supabase Storage, 14_storage.sql).
///
/// What is stored in a table column:
///   * public files (news images, logo) -> their public https link
///   * private files (documents, contracts, ...) -> "private-files/(path)"
///     They are opened through a signed link that expires after 10 minutes.
///   * an older pasted https link keeps working as it is.
///
/// Stored file names: "1a2b3c4d-contract.pdf" for plain English names;
/// any other name (Arabic, spaces, ...) is kept exactly by encoding it:
/// "1a2b3c4d_(base64url of the name).pdf" (storage paths allow only
/// English letters). [fileName] turns both back into the original name.
class StorageService {
  static const publicBucket = 'public-media';
  static const privateBucket = 'private-files';
  static const publicMaxBytes = 5 * 1024 * 1024;
  static const privateMaxBytes = 10 * 1024 * 1024;

  static const imageExtensions = ['jpg', 'jpeg', 'png', 'webp', 'gif'];
  static const fileExtensions = [
    'pdf',
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'doc',
    'docx',
    'xls',
    'xlsx',
  ];

  static SupabaseClient get _c => Supabase.instance.client;

  static bool isPrivate(String v) => v.startsWith('$privateBucket/');

  /// "documents/2026/1a2b3c4d-contract.pdf" -> "contract.pdf"
  /// "documents/2026/1a2b3c4d_2LnZgtiv.pdf"   -> "عقد.pdf"
  static String fileName(String v) {
    final last = Uri.decodeComponent(v.split('?').first.split('/').last);
    final enc = RegExp(
      r'^[0-9a-f]{8}_([A-Za-z0-9_-]+)\.([A-Za-z0-9]+)$',
    ).firstMatch(last);
    if (enc != null) {
      try {
        final b = enc.group(1)!;
        final padded = b.padRight(b.length + (4 - b.length % 4) % 4, '=');
        return '${utf8.decode(base64Url.decode(padded))}.${enc.group(2)}';
      } catch (_) {}
    }
    final m = RegExp(r'^[0-9a-f]{8}-(.+)$').firstMatch(last);
    return m?.group(1) ?? last;
  }

  /// The part of the storage path after the random id (see class doc).
  static String _storedName(String original) {
    final name = original.trim();
    if (RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(name) &&
        name.replaceAll(RegExp(r'[_.-]'), '').isNotEmpty) {
      return '-$name';
    }
    final dot = name.lastIndexOf('.');
    final ext = dot > 0 ? name.substring(dot + 1).toLowerCase() : 'bin';
    var base = dot > 0 ? name.substring(0, dot) : name;
    if (base.isEmpty) base = 'file';
    if (base.runes.length > 60) {
      base = String.fromCharCodes(base.runes.take(60));
    }
    final b64 = base64Url.encode(utf8.encode(base)).replaceAll('=', '');
    return '_$b64.$ext';
  }

  static bool isImage(String v) => RegExp(
    r'\.(png|jpe?g|webp|gif)$',
    caseSensitive: false,
  ).hasMatch(v.split('?').first);

  static String _contentType(String name) {
    final ext = name.split('.').last.toLowerCase();
    return switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'pdf' => 'application/pdf',
      'doc' => 'application/msword',
      'docx' =>
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls' => 'application/vnd.ms-excel',
      'xlsx' =>
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      _ => 'application/octet-stream',
    };
  }

  /// Uploads a file and returns the value to save in the column.
  static Future<String> upload({
    required Uint8List bytes,
    required String fileName,
    required String folder,
    required bool public,
  }) async {
    final max = public ? publicMaxBytes : privateMaxBytes;
    if (bytes.length > max) {
      throw 'The file is too large (max ${max ~/ (1024 * 1024)} MB).';
    }
    final bucket = public ? publicBucket : privateBucket;
    final rnd = Random.secure();
    final id = List.generate(
      8,
      (_) => rnd.nextInt(16).toRadixString(16),
    ).join();
    final stored = _storedName(fileName);
    final path = '$folder/${DateTime.now().year}/$id$stored';

    try {
      await _c.storage
          .from(bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: _contentType(stored)),
          );
    } on StorageException catch (e) {
      throw 'Upload failed: ${e.message}';
    }
    return public
        ? _c.storage.from(bucket).getPublicUrl(path)
        : '$bucket/$path';
  }

  /// A link that can be opened / shown (signed for private files).
  /// Word / Excel files are downloaded by the browser anyway, so they get
  /// their original name instead of the stored one.
  static Future<String> openableUrl(String v) async {
    if (!isPrivate(v)) return v;
    final url = await _c.storage
        .from(privateBucket)
        .createSignedUrl(v.substring(privateBucket.length + 1), 600);
    if (RegExp(r'\.(docx?|xlsx?)$', caseSensitive: false).hasMatch(v)) {
      return '$url&download=${Uri.encodeQueryComponent(fileName(v))}';
    }
    return url;
  }

  static Future<void> open(String v) async {
    final url = await openableUrl(v);
    await launchUrl(Uri.parse(url), webOnlyWindowName: '_blank');
  }

  /// (bucket, path) of a file stored by this app, or null for anything
  /// else (a pasted link from another site is never touched).
  /// True when [v] is a file this app stored in [folder] (the field's own
  /// upload folder, e.g. "complaints/2026/...").
  /// Automatic cleanup deletes ONLY such files: a link that points anywhere
  /// else (the logo, another record's file, a value typed through the API)
  /// is never deleted.
  static bool storedIn(String v, String folder) =>
      _object(v)?.$2.startsWith('$folder/') ?? false;

  static (String, String)? _object(String v) {
    if (isPrivate(v)) {
      return (privateBucket, v.substring(privateBucket.length + 1));
    }
    // same address as getPublicUrl() gives, without needing a connection
    final prefix =
        '${SupabaseConfig.url}/storage/v1/object/public/$publicBucket/';
    if (prefix.isNotEmpty && v.startsWith(prefix) && v.length > prefix.length) {
      return (
        publicBucket,
        Uri.decodeComponent(v.substring(prefix.length).split('?').first),
      );
    }
    return null;
  }

  /// Deletes files that are no longer used. Best effort: a failure is
  /// ignored (the file just stays in storage), it never blocks the user.
  static Future<void> remove(Iterable<String?> values) async {
    final byBucket = <String, List<String>>{};
    for (final v in values) {
      if (v == null || v.isEmpty) continue;
      final o = _object(v);
      if (o != null) byBucket.putIfAbsent(o.$1, () => []).add(o.$2);
    }
    for (final e in byBucket.entries) {
      try {
        await _c.storage.from(e.key).remove(e.value);
      } catch (_) {}
    }
  }
}
