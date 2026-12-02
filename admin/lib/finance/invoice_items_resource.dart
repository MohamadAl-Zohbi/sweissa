import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

/// Lines of a bill. The line total (quantity x price) and the bill's
/// totals are calculated by the database.
final invoiceItems = Resource(
  key: 'invoice_items',
  table: 'invoice_items',
  title: 'Invoice lines',
  singular: 'Line',
  icon: Icons.list_alt,
  titleFields: const ['description'],
  orderBy: 'created_at',
  ascending: true,
  fields: [
    F.ref('invoice_id', 'Invoice', invoiceRef, req: true, list: true),
    F.ref(
      'service_id',
      'Service',
      serviceRef,
      list: true,
      hint: 'Choosing a service fills the price',
    ),
    F.text('description', 'Description', req: true, list: true, search: true),
    F.decimal('quantity', 'Quantity', req: true, list: true, min: 0.01, def: 1),
    F.money('unit_price', 'Unit price', req: true, list: true),
    F.money('total_price', 'Total', list: true, computed: true),
  ],
  // the column is required; the database replaces it with quantity x price
  beforeSave: (d, _) => d['total_price'] = 0,
);
