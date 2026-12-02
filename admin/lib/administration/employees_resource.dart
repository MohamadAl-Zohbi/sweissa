import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

final employees = Resource(
  key: 'employees',
  table: 'employees',
  title: 'Employees',
  singular: 'Employee',
  icon: Icons.work,
  titleFields: const ['full_name'],
  fields: [
    F.number('employee_number', 'Employee no.', 'EMP'),
    F.text('full_name', 'Full name', req: true, list: true, search: true),
    F.text('job_title', 'Job title', list: true, search: true),
    F.text('department', 'Department', list: true, search: true),
    F.choice(
      'employment_type',
      'Employment',
      const ['full_time', 'part_time', 'contract', 'volunteer'],
      list: true,
      filter: true,
      def: 'full_time',
    ),
    F.phone('phone', 'Phone', list: true),
    F.email('email', 'Email'),
    F.text('address', 'Address'),
    F.date('hire_date', 'Hire date'),
    F.date('contract_end_date', 'Contract end'),
    F.money('salary', 'Salary'),
    F.currency(),
    F.status(const ['active', 'on_leave', 'terminated']),
    F.ref(
      'profile_id',
      'App account',
      profileRef,
      hint: 'Optional – only for staff who also log in to the app',
    ),
    F.long('notes', 'Notes'),
  ],
  children: const [
    // salaries are linked to the employee (employee_ref, 16_bulk_generation.sql)
    ChildSpec('monthly_salaries', 'employee_ref', title: 'Salaries'),
    ChildSpec('tasks', 'assigned_employee', title: 'Tasks'),
    ChildSpec('assets', 'assigned_employee', title: 'Assets in use'),
  ],
);
