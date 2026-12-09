import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import 'data_export.dart';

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
  // under the settings form: download everything as one Excel file
  detailExtra: (context, row, reload) => const DataExportCard(),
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
    // shown on the "Contact" page of the users app (27_contact_info.sql)
    F.phone('whatsapp', 'WhatsApp number', search: false),
    F.text(
      'opening_hours',
      'Opening hours',
      hint: 'e.g. Monday-Friday 8:00-14:00',
    ),
    F.decimal(
      'latitude',
      'Map location: latitude',
      min: -90,
      max: 90,
      hint: 'From Google Maps: right-click the building, copy the first number',
    ),
    F.decimal(
      'longitude',
      'Map location: longitude',
      min: -180,
      max: 180,
      hint: 'The second number',
    ),
    const Field(
      'emergency_numbers',
      'Emergency numbers',
      FieldType.multiline,
      hint: 'One per line, "Name: number" - e.g. Civil defense: 125',
    ),
  ],
);
