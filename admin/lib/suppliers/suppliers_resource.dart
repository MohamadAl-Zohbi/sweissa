import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';

final suppliers = Resource(
  key: 'suppliers',
  table: 'suppliers',
  title: 'Suppliers',
  singular: 'Supplier',
  icon: Icons.local_shipping,
  titleFields: const ['name'],
  fields: [
    F.text('name', 'Name', req: true, list: true, search: true),
    F.choice(
      'supplier_type',
      'Type',
      const ['supplier', 'contractor', 'service_provider', 'other'],
      list: true,
      filter: true,
    ),
    F.text('contact_person', 'Contact person', list: true, search: true),
    F.phone('phone', 'Phone', list: true),
    F.email('email', 'Email'),
    F.text('address', 'Address'),
    F.text('tax_number', 'Tax no.', search: true),
    F.long('notes', 'Notes'),
    F.boolean('is_active', 'Active', list: true, def: true),
  ],
  children: const [
    ChildSpec(
      'internal_works',
      'contractor_id',
      title: 'Projects (contractor)',
    ),
    ChildSpec('supplier_expenses', 'supplier_id', title: 'Expenses'),
  ],
);
