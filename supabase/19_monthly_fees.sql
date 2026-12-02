-- =====================================================================
-- 19_monthly_fees.sql  -  a fee for every household, every month
--
-- The admin presses "Generate monthly fees" (e.g. waste collection,
-- 10 USD, December 2026): every household (billed to its head) or every
-- citizen gets that fee for that month. A monthly fee is an ordinary row
-- of annual_fees with a month, so everything already built applies:
-- Receive payment creates its bill, receipts, exemption, the citizen's
-- Money box and statement, "still to collect" and the alerts.
--
--   annual_fees.fee_month  NEW, optional: 1-12 = monthly fee for that
--                          month; empty = yearly fee (as before)
--
--   generate_monthly_fees(name, year, month, amount, currency, due date,
--                         target, preview)
--     * administrator only; PREVIEW writes nothing; all or nothing
--     * running it twice for the same month never doubles: a household /
--       citizen that already has this fee for this month is skipped
--     * due date: the one given, otherwise the last day of that month
--
-- generate_yearly_fees (16) is updated to look only at yearly fees, so a
-- monthly and a yearly fee with the same name do not block each other.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 15 and 16. One transaction. Re-runnable.
-- =====================================================================

begin;

do $$
begin
  if to_regprocedure('public.generate_yearly_fees(text,integer,numeric,text,date,text,boolean)') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. Run 16_bulk_generation.sql first.';
  end if;
end $$;

alter table public.annual_fees add column if not exists fee_month integer;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'annual_fees_fee_month_check') then
    alter table public.annual_fees add constraint annual_fees_fee_month_check
      check (fee_month is null or fee_month between 1 and 12);
  end if;
end $$;
create index if not exists annual_fees_period_idx
  on public.annual_fees (fiscal_year, fee_month);


-- ---------------------------------------------------------------- monthly
create or replace function public.generate_monthly_fees(
  p_fee_name text,
  p_year     integer,
  p_month    integer,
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
  v_due      date;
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
  if p_month is null or p_month < 1 or p_month > 12 then
    raise exception 'Choose a valid month and year.';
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
  v_due := coalesce(p_due_date, (make_date(p_year, p_month, 1) + interval '1 month - 1 day')::date);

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
                    and f.fiscal_year = p_year and f.fee_month = p_month
                    and lower(f.fee_name) = lower(v_name)) then
        v_existing := v_existing + 1;
      else
        v_created := v_created + 1;
        if not p_preview then
          insert into public.annual_fees (household_id, citizen_id, fee_name, fiscal_year, fee_month,
                                          amount, currency, due_date)
          values (r.household_id, r.citizen_id, v_name, p_year, p_month, p_amount, p_currency, v_due);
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
                  where f.citizen_id = r.citizen_id and f.household_id is null
                    and f.fiscal_year = p_year and f.fee_month = p_month
                    and lower(f.fee_name) = lower(v_name)) then
        v_existing := v_existing + 1;
      else
        v_created := v_created + 1;
        if not p_preview then
          insert into public.annual_fees (citizen_id, fee_name, fiscal_year, fee_month, amount, currency, due_date)
          values (r.citizen_id, v_name, p_year, p_month, p_amount, p_currency, v_due);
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

revoke all on function public.generate_monthly_fees(text, integer, integer, numeric, text, date, text, boolean) from public, anon;
grant execute on function public.generate_monthly_fees(text, integer, integer, numeric, text, date, text, boolean) to authenticated;


-- ---------------------------------------------------------------- yearly: yearly fees only
create or replace function public.generate_yearly_fees(
  p_fee_name text,
  p_year     integer,
  p_amount   numeric,
  p_currency text default 'USD',
  p_due_date date default null,
  p_target   text default 'households',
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
                    and f.fiscal_year = p_year and f.fee_month is null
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
                    and f.fiscal_year = p_year and f.fee_month is null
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

commit;
