import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

final households = Resource(
  key: 'households',
  table: 'households',
  title: 'Households',
  singular: 'Household',
  icon: Icons.home_work,
  titleFields: const ['household_number', 'address'],
  fields: [
    F.number('household_number', 'Household no.', 'HH'),
    F.ref('head_of_household', 'Head of household', citizenRef, list: true),
    F.text('address', 'Address', list: true, search: true),
    F.text('neighborhood', 'Neighborhood', list: true, search: true),
    F.integer('number_of_members', 'Members', list: true, min: 0),
    F.choice(
      'housing_type',
      'Housing type',
      const ['house', 'apartment', 'building', 'other'],
      list: true,
      filter: true,
    ),
    F.choice(
      'ownership_type',
      'Ownership',
      const ['owned', 'rented', 'other'],
      list: true,
      filter: true,
    ),
    F.long('notes', 'Notes'),
  ],
  children: const [
    ChildSpec('citizens', 'household_id', title: 'Members'),
    ChildSpec('annual_fees', 'household_id'),
  ],
);
