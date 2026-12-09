import 'package:flutter/material.dart';

import '../phone_format.dart';
import '../storage_service.dart';
import 'field.dart';
import '../i18n.dart';
import '../i18n_ar.dart';

String two(int n) => n.toString().padLeft(2, '0');

String fmtDate(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';

String fmtDateTime(DateTime d) {
  final l = d.toLocal();
  return '${fmtDate(l)} ${two(l.hour)}:${two(l.minute)}';
}

num? toNum(dynamic v) => v is num ? v : (v is String ? num.tryParse(v) : null);

/// 1234567.5 -> "1,234,567.50"; whole numbers without decimals.
String groupDigits(num n) {
  final whole = n == n.roundToDouble();
  final s = n.abs().toStringAsFixed(whole ? 0 : 2);
  final parts = s.split('.');
  final digits = parts[0];
  final b = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) b.write(',');
    b.write(digits[i]);
  }
  final out = parts.length > 1 ? '$b.${parts[1]}' : b.toString();
  return n < 0 ? '-$out' : out;
}

/// "in_progress" -> "In progress"
String pretty(String v) {
  if (v.isEmpty) return v;
  if (v == 'm2') return 'm²';
  if (v == 'omt') return 'OMT';
  if (v == 'whish') return 'Whish Money';
  if (v.toUpperCase() == v) return v; // USD, LBP
  final s = v.replaceAll('_', ' ');
  final en = s[0].toUpperCase() + s.substring(1);
  if (!AppLanguage.isArabic) return en;
  // "partially_paid" -> "مدفوع جزئياً"
  return arabic['value:$v'] ?? tr(en);
}

/// The text shown for one field of a row.
String display(Field f, Map<String, dynamic> row) {
  final v = row[f.name];
  if (f.type == FieldType.ref) {
    if (v == null) return '';
    final label = row[f.refKey];
    if (label != null) return '$label';
    final s = '$v';
    return '#${s.substring(0, s.length < 8 ? s.length : 8)}';
  }
  if (v == null) return '';
  switch (f.type) {
    case FieldType.boolean:
      return v == true ? 'Yes' : 'No';
    case FieldType.decimal:
    case FieldType.integer:
      final n = toNum(v);
      if (n == null) return '$v';
      final text = f.type == FieldType.integer ? '$n' : groupDigits(n);
      final cur = row['currency'];
      return ltr((f.money && cur != null) ? '$text $cur' : text);
    case FieldType.dateTime:
      final d = DateTime.tryParse('$v');
      return d == null ? '$v' : fmtDateTime(d);
    case FieldType.date:
      final s = '$v';
      return s.length >= 10 ? s.substring(0, 10) : s;
    case FieldType.time:
      final s = '$v';
      return s.length >= 5 ? s.substring(0, 5) : s;
    case FieldType.choice:
      return pretty('$v');
    case FieldType.file:
      return StorageService.fileName('$v');
    case FieldType.phone:
      // "96171009191" -> "+961 71 009 191" (display only)
      return ltr(formatPhone(v));
    default:
      return '$v';
  }
}

/// Colour for a status value, by meaning.
Color statusColor(String value) {
  const good = {
    'completed',
    'resolved',
    'paid',
    'active',
    'accepted',
    'approved',
    'implemented',
    'held',
    'present',
    'available',
    'in_use',
    'new',
    'good',
    'open',
    'confirmed',
  };
  const working = {
    'in_progress',
    'processing',
    'reviewing',
    'partially_paid',
    'rented',
    'on_leave',
    'scheduled',
    'invited',
    'planned',
  };
  const waiting = {
    'pending',
    'needs_info',
    'unpaid',
    'draft',
    'suspended',
    'in_storage',
    'fair',
    'under_maintenance',
    'under_repair',
    'medium',
    'exempted',
  };
  const bad = {
    'rejected',
    'refused',
    'cancelled',
    'expired',
    'terminated',
    'revoked',
    'absent',
    'disposed',
    'dissolved',
    'poor',
    'broken',
    'urgent',
    'high',
    'closed',
  };
  if (good.contains(value)) return Colors.green.shade700;
  if (working.contains(value)) return Colors.blue.shade700;
  if (waiting.contains(value)) return Colors.orange.shade800;
  if (bad.contains(value)) return Colors.red.shade700;
  return Colors.blueGrey;
}

class StatusBadge extends StatelessWidget {
  final String value;
  const StatusBadge(this.value, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = statusColor(value);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(pretty(value), style: TextStyle(color: c, fontSize: 12)),
    );
  }
}
