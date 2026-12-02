-- =====================================================================
-- 08_admin_access.sql
-- Gives ACTIVE ADMINS full access (read / add / edit / delete) to every
-- table used by the admin dashboard. Everyone else gets NO access to
-- these tables, except the public read rules at the end.
--
-- Run in: Supabase Dashboard -> SQL Editor -> Run
-- Safe to run more than once. Tables that do not exist yet are skipped.
-- Requires public.is_admin() from 03_admin_users.sql.
-- (profiles and news already have their own rules: 01 / 03 / 04.)
-- =====================================================================

do $$
declare
  t text;
begin
  -- citizens is NOT here: 09_citizens.sql has its own stricter rules
  -- (no delete, archive instead).
  foreach t in array array[
    'households',
    'citizen_transactions', 'pen_appointments', 'complaints',
    'citizen_suggestions', 'documents',
    'services',
    'invoices', 'invoice_items', 'payments', 'annual_fees',
    'properties', 'rental_contracts', 'assets',
    'suppliers', 'internal_works', 'supplier_expenses',
    'employees', 'monthly_salaries', 'committees', 'committee_members',
    'tasks', 'meetings', 'meeting_attendees', 'decisions',
    'polls', 'poll_options', 'poll_votes',
    'municipality_settings'
  ] loop
    if to_regclass('public.' || t) is null then
      raise notice 'Skipped % (table does not exist)', t;
      continue;
    end if;

    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "Admin full access" on public.%I', t);
    -- the live project already has an identical admin_full_access policy
    if not exists (select 1 from pg_policies
                    where schemaname = 'public' and tablename = t
                      and policyname = 'admin_full_access') then
      execute format(
        'create policy "Admin full access" on public.%I for all to authenticated '
        'using (public.is_admin()) with check (public.is_admin())', t);
    end if;
    execute format(
      'grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end $$;


-- ---------------------------------------------------------------------
-- Public read rules (for the citizens' app). Add more here when the
-- users app starts showing other data.
-- ---------------------------------------------------------------------
do $$
begin
  -- (the live project already has public_read_services)
  if to_regclass('public.services') is not null
     and not exists (select 1 from pg_policies where schemaname = 'public'
                      and tablename = 'services' and policyname = 'public_read_services') then
    drop policy if exists "Anyone reads active services" on public.services;
    create policy "Anyone reads active services"
      on public.services for select to anon, authenticated
      using (is_active = true);
    grant select on public.services to anon;
  end if;

  if to_regclass('public.municipality_settings') is not null then
    drop policy if exists "Anyone reads settings" on public.municipality_settings;
    create policy "Anyone reads settings"
      on public.municipality_settings for select to anon, authenticated
      using (true);
    grant select on public.municipality_settings to anon;
  end if;
end $$;


-- ---------------------------------------------------------------------
-- Indexes on the columns the dashboard filters by (links + status),
-- so lists stay fast as the data grows. Skipped if the column is missing.
-- ---------------------------------------------------------------------
do $$
declare
  ix text[];
begin
  foreach ix slice 1 in array array[
    array['households', 'head_of_household'],
    array['citizen_transactions', 'citizen_id'],
    array['citizen_transactions', 'status'],
    array['pen_appointments', 'citizen_id'],
    array['pen_appointments', 'appointment_date'],
    array['complaints', 'citizen_id'],
    array['complaints', 'status'],
    array['citizen_suggestions', 'citizen_id'],
    array['documents', 'citizen_id'],
    array['invoices', 'citizen_id'],
    array['invoices', 'status'],
    array['invoice_items', 'invoice_id'],
    array['invoice_items', 'service_id'],
    array['payments', 'invoice_id'],
    array['payments', 'citizen_id'],
    array['annual_fees', 'citizen_id'],
    array['annual_fees', 'household_id'],
    array['rental_contracts', 'property_id'],
    array['rental_contracts', 'tenant_id'],
    array['internal_works', 'contractor_id'],
    array['supplier_expenses', 'supplier_id'],
    array['monthly_salaries', 'employee_id'],
    array['committee_members', 'committee_id'],
    array['committee_members', 'citizen_id'],
    array['tasks', 'assigned_to'],
    array['tasks', 'status'],
    array['meeting_attendees', 'meeting_id'],
    array['poll_options', 'poll_id'],
    array['poll_votes', 'poll_id']
  ] loop
    if exists (
      select 1 from information_schema.columns
       where table_schema = 'public' and table_name = ix[1] and column_name = ix[2]
    ) then
      execute format('create index if not exists %I on public.%I (%I)',
                     ix[1] || '_' || ix[2] || '_idx', ix[1], ix[2]);
    end if;
  end loop;
end $$;
