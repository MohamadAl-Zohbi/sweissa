import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

final decisions = Resource(
  key: 'decisions',
  table: 'decisions',
  title: 'Decisions',
  singular: 'Decision',
  icon: Icons.gavel,
  titleFields: const ['decision_number', 'title'],
  orderBy: 'decision_date',
  fields: [
    F.number('decision_number', 'Decision no.', 'DEC'),
    F.text('title', 'Title', req: true, list: true, search: true),
    F.long('description', 'Text of the decision', search: true),
    F.date('decision_date', 'Date', req: true, list: true, auto: Auto.today),
    F.text(
      'issued_by',
      'Issued by',
      list: true,
      hint: 'e.g. Municipal council',
    ),
    F.text('category', 'Category', list: true, search: true),
    F.file('attachment_url', 'Attachment', folder: 'decisions'),
    F.status(const ['active', 'draft', 'cancelled']),
    F.currentUser('created_by', 'Created by', profileRef),
  ],
);
