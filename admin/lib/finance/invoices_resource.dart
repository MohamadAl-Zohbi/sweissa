import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';
import 'finance_actions.dart';

/// Bills. Totals, paid amount and status are calculated by the database
/// (15_finance.sql); the status changes only through the buttons on the
/// bill's page (Receive payment, Mark as paid, Cancel bill, Reopen).
final invoices = Resource(
  key: 'invoices',
  table: 'invoices',
  title: 'Invoices',
  singular: 'Invoice',
  icon: Icons.receipt_long,
  titleFields: const ['invoice_number', 'citizen_id'],
  fields: [
    F.number('invoice_number', 'Invoice no.', 'INV'),
    F.ref('citizen_id', 'Citizen', citizenRef, req: true, list: true),
    F.date('invoice_date', 'Date', req: true, list: true, auto: Auto.today),
    F.date('due_date', 'Due date', list: true),
    F.ref(
      'annual_fee_id',
      'For yearly fee',
      annualFeeRef,
      hint: 'Only for a yearly-fee bill',
    ),
    F.ref(
      'rental_contract_id',
      'For rent contract',
      rentalContractRef,
      hint: 'Only for a rent bill (the due date gives the month)',
    ),
    F.money(
      'subtotal',
      'Subtotal',
      def: 0,
      hint: 'Calculated from the lines. Type it only for a bill without lines.',
    ),
    F.money('discount', 'Discount', def: 0),
    F.money('total_amount', 'Total', list: true, computed: true),
    F.money('paid_amount', 'Paid', list: true, computed: true),
    F.currency(),
    F.status(const [
      'unpaid',
      'partially_paid',
      'paid',
      'cancelled',
    ], computed: true),
    F.text('cancel_reason', 'Cancel reason', computed: true),
    F.long('description', 'Description'),
    F.currentUser('created_by', 'Created by', profileRef),
  ],
  children: const [
    ChildSpec('invoice_items', 'invoice_id', title: 'Lines'),
    ChildSpec('payments', 'invoice_id'),
  ],
  detailExtra: (context, row, reload) =>
      InvoiceActions(row: row, reload: reload),
);
