import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

final assets = Resource(
  key: 'assets',
  table: 'assets',
  title: 'Assets',
  singular: 'Asset',
  icon: Icons.inventory_2,
  titleFields: const ['name', 'asset_number'],
  fields: [
    F.number('asset_number', 'Asset no.', 'AS'),
    F.text('name', 'Name', req: true, list: true, search: true),
    F.text(
      'category',
      'Category',
      list: true,
      search: true,
      hint: 'e.g. vehicle, furniture, IT, tools',
    ),
    F.long('description', 'Description'),
    F.text('serial_number', 'Serial no.', search: true),
    F.date('purchase_date', 'Purchase date'),
    F.money('purchase_price', 'Purchase price'),
    F.currency(),
    F.integer('quantity', 'Quantity', list: true, min: 0, def: 1),
    F.choice(
      'condition',
      'Condition',
      const ['new', 'good', 'fair', 'poor', 'broken'],
      list: true,
      filter: true,
      badge: true,
      def: 'good',
    ),
    F.text('location', 'Location', list: true, search: true),
    F.ref('assigned_employee', 'Assigned to', staffRef),
    F.status(const [
      'available',
      'in_use',
      'in_storage',
      'under_repair',
      'disposed',
    ]),
  ],
);
