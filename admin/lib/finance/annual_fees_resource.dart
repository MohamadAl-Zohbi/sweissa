import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';
import 'bulk_generate.dart';
import 'finance_actions.dart';

/// Yearly fees. Paid amount and status follow the fee's bill (database);
/// payments and exemptions are done with the buttons on the fee's page.
final annualFees = Resource(
  key: 'annual_fees',
  table: 'annual_fees',
  title: 'Municipal fees',
  singular: 'Fee',
  icon: Icons.calendar_month,
  titleFields: const ['fee_name', 'fee_month', 'fiscal_year'],
  fields: [
    F.text('fee_name', 'Fee', req: true, list: true, search: true),
    F.integer(
      'fiscal_year',
      'Year',
      req: true,
      list: true,
      min: 2000,
      max: 2100,
      def: DateTime.now().year,
    ),
    F.integer(
      'fee_month',
      'Month',
      list: true,
      min: 1,
      max: 12,
      hint: 'Only for a monthly fee (1-12). Empty = yearly fee',
    ),
    F.ref('citizen_id', 'Citizen', citizenRef, list: true),
    F.ref('household_id', 'Household', householdRef, list: true),
    F.money('amount', 'Amount', req: true, list: true),
    F.money('paid_amount', 'Paid', list: true, computed: true),
    F.currency(),
    F.date('due_date', 'Due date', list: true),
    F.status(const [
      'unpaid',
      'partially_paid',
      'paid',
      'exempted',
    ], computed: true),
    F.text('exempt_reason', 'Exemption reason', computed: true),
    F.long('notes', 'Notes'),
  ],
  children: const [ChildSpec('invoices', 'annual_fee_id', title: 'Bills')],
  detailExtra: (context, row, reload) => FeeActions(row: row, reload: reload),
  toolbarActions: (context, reload) => [
    bulkButton(context, BulkKind.monthlyFees, reload),
    bulkButton(context, BulkKind.fees, reload),
  ],
);
