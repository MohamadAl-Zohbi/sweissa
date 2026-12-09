import 'dart:typed_data';

import 'package:flutter/material.dart'
    show BuildContext, ScaffoldMessenger, SnackBar, Text;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/crud/crud_service.dart';
import '../core/crud/format.dart';
import '../core/i18n.dart';
import '../core/phone_format.dart';
import '../shared/refs.dart';
import 'citizen_money.dart';

/// PDF receipt (A5) and bill (A4), built from what is in the database.
/// Text can be English or Arabic (names, the municipality's name): the
/// Noto fonts in assets/fonts/ are embedded and Arabic lines are written
/// right-to-left.

SupabaseClient get _c => Supabase.instance.client;

// ------------------------------------------------------------------ fonts
pw.ThemeData? _theme;
late pw.Font _latin, _latinBold, _ar, _arBold;

Future<pw.ThemeData> _loadTheme() async {
  if (_theme != null) return _theme!;
  Future<pw.Font> f(String n) async =>
      pw.Font.ttf(await rootBundle.load('assets/fonts/$n.ttf'));
  _ar = await f('NotoSansArabic-Regular');
  _arBold = await f('NotoSansArabic-Bold');
  _latin = await f('NotoSans-Regular');
  _latinBold = await f('NotoSans-Bold');
  _theme = pw.ThemeData.withFont(
    base: _latin,
    bold: _latinBold,
    fontFallback: [_ar],
  );
  return _theme!;
}

// ------------------------------------------------------------------ helpers
final _arabic = RegExp(r'[؀-ۿݐ-ݿﭐ-﷿ﹰ-﻿]');

/// Text that is written right-to-left when it contains Arabic. Arabic
/// lines use the Arabic font as the MAIN font (the PDF library only joins
/// Arabic letters and orders the words right-to-left for the main font).
pw.Widget _t(
  String s, {
  double size = 10,
  bool bold = false,
  PdfColor? color,
  pw.TextAlign? align,
}) {
  final rtl = _arabic.hasMatch(s);
  return pw.Text(
    s,
    textDirection: rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
    textAlign:
        align ??
        (AppLanguage.isArabic ? pw.TextAlign.right : pw.TextAlign.left),
    style: pw.TextStyle(
      fontSize: size,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: color,
      font: rtl ? (bold ? _arBold : _ar) : null,
      fontBold: rtl ? _arBold : null,
      fontFallback: rtl ? [bold ? _latinBold : _latin] : const [],
    ),
  );
}

String _money(Object? v, Object? cur) =>
    '${groupDigits(asNum(v))} ${cur ?? 'USD'}';

String _date(Object? v) {
  final d = v == null ? null : DateTime.tryParse('$v');
  return d == null ? '—' : fmtDate(d.toLocal());
}

String _dateTime(Object? v) {
  final d = v == null ? null : DateTime.tryParse('$v');
  return d == null ? '—' : fmtDateTime(d);
}

const _grey = PdfColors.grey700;

pw.TextDirection get _pageDirection =>
    AppLanguage.isArabic ? pw.TextDirection.rtl : pw.TextDirection.ltr;
const _line = PdfColors.grey400;

Future<DbRowPdf?> _one(String table, Object? id, [String cols = '*']) async {
  if (id == null) return null;
  final r = await _c.from(table).select(cols).eq('id', id).maybeSingle();
  return r == null ? null : Map<String, dynamic>.from(r);
}

typedef DbRowPdf = Map<String, dynamic>;

class _Letterhead {
  final DbRowPdf settings;
  final pw.ImageProvider? logo;
  _Letterhead(this.settings, this.logo);
}

Future<_Letterhead> _letterhead() async {
  DbRowPdf s = {};
  try {
    final rows = await _c.from('municipality_settings').select().limit(1);
    if (rows.isNotEmpty) s = Map<String, dynamic>.from(rows.first);
  } catch (_) {}
  pw.ImageProvider? logo;
  final url = s['logo_url'];
  if (url is String && url.startsWith('http')) {
    try {
      logo = await networkImage(url);
    } catch (_) {}
  }
  return _Letterhead(s, logo);
}

pw.Widget _header(_Letterhead h, String title, String number) {
  final s = h.settings;
  // each part keeps its own direction (Arabic address, English email)
  final contact = [
    s['address'],
    s['phone'] == null ? null : formatPhone(s['phone']),
    s['email'],
  ].where((v) => v != null && '$v'.trim().isNotEmpty).map((v) => '$v').toList();
  return pw.Column(
    children: [
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          if (h.logo != null) ...[
            pw.SizedBox(width: 46, height: 46, child: pw.Image(h.logo!)),
            pw.SizedBox(width: 10),
          ],
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _t(
                  '${s['municipality_name'] ?? tr('Municipality')}',
                  size: 14,
                  bold: true,
                ),
                if (contact.isNotEmpty)
                  pw.Wrap(
                    spacing: 10,
                    children: [
                      for (final part in contact)
                        _t(part, size: 8, color: _grey),
                    ],
                  ),
              ],
            ),
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              _t(tr(title), size: 13, bold: true, color: PdfColors.blueGrey800),
              _t(number, size: 11, bold: true),
            ],
          ),
        ],
      ),
      pw.SizedBox(height: 8),
      pw.Divider(color: _line, thickness: 1),
    ],
  );
}

/// Tables read right-to-left in Arabic: the first column is on the right.
/// (The PDF library does not mirror tables by itself.)
pw.Widget _table({
  pw.TableBorder? border,
  Map<int, pw.TableColumnWidth>? columnWidths,
  required List<pw.TableRow> children,
}) {
  if (!AppLanguage.isArabic) {
    return pw.Table(
      border: border,
      columnWidths: columnWidths,
      children: children,
    );
  }
  final n = children.fold<int>(
    0,
    (m, r) => r.children.length > m ? r.children.length : m,
  );
  return pw.Table(
    border: border,
    columnWidths: columnWidths == null
        ? null
        : {for (final e in columnWidths.entries) n - 1 - e.key: e.value},
    children: [
      for (final r in children)
        pw.TableRow(
          decoration: r.decoration,
          verticalAlignment: r.verticalAlignment,
          repeat: r.repeat,
          children: r.children.reversed.toList(),
        ),
    ],
  );
}

/// Sentence with values, e.g. _tm('Bill {no} on {date}', {...}).
pw.Widget _tm(
  String key,
  Map<String, Object?> args, {
  double size = 10,
  bool bold = false,
  PdfColor? color,
}) {
  if (!AppLanguage.isArabic) {
    return _t(tr(key, args), size: size, bold: bold, color: color);
  }
  final template = tr(key);
  final parts = <pw.Widget>[];
  var last = 0;
  for (final m in RegExp(r'\{(\w+)\}').allMatches(template)) {
    final words = template.substring(last, m.start).trim();
    if (words.isNotEmpty) {
      parts.add(_t(words, size: size, bold: bold, color: color));
    }
    parts.add(
      _t('${args[m.group(1)] ?? ''}', size: size, bold: bold, color: color),
    );
    last = m.end;
  }
  final rest = template.substring(last).trim();
  if (rest.isNotEmpty) {
    parts.add(_t(rest, size: size, bold: bold, color: color));
  }
  return pw.Wrap(spacing: 3, runSpacing: 2, children: parts);
}

/// label | value rows
pw.Widget _info(List<(String, Object)> rows) {
  return _table(
    columnWidths: const {0: pw.FixedColumnWidth(95), 1: pw.FlexColumnWidth()},
    children: [
      for (final (label, value) in rows)
        pw.TableRow(
          children: [
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              child: _t(tr(label), color: _grey),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              child: value is pw.Widget ? value : _t('$value'),
            ),
          ],
        ),
    ],
  );
}

pw.Widget _cancelledBox(pw.Widget? when, String? reason) => pw.Container(
  margin: const pw.EdgeInsets.only(top: 10),
  padding: const pw.EdgeInsets.all(8),
  decoration: pw.BoxDecoration(
    color: PdfColors.red50,
    border: pw.Border.all(color: PdfColors.red700),
  ),
  child: pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Wrap(
        spacing: 4,
        children: [
          _t(tr('CANCELLED'), bold: true, color: PdfColors.red800),
          ?when,
        ],
      ),
      if (reason != null && reason.isNotEmpty)
        _tm('Reason: {reason}', {'reason': reason}),
    ],
  ),
);

pw.Widget _watermark() => pw.FullPage(
  ignoreMargins: true,
  child: pw.Center(
    child: pw.Transform.rotate(
      angle: 0.5,
      child: pw.Text(
        tr('CANCELLED'),
        textDirection: _pageDirection,
        style: pw.TextStyle(
          fontSize: 72,
          fontWeight: pw.FontWeight.bold,
          color: PdfColors.red100,
          font: AppLanguage.isArabic ? _arBold : null,
        ),
      ),
    ),
  ),
);

pw.Widget _footer(String noteKey, [Map<String, Object?> args = const {}]) =>
    pw.Column(
      children: [
        pw.Divider(color: _line),
        pw.Wrap(
          spacing: 6,
          children: [
            _tm(
              'Printed on {date}',
              {'date': fmtDateTime(DateTime.now())},
              size: 7,
              color: _grey,
            ),
            _t('·', size: 7, color: _grey),
            _tm(noteKey, args, size: 7, color: _grey),
          ],
        ),
      ],
    );

// name and national ID on separate lines: an Arabic name and an English
// "ID 123" in one line would be mixed up by the right-to-left ordering
String _citizenName(DbRowPdf? c) => c == null ? '—' : '${c['full_name']}';

// ================================================================== receipt
Future<(Uint8List, String)> buildReceiptPdf(Object paymentId) async {
  final theme = await _loadTheme();
  final p = await _one('payments', paymentId);
  if (p == null) throw 'The payment was not found.';
  final results = await Future.wait<Object?>([
    _one('invoices', p['invoice_id']),
    _one('citizens', p['citizen_id'], 'full_name, national_id, phone'),
    _one('profiles', p['received_by'], 'full_name'),
    _one('profiles', p['cancelled_by'], 'full_name'),
    _letterhead(),
  ]);
  final inv = results[0] as DbRowPdf?;
  final citizen = results[1] as DbRowPdf?;
  final receiver = results[2] as DbRowPdf?;
  final canceller = results[3] as DbRowPdf?;
  final head = results[4] as _Letterhead;
  final cur = p['currency'];
  final cancelled = p['cancelled_at'] != null;
  final number = '${p['receipt_number'] ?? ''}';

  final method = [
    pretty('${p['payment_method'] ?? 'cash'}'),
    if (p['reference_number'] != null) 'ref. ${p['reference_number']}',
  ].join('  ·  ');

  final doc = pw.Document(theme: theme, title: 'Receipt $number');
  doc.addPage(
    pw.Page(
      pageTheme: pw.PageTheme(
        textDirection: _pageDirection,
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(28),
        theme: theme,
        buildBackground: cancelled ? (_) => _watermark() : null,
      ),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _header(head, 'PAYMENT RECEIPT', number),
          pw.SizedBox(height: 6),
          _info([
            ('Date', _dateTime(p['payment_date'])),
            ('Received from', _citizenName(citizen)),
            if (citizen?['national_id'] != null)
              ('National ID', '${citizen!['national_id']}'),
            if (inv != null)
              (
                'For bill',
                '${inv['invoice_number']}'
                    '${inv['description'] != null ? '  ·  ${inv['description']}' : ''}',
              ),
            ('Method', method),
            ('Received by', '${receiver?['full_name'] ?? '—'}'),
            if (p['notes'] != null) ('Notes', '${p['notes']}'),
          ]),
          pw.SizedBox(height: 12),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: cancelled ? PdfColors.grey100 : PdfColors.green50,
              border: pw.Border.all(
                color: cancelled ? PdfColors.grey500 : PdfColors.green700,
              ),
            ),
            child: pw.Column(
              children: [
                _t(tr('Amount received'), color: _grey),
                _t(_money(p['amount'], cur), size: 22, bold: true),
              ],
            ),
          ),
          if (cancelled)
            _cancelledBox(
              _tm(canceller != null ? 'on {date} by {who}' : 'on {date}', {
                'date': _dateTime(p['cancelled_at']),
                'who': canceller?['full_name'],
              }),
              p['cancel_reason'] as String?,
            ),
          if (inv != null) ...[
            pw.SizedBox(height: 12),
            _tm(
              'Bill {no} on {date}',
              {'no': inv['invoice_number'], 'date': fmtDate(DateTime.now())},
              bold: true,
              size: 9,
            ),
            pw.SizedBox(height: 2),
            _tm('Total {total} · paid {paid} · left {left}', {
              'total': _money(inv['total_amount'], cur),
              'paid': _money(inv['paid_amount'], cur),
              'left': _money(
                asNum(inv['total_amount']) - asNum(inv['paid_amount']),
                cur,
              ),
            }, size: 9),
          ],
          pw.Spacer(),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [_signature('Cashier signature'), _signature('Stamp')],
          ),
          pw.SizedBox(height: 10),
          _footer('Keep this receipt as proof of payment.'),
        ],
      ),
    ),
  );
  return (await doc.save(), 'receipt-$number.pdf');
}

pw.Widget _signature(String label) => pw.Column(
  children: [
    pw.SizedBox(height: 28),
    pw.Container(width: 120, height: 0.8, color: _line),
    pw.SizedBox(height: 2),
    _t(tr(label), size: 8, color: _grey),
  ],
);

// ================================================================== bill
Future<(Uint8List, String)> buildBillPdf(Object invoiceId) async {
  final theme = await _loadTheme();
  final inv = await _one('invoices', invoiceId);
  if (inv == null) throw 'The bill was not found.';
  final results = await Future.wait<Object?>([
    _c
        .from('invoice_items')
        .select()
        .eq('invoice_id', invoiceId)
        .order('created_at'),
    _c
        .from('payments')
        .select()
        .eq('invoice_id', invoiceId)
        .order('payment_date'),
    _one(
      'citizens',
      inv['citizen_id'],
      'full_name, national_id, phone, address',
    ),
    _one(
      'annual_fees',
      inv['annual_fee_id'],
      'fee_name, fiscal_year, fee_month',
    ),
    _one('rental_contracts', inv['rental_contract_id'], 'contract_number'),
    _letterhead(),
  ]);
  final items = results[0] as List;
  final pays = results[1] as List;
  final citizen = results[2] as DbRowPdf?;
  final fee = results[3] as DbRowPdf?;
  final rent = results[4] as DbRowPdf?;
  final head = results[5] as _Letterhead;
  final cur = inv['currency'];
  final cancelled = inv['status'] == 'cancelled';
  final number = '${inv['invoice_number']}';
  final left = asNum(inv['total_amount']) - asNum(inv['paid_amount']);

  pw.Widget cell(
    String s, {
    bool bold = false,
    bool right = false,
    PdfColor? color,
  }) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    child: _t(
      bold ? tr(s) : s,
      bold: bold,
      color: color,
      align: right == !AppLanguage.isArabic
          ? pw.TextAlign.right
          : pw.TextAlign.left,
    ),
  );

  pw.Widget totalRow(String label, String value, {bool bold = false}) => pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      _t(tr(label), bold: bold),
      _t(value, bold: bold),
    ],
  );

  final doc = pw.Document(theme: theme, title: 'Bill $number');
  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        textDirection: _pageDirection,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        theme: theme,
        buildBackground: cancelled ? (_) => _watermark() : null,
      ),
      header: (ctx) => ctx.pageNumber == 1
          ? _header(head, 'BILL', number)
          : _tm('Bill {no} (continued)', {'no': number}, size: 8, color: _grey),
      footer: (ctx) => _footer(
        'Page {p} of {n} · Please bring this bill when you pay.',
        {'p': ctx.pageNumber, 'n': ctx.pagesCount},
      ),
      build: (_) => [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: _info([
                ('Billed to', _citizenName(citizen)),
                if (citizen?['national_id'] != null)
                  ('National ID', '${citizen!['national_id']}'),
                if (citizen?['phone'] != null)
                  ('Phone', formatPhone(citizen!['phone'])),
                if (citizen?['address'] != null)
                  ('Address', '${citizen!['address']}'),
              ]),
            ),
            pw.SizedBox(width: 16),
            pw.Expanded(
              child: _info([
                ('Bill date', _date(inv['invoice_date'])),
                ('Due date', _date(inv['due_date'])),
                if (fee != null)
                  ('For', _tm('Yearly fee: {fee}', {'fee': feeTitle(fee)})),
                if (rent != null)
                  (
                    'For',
                    _tm('Rent, contract {no}', {'no': rent['contract_number']}),
                  ),
                ('Status', pretty('${inv['status'] ?? ''}')),
              ]),
            ),
          ],
        ),
        if (inv['description'] != null) ...[
          pw.SizedBox(height: 6),
          _t('${inv['description']}'),
        ],
        if (cancelled) _cancelledBox(null, inv['cancel_reason'] as String?),
        pw.SizedBox(height: 14),
        _table(
          border: const pw.TableBorder(
            horizontalInside: pw.BorderSide(color: _line, width: 0.5),
            bottom: pw.BorderSide(color: _line),
          ),
          columnWidths: const {
            0: pw.FlexColumnWidth(5),
            1: pw.FlexColumnWidth(1.2),
            2: pw.FlexColumnWidth(2),
            3: pw.FlexColumnWidth(2),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey200),
              children: [
                cell('Description', bold: true),
                cell('Qty', bold: true, right: true),
                cell('Unit price', bold: true, right: true),
                cell('Total', bold: true, right: true),
              ],
            ),
            for (final it in items)
              pw.TableRow(
                children: [
                  cell('${it['description'] ?? ''}'),
                  cell(groupDigits(asNum(it['quantity'])), right: true),
                  cell(_money(it['unit_price'], cur), right: true),
                  cell(_money(it['total_price'], cur), right: true),
                ],
              ),
            if (items.isEmpty)
              pw.TableRow(
                children: [
                  cell('${inv['description'] ?? tr('Amount due')}'),
                  cell('1', right: true),
                  cell(_money(inv['subtotal'], cur), right: true),
                  cell(_money(inv['subtotal'], cur), right: true),
                ],
              ),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.SizedBox(
            width: 230,
            child: pw.Column(
              children: [
                totalRow('Subtotal', _money(inv['subtotal'], cur)),
                if (asNum(inv['discount']) > 0)
                  totalRow('Discount', '- ${_money(inv['discount'], cur)}'),
                pw.Divider(color: _line),
                totalRow('Total', _money(inv['total_amount'], cur), bold: true),
                totalRow('Paid', _money(inv['paid_amount'], cur)),
                pw.Divider(color: _line),
                totalRow(
                  'Left to pay',
                  cancelled ? '—' : _money(left, cur),
                  bold: true,
                ),
              ],
            ),
          ),
        ),
        if (pays.isNotEmpty) ...[
          pw.SizedBox(height: 18),
          _t(tr('Payments'), bold: true, size: 11),
          pw.SizedBox(height: 4),
          _table(
            border: const pw.TableBorder(
              horizontalInside: pw.BorderSide(color: _line, width: 0.5),
            ),
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  cell('Receipt', bold: true),
                  cell('Date', bold: true),
                  cell('Method', bold: true),
                  cell('Amount', bold: true, right: true),
                ],
              ),
              for (final p in pays)
                pw.TableRow(
                  children: [
                    cell(
                      '${p['receipt_number']}'
                      '${p['cancelled_at'] != null && !AppLanguage.isArabic ? '  (cancelled)' : ''}',
                      color: p['cancelled_at'] != null
                          ? PdfColors.red700
                          : null,
                    ),
                    cell(_dateTime(p['payment_date'])),
                    cell(pretty('${p['payment_method'] ?? ''}')),
                    cell(_money(p['amount'], cur), right: true),
                  ],
                ),
            ],
          ),
        ],
      ],
    ),
  );
  return (await doc.save(), 'bill-$number.pdf');
}

// ================================================================== statement
Future<(Uint8List, String)> buildStatementPdf(Object citizenId) async {
  final theme = await _loadTheme();
  final results = await Future.wait<Object?>([
    _one('citizens', citizenId, 'full_name, national_id, phone, address'),
    CitizenAccount.load(citizenId),
    _letterhead(),
  ]);
  final citizen = results[0] as DbRowPdf?;
  final a = results[1] as CitizenAccount;
  final head = results[2] as _Letterhead;
  if (citizen == null) throw 'The citizen was not found.';
  final billNo = {for (final b in a.bills) b['id']: b['invoice_number']};

  pw.Widget cell(
    String s, {
    bool bold = false,
    bool right = false,
    PdfColor? color,
  }) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
    child: _t(
      bold ? tr(s) : s,
      size: 8.5,
      bold: bold,
      color: color,
      align: right == !AppLanguage.isArabic
          ? pw.TextAlign.right
          : pw.TextAlign.left,
    ),
  );
  pw.TableRow headRow(List<String> titles, Set<int> right) => pw.TableRow(
    decoration: const pw.BoxDecoration(color: PdfColors.grey200),
    children: [
      for (var i = 0; i < titles.length; i++)
        cell(titles[i], bold: true, right: right.contains(i)),
    ],
  );
  const border = pw.TableBorder(
    horizontalInside: pw.BorderSide(color: _line, width: 0.5),
    bottom: pw.BorderSide(color: _line),
  );

  final doc = pw.Document(
    theme: theme,
    title: 'Statement ${citizen['full_name']}',
  );
  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        textDirection: _pageDirection,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        theme: theme,
      ),
      header: (ctx) => ctx.pageNumber == 1
          ? _header(head, 'ACCOUNT STATEMENT', fmtDate(DateTime.now()))
          : _t(tr('Account statement (continued)'), size: 8, color: _grey),
      footer: (ctx) => _footer('Page {p} of {n}', {
        'p': ctx.pageNumber,
        'n': ctx.pagesCount,
      }),
      build: (_) => [
        _info([
          ('Citizen', _citizenName(citizen)),
          if (citizen['national_id'] != null)
            ('National ID', '${citizen['national_id']}'),
          if (citizen['phone'] != null)
            ('Phone', formatPhone(citizen['phone'])),
          if (citizen['address'] != null) ('Address', '${citizen['address']}'),
        ]),
        pw.SizedBox(height: 12),
        if (a.totals.isEmpty)
          _t(tr('No bills or fees.'), color: _grey)
        else
          for (final e in a.totals.entries)
            pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 6),
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: _line)),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  _tm(
                    'OWES {amount}',
                    {'amount': _money(e.value.owed, e.key)},
                    bold: true,
                    size: 12,
                  ),
                  _tm('Overdue {amount}', {
                    'amount': _money(e.value.overdue, e.key),
                  }),
                  _tm('Billed {amount}', {
                    'amount': _money(e.value.billed, e.key),
                  }),
                  _tm('Paid {amount}', {'amount': _money(e.value.paid, e.key)}),
                  if (e.value.notBilled > 0)
                    _tm('Fees not billed {amount}', {
                      'amount': _money(e.value.notBilled, e.key),
                    }),
                ],
              ),
            ),
        pw.SizedBox(height: 12),
        _t(tr('Bills'), bold: true, size: 11),
        pw.SizedBox(height: 4),
        _table(
          border: border,
          columnWidths: const {
            0: pw.FlexColumnWidth(2.4),
            1: pw.FlexColumnWidth(1.6),
            2: pw.FlexColumnWidth(3),
            3: pw.FlexColumnWidth(1.6),
            4: pw.FlexColumnWidth(1.6),
            5: pw.FlexColumnWidth(1.6),
            6: pw.FlexColumnWidth(1.7),
          },
          children: [
            headRow(
              [
                'Bill',
                'Date',
                'Description',
                'Total',
                'Paid',
                'Left',
                'Status',
              ],
              {3, 4, 5},
            ),
            for (final b in a.bills)
              pw.TableRow(
                children: [
                  cell('${b['invoice_number']}'),
                  cell(_date(b['invoice_date'])),
                  cell('${b['description'] ?? ''}'),
                  cell(_money(b['total_amount'], b['currency']), right: true),
                  cell(_money(b['paid_amount'], b['currency']), right: true),
                  cell(
                    b['status'] == 'cancelled'
                        ? '—'
                        : _money(
                            asNum(b['total_amount']) - asNum(b['paid_amount']),
                            b['currency'],
                          ),
                    right: true,
                  ),
                  cell(
                    pretty('${b['status'] ?? ''}'),
                    color: b['status'] == 'cancelled' ? PdfColors.red700 : null,
                  ),
                ],
              ),
          ],
        ),
        if (a.unbilledFees.isNotEmpty) ...[
          pw.SizedBox(height: 12),
          _t(tr('Fees not billed yet'), bold: true, size: 11),
          pw.SizedBox(height: 4),
          _table(
            border: border,
            children: [
              headRow(['Fee', 'Year', 'Due date', 'Left'], {3}),
              for (final f in a.unbilledFees)
                pw.TableRow(
                  children: [
                    cell('${f['fee_name']}'),
                    cell(
                      f['fee_month'] == null
                          ? '${f['fiscal_year']}'
                          : '${f['fee_month']}/${f['fiscal_year']}',
                    ),
                    cell(_date(f['due_date'])),
                    cell(
                      _money(
                        asNum(f['amount']) - asNum(f['paid_amount']),
                        f['currency'],
                      ),
                      right: true,
                    ),
                  ],
                ),
            ],
          ),
        ],
        pw.SizedBox(height: 12),
        _t(tr('Payments'), bold: true, size: 11),
        pw.SizedBox(height: 4),
        _table(
          border: border,
          children: [
            headRow(['Receipt', 'Date', 'Bill', 'Method', 'Amount'], {4}),
            for (final p in a.payments)
              pw.TableRow(
                children: [
                  cell(
                    '${p['receipt_number']}'
                    '${p['cancelled_at'] != null && !AppLanguage.isArabic ? ' (cancelled)' : ''}',
                    color: p['cancelled_at'] != null ? PdfColors.red700 : null,
                  ),
                  cell(_dateTime(p['payment_date'])),
                  cell('${billNo[p['invoice_id']] ?? '—'}'),
                  cell(pretty('${p['payment_method'] ?? ''}')),
                  cell(_money(p['amount'], p['currency']), right: true),
                ],
              ),
          ],
        ),
      ],
    ),
  );
  final safe = '${citizen['national_id'] ?? citizenId}'.replaceAll(
    RegExp(r'[^A-Za-z0-9-]'),
    '',
  );
  return (await doc.save(), 'statement-$safe.pdf');
}

// ================================================================== UI
/// Opens the browser's print window with the PDF.
Future<void> printPdf(
  BuildContext context,
  Future<(Uint8List, String)> Function() build,
) async {
  try {
    final (bytes, name) = await build();
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: name);
  } catch (e) {
    if (context.mounted) _error(context, e);
  }
}

/// Saves the PDF as a file (downloads it in the browser).
Future<void> downloadPdf(
  BuildContext context,
  Future<(Uint8List, String)> Function() build,
) async {
  try {
    final (bytes, name) = await build();
    await Printing.sharePdf(bytes: bytes, filename: name);
  } catch (e) {
    if (context.mounted) _error(context, e);
  }
}

void _error(BuildContext context, Object e) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        tr('Could not make the PDF: {error}', {
          'error': CrudService.friendlyError(e),
        }),
      ),
    ),
  );
}
