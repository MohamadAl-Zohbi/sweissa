#!/usr/bin/env bash
# =====================================================================
# Runs every database test against a LOCAL Supabase stack (Docker).
# It never touches the live project: the stack lives in
# supabase/tests/.local-stack (git-ignored) and is reset on each run.
#
# Needs: Docker Desktop running, the Supabase CLI, Python 3.
#   SUPABASE_CLI  path to the supabase executable (default: supabase)
#
# Usage (Git Bash):  bash supabase/tests/run_all.sh
# =====================================================================
set -u

TESTS_DIR="$(cd "$(dirname "$0")" && pwd)"
SQL_DIR="$(cd "$TESTS_DIR/.." && pwd)"
STACK_DIR="$TESTS_DIR/.local-stack"
CLI="${SUPABASE_CLI:-supabase}"
FAILS=0

pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1"; FAILS=$((FAILS + 1)); }

# ---------------------------------------------------------------- stack
mkdir -p "$STACK_DIR"
cd "$STACK_DIR" || exit 1
if [ ! -f supabase/config.toml ] && [ ! -f supabase/config.jsonc ]; then
  "$CLI" init --force >/dev/null
fi
# project id: config.toml (older CLI) or config.jsonc (newer CLI)
PROJECT_ID=$(sed -n -e 's/^project_id *= *"\(.*\)"/\1/p' \
                    -e 's/^ *"project_id": *"\(.*\)",*/\1/p' \
                    supabase/config.toml supabase/config.jsonc 2>/dev/null | head -1)
DB="supabase_db_${PROJECT_ID}"

# serve the REAL Edge Functions from the project
for f in admin-users signup send-push; do
  mkdir -p "supabase/functions/$f"
  cp "$SQL_DIR/functions/$f/index.ts" "supabase/functions/$f/index.ts"
done

echo "== starting local Supabase (first run downloads images)"
"$CLI" start -x studio,imgproxy,inbucket,realtime,logflare,vector,supavisor \
  >/dev/null 2>&1 || { echo "Could not start the local stack (is Docker running?)"; exit 1; }

psql_file() { docker exec -i "$DB" psql -U postgres -q -v ON_ERROR_STOP=1 < "$1" 2>&1; }
psql_cmd()  { docker exec -i "$DB" psql -U postgres -q -t -A -v ON_ERROR_STOP=1 -c "$1" 2>&1; }

reset_db() {
  "$CLI" db reset --local >/dev/null 2>&1 || { echo "db reset failed"; exit 1; }
}

# The starting point is an exact copy of the LIVE project's structure
# (live_baseline.sql), so the migrations are tested exactly as they will run
# on the live project. Our migrations then run in the live order:
#   06 -> 09 -> 10 -> 11 -> 12 -> 13 -> 14 -> 15 -> 16 -> 17 -> 18 -> 19 -> 08
apply_base() {
  psql_file "$TESTS_DIR/live_baseline.sql" >/dev/null || { echo "live_baseline.sql failed"; exit 1; }
}

expect_success() {   # $1 = file, $2 = label
  local out; out=$(psql_file "$SQL_DIR/$1")
  if echo "$out" | grep -q "ERROR"; then fail "$2"; echo "$out" | grep -E "ERROR|-" | head -8
  else pass "$2"; fi
}

expect_stop() {      # $1 = file, $2 = label, $3 = text that must be reported
  local out; out=$(psql_file "$SQL_DIR/$1")
  if echo "$out" | grep -q "MIGRATION STOPPED" && echo "$out" | grep -q "$3"; then pass "$2"
  else fail "$2"; echo "$out" | head -8; fi
}

# =====================================================================
echo; echo "== 1. existing data: 09 must stop on unsafe data and change nothing"
reset_db; apply_base
expect_success 06_freeze_sessions.sql "06 runs on the live structure"
# existing citizens that are the same person once normalized, and an
# unknown (too open) access rule
psql_cmd "
  insert into public.citizens (full_name, national_id, gender) values
    ('Ali Hassan', '12 34-AB', 'male'),
    ('Ali H.', '١٢٣٤-ab', 'male');
  create policy \"anyone reads\" on public.citizens for select to anon using (true);" >/dev/null

expect_stop 09_citizens.sql "09 stops on a duplicate national ID (spaces / Arabic digits)" "National ID 1234-AB"
expect_stop 09_citizens.sql "09 stops on an unknown access rule and does not remove it" "anyone reads"
[ -z "$(psql_cmd "select column_name from information_schema.columns where table_name='citizens' and column_name='archived_at'")" ] \
  && [ -z "$(psql_cmd "select to_regprocedure('public.normalize_national_id(text)')")" ] \
  && [ "$(psql_cmd "select count(*) from pg_policies where tablename='citizens'")" = "2" ] \
  && pass "nothing was changed after the stop (transaction rolled back)" \
  || fail "nothing was changed after the stop (transaction rolled back)"

psql_cmd "drop policy \"anyone reads\" on public.citizens;
          update public.citizens set national_id = '5678' where full_name = 'Ali H.';" >/dev/null
expect_success 09_citizens.sql "09 succeeds after the problems are fixed"
expect_success 09_citizens.sql "09 run again (repeatable)"
[ "$(psql_cmd "select national_id from public.citizens where full_name = 'Ali Hassan'")" = "1234-AB" ] \
  && pass "existing national IDs were normalized" || fail "existing national IDs were normalized"
[ -z "$(psql_cmd "select policyname from pg_policies where tablename='citizens' and policyname='admin_full_access'")" ] \
  && pass "the live admin_full_access rule on citizens (allowed DELETE) was replaced" \
  || fail "the live admin_full_access rule on citizens (allowed DELETE) was replaced"

echo; echo "== 2. 10 must stop on an unknown rule on profiles"
psql_cmd "create policy \"open profiles\" on public.profiles for select to anon using (true);" >/dev/null
expect_stop 10_profiles_security.sql "10 stops on an unknown policy on profiles" "open profiles"
psql_cmd "drop policy \"open profiles\" on public.profiles;" >/dev/null
expect_success 10_profiles_security.sql "10 succeeds"
expect_success 10_profiles_security.sql "10 run again (repeatable)"
[ "$(psql_cmd "select count(*) from pg_policies where tablename='profiles'
               and policyname in ('admin_full_access','profile_read_own','profile_update_own','Read own profile')")" = "4" ] \
  && pass "the 4 live rules on profiles are kept" || fail "the 4 live rules on profiles are kept"

echo; echo "== 2b. 11 must stop when there is more than one administrator"
psql_cmd "insert into auth.users (id, email) values
            ('00000000-0000-0000-0000-00000000aa01', '79900001@app.local'),
            ('00000000-0000-0000-0000-00000000aa02', '79900002@app.local');
          update public.profiles set role = 'admin'
           where id in ('00000000-0000-0000-0000-00000000aa01',
                        '00000000-0000-0000-0000-00000000aa02');" >/dev/null
expect_stop 11_single_admin.sql "11 stops when there are 2 administrators" "There are 2 administrators"
psql_cmd "update public.profiles set role = 'user'
           where id = '00000000-0000-0000-0000-00000000aa02';" >/dev/null
expect_success 11_single_admin.sql "11 succeeds with one administrator"
expect_success 11_single_admin.sql "11 run again (repeatable)"
expect_success 12_archive_freezes_account.sql "12 succeeds"
expect_success 12_archive_freezes_account.sql "12 run again (repeatable)"
expect_success 14_storage.sql "14 succeeds"
expect_success 14_storage.sql "14 run again (repeatable)"

# 15 on old-style data: a bill paid more than its total must stop it; a bill
# marked paid without payments must stay paid (gets a "before the payment
# system" payment)
psql_cmd "insert into public.invoices (invoice_number, subtotal, total_amount, paid_amount, status) values
            ('OLD-1', 100, 100, 150, 'partially_paid'),
            ('OLD-2', 0, 80, 0, 'paid'),
            ('OLD-3', 50, 50, 20, 'partially_paid');" >/dev/null
expect_stop 15_finance.sql "15 stops on a bill paid more than its total" "OLD-1"
[ "$(psql_cmd "select count(*) from information_schema.columns where table_name='payments' and column_name='cancelled_at'")" = "0" ]   && pass "nothing was changed after the stop" || fail "nothing was changed after the stop"
psql_cmd "update public.invoices set paid_amount = 100 where invoice_number = 'OLD-1';" >/dev/null
expect_success 15_finance.sql "15 succeeds after the bill is fixed"
expect_success 15_finance.sql "15 run again (repeatable)"
# an existing salary row (linked to an app account, as on live) must be
# linked to the employee that has that account
psql_cmd "insert into public.employees (id, employee_number, full_name, profile_id, salary)
            values ('00000000-0000-0000-0000-00000000ee01', 'EMP-OLD', 'Old Employee',
                    '00000000-0000-0000-0000-00000000aa01', 700);
          insert into public.monthly_salaries (employee_id, salary_month, salary_year, base_salary, net_salary)
            values ('00000000-0000-0000-0000-00000000aa01', 1, 2026, 700, 700);" >/dev/null
expect_success 16_bulk_generation.sql "16 succeeds"
[ "$(psql_cmd "select employee_ref from public.monthly_salaries where salary_year = 2026 and salary_month = 1")" \
  = "00000000-0000-0000-0000-00000000ee01" ] \
  && pass "existing salary rows are linked to their employee" \
  || fail "existing salary rows are linked to their employee"
expect_success 16_bulk_generation.sql "16 run again (repeatable)"
expect_success 17_request_workflows.sql "17 succeeds"
expect_success 17_request_workflows.sql "17 run again (repeatable)"
# an existing task assigned to an app account (as on live) must be
# linked to the employee that has that account
psql_cmd "insert into public.tasks (title, assigned_to)
          values ('Old task', '00000000-0000-0000-0000-00000000aa01');" >/dev/null
expect_success 18_staff_links.sql "18 succeeds"
expect_success 18_staff_links.sql "18 run again (repeatable)"
expect_success 19_monthly_fees.sql "19 succeeds"
expect_success 19_monthly_fees.sql "19 run again (repeatable)"
expect_success 21_overview_summary.sql "21 succeeds"
expect_success 21_overview_summary.sql "21 run again (repeatable)"
expect_success 22_account_requests.sql "22 succeeds"
expect_success 22_account_requests.sql "22 run again (repeatable)"
# 23: two accounts that are the same number written differently -> stop
before23=$(psql_cmd "select count(*) from auth.users where phone is not null")
psql_cmd "insert into auth.users (id, email) values
            ('00000000-0000-0000-0000-00000000dd01', '03999999@app.local'),
            ('00000000-0000-0000-0000-00000000dd02', '3999999@app.local');" >/dev/null
expect_stop 23_account_phones.sql "23 stops on two accounts with the same phone written differently" "03999999@app.local"
[ "$(psql_cmd "select count(*) from auth.users where phone is not null")" = "$before23" ] \
  && pass "23 changed nothing when it stopped" || fail "23 changed nothing when it stopped"
psql_cmd "delete from auth.users where email in ('03999999@app.local', '3999999@app.local');" >/dev/null
expect_success 23_account_phones.sql "23 succeeds"
expect_success 23_account_phones.sql "23 run again (repeatable)"
expect_success 25_my_household.sql "25 succeeds"
expect_success 25_my_household.sql "25 run again (repeatable)"
expect_success 13_citizen_submissions.sql "13 succeeds (after 14-25)"
expect_success 13_citizen_submissions.sql "13 run again (repeatable)"
expect_success 26_notifications.sql "26 succeeds"
expect_success 26_notifications.sql "26 run again (repeatable)"
expect_success 27_contact_info.sql "27 succeeds"
expect_success 27_contact_info.sql "27 run again (repeatable)"
expect_success 28_poll_voting.sql "28 succeeds"
expect_success 28_poll_voting.sql "28 run again (repeatable)"
expect_success 29_citizen_appointments.sql "29 succeeds"
expect_success 29_citizen_appointments.sql "29 run again (repeatable)"
expect_success 30_payment_proofs.sql "30 succeeds"
expect_success 31_bill_reminders.sql "31 succeeds"
expect_success 30_payment_proofs.sql "30 run again (repeatable)"
expect_success 31_bill_reminders.sql "31 run again (repeatable)"
expect_success 32_announcements.sql "32 succeeds"
expect_success 32_announcements.sql "32 run again (repeatable)"
expect_success 33_push.sql "33 succeeds"
expect_success 33_push.sql "33 run again (repeatable)"
expect_success 34_service_requests.sql "34 succeeds"
expect_success 34_service_requests.sql "34 run again (repeatable)"
expect_success 35_whatsapp_signup.sql "35 succeeds"
expect_success 35_whatsapp_signup.sql "35 run again (repeatable)"
expect_success 36_device_move.sql "36 succeeds"
expect_success 36_device_move.sql "36 run again (repeatable)"
[ "$(psql_cmd "select count(*) from auth.users where email like '%@app.local'
               and (phone is distinct from public.login_phone(split_part(email, '@', 1))
                    or phone not like '961%' or phone_confirmed_at is null)")" = "0" ] \
  && pass "23: every login account has its phone (international form, confirmed)" \
  || fail "23: every login account has its phone (international form, confirmed)"
[ "$(psql_cmd "select assigned_employee from public.tasks where title = 'Old task'")" \
  = "00000000-0000-0000-0000-00000000ee01" ] \
  && pass "existing tasks are linked to their employee" \
  || fail "existing tasks are linked to their employee"
[ "$(psql_cmd "select count(*) from information_schema.columns where table_schema = 'public'
               and column_name in ('assigned_employee', 'responsible_employee', 'organizer_employee')")" = "7" ] \
  && pass "all staff columns point to employees" \
  || fail "all staff columns point to employees"
[ "$(psql_cmd "select string_agg(invoice_number || ':' || total_amount || '/' || paid_amount || ':' || status, ' ' order by invoice_number) from public.invoices")"   = "OLD-1:100.00/100.00:paid OLD-2:80.00/80.00:paid OLD-3:50.00/20.00:partially_paid" ]   && pass "old bills keep what was paid (typed totals kept)"   || { fail "old bills keep what was paid (typed totals kept)"; psql_cmd "select invoice_number, total_amount, paid_amount, status from public.invoices"; }
[ "$(psql_cmd "select count(*) from public.payments where receipt_number like 'LEGACY-%'")" = "3" ]   && pass "one 'paid before the payment system' payment per old paid bill"   || fail "one 'paid before the payment system' payment per old paid bill"
[ "$(psql_cmd "select role from public.profiles where id = '00000000-0000-0000-0000-00000000aa01'")" = "admin" ] \
  && pass "the existing administrator is preserved" \
  || fail "the existing administrator is preserved"
[ "$(psql_cmd "select count(*) from information_schema.columns
               where table_name = 'profiles' and column_name in ('avatar_url', 'updated_at')")" = "2" ] \
  && pass "profiles columns reconciled (avatar_url, updated_at)" \
  || fail "profiles columns reconciled (avatar_url, updated_at)"

echo; echo "== 3. 08 must not touch citizens"
expect_success 08_admin_access.sql "08 runs"
expect_success 20_rls_speed.sql "20 succeeds (after 08)"
expect_success 20_rls_speed.sql "20 run again (repeatable)"
expect_success 24_hardening.sql "24 succeeds"
expect_success 24_hardening.sql "24 run again (repeatable)"
[ "$(psql_cmd "select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace
               and p.prorettype = 'trigger'::regtype
               and (has_function_privilege('anon', p.oid, 'execute')
                    or has_function_privilege('authenticated', p.oid, 'execute'))")" = "0" ]   && pass "24: no trigger function is callable from the apps"   || fail "24: no trigger function is callable from the apps"
[ "$(psql_cmd "select count(*) from pg_proc p where p.oid in ('public.finance_status(numeric,numeric)'::regprocedure,
                 'public.set_updated_at()'::regprocedure) and not exists (select 1 from unnest(p.proconfig) c where c like 'search_path=%')")" = "0" ]   && pass "24: functions have a fixed search path"   || fail "24: functions have a fixed search path"

[ "$(psql_cmd "select count(*) from pg_policies
               where (schemaname = 'public' or (schemaname = 'storage' and tablename = 'objects'))
                 and (coalesce(qual, '') || ' ' || coalesce(with_check, ''))
                     ~ '(?<!SELECT )(?<![[:alnum:]_.])((?:public\\.)?(?:is_admin|my_citizen_id)|auth\\.uid)\\(\\)'")" = "0" ] \
  && pass "20: every access rule checks admin / citizen once per request" \
  || fail "20: every access rule checks admin / citizen once per request"
[ "$(psql_cmd "select string_agg(policyname, ',' order by policyname) from pg_policies where tablename='citizens'")" \
  = "Admins add citizens,Admins edit citizens,Admins read citizens" ] \
  && pass "citizens keeps its own rules (no delete) after 08" || fail "citizens keeps its own rules (no delete) after 08"

# =====================================================================
echo; echo "== 4. fresh database: everything twice"
reset_db; apply_base
expect_success 06_freeze_sessions.sql "fresh 06 (1st run)"
expect_success 06_freeze_sessions.sql "fresh 06 (2nd run)"
expect_success 09_citizens.sql "fresh 09 (1st run)"
expect_success 09_citizens.sql "fresh 09 (2nd run)"
expect_success 10_profiles_security.sql "fresh 10 (1st run)"
expect_success 10_profiles_security.sql "fresh 10 (2nd run)"
expect_success 11_single_admin.sql "fresh 11 (1st run)"
expect_success 11_single_admin.sql "fresh 11 (2nd run)"
expect_success 12_archive_freezes_account.sql "fresh 12 (1st run)"
expect_success 12_archive_freezes_account.sql "fresh 12 (2nd run)"
expect_success 14_storage.sql "fresh 14 (1st run)"
expect_success 14_storage.sql "fresh 14 (2nd run)"
expect_success 15_finance.sql "fresh 15 (1st run)"
expect_success 15_finance.sql "fresh 15 (2nd run)"
expect_success 16_bulk_generation.sql "fresh 16 (1st run)"
expect_success 16_bulk_generation.sql "fresh 16 (2nd run)"
expect_success 17_request_workflows.sql "fresh 17 (1st run)"
expect_success 17_request_workflows.sql "fresh 17 (2nd run)"
expect_success 18_staff_links.sql "fresh 18 (1st run)"
expect_success 18_staff_links.sql "fresh 18 (2nd run)"
expect_success 19_monthly_fees.sql "fresh 19 (1st run)"
expect_success 19_monthly_fees.sql "fresh 19 (2nd run)"
expect_success 21_overview_summary.sql "fresh 21 (1st run)"
expect_success 21_overview_summary.sql "fresh 21 (2nd run)"
expect_success 22_account_requests.sql "fresh 22 (1st run)"
expect_success 22_account_requests.sql "fresh 22 (2nd run)"
expect_success 23_account_phones.sql "fresh 23 (1st run)"
expect_success 23_account_phones.sql "fresh 23 (2nd run)"
expect_success 25_my_household.sql "fresh 25 (1st run)"
expect_success 25_my_household.sql "fresh 25 (2nd run)"
expect_success 13_citizen_submissions.sql "fresh 13 (1st run)"
expect_success 13_citizen_submissions.sql "fresh 13 (2nd run)"
expect_success 26_notifications.sql "fresh 26 (1st run)"
expect_success 26_notifications.sql "fresh 26 (2nd run)"
expect_success 27_contact_info.sql "fresh 27 (1st run)"
expect_success 27_contact_info.sql "fresh 27 (2nd run)"
expect_success 28_poll_voting.sql "fresh 28 (1st run)"
expect_success 28_poll_voting.sql "fresh 28 (2nd run)"
expect_success 29_citizen_appointments.sql "fresh 29 (1st run)"
expect_success 29_citizen_appointments.sql "fresh 29 (2nd run)"
expect_success 30_payment_proofs.sql "fresh 30 (1st run)"
expect_success 31_bill_reminders.sql "fresh 31 (1st run)"
expect_success 30_payment_proofs.sql "fresh 30 (2nd run)"
expect_success 31_bill_reminders.sql "fresh 31 (2nd run)"
expect_success 32_announcements.sql "fresh 32 (1st run)"
expect_success 32_announcements.sql "fresh 32 (2nd run)"
expect_success 33_push.sql "fresh 33 (1st run)"
expect_success 33_push.sql "fresh 33 (2nd run)"
expect_success 34_service_requests.sql "fresh 34 (1st run)"
expect_success 34_service_requests.sql "fresh 34 (2nd run)"
expect_success 35_whatsapp_signup.sql "fresh 35 (1st run)"
expect_success 35_whatsapp_signup.sql "fresh 35 (2nd run)"
expect_success 36_device_move.sql "fresh 36 (1st run)"
expect_success 36_device_move.sql "fresh 36 (2nd run)"
expect_success 08_admin_access.sql "fresh 08"
expect_success 20_rls_speed.sql "fresh 20 (1st run)"
expect_success 20_rls_speed.sql "fresh 20 (2nd run)"
expect_success 24_hardening.sql "fresh 24 (1st run)"
expect_success 24_hardening.sql "fresh 24 (2nd run)"
[ "$(psql_cmd "select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace
               and p.prorettype = 'trigger'::regtype
               and (has_function_privilege('anon', p.oid, 'execute')
                    or has_function_privilege('authenticated', p.oid, 'execute'))")" = "0" ]   && pass "fresh 24: no trigger function is callable from the apps"   || fail "fresh 24: no trigger function is callable from the apps"
[ "$(psql_cmd "select count(*) from pg_proc p where p.oid in ('public.finance_status(numeric,numeric)'::regprocedure,
                 'public.set_updated_at()'::regprocedure) and not exists (select 1 from unnest(p.proconfig) c where c like 'search_path=%')")" = "0" ]   && pass "fresh 24: functions have a fixed search path"   || fail "fresh 24: functions have a fixed search path"

[ "$(psql_cmd "select count(*) from pg_policies
               where (schemaname = 'public' or (schemaname = 'storage' and tablename = 'objects'))
                 and (coalesce(qual, '') || ' ' || coalesce(with_check, ''))
                     ~ '(?<!SELECT )(?<![[:alnum:]_.])((?:public\\.)?(?:is_admin|my_citizen_id)|auth\\.uid)\\(\\)'")" = "0" ] \
  && pass "fresh 20: every access rule checks admin / citizen once per request" \
  || fail "fresh 20: every access rule checks admin / citizen once per request"

# REGRESSION: deleting the account that created / archived a citizen must
# clear the links and keep the citizen editable (no link to a deleted account)
psql_cmd "insert into auth.users (id, email) values
            ('00000000-0000-0000-0000-00000000bb01', '79900011@app.local');
          insert into public.citizens (id, full_name, created_by, archived_at)
          values ('00000000-0000-0000-0000-00000000cc01', 'Audit Test',
                  '00000000-0000-0000-0000-00000000bb01', now());
          update public.citizens set archived_by = '00000000-0000-0000-0000-00000000bb01'
           where id = '00000000-0000-0000-0000-00000000cc01';
          delete from auth.users where id = '00000000-0000-0000-0000-00000000bb01';" >/dev/null
[ "$(psql_cmd "select coalesce(created_by::text, 'null') || ',' || coalesce(archived_by::text, 'null')
               from public.citizens where id = '00000000-0000-0000-0000-00000000cc01'")" = "null,null" ] \
  && pass "REGRESSION: deleting the creator's account clears created_by / archived_by" \
  || fail "REGRESSION: deleting the creator's account clears created_by / archived_by"
out=$(psql_cmd "update public.citizens set address = 'still editable'
                 where id = '00000000-0000-0000-0000-00000000cc01'")
echo "$out" | grep -q ERROR \
  && { fail "REGRESSION: that citizen can still be edited"; echo "$out"; } \
  || pass "REGRESSION: that citizen can still be edited"
psql_cmd "update public.citizens set created_by = null where id = '00000000-0000-0000-0000-00000000cc01'" >/dev/null
psql_cmd "insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000bb02', '79900012@app.local');
          update public.citizens set created_by = '00000000-0000-0000-0000-00000000bb02'
           where id = '00000000-0000-0000-0000-00000000cc01';" >/dev/null
[ "$(psql_cmd "select coalesce(created_by::text, 'null') from public.citizens
               where id = '00000000-0000-0000-0000-00000000cc01'")" = "null" ] \
  && pass "created_by still cannot be changed to another account" \
  || fail "created_by still cannot be changed to another account"
psql_cmd "delete from auth.users where id = '00000000-0000-0000-0000-00000000bb02';" >/dev/null

# =====================================================================
echo; echo "== 5. access tests through the real Auth + REST API"
ENV_OUT=$("$CLI" status -o env 2>/dev/null)
export SUPABASE_URL=$(echo "$ENV_OUT" | sed -n 's/^API_URL="\(.*\)"/\1/p')
export SUPABASE_ANON_KEY=$(echo "$ENV_OUT" | sed -n 's/^ANON_KEY="\(.*\)"/\1/p')
export SUPABASE_SERVICE_ROLE_KEY=$(echo "$ENV_OUT" | sed -n 's/^SERVICE_ROLE_KEY="\(.*\)"/\1/p')
export DB_CONTAINER="$DB"
python -I "$TESTS_DIR/access_test.py" || FAILS=$((FAILS + 1))

echo
if [ "$FAILS" -eq 0 ]; then echo "ALL TESTS PASSED"; else echo "$FAILS FAILURE(S)"; fi
exit "$FAILS"
