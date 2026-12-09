-- 30_payment_proofs.sql
-- "I paid": a citizen who paid a bill by OMT, Whish Money or a bank
-- transfer sends a photo of the receipt from the users app; the admin
-- checks it and approves (a real payment is recorded) or rejects it.
--
--   * only VERIFIED citizens (my_citizen_id()), only for their OWN bills
--     that wait for a payment (unpaid / partially paid)
--   * amount > 0 and never more than what is left on the bill; the bill's
--     currency (USD and LBP are never mixed)
--   * method: omt, whish, bank_transfer, other
--   * the day he paid: within the last 60 days, not in the future
--   * a photo of the receipt is required, in HIS folder
--     private-files/payment-proofs/<his user id>/ (images, at most 5 MB)
--   * one proof waiting per bill; at most 10 proofs in 24 hours
--   * the admin approves (submit_payment_proof -> approve_payment_proof):
--     a payment is inserted with the normal rules of 15_finance.sql (bill
--     recalculated, receipt number, "payment" notification of 26)
--   * the admin rejects with a reason -> the citizen is notified
--   * the citizen reads his own proofs; he never writes the table directly
--
-- Run after 26 (notifications). Safe to run again.

create table if not exists public.payment_proofs (
  id                uuid primary key default gen_random_uuid(),
  invoice_id        uuid not null references public.invoices(id) on delete cascade,
  citizen_id        uuid references public.citizens(id) on delete set null,
  profile_id        uuid references public.profiles(id) on delete set null,
  amount            numeric(12,2) not null check (amount > 0),
  currency          text not null,
  method            text not null check (method in ('omt', 'whish', 'bank_transfer', 'other')),
  reference_number  text,
  paid_on           date not null,
  photo_url         text not null,
  note              text,
  status            text not null default 'pending'
                      check (status in ('pending', 'approved', 'rejected')),
  admin_note        text,
  payment_id        uuid references public.payments(id) on delete set null,
  decided_by        uuid references public.profiles(id) on delete set null,
  decided_at        timestamptz,
  created_at        timestamptz not null default now()
);

create index if not exists payment_proofs_status_idx  on public.payment_proofs (status, created_at desc);
create index if not exists payment_proofs_invoice_idx on public.payment_proofs (invoice_id);
create index if not exists payment_proofs_citizen_idx on public.payment_proofs (citizen_id);
create index if not exists payment_proofs_profile_idx on public.payment_proofs (profile_id);
create index if not exists payment_proofs_payment_idx on public.payment_proofs (payment_id);
create index if not exists payment_proofs_decided_by_idx on public.payment_proofs (decided_by);

alter table public.payment_proofs enable row level security;
-- reading only: every change goes through the functions below
revoke all on public.payment_proofs from anon, authenticated;
grant select on public.payment_proofs to authenticated;

drop policy if exists "Admin reads payment proofs" on public.payment_proofs;
create policy "Admin reads payment proofs" on public.payment_proofs
  for select to authenticated using ((select public.is_admin()));

drop policy if exists "Citizen reads own payment proofs" on public.payment_proofs;
create policy "Citizen reads own payment proofs" on public.payment_proofs
  for select to authenticated
  using (citizen_id is not null and citizen_id = (select public.my_citizen_id()));

-- the notification kinds (the full list, the same in 26, 29, 30, 31, 32 and 34)
alter table public.notifications drop constraint if exists notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in
  ('report_status', 'new_bill', 'payment', 'new_fee', 'request_status',
   'bill_cancelled', 'payment_cancelled', 'fee_exempted', 'appointment',
   'proof_rejected', 'bill_due_soon', 'bill_overdue', 'fee_due_soon',
   'fee_overdue', 'announcement', 'service_request'));

-- ------------------------------------------------------------ send one
create or replace function public.submit_payment_proof(
  p_invoice   uuid,
  p_amount    numeric,
  p_method    text,
  p_reference text,
  p_paid_on   date,
  p_photo     text,
  p_note      text default null
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_citizen uuid := public.my_citizen_id();
  v_inv     public.invoices%rowtype;
  v_left    numeric;
  v_ref     text := nullif(trim(coalesce(p_reference, '')), '');
  v_note    text := nullif(trim(coalesce(p_note, '')), '');
  v_id      uuid;
begin
  if v_citizen is null then
    raise exception 'Only verified citizens can send a payment proof.' using errcode = '42501';
  end if;
  select * into v_inv from public.invoices
   where id = p_invoice and citizen_id = v_citizen;
  if not found then
    raise exception 'The bill was not found.' using errcode = 'P0001';
  end if;
  if v_inv.status not in ('unpaid', 'partially_paid') then
    raise exception 'This bill is not waiting for a payment.' using errcode = 'P0001';
  end if;
  v_left := v_inv.total_amount - coalesce(v_inv.paid_amount, 0);
  if p_amount is null or p_amount <= 0 then
    raise exception 'The amount must be more than 0.' using errcode = '22023';
  end if;
  if p_amount > v_left then
    raise exception 'Only % % is left to pay on this bill.', v_left, coalesce(v_inv.currency, 'USD')
      using errcode = '22023';
  end if;
  if p_method is null or p_method not in ('omt', 'whish', 'bank_transfer', 'other') then
    raise exception 'Choose how you paid.' using errcode = '22023';
  end if;
  if p_paid_on is null or p_paid_on > current_date or p_paid_on < current_date - 60 then
    raise exception 'The payment day must be within the last 60 days.' using errcode = '22023';
  end if;
  if p_photo is null
     or p_photo not like 'private-files/payment-proofs/' || (select auth.uid())::text || '/%'
     or lower(p_photo) !~ '\.(jpe?g|png|webp)$' then
    raise exception 'Add a photo of the payment receipt.' using errcode = '22023';
  end if;
  if length(coalesce(v_ref, '')) > 100 then
    raise exception 'The reference can be at most 100 characters.' using errcode = '22023';
  end if;
  if length(coalesce(v_note, '')) > 500 then
    raise exception 'The note can be at most 500 characters.' using errcode = '22023';
  end if;

  -- one at a time per person (two quick taps, two devices)
  perform pg_advisory_xact_lock(hashtextextended('proof' || v_citizen::text, 30));
  if exists (select 1 from public.payment_proofs
              where invoice_id = p_invoice and status = 'pending') then
    raise exception 'A proof for this bill is already waiting for the municipality.' using errcode = 'P0001';
  end if;
  if (select count(*) from public.payment_proofs
       where citizen_id = v_citizen and created_at > now() - interval '24 hours') >= 10 then
    raise exception 'Too many payment proofs today. Please try again tomorrow.' using errcode = 'P0001';
  end if;

  insert into public.payment_proofs
    (invoice_id, citizen_id, profile_id, amount, currency, method,
     reference_number, paid_on, photo_url, note)
  values (p_invoice, v_citizen, (select auth.uid()), p_amount,
          coalesce(v_inv.currency, 'USD'), p_method, v_ref, p_paid_on, p_photo, v_note)
  returning id into v_id;
  return v_id;
end;
$$;

-- ------------------------------------------------------------ admin: approve
-- p_amount: what really arrived (default: the amount in the proof)
create or replace function public.approve_payment_proof(
  p_id     uuid,
  p_amount numeric default null,
  p_note   text default null
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_proof   public.payment_proofs%rowtype;
  v_payment uuid;
  v_method  text;
begin
  if not public.is_admin() then
    raise exception 'Only the administrator can decide payment proofs.' using errcode = '42501';
  end if;
  select * into v_proof from public.payment_proofs where id = p_id for update;
  if not found then
    raise exception 'The payment proof was not found.' using errcode = 'P0001';
  end if;
  if v_proof.status <> 'pending' then
    raise exception 'This payment proof was already decided.' using errcode = 'P0001';
  end if;
  v_method := case v_proof.method when 'omt' then 'OMT' when 'whish' then 'Whish Money'
                                  when 'bank_transfer' then 'bank transfer' else 'other' end;
  -- the normal payment rules apply (15_finance.sql: bill currency, not
  -- more than what is left, receipt number, bill recalculated)
  insert into public.payments
    (invoice_id, citizen_id, amount, currency, payment_method,
     reference_number, notes)
  values (v_proof.invoice_id, v_proof.citizen_id,
          coalesce(p_amount, v_proof.amount), v_proof.currency, v_proof.method,
          v_proof.reference_number,
          'Paid by ' || v_method || ' on ' || v_proof.paid_on
          || ' (proof sent in the app)')
  returning id into v_payment;

  update public.payment_proofs
     set status = 'approved', payment_id = v_payment,
         admin_note = nullif(trim(coalesce(p_note, '')), ''),
         decided_by = auth.uid(), decided_at = now()
   where id = p_id;
  return v_payment;
end;
$$;

-- ------------------------------------------------------------ admin: reject
create or replace function public.reject_payment_proof(p_id uuid, p_reason text)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_proof  public.payment_proofs%rowtype;
  v_reason text := nullif(trim(coalesce(p_reason, '')), '');
begin
  if not public.is_admin() then
    raise exception 'Only the administrator can decide payment proofs.' using errcode = '42501';
  end if;
  if v_reason is null then
    raise exception 'Write the reason (the citizen will see it).' using errcode = '22023';
  end if;
  select * into v_proof from public.payment_proofs where id = p_id for update;
  if not found then
    raise exception 'The payment proof was not found.' using errcode = 'P0001';
  end if;
  if v_proof.status <> 'pending' then
    raise exception 'This payment proof was already decided.' using errcode = 'P0001';
  end if;
  update public.payment_proofs
     set status = 'rejected', admin_note = v_reason,
         decided_by = auth.uid(), decided_at = now()
   where id = p_id;
  if v_proof.citizen_id is not null then
    perform public._notify_citizen(v_proof.citizen_id, 'proof_rejected', jsonb_build_object(
      'proof_id', v_proof.id,
      'invoice_number', (select invoice_number from public.invoices where id = v_proof.invoice_id),
      'amount', v_proof.amount,
      'currency', v_proof.currency,
      'reason', v_reason));
  end if;
end;
$$;

revoke all on function public.submit_payment_proof(uuid, numeric, text, text, date, text, text) from public, anon;
revoke all on function public.approve_payment_proof(uuid, numeric, text) from public, anon;
revoke all on function public.reject_payment_proof(uuid, text)           from public, anon;
grant execute on function public.submit_payment_proof(uuid, numeric, text, text, date, text, text) to authenticated;
grant execute on function public.approve_payment_proof(uuid, numeric, text) to authenticated;
grant execute on function public.reject_payment_proof(uuid, text)           to authenticated;

-- ------------------------------------------------------------ the photo
drop policy if exists "Citizen uploads payment proof" on storage.objects;
create policy "Citizen uploads payment proof"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'private-files'
    and name like 'payment-proofs/' || (select auth.uid())::text || '/%'
    and (select public.my_citizen_id()) is not null
    and lower(name) ~ '\.(jpe?g|png|webp)$'
    and coalesce((metadata ->> 'size')::bigint, 0) <= 5242880
  );

drop policy if exists "Citizen reads own payment proofs" on storage.objects;
create policy "Citizen reads own payment proofs"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'private-files'
    and name like 'payment-proofs/' || (select auth.uid())::text || '/%'
    and (select public.my_citizen_id()) is not null
  );
