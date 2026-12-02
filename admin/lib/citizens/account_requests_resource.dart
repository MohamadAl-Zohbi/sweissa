import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';
import 'account_request_review.dart';

/// People who created an app account themselves and wait for the admin
/// (22_account_requests.sql). What they entered is only a proposal: the
/// admin links them to the right citizen (or creates the citizen), asks
/// for more information or refuses - with the buttons on the request's
/// page. Nothing here can be typed or deleted by hand.
final accountRequests = Resource(
  key: 'account_requests',
  table: 'account_requests',
  title: 'Account requests',
  singular: 'Account request',
  icon: Icons.how_to_reg,
  titleFields: const ['full_name', 'phone'],
  hasUpdatedAt: true,
  canCreate: false,
  canEdit: false,
  canDelete: false,
  fields: [
    F.text('full_name', 'Full name', list: true, search: true, computed: true),
    F.text('father_name', 'Father name', computed: true),
    F.text('mother_name', 'Mother name', computed: true),
    F.text(
      'national_id',
      'National ID',
      list: true,
      search: true,
      computed: true,
    ),
    F.date('date_of_birth', 'Date of birth', list: true),
    F.choice('gender', 'Gender', const ['male', 'female', 'other']),
    F.text(
      'phone',
      'Phone of the account',
      list: true,
      search: true,
      computed: true,
      hint: 'From the verified account, not typed by the person',
    ),
    F.text('address', 'Address', computed: true),
    F.text('neighborhood', 'Neighborhood', computed: true),
    F.file('id_photo', 'ID photo', folder: 'account-requests', images: true),
    F.status(const [
      'pending',
      'needs_info',
      'approved',
      'refused',
    ], computed: true),
    F.text('status_note', 'Note for the person', computed: true),
    F.ref(
      'citizen_id',
      'Linked citizen',
      citizenRef,
      list: true,
      computed: true,
    ),
    F.dateTime('reviewed_at', 'Reviewed at', computed: true),
  ],
  detailExtra: (context, row, reload) =>
      AccountRequestReview(row: row, reload: reload),
);
