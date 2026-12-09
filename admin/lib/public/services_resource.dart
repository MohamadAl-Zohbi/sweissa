import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';

final services = Resource(
  key: 'services',
  table: 'services',
  title: 'Services & fees',
  singular: 'Service',
  icon: Icons.miscellaneous_services,
  titleFields: const ['name'],
  hasUpdatedAt: true,
  fields: [
    F.text('name', 'Name', req: true, list: true, search: true),
    F.long('description', 'Description'),
    F.text('category', 'Category', list: true, search: true),
    F.money('price', 'Price', req: true, list: true),
    F.currency(),
    F.boolean('is_active', 'Active', list: true, def: true),
    // 34_service_requests.sql: shown in the users app ("Request a paper");
    // a request makes a transaction + a bill for the price
    F.boolean('can_request', 'Citizens can request it in the app', list: true),
    F.long(
      'requirements',
      'What the citizen must know / bring',
      hint: 'Shown in the app before he requests it',
    ),
  ],
  children: const [
    ChildSpec('invoice_items', 'service_id', title: 'Billed in invoices'),
    ChildSpec(
      'citizen_transactions',
      'service_id',
      title: 'Requests for this paper',
    ),
  ],
);
