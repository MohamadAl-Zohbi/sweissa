import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

final news = Resource(
  key: 'news',
  table: 'news',
  title: 'News',
  singular: 'News item',
  icon: Icons.newspaper,
  titleFields: const ['title'],
  hasUpdatedAt: true,
  fields: [
    F.text('title', 'Title', req: true, list: true, search: true),
    F.long('summary', 'Summary', search: true),
    F.long('content', 'Content', req: true),
    F.file(
      'cover_image',
      'Cover image',
      folder: 'news',
      public: true,
      images: true,
    ),
    F.text('category', 'Category', list: true, search: true),
    F.boolean('is_published', 'Published (visible in the app)', list: true),
    F.dateTime('published_at', 'Published at', list: true),
    F.currentUser('author_id', 'Author', profileRef),
  ],
  beforeSave: (d, _) {
    if (d['is_published'] == true && d['published_at'] == null) {
      d['published_at'] = nowTimestamp();
    }
  },
);
