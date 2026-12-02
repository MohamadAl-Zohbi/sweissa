import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';
import 'request_workflow.dart';

final complaints = Resource(
  key: 'complaints',
  table: 'complaints',
  title: 'Complaints',
  singular: 'Complaint',
  icon: Icons.report_problem,
  titleFields: const ['title'],
  fields: [
    F.ref('citizen_id', 'Citizen', citizenRef, list: true),
    F.text('title', 'Title', req: true, list: true, search: true),
    F.long('description', 'Description', req: true, search: true),
    F.text(
      'category',
      'Category',
      list: true,
      search: true,
      hint: 'e.g. roads, water, electricity, waste',
    ),
    F.text('location', 'Location', search: true),
    F.decimal('latitude', 'Latitude', min: -90, max: 90),
    F.decimal('longitude', 'Longitude', min: -180, max: 180),
    F.file('attachment_url', 'Attachment', folder: 'complaints'),
    // status, answer and resolved_at change only through the buttons on
    // the complaint's page (17_request_workflows.sql)
    F.status(const [
      'pending',
      'reviewing',
      'in_progress',
      'resolved',
      'rejected',
    ], computed: true),
    F.ref('assigned_employee', 'Assigned to', staffRef, list: true),
    F.text('resolution', 'Answer to the citizen', computed: true),
    F.dateTime('resolved_at', 'Resolved at', computed: true),
  ],
  detailExtra: (context, row, reload) =>
      WorkflowCard(flow: complaintWorkflow, row: row, reload: reload),
);
