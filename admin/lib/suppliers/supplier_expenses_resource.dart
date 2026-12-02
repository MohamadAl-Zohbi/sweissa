import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

final supplierExpenses = Resource(
  key: 'supplier_expenses',
  table: 'supplier_expenses',
  title: 'Supplier expenses',
  singular: 'Expense',
  icon: Icons.request_quote,
  titleFields: const ['expense_number', 'title'],
  orderBy: 'expense_date',
  fields: [
    F.number('expense_number', 'Expense no.', 'EXP'),
    F.ref('supplier_id', 'Supplier', supplierRef, req: true, list: true),
    F.text('title', 'Title', req: true, list: true, search: true),
    F.long('description', 'Description'),
    F.money('amount', 'Amount', req: true, list: true),
    F.currency(),
    F.date('expense_date', 'Date', req: true, list: true, auto: Auto.today),
    F.status(
      const ['unpaid', 'partially_paid', 'paid'],
      name: 'payment_status',
      label: 'Payment',
    ),
    F.file('invoice_file', 'Invoice file', folder: 'supplier-invoices'),
    F.currentUser('recorded_by', 'Recorded by', profileRef),
  ],
);
