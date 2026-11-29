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
}
