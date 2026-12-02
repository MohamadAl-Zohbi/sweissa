import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

final committees = Resource(
  key: 'committees',
  table: 'committees',
  title: 'Committees',
  singular: 'Committee',
  icon: Icons.groups,
  titleFields: const ['name'],
  fields: [
    F.text('name', 'Name', req: true, list: true, search: true),
    F.text('committee_type', 'Type', list: true, search: true),
    F.long('description', 'Description'),
    F.ref('chairman_id', 'Chairman', citizenRef, list: true),
    F.date('start_date', 'Start'),
    F.date('end_date', 'End'),
    F.status(const ['active', 'inactive', 'dissolved']),
  ],
  children: const [
    ChildSpec('committee_members', 'committee_id', title: 'Members'),
  ],
);
