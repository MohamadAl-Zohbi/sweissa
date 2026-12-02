import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

final pollOptions = Resource(
  key: 'poll_options',
  table: 'poll_options',
  title: 'Poll options',
  singular: 'Option',
  icon: Icons.checklist,
  titleFields: const ['option_text'],
  orderBy: 'display_order',
  ascending: true,
  fields: [
    F.ref('poll_id', 'Poll', pollRef, req: true, list: true),
    F.text('option_text', 'Option', req: true, list: true, search: true),
    F.integer('display_order', 'Order', list: true, min: 0, def: 0),
  ],
);
