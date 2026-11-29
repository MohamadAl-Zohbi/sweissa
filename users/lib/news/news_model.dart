import 'package:intl/intl.dart';

/// One row of public.news.
class News {
  final String id;
  final String title;
  final String? content;
  final String? summary;
  final String? coverImage;
  final String? category;
  final DateTime? publishedAt;

  const News({
    required this.id,
    required this.title,
    this.content,
    this.summary,
    this.coverImage,
    this.category,
    this.publishedAt,
  });

  factory News.fromMap(Map<String, dynamic> map) {
    final image = (map['cover_image'] as String?)?.trim();
    return News(
      id: map['id'] as String,
      title: (map['title'] as String?) ?? '',
      content: map['content'] as String?,
      summary: map['summary'] as String?,
      coverImage: (image == null || image.isEmpty) ? null : image,
      category: map['category'] as String?,
      publishedAt: map['published_at'] == null
          ? null
          : DateTime.parse(map['published_at'] as String).toLocal(),
    );
  }

  /// "29 Nov 2026" / "٢٩ نوفمبر ٢٠٢٦" depending on [locale] ('ar' / 'en').
  String publishedDateText(String locale) {
    final d = publishedAt;
    if (d == null) return '';
    return DateFormat.yMMMd(locale).format(d);
  }
}
