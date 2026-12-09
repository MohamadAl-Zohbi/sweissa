import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';
import 'request_workflow.dart';

final appointments = Resource(
  key: 'pen_appointments',
  table: 'pen_appointments',
  title: 'Appointments',
  singular: 'Appointment',
  icon: Icons.event_available,
  titleFields: const ['subject', 'appointment_date'],
  orderBy: 'appointment_date',
  fields: [
    F.ref('citizen_id', 'Citizen', citizenRef, req: true, list: true),
    F.date('appointment_date', 'Date', req: true, list: true, auto: Auto.today),
    F.time('appointment_time', 'Time', req: true, list: true),
    F.text('subject', 'Subject', req: true, list: true, search: true),
    F.long('description', 'Description'),
    // status and its note change only through the buttons on the
    // appointment's page (17_request_workflows.sql)
    F.status(const [
      'pending',
      'confirmed',
      'completed',
      'cancelled',
    ], computed: true),
    F.text('status_note', 'Note for the citizen', computed: true),
    // set by the users app (29_citizen_appointments.sql)
    const Field(
      'requested_in_app',
      'Requested in the app',
      FieldType.boolean,
      inList: true,
      computed: true,
    ),
    const Field(
      'cancelled_by_citizen',
      'Cancelled by the citizen',
      FieldType.boolean,
      computed: true,
    ),
    F.ref('assigned_employee', 'With', staffRef, list: true),
    F.long('notes', 'Notes'),
  ],
  detailExtra: (context, row, reload) =>
      WorkflowCard(flow: appointmentWorkflow, row: row, reload: reload),
);
