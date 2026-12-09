-- 34_service_requests.sql
-- Citizens request a paper / service (residence certificate, ...) in the
-- users app. The admin chooses which services can be requested and their
-- price (Services & fees page); a request becomes a transaction that the
-- admin handles with the usual buttons (17_request_workflows.sql).
--
--   * services: can_request (shown in the app) + requirements (what the
--     citizen must know / bring); price and currency as before
--   * request_service(): only VERIFIED citizens (my_citizen_id()), only an
--     active service with can_request
--       - details at most 1000 characters
--       - up to 5 files (photos or PDF, 5 MB each: ID card, old paper...)
--         uploaded first to private-files/paper-requests/<his user id>/
--       - for him, for a member of his household (chosen from his
--         household) or for someone else (name + relationship typed);
--         the bill is always his
--       - one open request (pending / processing / approved) per service
--         and per person it is for
--       - at most 5 requests in 24 hours
--       - creates the transaction ('pending', "Requested in the app") and,
--         when the service has a price, a bill for it (My money: pay at the
--         office or send an OMT / Whish receipt, 30_payment_proofs.sql)
--   * my_service_requests(): his transactions (never the internal notes)
--   * cancel_my_service_request(): only while 'pending'
--   * rejected (by the admin) or cancelled (by him) and nothing paid yet ->
--     the bill is cancelled automatically; reopened by the admin -> a new
--     bill at today's price (when the old one was cancelled)
--   * the citizen is notified when the admin moves the request on
--     (processing / approved / rejected / completed)
--
-- Run after 33. Safe to run again.

alter table public.services
  add column if not exists can_request boolean not null default false,
  add column if not exists requirements text;

alter table public.citizen_transactions
  add column if not exists service_id uuid references public.services(id) on delete set null,
  add column if not exists invoice_id uuid references public.invoices(id) on delete set null,
  add column if not exists requested_in_app boolean not null default false,
  add column if not exists cancelled_by_citizen boolean not null default false,
  add column if not exists attachments text[] not null default '{}',
  add column if not exists for_citizen_id uuid references public.citizens(id) on delete set null,
  add column if not exists for_name text,
  add column if not exists for_relation text;

create index if not exists citizen_transactions_for_citizen_idx on public.citizen_transactions (for_citizen_id);

create index if not exists citizen_transactions_service_idx on public.citizen_transactions (service_id);
create index if not exists citizen_transactions_invoice_idx on public.citizen_transactions (invoice_id);
create index if not exists citizen_transactions_citizen_idx on public.citizen_transactions (citizen_id);

create sequence if not exists public.transaction_number_seq;
create sequence if not exists public.invoice_number_seq;

-- the notification kinds (the full list, the same in 26, 29, 30, 31, 32 and 34)
alter table public.notifications drop constraint if exists notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in
  ('report_status', 'new_bill', 'payment', 'new_fee', 'request_status',
   'bill_cancelled', 'payment_cancelled', 'fee_exempted', 'appointment',
   'proof_rejected', 'bill_due_soon', 'bill_overdue', 'fee_due_soon',
   'fee_overdue', 'announcement', 'service_request'));

-- ------------------------------------------------------------ its bill
-- One bill (one line) for the paper of a transaction, at the service's
-- price, in its currency. Free papers have none. Returns the bill.
create or replace function public._bill_service_request(p_tx uuid)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_tx   public.citizen_transactions%rowtype;
  v_svc  public.services%rowtype;
  v_bill uuid;
  v_for  text;
begin
  select * into v_tx from public.citizen_transactions where id = p_tx;
  select coalesce((select full_name from public.citizens where id = v_tx.for_citizen_id), v_tx.for_name)
    into v_for;
  select * into v_svc from public.services where id = v_tx.service_id;
  if not found or coalesce(v_svc.price, 0) <= 0 or v_tx.citizen_id is null then
    return null;
  end if;
  insert into public.invoices (invoice_number, citizen_id, currency, description)
  values ('INV-' || to_char((now() at time zone 'Asia/Beirut')::date, 'YYYYMM') || '-S'
            || lpad(nextval('public.invoice_number_seq')::text, 5, '0'),
          v_tx.citizen_id, coalesce(v_svc.currency, 'USD'),
          v_svc.name || coalesce(' - ' || v_for, '') || ' (' || v_tx.transaction_number || ')')
  returning id into v_bill;
  insert into public.invoice_items (invoice_id, service_id, description, quantity, unit_price)
  values (v_bill, v_svc.id, v_svc.name, 1, v_svc.price);
  update public.citizen_transactions set invoice_id = v_bill where id = p_tx;
  return v_bill;
end;
$$;

revoke all on function public._bill_service_request(uuid) from public, anon, authenticated;

-- ------------------------------------------------------------ for whom
-- The other members of his household (to request a paper for them).
create or replace function public.my_household_choices()
returns table (id uuid, full_name text, household_role text)
language sql
stable
security definer
set search_path = public
as $$
  select c.id, c.full_name, c.household_role
    from public.citizens me
    join public.citizens c on c.household_id = me.household_id
                          and c.id <> me.id and c.archived_at is null
   where me.id = public.my_citizen_id() and me.household_id is not null
   order by c.full_name;
$$;

revoke all on function public.my_household_choices() from public, anon;
grant execute on function public.my_household_choices() to authenticated;

-- ------------------------------------------------------------ request one
drop function if exists public.request_service(uuid, text);

create or replace function public.request_service(
  p_service      uuid,
  p_details      text   default null,
  p_files        text[] default '{}',
  p_for_citizen  uuid   default null,
  p_for_name     text   default null,
  p_for_relation text   default null
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_me       uuid := (select auth.uid());
  v_citizen  uuid := public.my_citizen_id();
  v_details  text := nullif(trim(coalesce(p_details, '')), '');
  v_files    text[] := coalesce(p_files, '{}');
  v_for_name text := nullif(regexp_replace(trim(coalesce(p_for_name, '')), '\s+', ' ', 'g'), '');
  v_relation text := nullif(trim(coalesce(p_for_relation, '')), '');
  v_svc      public.services%rowtype;
  v_file     text;
  v_id       uuid;
  v_number   text;
  v_today    date := (now() at time zone 'Asia/Beirut')::date;
begin
  if v_citizen is null then
    raise exception 'Only verified citizens can request a paper.' using errcode = '42501';
  end if;
  select * into v_svc from public.services
   where id = p_service and is_active and can_request;
  if not found then
    raise exception 'This paper cannot be requested in the app.' using errcode = 'P0001';
  end if;
  if length(coalesce(v_details, '')) > 1000 then
    raise exception 'The details can be at most 1000 characters.' using errcode = '22023';
  end if;

  -- for whom: him, one of his household, or someone else (name + relationship)
  if p_for_citizen is not null and (v_for_name is not null or v_relation is not null) then
    raise exception 'Choose who the paper is for.' using errcode = '22023';
  end if;
  if p_for_citizen is not null and not exists (
       select 1 from public.my_household_choices() h where h.id = p_for_citizen) then
    raise exception 'This person is not in your household.' using errcode = 'P0001';
  end if;
  if (v_for_name is null) <> (v_relation is null) then
    raise exception 'Write the name of the person and how they are related to you.' using errcode = '22023';
  end if;
  if v_for_name is not null
     and (length(v_for_name) not between 3 and 100 or length(v_relation) not between 2 and 50) then
    raise exception 'Write the name of the person and how they are related to you.' using errcode = '22023';
  end if;

  -- the files: his own uploads (photos / PDF), at most 5, no repeats
  if cardinality(v_files) > 5 then
    raise exception 'You can attach at most 5 files.' using errcode = '22023';
  end if;
  if cardinality(v_files) <> (select count(distinct f) from unnest(v_files) f) then
    raise exception 'A file was attached twice.' using errcode = '22023';
  end if;
  foreach v_file in array v_files loop
    if v_file is null
       or v_file not like 'private-files/paper-requests/' || v_me::text || '/%'
       or lower(v_file) !~ '\.(jpe?g|png|webp|pdf)$'
       or not exists (select 1 from storage.objects o
                       where o.bucket_id = 'private-files'
                         and o.name = substr(v_file, length('private-files/') + 1)) then
      raise exception 'A file could not be found. Attach it again.' using errcode = 'P0001';
    end if;
  end loop;

  -- one at a time per person (two quick taps, two devices)
  perform pg_advisory_xact_lock(hashtextextended('service' || v_citizen::text, 34));
  if exists (select 1 from public.citizen_transactions
              where citizen_id = v_citizen and service_id = p_service
                and status in ('pending', 'processing', 'approved')
                and for_citizen_id is not distinct from p_for_citizen
                and lower(coalesce(for_name, '')) = lower(coalesce(v_for_name, ''))) then
    raise exception 'You already have an open request for this paper.' using errcode = 'P0001';
  end if;
  if (select count(*) from public.citizen_transactions
       where citizen_id = v_citizen and requested_in_app
         and created_at > now() - interval '24 hours') >= 5 then
    raise exception 'Too many requests today. Please try again tomorrow.' using errcode = 'P0001';
  end if;

  v_number := 'TR-' || to_char(v_today, 'YYYYMMDD') || '-'
              || lpad(nextval('public.transaction_number_seq')::text, 5, '0');
  insert into public.citizen_transactions
    (transaction_number, citizen_id, transaction_type, title, description,
     status, transaction_date, service_id, requested_in_app, attachments,
     for_citizen_id, for_name, for_relation)
  values (v_number, v_citizen, coalesce(v_svc.category, v_svc.name), v_svc.name, v_details,
          'pending', now(), v_svc.id, true, v_files,
          p_for_citizen, v_for_name, v_relation)
  returning id into v_id;

  -- the bill for the paper (free papers have none); always his
  perform public._bill_service_request(v_id);
  return v_id;
end;
$$;

-- ------------------------------------------------------------ my requests
drop function if exists public.my_service_requests();

create or replace function public.my_service_requests()
returns table (
  id uuid,
  transaction_number text,
  title text,
  description text,
  status text,
  status_note text,
  requested_at timestamptz,
  completed_at timestamptz,
  requested_in_app boolean,
  cancelled_by_citizen boolean,
  invoice_id uuid,
  invoice_number text,
  invoice_status text,
  total_amount numeric,
  paid_amount numeric,
  currency text,
  attachments text[],
  for_name text,
  for_relation text
)
language sql
stable
security definer
set search_path = public
as $$
  select t.id, t.transaction_number, t.title, t.description, t.status, t.status_note,
         coalesce(t.transaction_date, t.created_at), t.completed_at, t.requested_in_app,
         t.cancelled_by_citizen, i.id, i.invoice_number, i.status, i.total_amount,
         i.paid_amount, i.currency, t.attachments,
         coalesce(fc.full_name, t.for_name),
         coalesce(fc.household_role, t.for_relation)
    from public.citizen_transactions t
    left join public.invoices i on i.id = t.invoice_id
    left join public.citizens fc on fc.id = t.for_citizen_id
   where t.citizen_id = public.my_citizen_id()
   order by coalesce(t.transaction_date, t.created_at) desc;
$$;

-- ------------------------------------------------------------ cancel mine
create or replace function public.cancel_my_service_request(p_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_citizen uuid := public.my_citizen_id();
begin
  if v_citizen is null then
    raise exception 'Only verified citizens can request a paper.' using errcode = '42501';
  end if;
  update public.citizen_transactions
     set status = 'rejected', status_note = 'Cancelled by the citizen.',
         cancelled_by_citizen = true
   where id = p_id and citizen_id = v_citizen and status = 'pending';
  if not found then
    raise exception 'This request cannot be cancelled any more.' using errcode = 'P0001';
  end if;
end;
$$;

revoke all on function public.request_service(uuid, text, text[], uuid, text, text) from public, anon;
revoke all on function public.my_service_requests()                 from public, anon;
revoke all on function public.cancel_my_service_request(uuid)       from public, anon;
grant execute on function public.request_service(uuid, text, text[], uuid, text, text) to authenticated;
grant execute on function public.my_service_requests()              to authenticated;
grant execute on function public.cancel_my_service_request(uuid)    to authenticated;

-- ------------------------------------------------------------ after a change
-- reopened by the admin: no longer "cancelled by the citizen"
create or replace function public.service_request_reopen()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.status <> 'rejected' then
    new.cancelled_by_citizen := false;
  end if;
  return new;
end;
$$;

drop trigger if exists service_request_reopen on public.citizen_transactions;
create trigger service_request_reopen
  before update of status on public.citizen_transactions
  for each row execute function public.service_request_reopen();
revoke execute on function public.service_request_reopen() from public, anon, authenticated;

-- rejected / cancelled with nothing paid -> the bill is cancelled;
-- reopened -> a new bill if that one was cancelled; the citizen is told
-- what the admin decided
create or replace function public.service_request_changed()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status is not distinct from old.status then
    return null;
  end if;
  if new.status = 'rejected' and new.invoice_id is not null then
    update public.invoices
       set status = 'cancelled',
           cancel_reason = case when new.cancelled_by_citizen
                                then 'The request was cancelled by the citizen.'
                                else 'The request was rejected.' end
     where id = new.invoice_id
       and status = 'unpaid'
       and coalesce(paid_amount, 0) = 0;
  end if;
  if old.status = 'rejected' and new.status <> 'rejected'
     and new.service_id is not null and new.invoice_id is not null
     and exists (select 1 from public.invoices
                  where id = new.invoice_id and status = 'cancelled') then
    perform public._bill_service_request(new.id);
  end if;
  if new.citizen_id is not null and not new.cancelled_by_citizen then
    perform public._notify_citizen(new.citizen_id, 'service_request', jsonb_build_object(
      'transaction_id', new.id,
      'number', new.transaction_number,
      'title', new.title,
      'for', coalesce((select full_name from public.citizens where id = new.for_citizen_id), new.for_name),
      'status', new.status,
      'note', new.status_note));
  end if;
  return null;
end;
$$;

drop trigger if exists service_request_changed on public.citizen_transactions;
create trigger service_request_changed
  after update of status on public.citizen_transactions
  for each row execute function public.service_request_changed();
revoke execute on function public.service_request_changed() from public, anon, authenticated;

-- ------------------------------------------------------------ the files
-- private-files/paper-requests/<his user id>/...: photos or PDF, 5 MB,
-- verified citizens only; he reads his own, the admin reads all (14)
drop policy if exists "Citizen uploads paper request file" on storage.objects;
create policy "Citizen uploads paper request file"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'private-files'
    and name like 'paper-requests/' || (select auth.uid())::text || '/%'
    and (select public.my_citizen_id()) is not null
    and lower(name) ~ '\.(jpe?g|png|webp|pdf)$'
    and coalesce((metadata ->> 'size')::bigint, 0) <= 5242880
  );

drop policy if exists "Citizen reads own paper request files" on storage.objects;
create policy "Citizen reads own paper request files"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'private-files'
    and name like 'paper-requests/' || (select auth.uid())::text || '/%'
    and (select public.my_citizen_id()) is not null
  );
