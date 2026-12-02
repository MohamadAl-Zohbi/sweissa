import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:admin/core/i18n.dart';
import 'package:admin/core/i18n_ar.dart';
import 'package:admin/core/crud/crud_service.dart';
import 'package:admin/registry.dart';

void main() {
  tearDown(() => AppLanguage.locale.value = const Locale('en'));

  test('English is unchanged, Arabic is used when switched on', () {
    expect(tr('Save'), 'Save');
    AppLanguage.locale.value = const Locale('ar');
    expect(tr('Save'), 'حفظ');
    expect(tr('Add {item}', {'item': tr('Invoice')}), 'إضافة فاتورة');
  });

  test('a missing translation shows the English text', () {
    AppLanguage.locale.value = const Locale('ar');
    expect(tr('Some text nobody translated'), 'Some text nobody translated');
  });

  test('database messages with values are translated, values kept', () {
    AppLanguage.locale.value = const Locale('ar');
    expect(
      translateDbMessage('Only 85.00 USD is left to pay on this bill.'),
      'المتبقّي للدفع على هذه الفاتورة 85.00 USD فقط.',
    );
    expect(
      translateDbMessage(
        'This appointment is on 2026-12-03; it cannot be completed before that day.',
      ),
      'هذا الموعد بتاريخ 2026-12-03؛ لا يمكن تسجيله كمنجز قبل ذلك اليوم.',
    );
    expect(
      translateDbMessage(
        'The total (10.00) cannot be less than what was already paid (20.00).',
      ),
      'لا يمكن أن يكون المجموع (10.00) أقل مما دُفع (20.00).',
    );
    // unknown message: unchanged
    expect(translateDbMessage('Something else.'), 'Something else.');
    // English: unchanged
    AppLanguage.locale.value = const Locale('en');
    expect(
      translateDbMessage('Only 85.00 USD is left to pay on this bill.'),
      'Only 85.00 USD is left to pay on this bill.',
    );
  });

  test('every message the database can raise has an Arabic version', () {
    // the messages in the migrations (not the MIGRATION STOPPED ones)
    final dir = Directory('../supabase');
    final raised = <String>{};
    for (final f in dir.listSync().whereType<File>()) {
      if (!RegExp(r'^(09|[12]\d)_.*\.sql$').hasMatch(f.uri.pathSegments.last)) {
        continue;
      }
      for (final m in RegExp(
        r"raise exception '((?:[^']|'')*)'",
      ).allMatches(f.readAsStringSync())) {
        final msg = m.group(1)!.replaceAll("''", "'");
        if (!msg.startsWith('MIGRATION STOPPED')) raised.add(msg);
      }
    }
    final known = {for (final (en, _) in dbMessages) en};
    final missing = raised.difference(known);
    expect(missing, isEmpty, reason: 'No Arabic for: $missing');
    expect(raised.length, greaterThan(50));
  });

  test('no Arabic text is missing a placeholder of its English key', () {
    for (final e in arabic.entries) {
      for (final m in RegExp(r'\{\w+\}').allMatches(e.key)) {
        expect(
          e.value.contains(m.group(0)!),
          isTrue,
          reason: '"${e.key}" -> "${e.value}" lost ${m.group(0)}',
        );
      }
    }
  });

  test('a duplicate value says which field is taken', () {
    registerResources();
    String msg(String rule) =>
        'duplicate key value violates unique constraint "$rule"';
    expect(
      duplicateMessage(msg('citizens_national_id_key')),
      'This national ID is already registered.',
    );
    expect(
      duplicateMessage(msg('invoices_invoice_number_key')),
      'Invoice no. is already used. Choose another one.',
    );
    expect(
      duplicateMessage(msg('payments_receipt_number_key')),
      'Receipt no. is already used. Choose another one.',
    );
    expect(
      duplicateMessage(msg('monthly_salaries_employee_ref_month_key')),
      'This employee already has a salary for that month.',
    );
    expect(
      duplicateMessage(msg('something_unknown')),
      'This value already exists and must be unique.',
    );
    AppLanguage.locale.value = const Locale('ar');
    expect(
      duplicateMessage(msg('citizens_national_id_key')),
      'رقم الهوية هذا مسجّل مسبقاً.',
    );
  });
}
