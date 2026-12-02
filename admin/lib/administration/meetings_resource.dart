import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

final meetings = Resource(
  key: 'meetings',
  table: 'meetings',
  title: 'Meetings',
  singular: 'Meeting',
  icon: Icons.meeting_room,
  titleFields: const ['title', 'meeting_date'],
  orderBy: 'meeting_date',
  fields: [
    F.text('title', 'Title', req: true, list: true, search: true),
    F.long('description', 'Agenda / description'),
    F.date('meeting_date', 'Date', req: true, list: true, auto: Auto.today),
    F.time('meeting_time', 'Time', list: true),
    F.text('location', 'Location', list: true),
    F.ref('organizer_employee', 'Organizer', staffRef),
    F.file('minutes_file', 'Minutes', folder: 'meetings'),
    F.status(const ['scheduled', 'held', 'cancelled']),
  ],
  children: const [
    ChildSpec('meeting_attendees', 'meeting_id', title: 'Attendees'),
  ],
);
