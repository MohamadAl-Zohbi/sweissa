import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

final meetingAttendees = Resource(
  key: 'meeting_attendees',
  table: 'meeting_attendees',
  title: 'Meeting attendees',
  singular: 'Attendee',
  icon: Icons.how_to_reg,
  titleFields: const ['attendee_name', 'employee_id'],
  orderBy: 'created_at',
  ascending: true,
  fields: [
    F.ref('meeting_id', 'Meeting', meetingRef, req: true, list: true),
    F.ref(
      'employee_id',
      'Employee',
      attendeeEmployeeRef,
      list: true,
      hint: 'Leave empty for someone who is not an employee',
    ),
    F.text(
      'attendee_name',
      'Name',
      list: true,
      search: true,
      hint: 'For guests without an account',
    ),
    F.status(
      const ['invited', 'present', 'absent', 'excused'],
      name: 'attendance_status',
      label: 'Attendance',
    ),
  ],
);
