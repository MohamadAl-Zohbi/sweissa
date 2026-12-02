import 'package:flutter_test/flutter_test.dart';
import 'package:admin/core/storage_service.dart';
import 'package:admin/core/supabase_config.dart';

void main() {
  test('automatic cleanup only touches the field\'s own upload folder', () {
    // a complaint attachment uploaded by the app
    expect(
      StorageService.storedIn(
        'private-files/complaints/2026/1a2b3c4d-photo.pdf',
        'complaints',
      ),
      isTrue,
    );
    // a file of another section, put into this field through the API
    expect(
      StorageService.storedIn(
        'private-files/documents/2026/1a2b3c4d-contract.pdf',
        'complaints',
      ),
      isFalse,
    );
    // a folder that only starts with the same letters
    expect(
      StorageService.storedIn(
        'private-files/complaints-old/2026/x.pdf',
        'complaints',
      ),
      isFalse,
    );
    // a public image of the news section is not a complaint file
    const pub = '${SupabaseConfig.url}/storage/v1/object/public/public-media/';
    expect(
      StorageService.storedIn('${pub}news/2026/1a2b3c4d-road.png', 'news'),
      isTrue,
    );
    expect(
      StorageService.storedIn('${pub}settings/2026/logo.png', 'complaints'),
      isFalse,
    );
    // a link to another website is never ours
    expect(
      StorageService.storedIn('https://example.com/a.pdf', 'complaints'),
      isFalse,
    );
  });
}
