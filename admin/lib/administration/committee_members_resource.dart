import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

final committeeMembers = Resource(
  key: 'committee_members',
  table: 'committee_members',
  title: 'Committee members',
  singular: 'Member',
  icon: Icons.person,
  titleFields: const ['member_name', 'citizen_id'],
  orderBy: 'created_at',
  ascending: true,
  fields: [
    F.ref('committee_id', 'Committee', committeeRef, req: true, list: true),
    F.ref('citizen_id', 'Citizen', citizenRef, list: true),
    F.text(
      'member_name',
      'Name',
      list: true,
      search: true,
      hint: 'Only needed if the person is not a registered citizen',
    ),
    F.text('position', 'Position', list: true, hint: 'e.g. member, secretary'),
    F.date('joined_at', 'Joined', auto: Auto.today),
  ],
);
