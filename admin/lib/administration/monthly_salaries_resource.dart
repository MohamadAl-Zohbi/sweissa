import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../finance/bulk_generate.dart';
import '../shared/refs.dart';

final monthlySalaries = Resource(
  key: 'monthly_salaries',
  table: 'monthly_salaries',
  title: 'Salaries',
  singular: 'Salary',
  icon: Icons.account_balance_wallet,
  titleFields: const ['employee_ref', 'salary_month', 'salary_year'],
  fields: [
    F.ref(
      'employee_ref',
      'Employee',
      employeeRef,
      req: true,
      list: true,
      hint: 'Choosing an employee fills the base salary',
    ),
    // older rows were linked to an app account; kept for reference only
    F.ref(
      'employee_id',
      'App account (older rows)',
      profileRef,
      computed: true,
    ),
    F.integer(
      'salary_year',
      'Year',
      req: true,
      list: true,
      min: 2000,
      max: 2100,
      def: DateTime.now().year,
    ),
    F.integer(
      'salary_month',
      'Month',
      req: true,
      list: true,
      min: 1,
      max: 12,
      def: DateTime.now().month,
    ),
    F.money('base_salary', 'Base salary', req: true),
    F.money('allowances', 'Allowances', def: 0),
    F.money('deductions', 'Deductions', def: 0),
    F.money('net_salary', 'Net salary', list: true, computed: true),
    F.currency(),
    F.date('payment_date', 'Paid on'),
    F.status(
      const ['pending', 'paid', 'cancelled'],
      name: 'payment_status',
      label: 'Payment',
    ),
    F.long('notes', 'Notes'),
  ],
  toolbarActions: (context, reload) => [
    bulkButton(context, BulkKind.salaries, reload),
  ],
  beforeSave: (d, _) {
    d['net_salary'] =
        asNum(d['base_salary']) +
        asNum(d['allowances']) -
        asNum(d['deductions']);
    if (d['payment_status'] == 'paid') d['payment_date'] ??= todayDate();
  },
);
