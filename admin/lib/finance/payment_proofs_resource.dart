import 'package:flutter/material.dart';

import '../core/crud/field.dart';
import '../core/crud/resource.dart';
import '../shared/refs.dart';
import 'payment_proof_review.dart';

/// Receipts of OMT / Whish Money / bank transfers that citizens sent from
/// the users app for one of their bills (30_payment_proofs.sql). The
/// admin checks the photo, then approves (a real payment with a receipt
/// number is recorded on the bill) or rejects with a reason - with the
/// buttons on the proof's page. Nothing here can be typed or deleted.
final paymentProofs = Resource(
  key: 'payment_proofs',
  table: 'payment_proofs',
  title: 'Payment proofs',
  singular: 'Payment proof',
  icon: Icons.receipt_outlined,
  titleFields: const ['reference_number', 'amount'],
  canCreate: false,
  canEdit: false,
  canDelete: false,
  fields: [
    F.status(const ['pending', 'approved', 'rejected'], computed: true),
    F.ref('invoice_id', 'Invoice', invoiceRef, list: true, computed: true),
    F.ref('citizen_id', 'Citizen', citizenRef, list: true, computed: true),
    F.money('amount', 'Amount', list: true, computed: true),
    F.currency(),
    F.choice(
      'method',
      'Paid by',
      const ['omt', 'whish', 'bank_transfer', 'other'],
      list: true,
      filter: true,
    ),
    F.text('reference_number', 'Reference no.', search: true, computed: true),
    F.date('paid_on', 'Paid on', list: true),
    F.file(
      'photo_url',
      'Receipt photo',
      folder: 'payment-proofs',
      images: true,
    ),
    F.long('note', "Citizen's note"),
    F.text('admin_note', 'Note for the citizen', computed: true),
    F.dateTime('created_at', 'Sent on', list: true, computed: true),
    F.ref('decided_by', 'Decided by', profileRef, computed: true),
    F.dateTime('decided_at', 'Decided on', computed: true),
  ],
  detailExtra: (context, row, reload) =>
      PaymentProofReview(row: row, reload: reload),
);
