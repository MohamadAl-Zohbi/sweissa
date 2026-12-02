import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';

final properties = Resource(
  key: 'properties',
  table: 'properties',
  title: 'Properties',
  singular: 'Property',
  icon: Icons.location_city,
  titleFields: const ['name', 'property_number'],
  hasUpdatedAt: true,
  fields: [
    F.number('property_number', 'Property no.', 'PR'),
    F.text('name', 'Name', req: true, list: true, search: true),
    F.text(
      'property_type',
      'Type',
      list: true,
      search: true,
      hint: 'e.g. land, building, shop, hall',
    ),
    F.text('address', 'Address', search: true),
    F.text('neighborhood', 'Neighborhood', list: true, search: true),
    F.decimal('area', 'Area', list: true, min: 0),
    F.choice('area_unit', 'Area unit', const ['m2', 'dunum'], def: 'm2'),
    F.choice(
      'ownership_type',
      'Ownership',
      const ['municipal', 'private', 'leased', 'other'],
      list: true,
      filter: true,
    ),
    F.money('estimated_value', 'Estimated value'),
    F.currency(),
    F.status(const [
      'active',
      'available',
      'rented',
      'under_maintenance',
      'sold',
    ]),
    F.long('description', 'Description'),
    F.file('documents_url', 'Documents', folder: 'properties'),
  ],
  children: const [ChildSpec('rental_contracts', 'property_id')],
);
