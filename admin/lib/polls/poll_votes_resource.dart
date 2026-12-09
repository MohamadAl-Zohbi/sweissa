import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

final pollVotes = Resource(
  key: 'poll_votes',
  table: 'poll_votes',
  title: 'Poll votes',
  singular: 'Vote',
  icon: Icons.ballot,
  titleFields: const ['option_id'],
  canCreate: false,
  canEdit: false,
  fields: [
    F.ref('poll_id', 'Poll', pollRef, list: true),
    F.ref('option_id', 'Option', pollOptionRef, list: true),
    F.ref('citizen_id', 'Citizen', citizenRef, list: true),
    F.ref('profile_id', 'Voter', profileRef, list: true),
    F.text('voter_identifier', 'Voter id', list: true, search: true),
  ],
);
