import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';
import 'request_workflow.dart';

final suggestions = Resource(
  key: 'citizen_suggestions',
  table: 'citizen_suggestions',
  title: 'Suggestions',
  singular: 'Suggestion',
  icon: Icons.lightbulb,
  titleFields: const ['title'],
  hasUpdatedAt: true,
  fields: [
    F.ref('citizen_id', 'Citizen', citizenRef, list: true),
    F.text('title', 'Title', req: true, list: true, search: true),
    F.long('description', 'Description', req: true, search: true),
    F.text('category', 'Category', list: true, search: true),
    // status and response change only through the buttons on the
    // suggestion's page (17_request_workflows.sql)
    F.status(const [
      'open',
      'reviewing',
      'accepted',
      'rejected',
      'implemented',
    ], computed: true),
    F.text('admin_response', 'Response to the citizen', computed: true),
  ],
  detailExtra: (context, row, reload) =>
      WorkflowCard(flow: suggestionWorkflow, row: row, reload: reload),
);
