import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../finance/citizen_money.dart';
import '../shared/refs.dart';
import 'citizen_account.dart';
import 'citizen_import/citizen_import_dialog.dart';
import 'citizen_logic.dart';
import '../core/i18n.dart';

final citizens = Resource(
  key: 'citizens',
  table: 'citizens',
  title: 'Citizens',
  singular: 'Citizen',
  icon: Icons.badge,
  titleFields: const ['full_name'],
  groups: const [
    FieldGroup('Identity', Icons.badge_outlined, [
      'full_name',
      'father_name',
      'mother_name',
      'national_id',
      'date_of_birth',
      'gender',
    ]),
    FieldGroup('Contact', Icons.call_outlined, [
      'phone',
      'email',
      'address',
      'neighborhood',
    ]),
    FieldGroup('Household and account', Icons.home_outlined, [
      'household_id',
      'household_role',
      'family_members',
      'profile_id',
    ]),
    FieldGroup('Internal notes', Icons.lock_outline, ['notes']),
  ],
  hasUpdatedAt: true,
  // official records: archived, never deleted (09_citizens.sql)
  canDelete: false,
  archivable: true,
  duplicateWarning: citizenDuplicateWarning,
  detailExtra: (context, row, reload) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CitizenAccountCard(citizen: row, onChanged: reload),
      const SizedBox(height: 8),
      CitizenMoneyCard(citizen: row, onChanged: reload),
    ],
  ),
  toolbarActions: (context, reload) => [
    OutlinedButton.icon(
      icon: const Icon(Icons.upload_file),
      label: Text(tr('Import citizens')),
      onPressed: () async {
        final created = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => const CitizenImportDialog(),
        );
        if (created == true) reload();
      },
    ),
  ],
  fields: [
    F.text('full_name', 'Full name', req: true, list: true, search: true),
    F.text('father_name', "Father's name", search: true),
    F.text('mother_name', "Mother's name"),
    F.text(
      'national_id',
      'National ID',
      list: true,
      search: true,
      hint: 'Spaces are removed and Arabic digits converted automatically',
    ),
    F.date('date_of_birth', 'Date of birth', list: true),
    F.choice(
      'gender',
      'Gender',
      const ['male', 'female', 'other'],
      list: true,
      filter: true,
    ),
    F.phone('phone', 'Phone', list: true),
    F.email('email', 'Email'),
    F.text('address', 'Address', search: true),
    F.text('neighborhood', 'Neighborhood', list: true, search: true),
    F.integer('family_members', 'Family members', list: true, min: 0),
    // the household he lives in (25_my_household.sql); shown in his app
    F.ref(
      'household_id',
      'Household',
      householdRef,
      list: true,
      hint: 'The household this person lives in',
    ),
    F.choice('household_role', 'Relation in the household', const [
      'head',
      'spouse',
      'child',
      'parent',
      'sibling',
      'other',
    ]),
    F.ref(
      'profile_id',
      'App account',
      profileRef,
      hint: 'Link to the login of this citizen (optional)',
    ),
    F.long(
      'notes',
      '🔒 Internal notes – staff only, never shown to the citizen',
    ),
    // filled by the database (audit + archive), shown on the detail page
    const Field(
      'created_by',
      'Created by',
      FieldType.ref,
      ref: profileRef,
      computed: true,
    ),
    const Field(
      'updated_by',
      'Last changed by',
      FieldType.ref,
      ref: profileRef,
      computed: true,
    ),
    const Field(
      'archived_at',
      'Archived on',
      FieldType.dateTime,
      computed: true,
    ),
    const Field(
      'archived_by',
      'Archived by',
      FieldType.ref,
      ref: profileRef,
      computed: true,
    ),
    const Field(
      'archive_reason',
      'Archive reason',
      FieldType.text,
      computed: true,
    ),
  ],
  children: const [
    ChildSpec('citizen_transactions', 'citizen_id', title: 'Transactions'),
    ChildSpec('complaints', 'citizen_id'),
    ChildSpec('pen_appointments', 'citizen_id', title: 'Appointments'),
    ChildSpec('documents', 'citizen_id'),
    ChildSpec('invoices', 'citizen_id'),
    ChildSpec('payments', 'citizen_id'),
    ChildSpec('annual_fees', 'citizen_id'),
    ChildSpec(
      'rental_contracts',
      'tenant_id',
      title: 'Rental contracts (tenant)',
    ),
    ChildSpec('citizen_suggestions', 'citizen_id', title: 'Suggestions'),
    ChildSpec('households', 'head_of_household', title: 'Households (head)'),
    ChildSpec(
      'committee_members',
      'citizen_id',
      title: 'Committee memberships',
    ),
  ],
);
