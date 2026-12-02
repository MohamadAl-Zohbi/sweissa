-- =====================================================================
-- 21_overview_summary.sql  -  Overview totals and charts counted in
--                             the database
--
-- The Overview page used to download rows (open bills, complaints,
-- transactions) and add them up in the app. Supabase sends at most 1,000
-- rows per request, so with more data the numbers were silently too low
-- (e.g. "money still owed" counted 1,000 of 6,001 open bills).
-- These two functions return only the totals, whatever the table size.
--
--   overview_owed()
--     money still owed on open bills (unpaid / partly paid), per
--     currency - USD and LBP are never added together
--
--   overview_activity(from_month, utc_offset_minutes)
--     new complaints and new transactions per month since from_month,
--     and all complaints per status. Months follow the admin's clock
--     (utc_offset_minutes, e.g. 120 for Beirut in winter).
--
-- Both: administrator only, read-only, change nothing. They run with the
-- caller's rights, so the normal access rules also apply.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 15 and 17. Run before 20. One transaction. Re-runnable.
-- =====================================================================

begin;

do $$
begin
  if not exists (select 1 from information_schema.columns
                  where table_schema = 'public' and table_name = 'invoices'
                    and column_name = 'paid_amount')
     or to_regprocedure('public.is_admin()') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. Run 15_finance.sql first.';
  end if;
end $$;

create or replace function public.overview_owed()
returns table (currency text, amount numeric)
language plpgsql
stable
security invoker
set search_path = public
as $$
begin
  if not (select public.is_admin()) then
    raise exception 'Only the administrator can see the overview.' using errcode = '42501';
  end if;
  return query
    select i.currency, sum(i.total_amount - coalesce(i.paid_amount, 0))
      from public.invoices i
     where i.status in ('unpaid', 'partially_paid')
       and i.total_amount - coalesce(i.paid_amount, 0) > 0
     group by i.currency
     order by i.currency;
end $$;

create or replace function public.overview_activity(
  p_from date,
  p_utc_offset_minutes integer default 0
)
returns json
language plpgsql
stable
security invoker
set search_path = public
as $$
declare
  o interval := make_interval(mins => coalesce(p_utc_offset_minutes, 0));
  result json;
begin
  if not (select public.is_admin()) then
    raise exception 'Only the administrator can see the overview.' using errcode = '42501';
  end if;
  if p_from is null then
    raise exception 'Choose the first month.' using errcode = '22023';
  end if;

  select json_build_object(
    'complaints_by_month', coalesce((
      select json_agg(json_build_object('month', m, 'n', n) order by m)
        from (select date_trunc('month', (c.created_at at time zone 'UTC') + o)::date m,
                     count(*) n
                from public.complaints c
               -- same moment as "first day of from_month, admin's clock"
               where c.created_at >= (p_from::timestamp - o) at time zone 'UTC'
               group by 1) x), '[]'::json),
    'transactions_by_month', coalesce((
      select json_agg(json_build_object('month', m, 'n', n) order by m)
        from (select date_trunc('month', (t.created_at at time zone 'UTC') + o)::date m,
                     count(*) n
                from public.citizen_transactions t
               where t.created_at >= (p_from::timestamp - o) at time zone 'UTC'
               group by 1) x), '[]'::json),
    'complaints_by_status', coalesce((
      select json_object_agg(s, n)
        from (select coalesce(c.status, 'pending') s, count(*) n
                from public.complaints c
               group by 1) x), '{}'::json)
  ) into result;
  return result;
end $$;

revoke all on function public.overview_owed() from public, anon;
revoke all on function public.overview_activity(date, integer) from public, anon;
grant execute on function public.overview_owed() to authenticated;
grant execute on function public.overview_activity(date, integer) to authenticated;

commit;
