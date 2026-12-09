import 'package:flutter/material.dart';
import '../core/app_theme.dart';

import '../l10n/app_localizations.dart';
import 'news_image.dart';
import 'news_model.dart';
import '../widgets/ui.dart';

class NewsDetailsPage extends StatelessWidget {
  final News news;

  const NewsDetailsPage({super.key, required this.news});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const AppBarGradient(),
        title: Text(AppLocalizations.of(context).newsTitle),
      ),
      body: PageBody(
        child: ListView(
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Hero(
                tag: 'news-image-${news.id}',
                child: NewsImage(url: news.coverImage),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (news.category != null && news.category!.isNotEmpty)
                        Chip(
                          label: Text(news.category!),
                          visualDensity: VisualDensity.compact,
                        ),
                      const Spacer(),
                      Text(
                        news.publishedDateText(
                          Localizations.localeOf(context).languageCode,
                        ),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    news.title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (news.summary != null && news.summary!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      news.summary!,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const Divider(height: 32),
                  Text(
                    news.content ?? '',
                    style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
