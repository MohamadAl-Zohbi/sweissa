import '../core/crud/field.dart';
import '../core/crud/format.dart';
import '../core/crud/resource.dart';
import '../core/i18n.dart';

// Links between tables (foreign keys) and small helpers shared by
// the resource files of every feature folder.

// --------------------------------------------------------------- links
const profileRef = RefSpec(
  'profiles',
  ['full_name', 'phone'],
  searchColumns: ['full_name', 'phone', 'email'],
);
const citizenRef = RefSpec(
  'citizens',
  ['full_name', 'national_id'],
  searchColumns: ['full_name', 'national_id', 'phone'],
  resourceKey: 'citizens',
  excludeArchived: true,
);
const householdRef = RefSpec(
  'households',
  ['household_number', 'address'],
  searchColumns: ['household_number', 'address', 'neighborhood'],
  resourceKey: 'households',
);
const invoiceRef = RefSpec(
  'invoices',
  ['invoice_number'],
  resourceKey: 'invoices',
  fill: {'citizen_id': 'citizen_id', 'currency': 'currency'},
);
const annualFeeRef = RefSpec(
  'annual_fees',
  ['fee_name', 'fee_month', 'fiscal_year'],
  resourceKey: 'annual_fees',
  fill: {
    'citizen_id': 'citizen_id',
    'currency': 'currency',
    'due_date': 'due_date',
  },
);
const rentalContractRef = RefSpec(
  'rental_contracts',
  ['contract_number'],
  resourceKey: 'rental_contracts',
  fill: {'citizen_id': 'tenant_id', 'currency': 'currency'},
);

/// An employee (staff assignments: tasks, complaints, meetings, ...).
const staffRef = RefSpec(
  'employees',
  ['full_name', 'job_title'],
  searchColumns: ['full_name', 'employee_number', 'job_title', 'department'],
  resourceKey: 'employees',
);

/// Picking an employee as meeting attendee fills the attendee's name.
const attendeeEmployeeRef = RefSpec(
  'employees',
  ['full_name', 'job_title'],
  searchColumns: ['full_name', 'employee_number', 'job_title', 'department'],
  resourceKey: 'employees',
  fill: {'attendee_name': 'full_name'},
);

/// Picking an employee fills the salary and currency (salary form).
const employeeRef = RefSpec(
  'employees',
  ['full_name', 'employee_number'],
  searchColumns: ['full_name', 'employee_number', 'job_title'],
  resourceKey: 'employees',
  fill: {'base_salary': 'salary', 'currency': 'currency'},
);
const serviceRef = RefSpec(
  'services',
  ['name'],
  searchColumns: ['name', 'category'],
  resourceKey: 'services',
  fill: {'unit_price': 'price', 'description': 'name'},
);
const propertyRef = RefSpec(
  'properties',
  ['name', 'property_number'],
  resourceKey: 'properties',
  fill: {'currency': 'currency'},
);
const supplierRef = RefSpec(
  'suppliers',
  ['name'],
  searchColumns: ['name', 'contact_person', 'phone'],
  resourceKey: 'suppliers',
);
const committeeRef = RefSpec('committees', ['name'], resourceKey: 'committees');
const meetingRef = RefSpec(
  'meetings',
  ['title', 'meeting_date'],
  searchColumns: ['title'],
  resourceKey: 'meetings',
);
const pollRef = RefSpec('polls', ['title'], resourceKey: 'polls');
const pollOptionRef = RefSpec('poll_options', ['option_text']);

// ------------------------------------------------------------ helpers
String todayDate() => fmtDate(DateTime.now());
String nowTimestamp() => DateTime.now().toUtc().toIso8601String();
num asNum(Object? v) => toNum(v) ?? 0;

/// Sets [col] to [value] when [status] has the given value and [col] is empty.
void stampWhen(
  DbRow d,
  String statusCol,
  String status,
  String col,
  String value,
) {
  if (d[statusCol] == status && d[col] == null) d[col] = value;
}

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "Waste collection · December 2026" (monthly) / "Municipal fee 2026".
String feeTitle(Map<String, dynamic> f) {
  final m = f['fee_month'];
  if (m is int && m >= 1 && m <= 12) {
    return '${f['fee_name']} · ${tr(_monthNames[m - 1])} ${f['fiscal_year']}';
  }
  return '${f['fee_name']} ${f['fiscal_year']}';
}
