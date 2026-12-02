import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';

final documents = Resource(
  key: 'documents',
  table: 'documents',
  title: 'Documents',
  singular: 'Document',
  icon: Icons.folder_copy,
  titleFields: const ['document_number', 'title'],
  fields: [
    F.number('document_number', 'Document no.', 'DOC'),
    F.ref('citizen_id', 'Citizen', citizenRef, list: true),
    F.text('title', 'Title', req: true, list: true, search: true),
    F.text('document_type', 'Type', list: true, search: true),
    F.long('description', 'Description'),
    F.file('file_url', 'File', folder: 'documents'),
    F.date('issue_date', 'Issue date', list: true, auto: Auto.today),
    F.date('expiry_date', 'Expiry date', list: true),
    F.status(const ['active', 'expired', 'revoked']),
    F.currentUser('created_by', 'Created by', profileRef),
  ],
);
