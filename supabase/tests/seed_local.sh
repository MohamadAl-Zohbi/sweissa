#!/usr/bin/env bash
# =====================================================================
# Puts test data into the LOCAL Supabase stack (after run_all.sh, which
# resets it): one administrator, 3 citizens and a little sample data in the
# other tables. Builds the local copy of the live structure first if it is
# missing. Never the live project.
#
#   Admin login (local only):  70000099 / AdminTest-123
#
# Usage (Git Bash):  bash supabase/tests/seed_local.sh
# =====================================================================
set -eu
TESTS_DIR="$(cd "$(dirname "$0")" && pwd)"
CLI="${SUPABASE_CLI:-supabase}"
cd "$TESTS_DIR/.local-stack"

ENV_OUT=$("$CLI" status -o env 2>/dev/null)
API=$(echo "$ENV_OUT" | sed -n 's/^API_URL="\(.*\)"/\1/p')
SR=$(echo "$ENV_OUT" | sed -n 's/^SERVICE_ROLE_KEY="\(.*\)"/\1/p')
case "$API" in http://127.0.0.1*|http://localhost*) ;; *) echo "Not a local stack."; exit 1;; esac
PROJECT_ID=$(sed -n -e 's/^project_id *= *"\(.*\)"/\1/p' -e 's/^ *"project_id": *"\(.*\)",*/\1/p' \
             supabase/config.toml supabase/config.jsonc 2>/dev/null | head -1)
DB="supabase_db_${PROJECT_ID}"

SQL_DIR="$(cd "$TESTS_DIR/.." && pwd)"
psql_q() { docker exec -i "$DB" psql -U postgres -q -t -A -c "$1"; }

# ---- structure: the live copy + our migrations (only if not there yet,
#      e.g. on a brand-new local stack; run_all.sh leaves it in place)
if [ -z "$(psql_q "select to_regclass('public.municipality_settings')")" ]; then
  echo "Building the local copy of the live structure ..."
  for f in "$TESTS_DIR/live_baseline.sql" "$SQL_DIR/06_freeze_sessions.sql" \
           "$SQL_DIR/09_citizens.sql" "$SQL_DIR/10_profiles_security.sql" \
           "$SQL_DIR/11_single_admin.sql" "$SQL_DIR/12_archive_freezes_account.sql" \
           "$SQL_DIR/14_storage.sql" "$SQL_DIR/15_finance.sql" "$SQL_DIR/16_bulk_generation.sql" "$SQL_DIR/17_request_workflows.sql" "$SQL_DIR/18_staff_links.sql" "$SQL_DIR/19_monthly_fees.sql" "$SQL_DIR/21_overview_summary.sql" "$SQL_DIR/22_account_requests.sql" "$SQL_DIR/23_account_phones.sql" "$SQL_DIR/25_my_household.sql" "$SQL_DIR/13_citizen_submissions.sql" "$SQL_DIR/26_notifications.sql" "$SQL_DIR/27_contact_info.sql" "$SQL_DIR/28_poll_voting.sql" "$SQL_DIR/29_citizen_appointments.sql" "$SQL_DIR/30_payment_proofs.sql" "$SQL_DIR/31_bill_reminders.sql" "$SQL_DIR/32_announcements.sql" "$SQL_DIR/33_push.sql" "$SQL_DIR/34_service_requests.sql" "$SQL_DIR/35_whatsapp_signup.sql" "$SQL_DIR/36_device_move.sql" \
           "$SQL_DIR/08_admin_access.sql" "$SQL_DIR/20_rls_speed.sql" "$SQL_DIR/24_hardening.sql"; do
    docker exec -i "$DB" psql -U postgres -q -v ON_ERROR_STOP=1 < "$f" >/dev/null 2>&1 \
      || { echo "Failed: $(basename "$f")"; exit 1; }
  done
fi

H=(-H "apikey: $SR" -H "Authorization: Bearer $SR" -H "Content-Type: application/json")
curl -s "${H[@]}" -X POST "$API/rest/v1/rpc/allow_account_creation" -d '{"p_email":"70000099@app.local"}' >/dev/null
curl -s "${H[@]}" -X POST "$API/auth/v1/admin/users" \
  -d '{"email":"70000099@app.local","password":"AdminTest-123","email_confirm":true,"user_metadata":{"phone":"70000099","full_name":"Sweissa Admin"}}' >/dev/null

docker exec -i "$DB" psql -U postgres -q -t -A <<'SQL'
begin;
set local app.allow_admin_change = 'on';
update public.profiles p set role = 'user'
  from auth.users u where u.id = p.id and p.role = 'admin' and u.email <> '70000099@app.local';
update public.profiles p set role = 'admin', full_name = 'Sweissa Admin', phone = '70000099'
  from auth.users u where u.id = p.id and u.email = '70000099@app.local';
commit;
insert into public.citizens (full_name, father_name, mother_name, national_id, date_of_birth,
                             gender, phone, address, neighborhood, family_members, notes)
select * from (values
  ('Ali Hassan',  'Mahmoud', 'Fatima', '100200300', date '1985-03-12', 'male',   '71111111', 'Main road 4',   'Centre', 5, 'Prefers calls in the evening'),
  ('Sara Khalil', 'Omar',    'Layla',  '100200301', date '1990-05-01', 'female', '03222222', 'Church street', 'North',  3, null),
  ('Hadi Saleh',  'Karim',   'Mona',   '100200302', date '1978-11-20', 'male',   '76333333', 'School lane',   'South',  6, null)
) as v(full_name, father_name, mother_name, national_id, date_of_birth, gender, phone, address, neighborhood, family_members, notes)
where not exists (select 1 from public.citizens c where c.national_id = v.national_id);
SQL

# ---- a little sample data so each section shows something (only once)
docker exec -i "$DB" psql -U postgres -q -t -A <<'SQL'
do $$
declare
  v_admin uuid := (select id from public.profiles where role = 'admin');
  v_ali   uuid := (select id from public.citizens where national_id = '100200300');
  v_sara  uuid := (select id from public.citizens where national_id = '100200301');
  v_hadi  uuid := (select id from public.citizens where national_id = '100200302');
  v_svc   uuid;
  v_inv   uuid;
  v_sup   uuid;
  v_prop  uuid;
  v_poll  uuid;
  v_hh    uuid;
begin
  if exists (select 1 from public.services) then
    return;  -- sample data already there
  end if;

  insert into public.municipality_settings (municipality_name, phone, email, address, currency, secondary_currency, description)
  values ('Sweissa Municipality', '07123456', 'info@sweissa.example', 'Main square, Sweissa', 'USD', 'LBP',
          'Local test settings');

  insert into public.services (name, category, price, currency, is_active) values
    ('Residence certificate', 'Certificates', 5,  'USD', true),
    ('Building permit',       'Permits',      150, 'USD', true),
    ('Water subscription',    'Utilities',    60, 'USD', true);
  select id into v_svc from public.services where name = 'Water subscription';

  insert into public.news (title, summary, content, category, is_published, published_at, author_id) values
    ('Road works on Main road', 'Main road closed on Monday', 'The municipality will resurface Main road on Monday.', 'Works', true, now() - interval '2 days', v_admin),
    ('Cleaning campaign',       'Join us on Saturday',        'A town cleaning campaign starts Saturday at 9:00.',   'Events', true, now() - interval '1 day',  v_admin),
    ('Draft: new parking rules', null, 'Not published yet.', 'Notices', false, null, v_admin);

  insert into public.households (household_number, head_of_household, address, neighborhood, number_of_members, housing_type, ownership_type)
  values ('HH-0001', v_ali, 'Main road 4', 'Centre', 5, 'house', 'owned')
  returning id into v_hh;

  insert into public.citizen_transactions (transaction_number, citizen_id, transaction_type, title, status, transaction_date)
  values ('TR-0001', v_ali, 'Certificate', 'Residence certificate request', 'pending', now() - interval '3 days'),
         ('TR-0002', v_sara, 'Permit', 'Building permit for an extension', 'processing', now() - interval '10 days');

  insert into public.pen_appointments (citizen_id, appointment_date, appointment_time, subject, status)
  values (v_sara, current_date + 1, '10:00', 'Discuss building permit', 'confirmed'),
         (v_hadi, current_date + 3, '12:30', 'Water subscription', 'pending');

  insert into public.complaints (citizen_id, title, description, category, location, status)
  values (v_hadi, 'Street light broken', 'The light in front of the school is off.', 'electricity', 'School lane', 'pending'),
         (v_ali,  'Garbage not collected', 'No collection since last week.',          'waste',       'Main road',   'pending');

  insert into public.citizen_suggestions (citizen_id, title, description, category, status)
  values (v_sara, 'More benches in the park', 'Elderly people need places to sit.', 'parks', 'open');

  insert into public.documents (document_number, citizen_id, title, document_type, issue_date, status, created_by)
  values ('DOC-0001', v_ali, 'Residence certificate', 'certificate', current_date - 30, 'active', v_admin);

  insert into public.invoices (invoice_number, citizen_id, invoice_date, due_date, subtotal, discount, total_amount, paid_amount, currency, status, created_by)
  values ('INV-0001', v_hadi, current_date - 15, current_date + 15, 60, 0, 60, 20, 'USD', 'partially_paid', v_admin)
  returning id into v_inv;
  insert into public.invoice_items (invoice_id, service_id, description, quantity, unit_price, total_price)
  values (v_inv, v_svc, 'Water subscription', 1, 60, 60);
  insert into public.payments (invoice_id, citizen_id, receipt_number, amount, currency, payment_method, payment_date, received_by)
  values (v_inv, v_hadi, 'RC-0001', 20, 'USD', 'cash', now() - interval '5 days', v_admin);

  insert into public.annual_fees (citizen_id, household_id, fee_name, fiscal_year, amount, paid_amount, currency, due_date, status)
  values (v_ali, v_hh, 'Municipal fee', extract(year from now())::int, 100, 0, 'USD', current_date + 60, 'unpaid');

  insert into public.properties (property_number, name, property_type, neighborhood, area, area_unit, ownership_type, currency, status)
  values ('PR-0001', 'Municipal shop 1', 'shop', 'Centre', 45, 'm2', 'municipal', 'USD', 'rented')
  returning id into v_prop;
  insert into public.rental_contracts (contract_number, property_id, tenant_id, start_date, end_date, monthly_rent, currency, payment_day, status)
  values ('RENT-0001', v_prop, v_sara, current_date - 90, current_date + 275, 200, 'USD', 5, 'active');

  insert into public.assets (asset_number, name, category, quantity, condition, location, status)
  values ('AS-0001', 'Garbage truck', 'vehicle', 1, 'good', 'Municipal garage', 'in_use');

  insert into public.suppliers (name, supplier_type, contact_person, phone, is_active)
  values ('Lebanon Roads Co.', 'contractor', 'Karim Daher', '03555666', true)
  returning id into v_sup;
  insert into public.internal_works (project_number, title, work_type, budget, currency, start_date, expected_end_date, progress_percentage, status, contractor_id)
  values ('PRJ-0001', 'Resurface Main road', 'roads', 25000, 'USD', current_date - 20, current_date + 40, 35, 'in_progress', v_sup);
  insert into public.supplier_expenses (supplier_id, expense_number, title, amount, currency, expense_date, payment_status, recorded_by)
  values (v_sup, 'EXP-0001', 'Asphalt – first delivery', 8000, 'USD', current_date - 10, 'paid', v_admin);

  insert into public.employees (employee_number, full_name, job_title, department, employment_type, phone, salary, currency, status)
  values ('EMP-0001', 'Rana Youssef', 'Secretary', 'Administration', 'full_time', '70999888', 600, 'USD', 'active');

  insert into public.tasks (title, assigned_to, created_by, priority, status, due_date)
  values ('Prepare council meeting agenda', v_admin, v_admin, 'high',   'pending',        current_date - 2),
         ('Check water network report',     v_admin, v_admin, 'medium', 'in_progress', current_date + 5);

  insert into public.meetings (title, meeting_date, meeting_time, location, organizer_id, status)
  values ('Municipal council – monthly meeting', current_date + 7, '18:00', 'Town hall', v_admin, 'scheduled');

  insert into public.committees (name, committee_type, chairman_id, status)
  values ('Environment committee', 'advisory', v_sara, 'active');

  insert into public.decisions (decision_number, title, decision_date, issued_by, category, status, created_by)
  values ('DEC-0001', 'Approve road resurfacing budget', current_date - 25, 'Municipal council', 'works', 'active', v_admin);

  insert into public.polls (title, description, start_date, end_date, status, created_by)
  values ('Where should the new park be?', 'Vote for the location', now() - interval '1 day', now() + interval '14 days', 'open', v_admin)
  returning id into v_poll;
  insert into public.poll_options (poll_id, option_text, display_order) values
    (v_poll, 'Near the school', 1), (v_poll, 'Next to the town hall', 2), (v_poll, 'North neighbourhood', 3);
  insert into public.poll_votes (poll_id, option_id, voter_identifier)
  select v_poll, id, 'demo-' || display_order from public.poll_options where poll_id = v_poll and display_order <= 2;
end $$;
SQL
echo "Local test data ready (live structure, 32 tables). Admin login: 70000099 / AdminTest-123"
