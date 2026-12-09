-- 31_bill_reminders.sql
-- Reminders for bills AND fees (yearly / monthly) that wait for a payment,
-- sent as notifications in the users app (26_notifications.sql). A daily job (pg_cron, 06:00 UTC =
-- 08:00 in Lebanon) runs send_bill_reminders():
--
--   * 'bill_due_soon'  the due date is in 0 to 3 days
--   * 'bill_overdue'   the due date has passed (sent once; a bill that is
--                      more than 7 days late when this starts is skipped,
--                      so old bills do not flood the citizen on day one)
--   * only bills that are unpaid / partially paid, of a citizen with an
--     account; never cancelled / paid / exempted bills
--   * each reminder is sent ONCE per bill (table bill_reminders), so running
--     the job twice, or by hand, sends nothing new
--   * if the admin moves the due date, the reminders of the bill start again
--   * fees (annual_fees, yearly or monthly) the same way: 'fee_due_soon' /
--     'fee_overdue', to the citizen of the fee or the HEAD of the household
--     (like the "new fee" notification); a fee that already has an open
--     bill is skipped (the bill gets its own reminder); log: fee_reminders
--
-- Needs the pg_cron extension (Supabase: Database > Extensions). Run after
-- 30 (payment proofs). Safe to run again.

create table if not exists public.bill_reminders (
  invoice_id uuid not null references public.invoices(id) on delete cascade,
  kind       text not null check (kind in ('bill_due_soon', 'bill_overdue')),
  due_date   date not null,
  sent_at    timestamptz not null default now(),
  primary key (invoice_id, kind, due_date)
);

alter table public.bill_reminders enable row level security;
-- written only by the job; the admin may read it
revoke all on public.bill_reminders from anon, authenticated;
grant select on public.bill_reminders to authenticated;
drop policy if exists "Admin reads bill reminders" on public.bill_reminders;
create policy "Admin reads bill reminders" on public.bill_reminders
  for select to authenticated using ((select public.is_admin()));

create table if not exists public.fee_reminders (
  fee_id     uuid not null references public.annual_fees(id) on delete cascade,
  kind       text not null check (kind in ('fee_due_soon', 'fee_overdue')),
  due_date   date not null,
  sent_at    timestamptz not null default now(),
  primary key (fee_id, kind, due_date)
);

alter table public.fee_reminders enable row level security;
revoke all on public.fee_reminders from anon, authenticated;
grant select on public.fee_reminders to authenticated;
drop policy if exists "Admin reads fee reminders" on public.fee_reminders;
create policy "Admin reads fee reminders" on public.fee_reminders
  for select to authenticated using ((select public.is_admin()));

-- the notification kinds (the full list, the same in 26, 29, 30, 31, 32 and 34)
alter table public.notifications drop constraint if exists notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in
  ('report_status', 'new_bill', 'payment', 'new_fee', 'request_status',
   'bill_cancelled', 'payment_cancelled', 'fee_exempted', 'appointment',
   'proof_rejected', 'bill_due_soon', 'bill_overdue', 'fee_due_soon',
   'fee_overdue', 'announcement', 'service_request'));

-- ------------------------------------------------------------ the job
-- returns how many reminders were sent
create or replace function public.send_bill_reminders()
returns integer
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_today date := (now() at time zone 'Asia/Beirut')::date;
  v_count integer := 0;
  r record;
begin
  -- one run at a time
  perform pg_advisory_xact_lock(hashtextextended('bill_reminders', 31));

  for r in
    select i.id, i.citizen_id, i.invoice_number, i.description, i.due_date,
           i.currency, i.total_amount - coalesce(i.paid_amount, 0) as left_to_pay,
           case when i.due_date >= v_today then 'bill_due_soon' else 'bill_overdue' end as kind
      from public.invoices i
      join public.citizens c on c.id = i.citizen_id and c.profile_id is not null
     where i.status in ('unpaid', 'partially_paid')
       and i.due_date is not null
       and i.total_amount - coalesce(i.paid_amount, 0) > 0
       and i.due_date between v_today - 7 and v_today + 3
  loop
    insert into public.bill_reminders (invoice_id, kind, due_date)
    values (r.id, r.kind, r.due_date)
    on conflict do nothing;
    if found then
      perform public._notify_citizen(r.citizen_id, r.kind, jsonb_build_object(
        'invoice_id', r.id,
        'invoice_number', r.invoice_number,
        'description', r.description,
        'due_date', r.due_date,
        'days', r.due_date - v_today,
        'amount', r.left_to_pay,
        'currency', coalesce(r.currency, 'USD')));
      v_count := v_count + 1;
    end if;
  end loop;

  -- fees (yearly / monthly) without an open bill
  for r in
    select f.id, c.id as citizen_id, f.fee_name, f.fiscal_year, f.fee_month,
           f.due_date, f.currency, f.household_id is not null as household,
           f.amount - coalesce(f.paid_amount, 0) as left_to_pay,
           case when f.due_date >= v_today then 'fee_due_soon' else 'fee_overdue' end as kind
      from public.annual_fees f
      left join public.households h on h.id = f.household_id
      join public.citizens c on c.id = coalesce(f.citizen_id, h.head_of_household)
                             and c.profile_id is not null
     where f.status in ('unpaid', 'partially_paid')
       and f.due_date is not null
       and f.amount - coalesce(f.paid_amount, 0) > 0
       and f.due_date between v_today - 7 and v_today + 3
       and not exists (select 1 from public.invoices i
                        where i.annual_fee_id = f.id and i.status <> 'cancelled')
  loop
    insert into public.fee_reminders (fee_id, kind, due_date)
    values (r.id, r.kind, r.due_date)
    on conflict do nothing;
    if found then
      perform public._notify_citizen(r.citizen_id, r.kind, jsonb_build_object(
        'fee_id', r.id,
        'fee_name', r.fee_name,
        'year', r.fiscal_year,
        'month', r.fee_month,
        'household', r.household,
        'due_date', r.due_date,
        'days', r.due_date - v_today,
        'amount', r.left_to_pay,
        'currency', coalesce(r.currency, 'USD')));
      v_count := v_count + 1;
    end if;
  end loop;
  return v_count;
end;
$$;

-- only the job (and the database owner) runs it
revoke all on function public.send_bill_reminders() from public, anon, authenticated;

-- ------------------------------------------------------------ schedule
create extension if not exists pg_cron;

do $$
begin
  if exists (select 1 from cron.job where jobname = 'bill-reminders') then
    perform cron.unschedule('bill-reminders');
  end if;
  perform cron.schedule('bill-reminders', '0 6 * * *', 'select public.send_bill_reminders()');
end $$;
