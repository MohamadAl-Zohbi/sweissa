import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';

final municipalitySettings = Resource(
  key: 'municipality_settings',
  table: 'municipality_settings',
  title: 'Municipality settings',
  singular: 'Settings',
  icon: Icons.settings,
  singleton: true,
  hasCreatedAt: false,
  hasUpdatedAt: true,
  orderBy: 'updated_at',
  fields: [
    F.text('municipality_name', 'Municipality name', req: true),
    F.file('logo_url', 'Logo', folder: 'settings', public: true, images: true),
    F.phone('phone', 'Phone'),
    F.email('email', 'Email'),
    F.text('address', 'Address'),
    F.url('website', 'Website'),
    F.currency('currency', 'Main currency'),
    Field(
      'secondary_currency',
      'Second currency',
      FieldType.choice,
      choices: const ['USD', 'LBP'],
    ),
    F.long('description', 'About the municipality'),
  ],
);
