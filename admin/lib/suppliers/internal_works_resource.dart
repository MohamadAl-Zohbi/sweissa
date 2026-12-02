import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

final internalWorks = Resource(
  key: 'internal_works',
  table: 'internal_works',
  title: 'Municipal projects',
  singular: 'Project',
  icon: Icons.construction,
  titleFields: const ['project_number', 'title'],
  fields: [
    F.number('project_number', 'Project no.', 'PRJ'),
    F.text('title', 'Title', req: true, list: true, search: true),
    F.long('description', 'Description'),
    F.text(
      'work_type',
      'Type',
      list: true,
      search: true,
      hint: 'e.g. roads, lighting, water network, cleaning',
    ),
    F.text('location', 'Location', search: true),
    F.money('budget', 'Budget', list: true),
    F.currency(),
    F.date('start_date', 'Start'),
    F.date('expected_end_date', 'Expected end', list: true),
    F.date('actual_end_date', 'Actual end'),
    F.decimal(
      'progress_percentage',
      'Progress %',
      list: true,
      min: 0,
      max: 100,
      def: 0,
    ),
    F.status(const [
      'planned',
      'in_progress',
      'completed',
      'suspended',
      'cancelled',
    ]),
    F.ref('responsible_employee', 'Responsible', staffRef),
    F.ref('contractor_id', 'Contractor', supplierRef, list: true),
  ],
  beforeSave: (d, _) {
    if (d['status'] == 'completed') {
      d['progress_percentage'] = 100;
      d['actual_end_date'] ??= todayDate();
    }
  },
);
