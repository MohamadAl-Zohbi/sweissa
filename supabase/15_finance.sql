-- =====================================================================
-- 15_finance.sql  -  bills, payments and the money calculations
--
-- The DATABASE calculates all money, the app never types a total:
--   invoice line   total_price  = quantity x unit_price
--   invoice        subtotal     = sum of its lines (if it has lines)
--                  total_amount = subtotal - discount
--                  paid_amount  = sum of its payments that are not cancelled
--                  status       = unpaid / partially_paid / paid (from the
--                                 payments) or cancelled (by the admin)
--   yearly fee     paid_amount / status follow the fee's bill
--   salary         net_salary   = base + allowances - deductions
--
-- Rules (enforced for everybody, also outside the app):
--   * a payment always belongs to a bill, in the bill's currency, for the
--     bill's citizen, and never more than what is left to pay
--   * a cancelled bill cannot be paid; a bill with payments cannot be
--     cancelled (cancel the payments first); cancelling needs a reason
--   * paid / partially paid cannot be set by hand: record a payment
--   * a payment is never deleted or changed: it is CANCELLED with a reason
--     (the receipt stays in the history); a cancelled payment stays cancelled
--   * a yearly fee can be EXEMPTED with a reason (only without payments);
--     its open bill is then cancelled automatically
--   * one open bill per yearly fee, one open rent bill per contract and month
--
-- New columns (all optional, existing rows are not affected):
--   invoices      annual_fee_id, rental_contract_id  (what the bill is for)
--                 cancel_reason
--   payments      cancelled_at, cancelled_by, cancel_reason
--   annual_fees   exempt_reason
--
-- Citizens with an app account may READ their own bills, bill lines,
-- payments, yearly fees and rent contracts. They cannot write anything.
--
-- Reports (admin): finance_cash_flow (money in / out per month and
-- currency) and finance_receivables (still to collect). USD and LBP are
-- never added together.
--
-- Existing data: line totals, invoice totals and salaries are recalculated
-- with the rules above (the notices say how many rows changed). An invoice
-- whose recorded paid_amount is higher than its payments gets ONE payment
-- for the difference, marked "Paid before the payment system", so that
-- nothing that was already paid becomes unpaid.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 03 (is_admin), 10 (is_ready_user, is_trusted_context), 09.
-- One transaction. Re-runnable.
-- =====================================================================

begin;

-- ---------------------------------------------------------------- pre-flight
do $$
declare
  v_list text;
begin
  if to_regprocedure('public.is_admin()') is null
     or to_regprocedure('public.is_ready_user()') is null
     or to_regprocedure('public.is_trusted_context()') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. Run 09, 10 and 11 first (is_admin / is_ready_user / is_trusted_context are missing).';
  end if;
  if to_regclass('public.invoices') is null or to_regclass('public.invoice_items') is null
     or to_regclass('public.payments') is null or to_regclass('public.annual_fees') is null
     or to_regclass('public.rental_contracts') is null or to_regclass('public.monthly_salaries') is null
     or to_regclass('public.supplier_expenses') is null or to_regclass('public.households') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. A finance table is missing.';
  end if;

  -- a discount larger than the bill
  select string_agg(i.invoice_number, ', ') into v_list
    from public.invoices i
    left join lateral (select count(*) n, sum(round(coalesce(it.quantity, 1) * it.unit_price, 2)) s
                         from public.invoice_items it where it.invoice_id = i.id) x on true
   where coalesce(i.discount, 0) < 0
      or coalesce(i.discount, 0) > (case when x.n > 0 then x.s else coalesce(i.subtotal, 0) end);
  if v_list is not null then
    raise exception 'MIGRATION STOPPED - nothing was changed. These invoices have a discount below 0 or larger than their subtotal: %. Fix them first.', v_list;
  end if;

  -- paid more than the bill total
  select string_agg(i.invoice_number, ', ') into v_list
    from public.invoices i
    left join lateral (select count(*) n, sum(round(coalesce(it.quantity, 1) * it.unit_price, 2)) s
                         from public.invoice_items it where it.invoice_id = i.id) x on true
   where coalesce(i.status, '') <> 'cancelled'
     and greatest(coalesce(i.paid_amount, 0),
                  coalesce((select sum(p.amount) from public.payments p where p.invoice_id = i.id and to_jsonb(p) ->> 'cancelled_at' is null), 0))
         > (case when x.n > 0 then x.s else coalesce(i.subtotal, 0) end) - coalesce(i.discount, 0)
     -- an invoice without lines and without subtotal keeps its typed total
     and not (coalesce(x.n, 0) = 0 and coalesce(i.subtotal, 0) = 0
              and coalesce(i.total_amount, 0) >= greatest(coalesce(i.paid_amount, 0),
                  coalesce((select sum(p.amount) from public.payments p where p.invoice_id = i.id and to_jsonb(p) ->> 'cancelled_at' is null), 0)));
  if v_list is not null then
    raise exception 'MIGRATION STOPPED - nothing was changed. These invoices are paid MORE than their total: %. Fix the amounts first.', v_list;
  end if;

  -- negative salary
  select string_agg(s.id::text, ', ') into v_list
    from public.monthly_salaries s
   where coalesce(s.base_salary, 0) + coalesce(s.allowances, 0) - coalesce(s.deductions, 0) < 0;
  if v_list is not null then
    raise exception 'MIGRATION STOPPED - nothing was changed. These salaries would be negative (deductions larger than salary + allowances): %.', v_list;
  end if;
end $$;


-- ---------------------------------------------------------------- columns
alter table public.invoices
  add column if not exists annual_fee_id      uuid,
  add column if not exists rental_contract_id uuid,
  add column if not exists cancel_reason      text;

alter table public.payments
  add column if not exists cancelled_at  timestamptz,
  add column if not exists cancelled_by  uuid,
  add column if not exists cancel_reason text;

alter table public.annual_fees
  add column if not exists exempt_reason text;

do $$
begin
  -- a fee / contract that has bills cannot be deleted (exempt / terminate it)
  if not exists (select 1 from pg_constraint where conname = 'invoices_annual_fee_id_fkey') then
    alter table public.invoices add constraint invoices_annual_fee_id_fkey
      foreign key (annual_fee_id) references public.annual_fees (id) on delete restrict;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'invoices_rental_contract_id_fkey') then
    alter table public.invoices add constraint invoices_rental_contract_id_fkey
      foreign key (rental_contract_id) references public.rental_contracts (id) on delete restrict;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'payments_cancelled_by_fkey') then
    alter table public.payments add constraint payments_cancelled_by_fkey
      foreign key (cancelled_by) references public.profiles (id) on delete set null;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'invoices_one_purpose') then
    alter table public.invoices add constraint invoices_one_purpose
      check (annual_fee_id is null or rental_contract_id is null);
  end if;
end $$;

create index if not exists invoices_annual_fee_id_idx      on public.invoices (annual_fee_id);
create index if not exists invoices_rental_contract_id_idx on public.invoices (rental_contract_id);
create index if not exists payments_cancelled_at_idx       on public.payments (cancelled_at);

-- one open bill per yearly fee, one open rent bill per contract and month
create unique index if not exists invoices_one_open_bill_per_fee
  on public.invoices (annual_fee_id)
  where annual_fee_id is not null and status <> 'cancelled';
create unique index if not exists invoices_one_open_rent_bill_per_month
  on public.invoices (rental_contract_id, (date_trunc('month', due_date::timestamp)))
  where rental_contract_id is not null and status <> 'cancelled';

create sequence if not exists public.receipt_number_seq;


-- ---------------------------------------------------------------- remove old triggers (re-run)
drop trigger if exists invoice_items_before_write on public.invoice_items;
drop trigger if exists invoice_items_after_write  on public.invoice_items;
drop trigger if exists invoices_before_write      on public.invoices;
drop trigger if exists invoices_after_write       on public.invoices;
drop trigger if exists invoices_before_delete     on public.invoices;
drop trigger if exists payments_before_write      on public.payments;
drop trigger if exists payments_after_write       on public.payments;
drop trigger if exists payments_before_delete     on public.payments;
drop trigger if exists annual_fees_before_write   on public.annual_fees;
drop trigger if exists annual_fees_after_write    on public.annual_fees;
drop trigger if exists monthly_salaries_before_write on public.monthly_salaries;


-- ---------------------------------------------------------------- existing data
do $$
declare
  n int;
begin
  update public.invoice_items
     set quantity = coalesce(quantity, 1),
         total_price = round(coalesce(quantity, 1) * unit_price, 2)
   where total_price is distinct from round(coalesce(quantity, 1) * unit_price, 2)
      or quantity is null;
  get diagnostics n = row_count;
  if n > 0 then raise notice 'Recalculated % invoice line total(s).', n; end if;

  -- invoices without lines whose total was typed directly: keep that total
  update public.invoices i
     set subtotal = coalesce(i.total_amount, 0) + coalesce(i.discount, 0)
   where coalesce(i.subtotal, 0) = 0 and coalesce(i.total_amount, 0) > 0
     and not exists (select 1 from public.invoice_items it where it.invoice_id = i.id);
  get diagnostics n = row_count;
  if n > 0 then raise notice 'Kept the typed total of % invoice(s) without lines.', n; end if;

  -- marked "paid" but with a smaller paid amount: the status wins
  update public.invoices i
     set paid_amount = i.total_amount
   where i.status = 'paid' and coalesce(i.paid_amount, 0) < coalesce(i.total_amount, 0);
  get diagnostics n = row_count;
  if n > 0 then raise notice '% invoice(s) were marked paid with a smaller paid amount: treated as fully paid.', n; end if;
  update public.annual_fees f
     set paid_amount = f.amount
   where f.status = 'paid' and coalesce(f.paid_amount, 0) < coalesce(f.amount, 0);
  get diagnostics n = row_count;
  if n > 0 then raise notice '% yearly fee(s) were marked paid with a smaller paid amount: treated as fully paid.', n; end if;

  -- recorded as paid without payment rows: one payment for the difference
  insert into public.payments (invoice_id, citizen_id, receipt_number, amount, currency,
                               payment_method, payment_date, received_by, notes)
  select i.id, i.citizen_id, 'LEGACY-' || i.invoice_number,
         i.paid_amount - coalesce(p.s, 0), coalesce(i.currency, 'USD'), 'other',
         coalesce(i.invoice_date::timestamptz, i.created_at, now()), i.created_by,
         'Paid before the payment system (added by migration 15 from the invoice''s paid amount).'
    from public.invoices i
    left join lateral (select sum(amount) s from public.payments
                        where invoice_id = i.id and cancelled_at is null) p on true
   where coalesce(i.status, '') <> 'cancelled'
     and coalesce(i.paid_amount, 0) > coalesce(p.s, 0)
     and not exists (select 1 from public.payments x where x.receipt_number = 'LEGACY-' || i.invoice_number);
  get diagnostics n = row_count;
  if n > 0 then raise notice 'Added % "paid before the payment system" payment(s).', n; end if;
end $$;


-- ---------------------------------------------------------------- helper
create or replace function public.finance_status(p_total numeric, p_paid numeric)
returns text
language sql
immutable
set search_path = public
as $$
  select case when coalesce(p_paid, 0) <= 0 then 'unpaid'
              when p_paid >= coalesce(p_total, 0) then 'paid'
              else 'partially_paid' end;
$$;

-- same as 13_citizen_submissions.sql (identical, so the order does not matter)
create or replace function public.my_citizen_id()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select c.id
    from public.citizens c
   where c.profile_id = (select auth.uid())
     and c.archived_at is null
     and public.is_ready_user()
   limit 1;
$$;

revoke all on function public.my_citizen_id() from public, anon;
grant execute on function public.my_citizen_id() to authenticated;

-- the households the logged-in citizen is head of (citizens cannot read the
-- households table itself, so the fee rule asks through this function)
create or replace function public.my_household_ids()
returns setof uuid
language sql
stable
security definer
set search_path = public
as $$
  select h.id
    from public.households h
   where h.head_of_household is not null
     and h.head_of_household = public.my_citizen_id();
$$;

revoke all on function public.my_household_ids() from public, anon;
grant execute on function public.my_household_ids() to authenticated;


-- ---------------------------------------------------------------- invoice lines
create or replace function public.invoice_items_before_write()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if (select status from public.invoices where id = new.invoice_id) = 'cancelled' then
    raise exception 'This bill is cancelled. Reopen it before changing its lines.';
  end if;
  new.quantity := coalesce(new.quantity, 1);
  if new.quantity <= 0 then
    raise exception 'The quantity must be more than 0.';
  end if;
  if new.unit_price < 0 then
    raise exception 'The price cannot be negative.';
  end if;
  new.total_price := round(new.quantity * new.unit_price, 2);
  return new;
end;
$$;

create or replace function public.invoice_items_after_write()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'DELETE' then
    if (select status from public.invoices where id = old.invoice_id) = 'cancelled' then
      raise exception 'This bill is cancelled. Reopen it before changing its lines.';
    end if;
  end if;
  if tg_op <> 'INSERT' then
    update public.invoices set id = id where id = old.invoice_id;   -- recalculate
  end if;
  if tg_op = 'INSERT' or (tg_op = 'UPDATE' and new.invoice_id is distinct from old.invoice_id) then
    update public.invoices set id = id where id = new.invoice_id;
  end if;
  return null;
end;
$$;

create trigger invoice_items_before_write
  before insert or update on public.invoice_items
  for each row execute function public.invoice_items_before_write();
create trigger invoice_items_after_write
  after insert or update or delete on public.invoice_items
  for each row execute function public.invoice_items_after_write();


-- ---------------------------------------------------------------- invoices
create or replace function public.invoices_before_write()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_lines   int;
  v_sum     numeric;
  v_paid    numeric;
  v_calc    text;
  v_fee     public.annual_fees%rowtype;
  v_rent    public.rental_contracts%rowtype;
begin
  -- what the bill is for
  if new.annual_fee_id is not null then
    select * into v_fee from public.annual_fees where id = new.annual_fee_id;
    if new.currency is distinct from coalesce(v_fee.currency, 'USD') then
      raise exception 'The bill must be in the fee''s currency (%).', coalesce(v_fee.currency, 'USD');
    end if;
    new.citizen_id := coalesce(new.citizen_id, v_fee.citizen_id,
      (select h.head_of_household from public.households h where h.id = v_fee.household_id));
  end if;
  if new.rental_contract_id is not null then
    select * into v_rent from public.rental_contracts where id = new.rental_contract_id;
    if new.currency is distinct from coalesce(v_rent.currency, 'USD') then
      raise exception 'The bill must be in the contract''s currency (%).', coalesce(v_rent.currency, 'USD');
    end if;
    if new.due_date is null then
      raise exception 'A rent bill needs a due date (the month it is for).';
    end if;
    new.citizen_id := coalesce(new.citizen_id, v_rent.tenant_id);
  end if;

  -- amounts
  select count(*), coalesce(sum(total_price), 0) into v_lines, v_sum
    from public.invoice_items where invoice_id = new.id;
  if v_lines > 0 then
    new.subtotal := v_sum;
  end if;
  new.subtotal := coalesce(new.subtotal, 0);
  new.discount := coalesce(new.discount, 0);
  if new.subtotal < 0 then
    raise exception 'The subtotal cannot be negative.';
  end if;
  if new.discount < 0 or new.discount > new.subtotal then
    raise exception 'The discount must be between 0 and the subtotal (%).', new.subtotal;
  end if;
  new.total_amount := new.subtotal - new.discount;

  select coalesce(sum(amount), 0) into v_paid
    from public.payments where invoice_id = new.id and cancelled_at is null;
  new.paid_amount := v_paid;
  if v_paid > new.total_amount then
    raise exception 'The total (%) cannot be less than what was already paid (%).', new.total_amount, v_paid;
  end if;

  if tg_op = 'UPDATE' and v_paid > 0 and (
       new.currency is distinct from old.currency
       or new.citizen_id is distinct from old.citizen_id
       or new.annual_fee_id is distinct from old.annual_fee_id
       or new.rental_contract_id is distinct from old.rental_contract_id) then
    raise exception 'This bill has payments: its citizen, currency and purpose cannot change.';
  end if;

  -- status
  v_calc := public.finance_status(new.total_amount, v_paid);
  if new.status = 'cancelled' then
    if tg_op = 'INSERT' or old.status is distinct from 'cancelled' then
      if v_paid > 0 then
        raise exception 'This bill has payments. Cancel its payments first, then cancel the bill.';
      end if;
      if nullif(trim(coalesce(new.cancel_reason, '')), '') is null then
        raise exception 'Give a reason for cancelling the bill.';
      end if;
    end if;
  else
    if tg_op = 'UPDATE' and new.status is distinct from old.status
       and coalesce(old.status, '') <> 'cancelled' and new.status is distinct from v_calc then
      raise exception 'The status "%" comes from the payments. Record a payment (or cancel one) instead of changing the status.', new.status;
    end if;
    if tg_op = 'UPDATE' and old.status = 'cancelled' and new.annual_fee_id is not null
       and (select status from public.annual_fees where id = new.annual_fee_id) = 'exempted' then
      raise exception 'This yearly fee is exempted. Remove the exemption first.';
    end if;
    new.status := v_calc;
    new.cancel_reason := null;
  end if;
  return new;
end;
$$;

create or replace function public.invoices_after_write()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- the yearly fee follows its bill
  if tg_op <> 'INSERT' and old.annual_fee_id is not null then
    update public.annual_fees set id = id where id = old.annual_fee_id;
  end if;
  if tg_op <> 'DELETE' and new.annual_fee_id is not null
     and (tg_op = 'INSERT' or new.annual_fee_id is distinct from old.annual_fee_id
          or new.paid_amount is distinct from old.paid_amount
          or new.status is distinct from old.status) then
    update public.annual_fees set id = id where id = new.annual_fee_id;
  end if;
  return null;
end;
$$;

-- NOT security definer: is_trusted_context() must see the real caller
create or replace function public.invoices_before_delete()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
begin
  if exists (select 1 from public.payments where invoice_id = old.id)
     and not public.is_trusted_context() then
    raise exception 'This bill has payments (receipts) and cannot be deleted. Cancel it instead.';
  end if;
  return old;
end;
$$;

create trigger invoices_before_write
  before insert or update on public.invoices
  for each row execute function public.invoices_before_write();
create trigger invoices_after_write
  after insert or update or delete on public.invoices
  for each row execute function public.invoices_after_write();
create trigger invoices_before_delete
  before delete on public.invoices
  for each row execute function public.invoices_before_delete();


-- ---------------------------------------------------------------- payments
create or replace function public.payments_before_write()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_inv  public.invoices%rowtype;
  v_left numeric;
begin
  if tg_op = 'INSERT' then
    if new.invoice_id is null then
      raise exception 'A payment must belong to a bill (invoice).';
    end if;
    select * into v_inv from public.invoices where id = new.invoice_id for update;
    if not found then
      raise exception 'The bill was not found.';
    end if;
    if v_inv.status = 'cancelled' then
      raise exception 'This bill is cancelled and cannot be paid.';
    end if;
    if new.amount is null or new.amount <= 0 then
      raise exception 'The amount must be more than 0.';
    end if;
    if new.currency is distinct from coalesce(v_inv.currency, 'USD') then
      raise exception 'The payment must be in the bill''s currency (%).', coalesce(v_inv.currency, 'USD');
    end if;
    if new.citizen_id is null then
      new.citizen_id := v_inv.citizen_id;
    elsif new.citizen_id is distinct from v_inv.citizen_id then
      raise exception 'The payment must be for the bill''s citizen.';
    end if;
    select v_inv.total_amount - coalesce(sum(amount), 0) into v_left
      from public.payments where invoice_id = new.invoice_id and cancelled_at is null;
    if new.amount > v_left then
      raise exception 'Only % % is left to pay on this bill.', v_left, coalesce(v_inv.currency, 'USD');
    end if;
    if nullif(trim(coalesce(new.receipt_number, '')), '') is null then
      new.receipt_number := 'RCP-' || to_char(now(), 'YYYY') || '-'
                            || lpad(nextval('public.receipt_number_seq')::text, 6, '0');
    end if;
    new.received_by   := coalesce(new.received_by, auth.uid());
    new.payment_date  := coalesce(new.payment_date, now());
    new.cancelled_at  := null;
    new.cancelled_by  := null;
    new.cancel_reason := null;
    return new;
  end if;

  -- UPDATE: a receipt never changes; it can only be cancelled (once)
  if old.cancelled_at is not null then
    if row(new.*) is distinct from row(old.*) then
      raise exception 'This payment is cancelled and cannot be changed.';
    end if;
    return new;
  end if;
  if new.invoice_id is distinct from old.invoice_id
     or new.citizen_id is distinct from old.citizen_id
     or new.amount is distinct from old.amount
     or new.currency is distinct from old.currency
     or new.receipt_number is distinct from old.receipt_number
     or new.payment_date is distinct from old.payment_date
     or new.received_by is distinct from old.received_by then
    raise exception 'A payment cannot be changed. Cancel it (with a reason) and record a new one.';
  end if;
  if new.cancelled_at is not null then
    if nullif(trim(coalesce(new.cancel_reason, '')), '') is null then
      raise exception 'Give a reason for cancelling the payment.';
    end if;
    new.cancelled_at := now();
    new.cancelled_by := auth.uid();
  else
    new.cancelled_by := null;
    new.cancel_reason := null;
  end if;
  return new;
end;
$$;

create or replace function public.payments_after_write()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op <> 'INSERT' and old.invoice_id is not null then
    update public.invoices set id = id where id = old.invoice_id;   -- recalculate
  end if;
  if tg_op <> 'DELETE' and new.invoice_id is not null
     and (tg_op = 'INSERT' or new.invoice_id is distinct from old.invoice_id) then
    update public.invoices set id = id where id = new.invoice_id;
  end if;
  return null;
end;
$$;

-- NOT security definer: is_trusted_context() must see the real caller
create or replace function public.payments_before_delete()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
begin
  if not public.is_trusted_context() then
    raise exception 'A payment (receipt) cannot be deleted. Cancel it with a reason instead.';
  end if;
  return old;
end;
$$;

create trigger payments_before_write
  before insert or update on public.payments
  for each row execute function public.payments_before_write();
create trigger payments_after_write
  after insert or update or delete on public.payments
  for each row execute function public.payments_after_write();
create trigger payments_before_delete
  before delete on public.payments
  for each row execute function public.payments_before_delete();


-- ---------------------------------------------------------------- yearly fees
create or replace function public.annual_fees_before_write()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_open_bill boolean := false;
  v_has_bill  boolean := false;
  v_calc      text;
begin
  if tg_op = 'UPDATE' then
    v_has_bill  := exists (select 1 from public.invoices where annual_fee_id = new.id);
    v_open_bill := exists (select 1 from public.invoices where annual_fee_id = new.id and status <> 'cancelled');
  end if;

  if new.amount < 0 then
    raise exception 'The amount cannot be negative.';
  end if;
  if v_open_bill and (new.amount is distinct from old.amount or new.currency is distinct from old.currency) then
    raise exception 'This fee has a bill. Cancel the bill before changing the amount or currency.';
  end if;

  -- paid amount: from its bill(s); never typed by hand
  if v_has_bill then
    select coalesce(sum(p.amount), 0) into new.paid_amount
      from public.payments p join public.invoices i on i.id = p.invoice_id
     where i.annual_fee_id = new.id and p.cancelled_at is null;
  elsif tg_op = 'INSERT' then
    new.paid_amount := 0;
  else
    new.paid_amount := coalesce(old.paid_amount, 0);   -- older fees without a bill
  end if;

  v_calc := public.finance_status(new.amount, new.paid_amount);
  if new.status = 'exempted' then
    if tg_op = 'INSERT' or old.status is distinct from 'exempted' then
      if new.paid_amount > 0 then
        raise exception 'This fee already has payments and cannot be exempted. Cancel the payments first.';
      end if;
      if nullif(trim(coalesce(new.exempt_reason, '')), '') is null then
        raise exception 'Give a reason for the exemption.';
      end if;
    end if;
  else
    if tg_op = 'UPDATE' and new.status is distinct from old.status
       and coalesce(old.status, '') <> 'exempted' and new.status is distinct from v_calc then
      raise exception 'The status "%" comes from the payments. Record a payment on the fee''s bill instead.', new.status;
    end if;
    new.status := v_calc;
    new.exempt_reason := null;
  end if;
  return new;
end;
$$;

create or replace function public.annual_fees_after_write()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- exempted: its open bill is not owed any more
  if new.status = 'exempted' and (tg_op = 'INSERT' or old.status is distinct from 'exempted') then
    update public.invoices
       set status = 'cancelled', cancel_reason = 'Yearly fee exempted: ' || new.exempt_reason
     where annual_fee_id = new.id and status <> 'cancelled';
  end if;
  return null;
end;
$$;

create trigger annual_fees_before_write
  before insert or update on public.annual_fees
  for each row execute function public.annual_fees_before_write();
create trigger annual_fees_after_write
  after insert or update on public.annual_fees
  for each row execute function public.annual_fees_after_write();


-- ---------------------------------------------------------------- salaries
create or replace function public.monthly_salaries_before_write()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.base_salary := coalesce(new.base_salary, 0);
  new.allowances  := coalesce(new.allowances, 0);
  new.deductions  := coalesce(new.deductions, 0);
  if new.base_salary < 0 or new.allowances < 0 or new.deductions < 0 then
    raise exception 'Salary, allowances and deductions cannot be negative.';
  end if;
  new.net_salary := new.base_salary + new.allowances - new.deductions;
  if new.net_salary < 0 then
    raise exception 'The deductions are larger than the salary + allowances.';
  end if;
  return new;
end;
$$;

create trigger monthly_salaries_before_write
  before insert or update on public.monthly_salaries
  for each row execute function public.monthly_salaries_before_write();


-- ---------------------------------------------------------------- recalculate existing rows
do $$
declare
  n int;
begin
  -- count first what will change, for the notices
  select count(*) into n from public.invoices i
   where coalesce(i.status, '') <> 'cancelled'
     and (i.paid_amount is distinct from
            (select coalesce(sum(amount), 0) from public.payments p
              where p.invoice_id = i.id and p.cancelled_at is null)
          or i.status is distinct from public.finance_status(i.total_amount,
            (select coalesce(sum(amount), 0) from public.payments p
              where p.invoice_id = i.id and p.cancelled_at is null)));
  update public.invoices set id = id;
  if n > 0 then raise notice 'Recalculated the paid amount / status of % invoice(s).', n; end if;

  update public.annual_fees set id = id;

  select count(*) into n from public.monthly_salaries
   where net_salary is distinct from coalesce(base_salary, 0) + coalesce(allowances, 0) - coalesce(deductions, 0);
  update public.monthly_salaries set id = id;
  if n > 0 then raise notice 'Recalculated the net amount of % salary row(s).', n; end if;
end $$;


-- ---------------------------------------------------------------- citizens read their own
drop policy if exists "Citizens read own invoices" on public.invoices;
create policy "Citizens read own invoices"
  on public.invoices for select to authenticated
  using (citizen_id is not null and citizen_id = public.my_citizen_id());

drop policy if exists "Citizens read own invoice lines" on public.invoice_items;
create policy "Citizens read own invoice lines"
  on public.invoice_items for select to authenticated
  using (exists (select 1 from public.invoices i
                  where i.id = invoice_id
                    and i.citizen_id is not null
                    and i.citizen_id = public.my_citizen_id()));

drop policy if exists "Citizens read own payments" on public.payments;
create policy "Citizens read own payments"
  on public.payments for select to authenticated
  using (citizen_id is not null and citizen_id = public.my_citizen_id());

drop policy if exists "Citizens read own yearly fees" on public.annual_fees;
create policy "Citizens read own yearly fees"
  on public.annual_fees for select to authenticated
  using (
    (citizen_id is not null and citizen_id = public.my_citizen_id())
    or (household_id is not null
        and household_id in (select public.my_household_ids())));

drop policy if exists "Citizens read own rent contracts" on public.rental_contracts;
create policy "Citizens read own rent contracts"
  on public.rental_contracts for select to authenticated
  using (tenant_id is not null and tenant_id = public.my_citizen_id());


-- ---------------------------------------------------------------- reports (admin)
-- Only the administrator gets rows (is_admin); security_invoker keeps the
-- reader's own access rules on the tables underneath.
drop view if exists public.finance_cash_flow;
create view public.finance_cash_flow with (security_invoker = true) as
with moves as (
  select date_trunc('month', p.payment_date)::date as month,
         coalesce(p.currency, 'USD') as currency,
         p.amount as money_in, 0::numeric as salaries_out, 0::numeric as suppliers_out
    from public.payments p
   where p.cancelled_at is null
  union all
  select coalesce(date_trunc('month', s.payment_date)::date, make_date(s.salary_year, s.salary_month, 1)),
         coalesce(s.currency, 'USD'), 0, s.net_salary, 0
    from public.monthly_salaries s
   where s.payment_status = 'paid'
  union all
  select date_trunc('month', coalesce(e.expense_date, e.created_at::date))::date,
         coalesce(e.currency, 'USD'), 0, 0, e.amount
    from public.supplier_expenses e
   where e.payment_status = 'paid'
)
select month, currency,
       sum(money_in)      as money_in,
       sum(salaries_out)  as salaries_out,
       sum(suppliers_out) as suppliers_out,
       sum(money_in) - sum(salaries_out) - sum(suppliers_out) as net
  from moves
 where public.is_admin()
 group by month, currency;

drop view if exists public.finance_receivables;
create view public.finance_receivables with (security_invoker = true) as
with due as (
  select coalesce(i.currency, 'USD') as currency,
         i.total_amount - coalesce(i.paid_amount, 0) as left_to_pay,
         (i.due_date is not null and i.due_date < current_date) as overdue
    from public.invoices i
   where i.status in ('unpaid', 'partially_paid')
  union all
  -- yearly fees that do not have an open bill yet
  select coalesce(f.currency, 'USD'),
         f.amount - coalesce(f.paid_amount, 0),
         (f.due_date is not null and f.due_date < current_date)
    from public.annual_fees f
   where f.status in ('unpaid', 'partially_paid')
     and not exists (select 1 from public.invoices i
                      where i.annual_fee_id = f.id and i.status <> 'cancelled')
)
select currency,
       sum(left_to_pay) as to_collect,
       coalesce(sum(left_to_pay) filter (where overdue), 0) as overdue,
       count(*) as open_bills
  from due
 where public.is_admin()
 group by currency;

revoke all on public.finance_cash_flow, public.finance_receivables from anon;
grant select on public.finance_cash_flow, public.finance_receivables to authenticated;

commit;
