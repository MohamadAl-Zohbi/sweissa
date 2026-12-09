import 'package:supabase_flutter/supabase_flutter.dart';

import 'news_model.dart';

class NewsService {
  static SupabaseClient get _client => Supabase.instance.client;

  static const _columns =
      'id, title, content, summary, cover_image, category, published_at';

  /// Latest published news, newest first. Works for guests too
  /// (RLS policy "Anyone reads published news").
  static Future<List<News>> latest({int limit = 3}) async {
    final rows = await _client
        .from('news')
        .select(_columns)
        .eq('is_published', true)
        .order('published_at', ascending: false, nullsFirst: false)
        .limit(limit);

    return rows.map(News.fromMap).toList();
  }

  /// One page of published news, newest first, optionally of one category.
  static Future<List<News>> page({
    required int offset,
    int size = 20,
    String? category,
  }) async {
    var q = _client.from('news').select(_columns).eq('is_published', true);
    if (category != null) q = q.eq('category', category);
    final rows = await q
        .order('published_at', ascending: false, nullsFirst: false)
        .order('id')
        .range(offset, offset + size - 1);
    return rows.map(News.fromMap).toList();
  }

  /// The categories that have published news (for the filter chips).
  static Future<List<String>> categories() async {
    final rows = await _client
        .from('news')
        .select('category')
        .eq('is_published', true)
        .not('category', 'is', null)
        .limit(1000);
    final set = <String>{
      for (final r in rows)
        if ('${r['category'] ?? ''}'.trim().isNotEmpty)
          '${r['category']}'.trim(),
    };
    return set.toList()..sort();
  }
}
