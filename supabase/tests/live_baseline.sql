-- =====================================================================
-- LIVE BASELINE - LOCAL TESTING ONLY. Never run this on the live project.
--
-- An exact copy of the structure of the live Supabase project
-- (orqvkzdkjngdinhcuhwc) as exported on 2026-11-30, BEFORE our
-- migrations 06 and 09-12: tables, columns, defaults, required fields,
-- allowed values, links, access rules (RLS), functions and triggers.
-- Rebuilt from the read-only structure queries (no data).
--
-- The local test database starts from this file, then our migrations run
-- on top - the same order as on the live project.
-- (numeric precisions are taken from the schema document.)
-- =====================================================================

-- ---------------------------------------------------------------- profiles
create table public.profiles (
  id                   uuid primary key references auth.users (id) on delete cascade,
  full_name            text not null default ''::text,
  phone                text,
  email                text,
  role                 text not null default 'user'::text
                         constraint profiles_role_check check (role = any (array['admin'::text, 'user'::text])),
  avatar_url           text,
  is_active            boolean not null default true,
  created_at           timestamptz default now(),
  updated_at           timestamptz default now(),
  must_change_password boolean not null default false,
  device_id            text,
  device_name          text,
  device_bound_at      timestamptz
);

-- ---------------------------------------------------------------- citizens
create table public.citizens (
  id             uuid primary key default gen_random_uuid(),
  profile_id     uuid constraint citizens_profile_id_fkey references public.profiles (id) on delete set null,
  full_name      text not null,
  father_name    text,
  mother_name    text,
  national_id    text constraint citizens_national_id_key unique,
  date_of_birth  date,
  gender         text constraint citizens_gender_check
                   check (gender = any (array['male'::text, 'female'::text, 'other'::text])),
  phone          text,
  email          text,
  address        text,
  neighborhood   text,
  family_members integer default 1,
  notes          text,
  created_at     timestamptz default now(),
  updated_at     timestamptz default now()
);

create table public.households (
  id                uuid primary key default gen_random_uuid(),
  household_number  text constraint households_household_number_key unique,
  head_of_household uuid references public.citizens (id) on delete set null,
  address           text,
  neighborhood      text,
  number_of_members integer default 1,
  housing_type      text,
  ownership_type    text,
  notes             text,
  created_at        timestamptz default now()
);

-- ---------------------------------------------------------------- requests
create table public.citizen_transactions (
  id                 uuid primary key default gen_random_uuid(),
  transaction_number text not null constraint citizen_transactions_transaction_number_key unique,
  citizen_id         uuid references public.citizens (id) on delete set null,
  transaction_type   text not null,
  title              text not null,
  description        text,
  status             text default 'pending'::text constraint citizen_transactions_status_check
                       check (status = any (array['pending'::text, 'processing'::text, 'approved'::text, 'rejected'::text, 'completed'::text])),
  assigned_to        uuid references public.profiles (id) on delete set null,
  transaction_date   timestamptz default now(),
  completed_at       timestamptz,
  notes              text,
  created_at         timestamptz default now()
);

create table public.pen_appointments (
  id               uuid primary key default gen_random_uuid(),
  citizen_id       uuid references public.citizens (id) on delete set null,
  appointment_date date not null,
  appointment_time time not null,
  subject          text not null,
  description      text,
  status           text default 'pending'::text constraint pen_appointments_status_check
                     check (status = any (array['pending'::text, 'confirmed'::text, 'completed'::text, 'cancelled'::text])),
  assigned_to      uuid references public.profiles (id) on delete set null,
  notes            text,
  created_at       timestamptz default now()
);

create table public.complaints (
  id             uuid primary key default gen_random_uuid(),
  citizen_id     uuid references public.citizens (id) on delete set null,
  title          text not null,
  description    text not null,
  category       text,
  location       text,
  latitude       double precision,
  longitude      double precision,
  attachment_url text,
  status         text default 'pending'::text constraint complaints_status_check
                   check (status = any (array['pending'::text, 'reviewing'::text, 'in_progress'::text, 'resolved'::text, 'rejected'::text])),
  assigned_to    uuid references public.profiles (id) on delete set null,
  resolution     text,
  resolved_at    timestamptz,
  created_at     timestamptz default now()
);

create table public.citizen_suggestions (
  id             uuid primary key default gen_random_uuid(),
  citizen_id     uuid references public.citizens (id) on delete set null,
  title          text not null,
  description    text not null,
  category       text,
  status         text default 'open'::text constraint citizen_suggestions_status_check
                   check (status = any (array['open'::text, 'reviewing'::text, 'accepted'::text, 'rejected'::text, 'implemented'::text])),
  admin_response text,
  created_at     timestamptz default now(),
  updated_at     timestamptz default now()
);

create table public.documents (
  id              uuid primary key default gen_random_uuid(),
  document_number text constraint documents_document_number_key unique,
  citizen_id      uuid references public.citizens (id) on delete set null,
  title           text not null,
  document_type   text,
  description     text,
  file_url        text,
  issue_date      date,
  expiry_date     date,
  status          text default 'active'::text,
  created_by      uuid references public.profiles (id) on delete set null,
  created_at      timestamptz default now()
);

-- ---------------------------------------------------------------- public
create table public.news (
  id           uuid primary key default gen_random_uuid(),
  title        text not null,
  content      text not null,
  summary      text,
  cover_image  text,
  category     text,
  author_id    uuid references public.profiles (id) on delete set null,
  is_published boolean default false,
  published_at timestamptz,
  created_at   timestamptz default now(),
  updated_at   timestamptz default now()
);

create table public.services (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  description text,
  category    text,
  price       numeric(12,2) not null default 0,
  currency    text default 'USD'::text,
  is_active   boolean default true,
  created_at  timestamptz default now(),
  updated_at  timestamptz default now()
);

-- ---------------------------------------------------------------- finance
create table public.invoices (
  id             uuid primary key default gen_random_uuid(),
  invoice_number text not null constraint invoices_invoice_number_key unique,
  citizen_id     uuid references public.citizens (id) on delete set null,
  invoice_date   date default current_date,
  due_date       date,
  subtotal       numeric(12,2) default 0,
  discount       numeric(12,2) default 0,
  total_amount   numeric(12,2) not null default 0,
  paid_amount    numeric(12,2) default 0,
  currency       text default 'USD'::text,
  status         text default 'unpaid'::text constraint invoices_status_check
                   check (status = any (array['unpaid'::text, 'partially_paid'::text, 'paid'::text, 'cancelled'::text])),
  description    text,
  created_by     uuid references public.profiles (id) on delete set null,
  created_at     timestamptz default now()
);

create table public.invoice_items (
  id          uuid primary key default gen_random_uuid(),
  invoice_id  uuid not null references public.invoices (id) on delete cascade,
  service_id  uuid references public.services (id) on delete set null,
  description text not null,
  quantity    numeric(12,2) default 1,
  unit_price  numeric(12,2) not null,
  total_price numeric(12,2) not null,
  created_at  timestamptz default now()
);

create table public.payments (
  id               uuid primary key default gen_random_uuid(),
  invoice_id       uuid references public.invoices (id) on delete set null,
  citizen_id       uuid references public.citizens (id) on delete set null,
  receipt_number   text constraint payments_receipt_number_key unique,
  amount           numeric(12,2) not null,
  currency         text default 'USD'::text,
  payment_method   text,
  payment_date     timestamptz default now(),
  reference_number text,
  received_by      uuid references public.profiles (id) on delete set null,
  notes            text,
  created_at       timestamptz default now()
);

create table public.annual_fees (
  id           uuid primary key default gen_random_uuid(),
  citizen_id   uuid references public.citizens (id) on delete set null,
  household_id uuid references public.households (id) on delete set null,
  fee_name     text not null,
  fiscal_year  integer not null,
  amount       numeric(12,2) not null,
  paid_amount  numeric(12,2) default 0,
  currency     text default 'USD'::text,
  due_date     date,
  status       text default 'unpaid'::text constraint annual_fees_status_check
                 check (status = any (array['unpaid'::text, 'partially_paid'::text, 'paid'::text, 'exempted'::text])),
  notes        text,
  created_at   timestamptz default now()
);

-- ---------------------------------------------------------------- properties & assets
create table public.properties (
  id              uuid primary key default gen_random_uuid(),
  property_number text constraint properties_property_number_key unique,
  name            text not null,
  property_type   text,
  address         text,
  neighborhood    text,
  area            numeric(12,2),
  area_unit       text default 'm2'::text,
  ownership_type  text,
  estimated_value numeric(12,2),
  currency        text default 'USD'::text,
  status          text default 'active'::text,
  description     text,
  documents_url   text,
  created_at      timestamptz default now(),
  updated_at      timestamptz default now()
);

create table public.rental_contracts (
  id              uuid primary key default gen_random_uuid(),
  contract_number text not null constraint rental_contracts_contract_number_key unique,
  property_id     uuid references public.properties (id) on delete set null,
  tenant_id       uuid references public.citizens (id) on delete set null,
  start_date      date not null,
  end_date        date not null,
  monthly_rent    numeric(12,2) not null,
  currency        text default 'USD'::text,
  payment_day     integer,
  status          text default 'active'::text constraint rental_contracts_status_check
                    check (status = any (array['active'::text, 'expired'::text, 'terminated'::text])),
  contract_file   text,
  notes           text,
  created_at      timestamptz default now()
);

create table public.assets (
  id             uuid primary key default gen_random_uuid(),
  asset_number   text constraint assets_asset_number_key unique,
  name           text not null,
  category       text,
  description    text,
  serial_number  text,
  purchase_date  date,
  purchase_price numeric(12,2),
  currency       text default 'USD'::text,
  quantity       integer default 1,
  condition      text default 'good'::text,
  location       text,
  assigned_to    uuid references public.profiles (id) on delete set null,
  status         text default 'available'::text,
  created_at     timestamptz default now()
);

-- ---------------------------------------------------------------- suppliers & projects
create table public.suppliers (
  id             uuid primary key default gen_random_uuid(),
  name           text not null,
  supplier_type  text,
  contact_person text,
  phone          text,
  email          text,
  address        text,
  tax_number     text,
  notes          text,
  is_active      boolean default true,
  created_at     timestamptz default now()
);

create table public.internal_works (
  id                  uuid primary key default gen_random_uuid(),
  project_number      text constraint internal_works_project_number_key unique,
  title               text not null,
  description         text,
  work_type           text,
  location            text,
  budget              numeric(14,2),
  currency            text default 'USD'::text,
  start_date          date,
  expected_end_date   date,
  actual_end_date     date,
  progress_percentage numeric(5,2) default 0 constraint internal_works_progress_percentage_check
                        check (progress_percentage >= 0::numeric and progress_percentage <= 100::numeric),
  status              text default 'planned'::text constraint internal_works_status_check
                        check (status = any (array['planned'::text, 'in_progress'::text, 'completed'::text, 'suspended'::text, 'cancelled'::text])),
  responsible_id      uuid references public.profiles (id) on delete set null,
  contractor_id       uuid references public.suppliers (id) on delete set null,
  created_at          timestamptz default now()
);

create table public.supplier_expenses (
  id             uuid primary key default gen_random_uuid(),
  supplier_id    uuid references public.suppliers (id) on delete set null,
  expense_number text constraint supplier_expenses_expense_number_key unique,
  title          text not null,
  description    text,
  amount         numeric(12,2) not null,
  currency       text default 'USD'::text,
  expense_date   date default current_date,
  payment_status text default 'unpaid'::text,
  invoice_file   text,
  recorded_by    uuid references public.profiles (id) on delete set null,
  created_at     timestamptz default now()
);

-- ---------------------------------------------------------------- administration
create table public.employees (
  id                uuid primary key default gen_random_uuid(),
  profile_id        uuid references public.profiles (id) on delete set null,
  employee_number   text not null constraint employees_employee_number_key unique,
  full_name         text not null,
  job_title         text,
  department        text,
  employment_type   text,
  phone             text,
  email             text,
  address           text,
  hire_date         date,
  contract_end_date date,
  salary            numeric(12,2),
  currency          text default 'USD'::text,
  status            text default 'active'::text,
  notes             text,
  created_at        timestamptz default now()
);

create table public.monthly_salaries (
  id             uuid primary key default gen_random_uuid(),
  employee_id    uuid references public.profiles (id) on delete set null,
  salary_month   integer not null constraint monthly_salaries_salary_month_check
                   check (salary_month >= 1 and salary_month <= 12),
  salary_year    integer not null,
  base_salary    numeric(12,2) not null default 0,
  allowances     numeric(12,2) default 0,
  deductions     numeric(12,2) default 0,
  net_salary     numeric(12,2) not null default 0,
  currency       text default 'USD'::text,
  payment_date   date,
  payment_status text default 'pending'::text constraint monthly_salaries_payment_status_check
                   check (payment_status = any (array['pending'::text, 'paid'::text, 'cancelled'::text])),
  notes          text,
  created_at     timestamptz default now(),
  constraint monthly_salaries_employee_id_salary_month_salary_year_key
    unique (employee_id, salary_month, salary_year)
);

create table public.committees (
  id             uuid primary key default gen_random_uuid(),
  name           text not null,
  description    text,
  committee_type text,
  chairman_id    uuid references public.citizens (id) on delete set null,
  start_date     date,
  end_date       date,
  status         text default 'active'::text,
  created_at     timestamptz default now()
);

create table public.committee_members (
  id           uuid primary key default gen_random_uuid(),
  committee_id uuid not null references public.committees (id) on delete cascade,
  citizen_id   uuid references public.citizens (id) on delete set null,
  member_name  text,
  position     text,
  joined_at    date,
  created_at   timestamptz default now()
);

create table public.tasks (
  id           uuid primary key default gen_random_uuid(),
  title        text not null,
  description  text,
  assigned_to  uuid references public.profiles (id) on delete set null,
  created_by   uuid references public.profiles (id) on delete set null,
  priority     text default 'medium'::text constraint tasks_priority_check
                 check (priority = any (array['low'::text, 'medium'::text, 'high'::text, 'urgent'::text])),
  status       text default 'pending'::text constraint tasks_status_check
                 check (status = any (array['pending'::text, 'in_progress'::text, 'completed'::text, 'cancelled'::text])),
  start_date   date,
  due_date     date,
  completed_at date,
  created_at   timestamptz default now()
);

create table public.meetings (
  id           uuid primary key default gen_random_uuid(),
  title        text not null,
  description  text,
  meeting_date date not null,
  meeting_time time,
  location     text,
  organizer_id uuid references public.profiles (id) on delete set null,
  minutes_file text,
  status       text default 'scheduled'::text,
  created_at   timestamptz default now()
);

create table public.meeting_attendees (
  id                uuid primary key default gen_random_uuid(),
  meeting_id        uuid not null references public.meetings (id) on delete cascade,
  profile_id        uuid references public.profiles (id) on delete set null,
  attendee_name     text,
  attendance_status text default 'invited'::text,
  created_at        timestamptz default now()
);

create table public.decisions (
  id              uuid primary key default gen_random_uuid(),
  decision_number text constraint decisions_decision_number_key unique,
  title           text not null,
  description     text,
  decision_date   date,
  issued_by       text,
  category        text,
  attachment_url  text,
  status          text default 'active'::text,
  created_by      uuid references public.profiles (id) on delete set null,
  created_at      timestamptz default now()
);

-- ---------------------------------------------------------------- polls & settings
create table public.polls (
  id                   uuid primary key default gen_random_uuid(),
  title                text not null,
  description          text,
  start_date           timestamptz default now(),
  end_date             timestamptz,
  status               text default 'open'::text constraint polls_status_check
                         check (status = any (array['draft'::text, 'open'::text, 'closed'::text])),
  allow_multiple_votes boolean default false,
  created_by           uuid references public.profiles (id) on delete set null,
  created_at           timestamptz default now()
);

create table public.poll_options (
  id            uuid primary key default gen_random_uuid(),
  poll_id       uuid not null references public.polls (id) on delete cascade,
  option_text   text not null,
  display_order integer default 0,
  created_at    timestamptz default now()
);

create table public.poll_votes (
  id               uuid primary key default gen_random_uuid(),
  poll_id          uuid not null references public.polls (id) on delete cascade,
  option_id        uuid not null references public.poll_options (id) on delete cascade,
  profile_id       uuid references public.profiles (id) on delete cascade,
  voter_identifier text,
  created_at       timestamptz default now()
);

create table public.municipality_settings (
  id                 uuid primary key default gen_random_uuid(),
  municipality_name  text not null default 'بلدية السويْسِيّة'::text,
  logo_url           text,
  phone              text,
  email              text,
  address            text,
  website            text,
  currency           text default 'USD'::text,
  secondary_currency text default 'LBP'::text,
  description        text,
  updated_at         timestamptz default now()
);


-- =====================================================================
-- FUNCTIONS (exactly as exported from the live project)
-- =====================================================================
CREATE OR REPLACE FUNCTION public.admin_reset_device(p_user_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_admin() then
    raise exception 'Only admins can reset a device';
  end if;

  update public.profiles
     set device_id = null, device_name = null, device_bound_at = null
   where id = p_user_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.check_device(p_device_id text, p_device_name text DEFAULT NULL::text, p_claim boolean DEFAULT false)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_profile public.profiles%rowtype;
begin
  if auth.uid() is null then
    return 'no_profile';
  end if;

  if p_device_id is null or length(trim(p_device_id)) = 0 then
    raise exception 'device id is required';
  end if;

  select * into v_profile
    from public.profiles
   where id = (select auth.uid())
   for update;                       -- avoids two phones claiming at once

  if not found then
    return 'no_profile';
  end if;

  if v_profile.is_active is not true then
    return 'frozen';
  end if;

  if v_profile.device_id is null then
    if not p_claim then
      return 'other_device';          -- not linked: must log in again
    end if;
    perform set_config('app.device_claim', 'on', true);
    update public.profiles
       set device_id       = p_device_id,
           device_name     = left(p_device_name, 120),
           device_bound_at = now()
     where id = v_profile.id;
    return 'ok';
  end if;

  if v_profile.device_id = p_device_id then
    return 'ok';
  end if;

  return 'other_device';
end;
$function$;

CREATE OR REPLACE FUNCTION public.handle_new_user()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
    INSERT INTO public.profiles (id, full_name, email)
    VALUES (
        NEW.id,
        COALESCE(NEW.raw_user_meta_data->>'full_name', ''),
        NEW.email
    )
    ON CONFLICT (id) DO NOTHING;
    RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.is_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid())
      and role = 'admin'
      and is_active = true
  );
$function$;

CREATE OR REPLACE FUNCTION public.mark_password_changed()
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.profiles
     set must_change_password = false
   where id = (select auth.uid());
$function$;

CREATE OR REPLACE FUNCTION public.protect_device_columns()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is not null
     and not public.is_admin()
     and coalesce(current_setting('app.device_claim', true), '') <> 'on'
     and (new.device_id       is distinct from old.device_id
       or new.device_name     is distinct from old.device_name
       or new.device_bound_at is distinct from old.device_bound_at) then
    raise exception 'You are not allowed to change the linked device';
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.protect_profile_role()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    IF auth.uid() IS NOT NULL
       AND NOT public.is_admin()
       AND (
           NEW.role IS DISTINCT FROM OLD.role
           OR NEW.is_active IS DISTINCT FROM OLD.is_active
       )
    THEN
        RAISE EXCEPTION 'You cannot modify your account permissions';
    END IF;
    RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.set_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$function$;


-- =====================================================================
-- TRIGGERS
-- =====================================================================
create trigger set_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();
create trigger set_updated_at before update on public.citizens
  for each row execute function public.set_updated_at();
create trigger set_updated_at before update on public.citizen_suggestions
  for each row execute function public.set_updated_at();
create trigger set_updated_at before update on public.news
  for each row execute function public.set_updated_at();
create trigger set_updated_at before update on public.services
  for each row execute function public.set_updated_at();
create trigger set_updated_at before update on public.properties
  for each row execute function public.set_updated_at();

create trigger protect_profile_role_trigger before update on public.profiles
  for each row execute function public.protect_profile_role();
create trigger protect_device_columns before update on public.profiles
  for each row execute function public.protect_device_columns();

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();


-- =====================================================================
-- ACCESS RULES (RLS on for every table + the live policies)
-- =====================================================================
do $$
declare
  t text;
begin
  foreach t in array array[
    'profiles', 'citizens', 'households', 'citizen_transactions', 'pen_appointments',
    'complaints', 'citizen_suggestions', 'documents', 'news', 'services', 'invoices',
    'invoice_items', 'payments', 'annual_fees', 'properties', 'rental_contracts',
    'assets', 'suppliers', 'internal_works', 'supplier_expenses', 'employees',
    'monthly_salaries', 'committees', 'committee_members', 'tasks', 'meetings',
    'meeting_attendees', 'decisions', 'polls', 'poll_options', 'poll_votes',
    'municipality_settings'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format(
      'create policy admin_full_access on public.%I for all to authenticated '
      'using (is_admin()) with check (is_admin())', t);
  end loop;
end $$;

create policy profile_read_own on public.profiles for select to authenticated
  using (id = (select auth.uid() as uid));
create policy profile_update_own on public.profiles for update to authenticated
  using (id = (select auth.uid() as uid)) with check (id = (select auth.uid() as uid));
create policy "Read own profile" on public.profiles for select to authenticated
  using (id = auth.uid());

create policy public_read_published_news on public.news for select to anon, authenticated
  using (is_published = true);
create policy "Anyone reads published news" on public.news for select to anon, authenticated
  using (is_published = true);
create policy "Admin reads all news" on public.news for select to authenticated
  using (is_admin());
create policy "Admin inserts news" on public.news for insert to authenticated
  with check (is_admin());
create policy "Admin updates news" on public.news for update to authenticated
  using (is_admin()) with check (is_admin());
create policy "Admin deletes news" on public.news for delete to authenticated
  using (is_admin());

create policy public_read_services on public.services for select to anon, authenticated
  using (is_active = true);

create policy public_read_open_polls on public.polls for select to anon, authenticated
  using ((status = 'open'::text) and ((end_date is null) or (end_date > now())));
create policy public_read_poll_options on public.poll_options for select to anon, authenticated
  using (exists (select 1 from polls
                  where polls.id = poll_options.poll_id and polls.status = 'open'::text
                    and (polls.end_date is null or polls.end_date > now())));

create policy citizen_create_suggestions on public.citizen_suggestions for insert to authenticated
  with check (exists (select 1 from citizens
                       where citizens.id = citizen_suggestions.citizen_id
                         and citizens.profile_id = (select auth.uid() as uid)));
create policy citizen_create_complaints on public.complaints for insert to authenticated
  with check (exists (select 1 from citizens
                       where citizens.id = complaints.citizen_id
                         and citizens.profile_id = (select auth.uid() as uid)));

create policy authenticated_vote on public.poll_votes for insert to authenticated
  with check ((profile_id = (select auth.uid() as uid))
              and (exists (select 1 from polls
                            where polls.id = poll_votes.poll_id and polls.status = 'open'::text
                              and (polls.end_date is null or polls.end_date > now())))
              and (exists (select 1 from poll_options
                            where poll_options.id = poll_votes.option_id
                              and poll_options.poll_id = poll_votes.poll_id)));
