import 'core/crud/resource.dart';
import 'administration/committee_members_resource.dart';
import 'administration/committees_resource.dart';
import 'administration/decisions_resource.dart';
import 'administration/employees_resource.dart';
import 'administration/meeting_attendees_resource.dart';
import 'administration/meetings_resource.dart';
import 'administration/monthly_salaries_resource.dart';
import 'administration/tasks_resource.dart';
import 'citizens/account_requests_resource.dart';
import 'citizens/citizens_resource.dart';
import 'citizens/households_resource.dart';
import 'finance/annual_fees_resource.dart';
import 'finance/invoice_items_resource.dart';
import 'finance/invoices_resource.dart';
import 'finance/payment_proofs_resource.dart';
import 'finance/payments_resource.dart';
import 'polls/poll_options_resource.dart';
import 'polls/poll_votes_resource.dart';
import 'polls/polls_resource.dart';
import 'properties/assets_resource.dart';
import 'properties/properties_resource.dart';
import 'properties/rental_contracts_resource.dart';
import 'public/announcements_resource.dart';
import 'public/news_resource.dart';
import 'public/services_resource.dart';
import 'requests/appointments_resource.dart';
import 'requests/complaints_resource.dart';
import 'requests/documents_resource.dart';
import 'requests/suggestions_resource.dart';
import 'requests/transactions_resource.dart';
import 'settings/municipality_settings_resource.dart';
import 'suppliers/internal_works_resource.dart';
import 'suppliers/supplier_expenses_resource.dart';
import 'suppliers/suppliers_resource.dart';

/// Every table of the admin dashboard.
/// Each table is described in its own file inside its feature folder
/// (citizens/, requests/, finance/, ...). The shared engine in core/crud/
/// builds the list, form and detail pages from these descriptions.
///
/// To add a column: add one F.xxx(...) line in that table's file.
/// To add a table: create its file, add it to [allResources] and put its
/// key in [navGroups].
///
/// (profiles is managed by the custom Users page, because creating logins
/// needs the "admin-users" Edge Function.)
final allResources = <Resource>[
  citizens,
  households,
  accountRequests,
  citizenTransactions,
  appointments,
  complaints,
  suggestions,
  documents,
  news,
  announcements,
  services,
  invoices,
  invoiceItems,
  payments,
  paymentProofs,
  annualFees,
  properties,
  rentalContracts,
  assets,
  suppliers,
  internalWorks,
  supplierExpenses,
  employees,
  monthlySalaries,
  committees,
  committeeMembers,
  tasks,
  meetings,
  meetingAttendees,
  decisions,
  polls,
  pollOptions,
  pollVotes,
  municipalitySettings,
];

/// Side menu. 'overview', 'users' and 'cash_flow' are custom pages; the rest are keys
/// of [allResources]. Child tables (invoice items, members, attendees,
/// poll options/votes) are reached from their parent's page.
const navGroups = [
  NavGroup('Main', ['overview', 'users']),
  NavGroup('Citizens', ['citizens', 'households', 'account_requests']),
  NavGroup('Requests', [
    'citizen_transactions',
    'pen_appointments',
    'complaints',
    'citizen_suggestions',
    'documents',
  ]),
  NavGroup('Public', ['news', 'announcements', 'services', 'polls']),
  NavGroup('Finance', [
    'cash_flow',
    'invoices',
    'payments',
    'payment_proofs',
    'annual_fees',
  ]),
  NavGroup('Properties & assets', ['properties', 'rental_contracts', 'assets']),
  NavGroup('Suppliers & projects', [
    'suppliers',
    'internal_works',
    'supplier_expenses',
  ]),
  NavGroup('Administration', [
    'employees',
    'monthly_salaries',
    'tasks',
    'meetings',
    'committees',
    'decisions',
  ]),
  NavGroup('Settings', ['municipality_settings']),
];

void registerResources() => ResourceRegistry.register(allResources, navGroups);
