import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/file_widgets.dart';
import '../core/i18n.dart';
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
    // 34_service_requests.sql: requests made by citizens in the app
    F.ref('service_id', 'Service', serviceRef, computed: true),
    // who the paper is for (a member of his household, or someone else)
    F.ref('for_citizen_id', 'Requested for', citizenRef, computed: true),
    F.text('for_name', 'Requested for (name)', computed: true),
    F.text('for_relation', 'Relationship', computed: true),
    F.ref('invoice_id', 'Bill', invoiceRef, computed: true),
    F.boolean('requested_in_app', 'Requested in the app', computed: true),
    F.boolean(
      'cancelled_by_citizen',
      'Cancelled by the citizen',
      computed: true,
    ),
  ],
  detailExtra: (context, row, reload) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _AttachedFiles(row),
      WorkflowCard(flow: transactionWorkflow, row: row, reload: reload),
    ],
  ),
);

/// The files the citizen attached in the app (ID card, an old paper...).
class _AttachedFiles extends StatelessWidget {
  final DbRow row;
  const _AttachedFiles(this.row);

  @override
  Widget build(BuildContext context) {
    final files = [
      for (final f in (row['attachments'] as List? ?? const [])) '$f',
    ];
    if (files.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.attach_file),
                const SizedBox(width: 8),
                Text(
                  tr('Files sent by the citizen ({n})', {'n': files.length}),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final f in files)
                  SizedBox(width: 220, child: FileValueView(f)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
