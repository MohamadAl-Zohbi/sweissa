import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'news_details_page.dart';
import 'news_image.dart';
import 'news_model.dart';
import 'news_service.dart';
import '../widgets/ui.dart';
import '../core/app_theme.dart';

/// All published news, newest first, with category filters. More news is
/// loaded when the reader scrolls to the end. Open to everybody.
class AllNewsPage extends StatefulWidget {
  const AllNewsPage({super.key});

  @override
  State<AllNewsPage> createState() => _AllNewsPageState();
}

class _AllNewsPageState extends State<AllNewsPage> {
  static const _pageSize = 20;

  final _items = <News>[];
  List<String> _categories = const [];
  String? _category; // null = all
  bool _loading = false;
  bool _done = false;
  Object? _error;
  int _request = 0; // ignores answers of an older filter

  @override
  void initState() {
    super.initState();
    NewsService.categories()
        .then((c) {
          if (mounted) setState(() => _categories = c);
        })
        .catchError((_) {});
    _loadMore();
  }

  Future<void> _restart(String? category) async {
    setState(() {
      _category = category;
      _items.clear();
      _done = false;
      _error = null;
    });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || _done) return;
    final request = ++_request;
    setState(() => _loading = true);
    try {
      final page = await NewsService.page(
        offset: _items.length,
        size: _pageSize,
        category: _category,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _items.addAll(page);
        _done = page.length < _pageSize;
      });
    } catch (e) {
      if (mounted && request == _request) setState(() => _error = e);
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const AppBarGradient(),
        title: Text(t.allNews),
      ),
      body: PageBody(
        child: RefreshIndicator(
          onRefresh: () => _restart(_category),
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.pixels > n.metrics.maxScrollExtent - 300) {
                _loadMore();
              }
              return false;
            },
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (_categories.isNotEmpty)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                    child: Row(
                      children: [
                        for (final c in [null, ..._categories])
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: ChoiceChip(
                              label: Text(c ?? t.allCategories),
                              selected: _category == c,
                              onSelected: (_) => _restart(c),
                            ),
                          ),
                      ],
                    ),
                  ),
                for (final n in _items)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => NewsDetailsPage(news: n),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 110,
                              height: 96,
                              child: NewsImage(url: n.coverImage),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      n.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    if ((n.summary ?? '').trim().isNotEmpty)
                                      Text(
                                        n.summary!,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    const SizedBox(height: 4),
                                    Text(
                                      [
                                        if ((n.category ?? '').isNotEmpty)
                                          n.category!,
                                        n.publishedDateText(locale),
                                      ].join(' · '),
                                      style: const TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (_error != null && !_loading)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Text(t.newsLoadError),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () {
                            setState(() => _error = null);
                            _loadMore();
                          },
                          icon: const Icon(Icons.refresh),
                          label: Text(t.retry),
                        ),
                      ],
                    ),
                  ),
                if (!_loading && _error == null && _items.isEmpty)
                  EmptyState(icon: Icons.newspaper_rounded, title: t.noNews),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
