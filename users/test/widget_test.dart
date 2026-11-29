import 'package:flutter_test/flutter_test.dart';

import 'package:users/auth/auth_service.dart';
import 'package:users/news/news_model.dart';

void main() {
  test('phoneToEmail keeps only digits', () {
    expect(AuthService.phoneToEmail('70 123-456'), '70123456@app.local');
  });

  test('News.fromMap reads a row and treats empty image as null', () {
    final news = News.fromMap({
      'id': 'abc',
      'title': 'Hello',
      'cover_image': '  ',
      'published_at': '2026-11-29T10:00:00Z',
    });
    expect(news.title, 'Hello');
    expect(news.coverImage, isNull);
    expect(news.publishedAt, isNotNull);
  });
}
