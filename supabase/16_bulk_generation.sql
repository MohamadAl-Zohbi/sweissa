-- =====================================================================
-- 16_bulk_generation.sql  -  create many records with one click
--
--   generate_yearly_fees(...)       one yearly fee per household (billed to
--                                   its head) or per citizen
--   generate_rent_bills(month)      one bill per active rent contract
--   generate_monthly_salaries(...)  one salary row per active employee
--
-- Also: salaries are linked to the EMPLOYEES list (new column
-- monthly_salaries.employee_ref), so employees need no app account.
--
-- Every function:
--   * is for the administrator only
--   * has a PREVIEW mode (p_preview = true): counts only, writes nothing
--   * is safe to run twice: what already exists is skipped, never doubled
--   * runs in one transaction: all or nothing
--   * returns { created, skipped_existing, skipped, notes[] }
-- The money rules of 15_finance.sql still apply to everything created.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 15_finance.sql. One transaction. Re-runnable.
-- =====================================================================

begin;

do $$
begin
  if to_regprocedure('public.finance_status(numeric,numeric)') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. Run 15_finance.sql first.';
  end if;
end $$;

create sequence if not exists public.invoice_number_seq;
grant usage on sequence public.invoice_number_seq to authenticated;


-- ---------------------------------------------------------------- yearly fees
create or replace function public.generate_yearly_fees(
  p_fee_name text,
  p_year     integer,
  p_amount   numeric,
  p_currency text default 'USD',
  p_due_date date default null,
  p_target   text default 'households',   -- 'households' or 'citizens'
  p_preview  boolean default true
)
returns jsonb
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_name     text := nullif(trim(coalesce(p_fee_name, '')), '');
  v_created  int := 0;
  v_existing int := 0;
  r          record;
begin
  if not public.is_admin() then
    raise exception 'Only the administrator can generate fees.';
  end if;
  if v_name is null then
    raise exception 'Give the fee a name.';
  end if;
  if p_year is null or p_year < 2000 or p_year > 2100 then
    raise exception 'Give a year between 2000 and 2100.';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'The amount must be more than 0.';
  end if;
  if p_currency not in ('USD', 'LBP') then
    raise exception 'The currency must be USD or LBP.';
  end if;
  if p_target not in ('households', 'citizens') then
    raise exception 'Choose households or citizens.';
  end if;

  if p_target = 'households' then
    for r in
      select h.id as household_id,
             case when c.archived_at is null then h.head_of_household end as citizen_id
        from public.households h
        left join public.citizens c on c.id = h.head_of_household
       order by h.household_number nulls last, h.created_at
    loop
      if exists (select 1 from public.annual_fees f
                  where f.household_id = r.household_id
                    and f.fiscal_year = p_year
                    and lower(f.fee_name) = lower(v_name)) then
        v_existing := v_existing + 1;
      else
        v_created := v_created + 1;
        if not p_preview then
          insert into public.annual_fees (household_id, citizen_id, fee_name, fiscal_year,
                                          amount, currency, due_date)
          values (r.household_id, r.citizen_id, v_name, p_year, p_amount, p_currency, p_due_date);
        end if;
      end if;
    end loop;
  else
    for r in
      select c.id as citizen_id from public.citizens c
       where c.archived_at is null
       order by c.full_name
    loop
      if exists (select 1 from public.annual_fees f
                  where f.citizen_id = r.citizen_id
                    and f.fiscal_year = p_year
                    and lower(f.fee_name) = lower(v_name)) then
        v_existing := v_existing + 1;
      else
        v_created := v_created + 1;
        if not p_preview then
          insert into public.annual_fees (citizen_id, fee_name, fiscal_year, amount, currency, due_date)
          values (r.citizen_id, v_name, p_year, p_amount, p_currency, p_due_date);
        end if;
      end if;
    end loop;
  end if;

  return jsonb_build_object(
    'created', v_created,
    'skipped_existing', v_existing,
    'skipped', 0,
    'notes', case when p_target = 'citizens'
                  then jsonb_build_array('Archived citizens are not included.')
                  else jsonb_build_array('Each household''s fee is billed to its head (if the head is not archived).')
             end);
end;
$$;


-- ---------------------------------------------------------------- rent bills
create or replace function public.generate_rent_bills(
  p_month   date,                 -- any day of the month
  p_preview boolean default true
)
returns jsonb
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_first    date := date_trunc('month', p_month)::date;
  v_last     date := (date_trunc('month', p_month) + interval '1 month - 1 day')::date;
  v_created  int := 0;
  v_existing int := 0;
  v_skipped  int := 0;
  v_notes    jsonb := '[]'::jsonb;
  v_inv      uuid;
  v_due      date;
  v_label    text := to_char(v_first, 'FMMonth YYYY');
  r          record;
begin
  if not public.is_admin() then
    raise exception 'Only the administrator can generate rent bills.';
  end if;
  if p_month is null then
    raise exception 'Choose a month.';
  end if;

  for r in
    select rc.* from public.rental_contracts rc
     where rc.status = 'active'
       and rc.start_date <= v_last
       and rc.end_date >= v_first
     order by rc.contract_number
  loop
    if exists (select 1 from public.invoices i
                where i.rental_contract_id = r.id
                  and i.status <> 'cancelled'
                  and date_trunc('month', i.due_date::timestamp) = date_trunc('month', v_first::timestamp)) then
      v_existing := v_existing + 1;
      continue;
    end if;
    if coalesce(r.monthly_rent, 0) <= 0 then
      v_skipped := v_skipped + 1;
      v_notes := v_notes || to_jsonb('Contract ' || r.contract_number || ': no monthly rent.');
      continue;
    end if;
    v_created := v_created + 1;
    if p_preview then
      continue;
    end if;
    v_due := least(v_first + (coalesce(r.payment_day, 1) - 1), v_last);
    insert into public.invoices (invoice_number, rental_contract_id, citizen_id, invoice_date,
                                 due_date, currency, description, created_by)
    values ('INV-' || to_char(v_first, 'YYYYMM') || '-R'
              || lpad(nextval('public.invoice_number_seq')::text, 5, '0'),
            r.id, r.tenant_id, current_date, v_due, coalesce(r.currency, 'USD'),
            'Rent ' || v_label || ' · ' || r.contract_number, auth.uid())
    returning id into v_inv;
    insert into public.invoice_items (invoice_id, description, quantity, unit_price, total_price)
    values (v_inv, 'Rent ' || v_label || ' (' || r.contract_number || ')', 1, r.monthly_rent, r.monthly_rent);
  end loop;

  return jsonb_build_object('created', v_created, 'skipped_existing', v_existing,
                            'skipped', v_skipped, 'notes', v_notes);
end;
$$;


-- ---------------------------------------------------------------- salaries
-- On live, monthly_salaries.employee_id points to an APP ACCOUNT (profiles).
-- Employees are only data in the admin system and do not need an account,
-- so a salary now points to the EMPLOYEES list (employee_ref). The old
-- employee_id column stays (optional) for existing rows.
alter table public.monthly_salaries add column if not exists employee_ref uuid;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'monthly_salaries_employee_ref_fkey') then
    alter table public.monthly_salaries add constraint monthly_salaries_employee_ref_fkey
      foreign key (employee_ref) references public.employees (id) on delete set null;
  end if;
end $$;

-- existing salary rows: link them to the employee that has that app account
-- (only when exactly one employee has it)
update public.monthly_salaries s
   set employee_ref = e.id
  from public.employees e
 where s.employee_ref is null
   and s.employee_id is not null
   and e.profile_id = s.employee_id
   and (select count(*) from public.employees e2 where e2.profile_id = s.employee_id) = 1;

-- one salary row per employee and month
create unique index if not exists monthly_salaries_employee_ref_month_key
  on public.monthly_salaries (employee_ref, salary_year, salary_month)
  where employee_ref is not null;
create index if not exists monthly_salaries_employee_ref_idx
  on public.monthly_salaries (employee_ref);

-- one row per active employee with a salary; no app account needed
create or replace function public.generate_monthly_salaries(
  p_year    integer,
  p_month   integer,
  p_preview boolean default true
)
returns jsonb
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_created  int := 0;
  v_existing int := 0;
  v_skipped  int := 0;
  v_notes    jsonb := '[]'::jsonb;
  r          record;
begin
  if not public.is_admin() then
    raise exception 'Only the administrator can generate salaries.';
  end if;
  if p_month is null or p_month < 1 or p_month > 12 or p_year is null or p_year < 2000 or p_year > 2100 then
    raise exception 'Choose a valid month and year.';
  end if;

  for r in
    select e.* from public.employees e
     where coalesce(e.status, 'active') = 'active'
     order by e.full_name
  loop
    if coalesce(r.salary, 0) <= 0 then
      v_skipped := v_skipped + 1;
      v_notes := v_notes || to_jsonb(r.full_name || ': no salary set on the employee.');
      continue;
    end if;
    if exists (select 1 from public.monthly_salaries s
                where s.employee_ref = r.id
                  and s.salary_year = p_year and s.salary_month = p_month) then
      v_existing := v_existing + 1;
      continue;
    end if;
    v_created := v_created + 1;
    if not p_preview then
      insert into public.monthly_salaries (employee_ref, salary_year, salary_month, base_salary,
                                           allowances, deductions, currency, payment_status)
      values (r.id, p_year, p_month, r.salary, 0, 0, coalesce(r.currency, 'USD'), 'pending');
    end if;
  end loop;

  return jsonb_build_object('created', v_created, 'skipped_existing', v_existing,
                            'skipped', v_skipped, 'notes', v_notes);
end;
$$;

revoke all on function public.generate_yearly_fees(text, integer, numeric, text, date, text, boolean) from public, anon;
revoke all on function public.generate_rent_bills(date, boolean) from public, anon;
revoke all on function public.generate_monthly_salaries(integer, integer, boolean) from public, anon;
grant execute on function public.generate_yearly_fees(text, integer, numeric, text, date, text, boolean) to authenticated;
grant execute on function public.generate_rent_bills(date, boolean) to authenticated;
grant execute on function public.generate_monthly_salaries(integer, integer, boolean) to authenticated;

commit;
