import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

final tasks = Resource(
  key: 'tasks',
  table: 'tasks',
  title: 'Tasks',
  singular: 'Task',
  icon: Icons.task_alt,
  titleFields: const ['title'],
  fields: [
    F.text('title', 'Title', req: true, list: true, search: true),
    F.long('description', 'Description', search: true),
    F.ref('assigned_employee', 'Assigned to', staffRef, list: true),
    F.choice(
      'priority',
      'Priority',
      const ['low', 'medium', 'high', 'urgent'],
      req: true,
      list: true,
      filter: true,
      badge: true,
      def: 'medium',
    ),
    F.status(const ['pending', 'in_progress', 'completed', 'cancelled']),
    F.date('start_date', 'Start', auto: Auto.today),
    F.date('due_date', 'Due', list: true),
    F.date('completed_at', 'Completed on'),
    F.currentUser('created_by', 'Created by', profileRef),
  ],
  beforeSave: (d, _) =>
      stampWhen(d, 'status', 'completed', 'completed_at', todayDate()),
);
