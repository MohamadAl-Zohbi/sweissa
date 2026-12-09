import 'dart:typed_data';

import 'package:flutter/material.dart'
    show BuildContext, Localizations, ScaffoldMessenger, SnackBar, Text;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/app_localizations.dart';
import 'money_service.dart';
import 'my_money_page.dart' show statusText;

/// The citizen's own copies, as PDF, in the app's language:
///   * a payment receipt (A5)
///   * a bill (A4)
///   * an account statement: totals, bills, fees not billed, payments (A4)
/// Same layouts as the municipality's documents (admin app,
/// finance_pdf.dart) without staff names and signature lines: each says it
/// is an electronic copy. Everything comes from what the citizen may read
/// (his own money rows, his record, the municipality settings).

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

// ------------------------------------------------------------------ values
final _arabic = RegExp(r'[؀-ۿݐ-ݿﭐ-﷿ﹰ-﻿]');
const _grey = PdfColors.grey700;
const _line = PdfColors.grey400;

num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;

String _money(Object? amount, Object? currency) {
  final v = _n(amount);
  final whole = v == v.roundToDouble();
  final s = whole ? v.round().toString() : v.toStringAsFixed(2);
  final parts = s.split('.');
  final digits = parts[0].replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  return '$digits${parts.length > 1 ? '.${parts[1]}' : ''} ${currency ?? 'USD'}';
}

String _date(Object? v, {bool time = false}) {
  final d = v == null ? null : DateTime.tryParse('$v')?.toLocal();
  if (d == null) return '—';
  String two(int x) => '$x'.padLeft(2, '0');
  final day = '${d.year}-${two(d.month)}-${two(d.day)}';
  return time ? '$day ${two(d.hour)}:${two(d.minute)}' : day;
}

String _now({bool time = false}) =>
    _date(DateTime.now().toIso8601String(), time: time);

String _method(AppLocalizations t, Object? m) => switch ('${m ?? 'cash'}') {
  'cash' => t.methodCash,
  'bank_transfer' => t.methodBank,
  'check' => t.methodCheck,
  'card' => t.methodCard,
  _ => t.methodOther,
};

DbRow _row(Object? v) => v is Map ? Map<String, dynamic>.from(v) : const {};

/// The citizen's record (name, national ID) and the municipality settings
/// with its logo: the same for every document.
Future<(DbRow, DbRow, pw.ImageProvider?)> _common() async {
  final r = await Future.wait<Object?>([
    _c.rpc('my_citizen_record'),
    _c.from('municipality_settings').select().limit(1),
  ]);
  final rec = r[0];
  final me = rec is List && rec.isNotEmpty ? _row(rec.first) : _row(rec);
  final setRows = r[1] as List;
  final s = setRows.isEmpty ? const <String, dynamic>{} : _row(setRows.first);
  pw.ImageProvider? logo;
  final url = s['logo_url'];
  if (url is String && url.startsWith('http')) {
    try {
      logo = await networkImage(url);
    } catch (_) {}
  }
  return (me, s, logo);
}

// ------------------------------------------------------------------ layout
/// Builds the pieces of a document in one language.
class _Doc {
  final AppLocalizations l;
  final bool rtl; // Arabic page
  _Doc(this.l, this.rtl);

  pw.TextDirection get dir => rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;

  /// Text in its own direction (Arabic text uses the Arabic font as the
  /// main font: only then are the letters joined and ordered right-to-left).
  pw.Widget t(
    String s, {
    double size = 10,
    bool bold = false,
    PdfColor? color,
    pw.TextAlign? align,
  }) {
    final ar = _arabic.hasMatch(s);
    return pw.Text(
      s,
      textDirection: ar ? pw.TextDirection.rtl : pw.TextDirection.ltr,
      textAlign: align ?? (rtl ? pw.TextAlign.right : pw.TextAlign.left),
      style: pw.TextStyle(
        fontSize: size,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: color,
        font: ar ? (bold ? _arBold : _ar) : null,
        fontBold: ar ? _arBold : null,
        fontFallback: ar ? [bold ? _latinBold : _latin] : const [],
      ),
    );
  }

  /// Words and a value side by side, each in its own direction (inside one
  /// Arabic sentence a date or an English value would be mixed up).
  pw.Widget pair(
    String words,
    String value, {
    double size = 10,
    bool bold = false,
    PdfColor? color,
  }) => pw.Wrap(
    spacing: 4,
    children: [
      t(words, size: size, bold: bold, color: color),
      t(value, size: size, bold: bold, color: color),
    ],
  );

  /// A table whose first column is on the right in Arabic (the PDF library
  /// does not mirror tables by itself).
  pw.Widget table({
    required List<List<pw.Widget>> rows,
    List<double>? widths,
    bool header = true,
    bool lines = true,
  }) {
    List<T> o<T>(List<T> x) => rtl ? x.reversed.toList() : x;
    return pw.Table(
      border: lines
          ? const pw.TableBorder(
              horizontalInside: pw.BorderSide(color: _line, width: 0.5),
              bottom: pw.BorderSide(color: _line),
            )
          : null,
      columnWidths: widths == null
          ? null
          : {for (final (i, w) in o(widths).indexed) i: pw.FlexColumnWidth(w)},
      children: [
        for (final (i, r) in rows.indexed)
          pw.TableRow(
            decoration: header && i == 0
                ? const pw.BoxDecoration(color: PdfColors.grey200)
                : null,
            children: o(r),
          ),
      ],
    );
  }

  /// One table cell; [end] = numbers, at the far side (right in English,
  /// left in Arabic).
  pw.Widget cell(
    String s, {
    bool bold = false,
    bool end = false,
    PdfColor? color,
    double size = 9,
  }) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    child: t(
      s,
      size: size,
      bold: bold,
      color: color,
      align: end == !rtl ? pw.TextAlign.right : pw.TextAlign.left,
    ),
  );

  List<pw.Widget> head(List<String> titles, Set<int> end) => [
    for (final (i, s) in titles.indexed)
      cell(s, bold: true, end: end.contains(i)),
  ];

  /// label | value rows
  pw.Widget info(List<(String, String)> rows) => table(
    header: false,
    lines: false,
    widths: const [1, 2.4],
    rows: [
      for (final (label, value) in rows)
        [
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            child: t(label, color: _grey),
          ),
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            child: t(value),
          ),
        ],
    ],
  );

  pw.Widget letterhead(
    DbRow s,
    pw.ImageProvider? logo,
    String title,
    String number,
  ) {
    final contact = [
      s['address'],
      s['phone'],
      s['email'],
    ].where((v) => v != null && '$v'.trim().isNotEmpty).map((v) => '$v');
    return pw.Column(
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            if (logo != null) ...[
              pw.SizedBox(width: 46, height: 46, child: pw.Image(logo)),
              pw.SizedBox(width: 10),
            ],
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  t('${s['municipality_name'] ?? ''}', size: 14, bold: true),
                  pw.Wrap(
                    spacing: 10,
                    children: [
                      for (final part in contact)
                        t(part, size: 8, color: _grey),
                    ],
                  ),
                ],
              ),
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                t(title, size: 13, bold: true, color: PdfColors.blueGrey800),
                t(number, size: 11, bold: true),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Divider(color: _line, thickness: 1),
        pw.SizedBox(height: 6),
      ],
    );
  }

  /// "Electronic copy ... printed on the date" (+ the page number).
  pw.Widget footer({int? page, int? pages}) {
    final note = l.receiptCopyNote('\u0000').split('\u0000');
    return pw.Column(
      children: [
        pw.Divider(color: _line),
        pw.Wrap(
          spacing: 3,
          children: [
            for (final (i, part) in note.indexed) ...[
              if (i > 0) t(_now(time: true), size: 7, color: _grey),
              if (part.trim().isNotEmpty) t(part.trim(), size: 7, color: _grey),
            ],
            if (page != null && pages != null && pages > 1) ...[
              t('·', size: 7, color: _grey),
              t(l.pageOf(page, pages), size: 7, color: _grey),
            ],
          ],
        ),
      ],
    );
  }

  pw.Widget stamp(String text) => pw.FullPage(
    ignoreMargins: true,
    child: pw.Center(
      child: pw.Transform.rotate(
        angle: 0.5,
        child: pw.Opacity(
          opacity: 0.25,
          child: t(
            text,
            size: 80,
            bold: true,
            color: PdfColors.red700,
            align: pw.TextAlign.center,
          ),
        ),
      ),
    ),
  );

  pw.Widget cancelledBox(
    String title,
    Object? when,
    Object? reason,
  ) => pw.Container(
    width: double.infinity,
    margin: const pw.EdgeInsets.only(top: 10),
    padding: const pw.EdgeInsets.all(8),
    decoration: pw.BoxDecoration(
      color: PdfColors.red50,
      border: pw.Border.all(color: PdfColors.red700),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        when == null
            ? t(title, bold: true, color: PdfColors.red800)
            : pair(
                title,
                _date(when, time: true),
                bold: true,
                color: PdfColors.red800,
              ),
        // label and reason apart: the reason may be English
        if ('${reason ?? ''}'.isNotEmpty) pair('${l.cancelReason}:', '$reason'),
      ],
    ),
  );

  pw.PageTheme page(
    pw.ThemeData theme,
    PdfPageFormat format, {
    bool cancelled = false,
  }) => pw.PageTheme(
    textDirection: dir,
    pageFormat: format,
    margin: pw.EdgeInsets.all(format == PdfPageFormat.a5 ? 28 : 36),
    theme: theme,
    // see-through stamp ON TOP of the page, so boxes cannot hide it
    buildForeground: cancelled ? (_) => stamp(l.cancelledStamp) : null,
  );
}

// ================================================================== receipt
Future<(Uint8List, String)> buildReceiptPdf(
  DbRow p,
  AppLocalizations l,
  bool arabic,
) async {
  final theme = await _loadTheme();
  final r = await Future.wait<Object?>([
    p['invoice_id'] == null
        ? Future.value(null)
        : _c.from('invoices').select().eq('id', p['invoice_id']).maybeSingle(),
    _common(),
  ]);
  final inv = r[0] as DbRow?;
  final (me, s, logo) = r[1] as (DbRow, DbRow, pw.ImageProvider?);
  final d = _Doc(l, arabic);
  final cur = p['currency'];
  final cancelled = p['cancelled_at'] != null;
  final number = '${p['receipt_number'] ?? ''}';

  final doc = pw.Document(theme: theme, title: '${l.receiptTitle} $number');
  doc.addPage(
    pw.Page(
      pageTheme: d.page(theme, PdfPageFormat.a5, cancelled: cancelled),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          d.letterhead(s, logo, l.receiptTitle, number),
          d.info([
            (l.paymentDate, _date(p['payment_date'], time: true)),
            (l.receivedFrom, '${me['full_name'] ?? '—'}'),
            if (me['national_id'] != null)
              (l.nationalId, '${me['national_id']}'),
            if (inv != null)
              (
                l.forBill,
                '${inv['invoice_number']}'
                    '${inv['description'] != null ? '  ·  ${inv['description']}' : ''}',
              ),
            (l.paymentMethod, _method(l, p['payment_method'])),
            if (p['reference_number'] != null)
              (l.reference, '${p['reference_number']}'),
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
                d.t(l.amountReceived, color: _grey, align: pw.TextAlign.center),
                d.t(
                  _money(p['amount'], cur),
                  size: 22,
                  bold: true,
                  align: pw.TextAlign.center,
                ),
              ],
            ),
          ),
          if (cancelled)
            d.cancelledBox(
              l.paymentCancelled,
              p['cancelled_at'],
              p['cancel_reason'],
            ),
          if (inv != null) ...[
            pw.SizedBox(height: 12),
            d.pair(l.billToday, _now(), bold: true, size: 9),
            pw.SizedBox(height: 2),
            d.info([
              (l.total, _money(inv['total_amount'], cur)),
              (l.alreadyPaid, _money(inv['paid_amount'], cur)),
              (
                l.leftToPay,
                _money(_n(inv['total_amount']) - _n(inv['paid_amount']), cur),
              ),
            ]),
          ],
          pw.Spacer(),
          d.footer(),
        ],
      ),
    ),
  );
  return (await doc.save(), 'receipt-$number.pdf');
}

// ================================================================== bill
Future<(Uint8List, String)> buildBillPdf(
  DbRow inv,
  AppLocalizations l,
  bool arabic,
) async {
  final theme = await _loadTheme();
  final r = await Future.wait<Object?>([
    MyMoney.billDetails(inv['id']),
    _common(),
  ]);
  final (items, pays) = r[0] as (List<DbRow>, List<DbRow>);
  final (me, s, logo) = r[1] as (DbRow, DbRow, pw.ImageProvider?);
  final d = _Doc(l, arabic);
  final cur = inv['currency'];
  final cancelled = inv['status'] == 'cancelled';
  final number = '${inv['invoice_number'] ?? ''}';
  final left = _n(inv['total_amount']) - _n(inv['paid_amount']);
  final payments = [...pays]
    ..sort((a, b) => '${a['payment_date']}'.compareTo('${b['payment_date']}'));

  pw.Widget totalRow(String label, String value, {bool bold = false}) => pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      d.t(label, bold: bold),
      d.t(value, bold: bold),
    ],
  );

  final doc = pw.Document(theme: theme, title: '${l.billTitle} $number');
  doc.addPage(
    pw.MultiPage(
      pageTheme: d.page(theme, PdfPageFormat.a4, cancelled: cancelled),
      header: (ctx) => ctx.pageNumber == 1
          ? d.letterhead(s, logo, l.billTitle, number)
          : d.pair(l.billTitle, number, size: 8, color: _grey),
      footer: (ctx) => d.footer(page: ctx.pageNumber, pages: ctx.pagesCount),
      build: (_) => [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: d.info([
                (l.billedTo, '${me['full_name'] ?? '—'}'),
                if (me['national_id'] != null)
                  (l.nationalId, '${me['national_id']}'),
              ]),
            ),
            pw.SizedBox(width: 16),
            pw.Expanded(
              child: d.info([
                (l.billDate, _date(inv['invoice_date'])),
                (l.dueDate, _date(inv['due_date'])),
                (l.colStatus, statusText(l, inv['status'])),
              ]),
            ),
          ],
        ),
        if ('${inv['description'] ?? ''}'.isNotEmpty) ...[
          pw.SizedBox(height: 6),
          d.t('${inv['description']}', bold: true),
        ],
        if (cancelled)
          d.cancelledBox(l.statusCancelled, null, inv['cancel_reason']),
        pw.SizedBox(height: 14),
        d.table(
          widths: const [5, 1.2, 2, 2],
          rows: [
            d.head(
              [l.colDescription, l.colQty, l.colUnitPrice, l.total],
              {1, 2, 3},
            ),
            for (final it in items)
              [
                d.cell('${it['description'] ?? ''}'),
                d.cell('${_n(it['quantity'])}', end: true),
                d.cell(_money(it['unit_price'], cur), end: true),
                d.cell(_money(it['total_price'], cur), end: true),
              ],
            if (items.isEmpty)
              [
                d.cell('${inv['description'] ?? ''}'),
                d.cell('1', end: true),
                d.cell(_money(inv['subtotal'], cur), end: true),
                d.cell(_money(inv['subtotal'], cur), end: true),
              ],
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Align(
          alignment: arabic
              ? pw.Alignment.centerLeft
              : pw.Alignment.centerRight,
          child: pw.SizedBox(
            width: 230,
            child: pw.Column(
              children: [
                totalRow(l.subtotal, _money(inv['subtotal'], cur)),
                if (_n(inv['discount']) > 0)
                  totalRow(l.discount, '- ${_money(inv['discount'], cur)}'),
                pw.Divider(color: _line),
                totalRow(l.total, _money(inv['total_amount'], cur), bold: true),
                totalRow(l.alreadyPaid, _money(inv['paid_amount'], cur)),
                pw.Divider(color: _line),
                totalRow(
                  l.leftToPay,
                  cancelled ? '—' : _money(left, cur),
                  bold: true,
                ),
              ],
            ),
          ),
        ),
        if (payments.isNotEmpty) ...[
          pw.SizedBox(height: 18),
          d.t(l.myPayments, bold: true, size: 11),
          pw.SizedBox(height: 4),
          d.table(
            widths: const [2.6, 2.4, 2, 2],
            rows: [
              d.head([l.receipt, l.colDate, l.paymentMethod, l.colAmount], {3}),
              for (final p in payments) _paymentCells(d, p, withBill: null),
            ],
          ),
        ],
      ],
    ),
  );
  return (await doc.save(), 'bill-$number.pdf');
}

/// receipt | date | (bill) | method | amount; a cancelled payment in red.
List<pw.Widget> _paymentCells(_Doc d, DbRow p, {required String? withBill}) {
  final cancelled = p['cancelled_at'] != null;
  final red = cancelled ? PdfColors.red700 : null;
  return [
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        d.cell('${p['receipt_number'] ?? ''}', color: red),
        if (cancelled) d.cell(d.l.statusCancelled, color: red, size: 7.5),
      ],
    ),
    d.cell(_date(p['payment_date'], time: true)),
    ?(withBill == null ? null : d.cell(withBill)),
    d.cell(_method(d.l, p['payment_method'])),
    d.cell(_money(p['amount'], p['currency']), end: true, color: red),
  ];
}

// ================================================================== statement
Future<(Uint8List, String)> buildStatementPdf(
  AppLocalizations l,
  bool arabic,
) async {
  final theme = await _loadTheme();
  final r = await Future.wait<Object?>([MyMoney.load(), _common()]);
  final m = r[0] as MyMoney;
  final (me, s, logo) = r[1] as (DbRow, DbRow, pw.ImageProvider?);
  if (m.blocked != null) throw StateError('not a verified citizen');
  final d = _Doc(l, arabic);
  final billNo = {for (final b in m.bills) b['id']: b['invoice_number']};
  final unbilled = m.unbilledFees;

  pw.Widget amount(String label, String value, {bool big = false}) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      d.t(label, size: 8, color: _grey),
      d.t(value, size: big ? 13 : 10, bold: big),
    ],
  );

  final doc = pw.Document(theme: theme, title: l.statementTitle);
  doc.addPage(
    pw.MultiPage(
      pageTheme: d.page(theme, PdfPageFormat.a4),
      header: (ctx) => ctx.pageNumber == 1
          ? d.letterhead(s, logo, l.statementTitle, _now())
          : d.t(l.statementTitle, size: 8, color: _grey),
      footer: (ctx) => d.footer(page: ctx.pageNumber, pages: ctx.pagesCount),
      build: (_) => [
        d.info([
          (l.accountOf, '${me['full_name'] ?? '—'}'),
          if (me['national_id'] != null) (l.nationalId, '${me['national_id']}'),
        ]),
        pw.SizedBox(height: 10),
        if (m.totals.isEmpty)
          d.t(l.nothingOwed, color: _grey)
        else
          // one box per currency (USD and LBP are never added together)
          for (final e in m.totals.entries)
            pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 6),
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: _line)),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  amount(l.stillToPay, _money(e.value.owed, e.key), big: true),
                  amount(l.overdue, _money(e.value.overdue, e.key)),
                  amount(l.billedTotal, _money(e.value.billed, e.key)),
                  amount(l.alreadyPaid, _money(e.value.paid, e.key)),
                ],
              ),
            ),
        pw.SizedBox(height: 12),
        d.t(l.myBills, bold: true, size: 11),
        pw.SizedBox(height: 4),
        if (m.bills.isEmpty)
          d.t(l.noBills, color: _grey)
        else
          d.table(
            widths: const [2.2, 1.7, 3, 1.7, 1.7, 1.7, 1.6],
            rows: [
              d.head(
                [
                  l.colBill,
                  l.colDate,
                  l.colDescription,
                  l.total,
                  l.alreadyPaid,
                  l.colLeft,
                  l.colStatus,
                ],
                {3, 4, 5},
              ),
              for (final b in m.bills)
                [
                  d.cell('${b['invoice_number'] ?? ''}', size: 8.5),
                  d.cell(_date(b['invoice_date']), size: 8.5),
                  d.cell('${b['description'] ?? ''}', size: 8.5),
                  d.cell(
                    _money(b['total_amount'], b['currency']),
                    end: true,
                    size: 8.5,
                  ),
                  d.cell(
                    _money(b['paid_amount'], b['currency']),
                    end: true,
                    size: 8.5,
                  ),
                  d.cell(
                    b['status'] == 'cancelled'
                        ? '—'
                        : _money(
                            _n(b['total_amount']) - _n(b['paid_amount']),
                            b['currency'],
                          ),
                    end: true,
                    size: 8.5,
                  ),
                  d.cell(
                    statusText(l, b['status']),
                    size: 8.5,
                    color: b['status'] == 'cancelled' ? PdfColors.red700 : null,
                  ),
                ],
            ],
          ),
        if (unbilled.isNotEmpty) ...[
          pw.SizedBox(height: 12),
          d.t(l.feesNotBilled, bold: true, size: 11),
          pw.SizedBox(height: 4),
          d.table(
            widths: const [4, 1.6, 1.8, 2],
            rows: [
              d.head([l.colFee, l.colPeriod, l.dueDate, l.colLeft], {3}),
              for (final f in unbilled)
                [
                  d.cell('${f['fee_name'] ?? ''}'),
                  d.cell(
                    f['fee_month'] == null
                        ? '${f['fiscal_year']}'
                        : '${f['fiscal_year']}-${'${f['fee_month']}'.padLeft(2, '0')}',
                  ),
                  d.cell(_date(f['due_date'])),
                  d.cell(
                    _money(
                      _n(f['amount']) - _n(f['paid_amount']),
                      f['currency'],
                    ),
                    end: true,
                  ),
                ],
            ],
          ),
        ],
        pw.SizedBox(height: 12),
        d.t(l.myPayments, bold: true, size: 11),
        pw.SizedBox(height: 4),
        if (m.payments.isEmpty)
          d.t(l.noPayments, color: _grey)
        else
          d.table(
            widths: const [2.4, 2.4, 1.8, 1.8, 2],
            rows: [
              d.head(
                [l.receipt, l.colDate, l.colBill, l.paymentMethod, l.colAmount],
                {4},
              ),
              for (final p in m.payments)
                _paymentCells(
                  d,
                  p,
                  withBill: '${billNo[p['invoice_id']] ?? '—'}',
                ),
            ],
          ),
      ],
    ),
  );
  final safe = '${me['national_id'] ?? 'me'}'.replaceAll(
    RegExp(r'[^A-Za-z0-9-]'),
    '',
  );
  return (await doc.save(), 'statement-$safe-${_now()}.pdf');
}

// ================================================================== UI
/// Makes a document and saves it (downloads it in the browser; the share
/// sheet on a phone).
Future<void> _save(
  BuildContext context,
  Future<(Uint8List, String)> Function(AppLocalizations, bool) build,
) async {
  final l = AppLocalizations.of(context);
  final arabic = Localizations.localeOf(context).languageCode == 'ar';
  final messenger = ScaffoldMessenger.of(context);
  try {
    final (bytes, name) = await build(l, arabic);
    await Printing.sharePdf(bytes: bytes, filename: name);
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l.pdfError)));
  }
}

Future<void> downloadReceipt(BuildContext context, DbRow payment) =>
    _save(context, (l, ar) => buildReceiptPdf(payment, l, ar));

Future<void> downloadBill(BuildContext context, DbRow bill) =>
    _save(context, (l, ar) => buildBillPdf(bill, l, ar));

Future<void> downloadStatement(BuildContext context) =>
    _save(context, buildStatementPdf);
