import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../finance/bulk_generate.dart';
import '../shared/refs.dart';

final rentalContracts = Resource(
  key: 'rental_contracts',
  table: 'rental_contracts',
  title: 'Rental contracts',
  singular: 'Rental contract',
  icon: Icons.handshake,
  titleFields: const ['contract_number'],
  fields: [
    F.number('contract_number', 'Contract no.', 'RENT'),
    F.ref('property_id', 'Property', propertyRef, req: true, list: true),
    F.ref('tenant_id', 'Tenant', citizenRef, req: true, list: true),
    F.date('start_date', 'Start', req: true, list: true, auto: Auto.today),
    F.date('end_date', 'End', req: true, list: true),
    F.money('monthly_rent', 'Monthly rent', req: true, list: true),
    F.currency(),
    F.integer('payment_day', 'Payment day of month', min: 1, max: 31),
    F.status(const ['active', 'expired', 'terminated']),
    F.file('contract_file', 'Contract file', folder: 'contracts'),
    F.long('notes', 'Notes'),
  ],
  children: const [
    ChildSpec('invoices', 'rental_contract_id', title: 'Rent bills'),
  ],
  toolbarActions: (context, reload) => [
    bulkButton(context, BulkKind.rent, reload),
  ],
);
