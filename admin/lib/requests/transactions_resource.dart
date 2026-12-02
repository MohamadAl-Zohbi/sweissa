import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';
import 'request_workflow.dart';

final citizenTransactions = Resource(
  key: 'citizen_transactions',
  table: 'citizen_transactions',
  title: 'Transactions',
  singular: 'Transaction',
  icon: Icons.description,
  titleFields: const ['transaction_number', 'title'],
  fields: [
    F.number('transaction_number', 'Transaction no.', 'TR'),
    F.ref('citizen_id', 'Citizen', citizenRef, req: true, list: true),
    F.text(
      'transaction_type',
      'Type',
      req: true,
      list: true,
      search: true,
      hint: 'e.g. residence certificate, building permit',
    ),
    F.text('title', 'Title', req: true, list: true, search: true),
    F.long('description', 'Description', search: true),
    // status, its note and completed_at change only through the buttons
    // on the transaction's page (17_request_workflows.sql)
    F.status(const [
      'pending',
      'processing',
      'approved',
      'rejected',
      'completed',
    ], computed: true),
    F.text('status_note', 'Note for the citizen', computed: true),
    F.ref('assigned_employee', 'Assigned to', staffRef, list: true),
    F.dateTime('transaction_date', 'Date', list: true, auto: Auto.now),
    F.dateTime('completed_at', 'Completed at', computed: true),
    F.long('notes', 'Notes'),
  ],
  detailExtra: (context, row, reload) =>
      WorkflowCard(flow: transactionWorkflow, row: row, reload: reload),
);
