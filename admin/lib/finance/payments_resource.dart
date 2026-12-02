import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';
import 'finance_actions.dart';

/// Payments (receipts). The database gives the receipt number, the
/// citizen and the receiver. A payment is never edited or deleted: it is
/// cancelled with a reason on its page and stays in the history.
final payments = Resource(
  key: 'payments',
  table: 'payments',
  title: 'Payments',
  singular: 'Payment',
  icon: Icons.payments,
  titleFields: const ['receipt_number'],
  orderBy: 'payment_date',
  canEdit: false,
  canDelete: false,
  fields: [
    F.text(
      'receipt_number',
      'Receipt no.',
      list: true,
      search: true,
      computed: true,
    ),
    F.ref(
      'invoice_id',
      'Invoice',
      invoiceRef,
      req: true,
      list: true,
      hint: "Tip: use 'Receive payment' on the bill's page",
    ),
    F.ref('citizen_id', 'Citizen', citizenRef, list: true, computed: true),
    F.money('amount', 'Amount', req: true, list: true),
    F.currency(),
    F.choice(
      'payment_method',
      'Method',
      paymentMethods,
      req: true,
      list: true,
      filter: true,
      def: 'cash',
    ),
    F.dateTime('payment_date', 'Date', list: true, auto: Auto.now),
    F.text('reference_number', 'Reference no.', search: true),
    F.currentUser('received_by', 'Received by', profileRef),
    F.long('notes', 'Notes'),
    F.dateTime('cancelled_at', 'Cancelled on', list: true, computed: true),
    F.ref('cancelled_by', 'Cancelled by', profileRef, computed: true),
    F.text('cancel_reason', 'Cancel reason', computed: true),
  ],
  detailExtra: (context, row, reload) =>
      PaymentActions(row: row, reload: reload),
);
