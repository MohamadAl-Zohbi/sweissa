import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';
import 'poll_results.dart';

final polls = Resource(
  key: 'polls',
  table: 'polls',
  title: 'Polls',
  singular: 'Poll',
  icon: Icons.how_to_vote,
  titleFields: const ['title'],
  fields: [
    F.text('title', 'Question / title', req: true, list: true, search: true),
    F.long('description', 'Description'),
    F.dateTime('start_date', 'Opens', list: true, auto: Auto.now),
    F.dateTime('end_date', 'Closes', list: true),
    F.status(const ['draft', 'open', 'closed'], def: 'open'),
    F.boolean('allow_multiple_votes', 'Allow more than one vote per person'),
    F.currentUser('created_by', 'Created by', profileRef),
  ],
  children: const [
    ChildSpec('poll_options', 'poll_id', title: 'Options'),
    ChildSpec('poll_votes', 'poll_id', title: 'Votes'),
  ],
  detailExtra: (context, row, _) => PollResults(pollId: row['id']),
);
