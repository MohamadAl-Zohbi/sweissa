-- =====================================================================
-- 26_notifications.sql  -  in-app notifications for the users app
--
-- The DATABASE writes a notification for the person concerned whenever
-- something happens, wherever the change comes from (admin app, bulk
-- generation, SQL Editor):
--
--   report_status    his report (complaint) changed status (+ the answer)
--   new_bill         a new bill for him
--   payment          a payment recorded on one of his bills
--   new_fee          a new fee for him, or for the household he heads
--   request_status   his account request was decided (sign-up, 22)
--   bill_cancelled   one of his bills was cancelled (+ the reason)
--   payment_cancelled  a payment on one of his bills was cancelled
--   fee_exempted     he (or his household) was exempted from a fee
--                    (its open bill is cancelled automatically: only this
--                    one notification is sent, not also bill_cancelled)
--
-- A notification is for one LOGIN ACCOUNT (profile_id): the account
-- linked to the citizen (citizens.profile_id), or the account of the
-- request. Citizens without an app account get nothing (nothing to do).
-- The text is NOT stored: only the kind and the values (data), so the
-- app shows it in the reader's language (English / Arabic).
--
-- Access:
--   * a person reads only HIS OWN notifications
--   * he can only mark them as read (mark_notifications_read)
--   * nobody writes notifications from the apps: only these triggers
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 13, 15, 22. Then run 20 and 24 again. One transaction.
-- Re-runnable.
-- =====================================================================

begin;

do $$
begin
  if to_regclass('public.account_requests') is null
     or to_regprocedure('public.complaints_submission_guard()') is null
     or not exists (select 1 from information_schema.columns where table_schema = 'public'
                     and table_name = 'payments' and column_name = 'cancelled_at') then
    raise exception 'MIGRATION STOPPED - nothing was changed. Run 13, 15 and 22 first.';
  end if;
end $$;

create table if not exists public.notifications (
  id          bigint generated always as identity primary key,
  profile_id  uuid not null references public.profiles (id) on delete cascade,
  kind        text not null,
  data        jsonb not null default '{}'::jsonb,
  created_at  timestamptz not null default now(),
  read_at     timestamptz
);
-- the kinds (re-written each run, so new kinds can be added)
alter table public.notifications drop constraint if exists notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in
  ('report_status', 'new_bill', 'payment', 'new_fee', 'request_status',
   'bill_cancelled', 'payment_cancelled', 'fee_exempted', 'appointment',
   'proof_rejected', 'bill_due_soon', 'bill_overdue', 'fee_due_soon',
   'fee_overdue', 'announcement', 'service_request'));

create index if not exists notifications_profile_idx
  on public.notifications (profile_id, created_at desc);
create index if not exists notifications_unread_idx
  on public.notifications (profile_id) where read_at is null;

alter table public.notifications enable row level security;
revoke all on public.notifications from anon, authenticated;
grant select on public.notifications to authenticated;

drop policy if exists "Read own notifications" on public.notifications;
create policy "Read own notifications" on public.notifications
  for select to authenticated using (profile_id = (select auth.uid()));

-- mark some (or all) of HIS notifications as read
create or replace function public.mark_notifications_read(p_ids bigint[] default null)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  n int;
begin
  if auth.uid() is null then
    raise exception 'Not logged in.' using errcode = '42501';
  end if;
  update public.notifications
     set read_at = now()
   where profile_id = auth.uid()
     and read_at is null
     and (p_ids is null or id = any (p_ids));
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.mark_notifications_read(bigint[]) from public, anon;
grant execute on function public.mark_notifications_read(bigint[]) to authenticated;


-- ---------------------------------------------------------------------
-- helper: write one notification for a citizen's app account (if any)
-- ---------------------------------------------------------------------
create or replace function public._notify_citizen(p_citizen uuid, p_kind text, p_data jsonb)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.notifications (profile_id, kind, data)
  select c.profile_id, p_kind, p_data
    from public.citizens c
   where c.id = p_citizen and c.profile_id is not null;
$$;
revoke all on function public._notify_citizen(uuid, text, jsonb) from public, anon, authenticated;


-- ---------------------------------------------------------------------
-- the triggers
-- ---------------------------------------------------------------------
create or replace function public.notify_report_status()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.citizen_id is not null and new.status is distinct from old.status then
    perform public._notify_citizen(new.citizen_id, 'report_status', jsonb_build_object(
      'complaint_id', new.id, 'title', new.title, 'status', new.status,
      'answer', case when new.status in ('resolved', 'rejected') then new.resolution end));
  end if;
  return null;
end $$;

drop trigger if exists notify_report_status on public.complaints;
create trigger notify_report_status
  after update of status on public.complaints
  for each row execute function public.notify_report_status();

create or replace function public.notify_new_bill()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.citizen_id is not null and coalesce(new.status, '') <> 'cancelled' then
    perform public._notify_citizen(new.citizen_id, 'new_bill', jsonb_build_object(
      'invoice_id', new.id, 'invoice_number', new.invoice_number,
      'description', new.description, 'due_date', new.due_date, 'currency', new.currency));
  end if;
  return null;
end $$;

drop trigger if exists notify_new_bill on public.invoices;
create trigger notify_new_bill
  after insert on public.invoices
  for each row execute function public.notify_new_bill();

create or replace function public.notify_payment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.citizen_id is not null and new.cancelled_at is null then
    perform public._notify_citizen(new.citizen_id, 'payment', jsonb_build_object(
      'payment_id', new.id, 'receipt_number', new.receipt_number,
      'amount', new.amount, 'currency', new.currency,
      'invoice_number', (select invoice_number from public.invoices where id = new.invoice_id)));
  end if;
  return null;
end $$;

drop trigger if exists notify_payment on public.payments;
create trigger notify_payment
  after insert on public.payments
  for each row execute function public.notify_payment();

create or replace function public.notify_new_fee()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_citizen uuid := coalesce(new.citizen_id,
    (select h.head_of_household from public.households h where h.id = new.household_id));
begin
  if v_citizen is not null and coalesce(new.status, '') <> 'exempted' then
    perform public._notify_citizen(v_citizen, 'new_fee', jsonb_build_object(
      'fee_id', new.id, 'fee_name', new.fee_name, 'amount', new.amount,
      'currency', new.currency, 'year', new.fiscal_year, 'month', new.fee_month,
      'due_date', new.due_date, 'household', new.household_id is not null));
  end if;
  return null;
end $$;

drop trigger if exists notify_new_fee on public.annual_fees;
create trigger notify_new_fee
  after insert on public.annual_fees
  for each row execute function public.notify_new_fee();

create or replace function public.notify_request_status()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status is distinct from old.status and new.status <> 'pending' then
    insert into public.notifications (profile_id, kind, data)
    select new.user_id, 'request_status',
           jsonb_build_object('status', new.status, 'note', new.status_note)
     where exists (select 1 from public.profiles where id = new.user_id);
  end if;
  return null;
end $$;

drop trigger if exists notify_request_status on public.account_requests;
create trigger notify_request_status
  after update of status on public.account_requests
  for each row execute function public.notify_request_status();

-- ---------------------------------------------------------------------
-- cancellations: nothing disappears silently from the citizen's account
-- ---------------------------------------------------------------------
create or replace function public.notify_bill_cancelled()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.citizen_id is not null and new.status = 'cancelled'
     and old.status is distinct from 'cancelled'
     -- an exempted fee cancels its bill: the citizen gets fee_exempted
     and not exists (select 1 from public.annual_fees f
                      where f.id = new.annual_fee_id and f.status = 'exempted') then
    perform public._notify_citizen(new.citizen_id, 'bill_cancelled', jsonb_build_object(
      'invoice_id', new.id, 'invoice_number', new.invoice_number,
      'description', new.description, 'reason', new.cancel_reason));
  end if;
  return null;
end $$;

drop trigger if exists notify_bill_cancelled on public.invoices;
create trigger notify_bill_cancelled
  after update of status on public.invoices
  for each row execute function public.notify_bill_cancelled();

create or replace function public.notify_payment_cancelled()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.citizen_id is not null and new.cancelled_at is not null and old.cancelled_at is null then
    perform public._notify_citizen(new.citizen_id, 'payment_cancelled', jsonb_build_object(
      'payment_id', new.id, 'receipt_number', new.receipt_number,
      'amount', new.amount, 'currency', new.currency, 'reason', new.cancel_reason,
      'invoice_number', (select invoice_number from public.invoices where id = new.invoice_id)));
  end if;
  return null;
end $$;

drop trigger if exists notify_payment_cancelled on public.payments;
create trigger notify_payment_cancelled
  after update of cancelled_at on public.payments
  for each row execute function public.notify_payment_cancelled();

create or replace function public.notify_fee_exempted()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_citizen uuid := coalesce(new.citizen_id,
    (select h.head_of_household from public.households h where h.id = new.household_id));
begin
  if v_citizen is not null and new.status = 'exempted' and old.status is distinct from 'exempted' then
    perform public._notify_citizen(v_citizen, 'fee_exempted', jsonb_build_object(
      'fee_id', new.id, 'fee_name', new.fee_name, 'amount', new.amount,
      'currency', new.currency, 'reason', new.exempt_reason,
      'household', new.household_id is not null));
  end if;
  return null;
end $$;

drop trigger if exists notify_fee_exempted on public.annual_fees;
create trigger notify_fee_exempted
  after update of status on public.annual_fees
  for each row execute function public.notify_fee_exempted();

commit;
