-- =====================================================================
-- 22_account_requests.sql  -  account requests reviewed by the admin
--
-- Prepares self sign-up (users app, phone + WhatsApp code - later).
-- Self sign-up itself STAYS BLOCKED (11_single_admin.sql): this file only
-- adds what the admin needs to review the people who sign up.
--
--   profiles.awaiting_approval   NEW. true = account made by the person
--       himself, not yet linked to a citizen by the admin. Such an account
--       is NOT a ready user: it sees no personal data and cannot vote.
--       Only the server / the admin can change it.
--
--   account_requests             NEW. what the person entered at sign-up
--       (name, father's name, national ID, date of birth, address, ...).
--       It is only a PROPOSAL: it never changes a citizen record by itself.
--       * the person sends ONE request, reads only his own, and may edit it
--         only when the admin asked for more information
--       * the phone is taken from the verified account, never typed
--       * status: pending -> needs_info -> approved / refused
--         (every change is kept in status_history)
--
--   Admin actions (administrator only):
--     account_request_link(request, citizen)   link the account to a citizen
--     account_request_ask_info(request, note)  ask for more information
--     account_request_refuse(request, reason)  refuse (reason shown to him)
--     account_request_reopen(request)          refused -> pending again
--     account_request_unlink(request, reason)  undo a wrong link
--     account_request_matches(request)         citizens that may be him:
--         same national ID, same phone or similar name, with "archived"
--         and "already has an account" flags for the warnings
--   "Create citizen from this request" = the normal citizen form, filled
--   from the request, then account_request_link.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 09, 11, 17. Run before 08 and 20. One transaction. Re-runnable.
-- =====================================================================

begin;

do $$
begin
  if to_regprocedure('public.log_status_change()') is null
     or to_regprocedure('public.normalize_national_id(text)') is null
     or to_regprocedure('public.auth_block_self_signup()') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. Run 09, 11 and 17 first.';
  end if;
end $$;

-- ------------------------------------------------------------ profiles
alter table public.profiles
  add column if not exists awaiting_approval boolean not null default false;

-- an account waiting for the admin is not a ready user
create or replace function public.is_ready_user()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select p.is_active = true and p.must_change_password = false
            and p.awaiting_approval = false
       from public.profiles p
      where p.id = (select auth.uid())),
    false);
$$;

-- poll votes: only ready users (not accounts waiting for the admin).
-- 28_poll_voting.sql later removes this rule (votes go through its function),
-- so only change it while it still exists: running this file again is safe.
do $do$
begin
  if exists (select 1 from pg_policies
              where schemaname = 'public' and tablename = 'poll_votes'
                and policyname = 'authenticated_vote') then
    alter policy authenticated_vote on public.poll_votes
      with check (
        profile_id = (select auth.uid())
        and (select public.is_ready_user())
        and exists (select 1 from public.polls
                     where polls.id = poll_votes.poll_id and polls.status = 'open'
                       and (polls.end_date is null or polls.end_date > now()))
        and exists (select 1 from public.poll_options
                     where poll_options.id = poll_votes.option_id
                       and poll_options.poll_id = poll_votes.poll_id));
  end if;
end
$do$;

-- -------------------------------------------------------------- table
create table if not exists public.account_requests (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null unique references auth.users(id) on delete cascade,
  phone          text,
  full_name      text not null check (btrim(full_name) <> ''),
  father_name    text,
  mother_name    text,
  national_id    text,
  date_of_birth  date check (date_of_birth is null or date_of_birth <= current_date),
  gender         text check (gender is null or gender in ('male', 'female', 'other')),
  address        text,
  neighborhood   text,
  id_photo       text,
  status         text not null default 'pending'
                 check (status in ('pending', 'needs_info', 'approved', 'refused')),
  status_note    text,
  citizen_id     uuid references public.citizens(id) on delete set null,
  reviewed_by    uuid references public.profiles(id) on delete set null,
  reviewed_at    timestamptz,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
create index if not exists account_requests_status_idx
  on public.account_requests (status, created_at desc);
create index if not exists account_requests_national_id_idx
  on public.account_requests (national_id);

alter table public.account_requests enable row level security;
revoke all on public.account_requests from anon;
grant select, insert, update on public.account_requests to authenticated;

-- the phone of the CALLER's own login account: real phone, or the
-- "70123456@app.local" login (only his own - never someone else's)
drop function if exists public.account_phone(uuid);
create or replace function public.my_account_phone()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(nullif(u.phone, ''),
                  case when u.email like '%@app.local' then split_part(u.email, '@', 1) end)
    from auth.users u where u.id = (select auth.uid());
$$;
revoke all on function public.my_account_phone() from public, anon;
grant execute on function public.my_account_phone() to authenticated;

-- what the person may write; the admin works through the functions below
create or replace function public.account_requests_guard()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if public.is_trusted_context() then        -- server / admin functions
    return new;
  end if;

  if tg_op = 'INSERT' then
    if not exists (select 1 from public.profiles
                    where id = (select auth.uid()) and awaiting_approval) then
      raise exception 'Your account does not need a request.' using errcode = '42501';
    end if;
    new.user_id := (select auth.uid());
    new.status := 'pending';
    new.citizen_id := null;
    new.reviewed_by := null;
    new.reviewed_at := null;
    new.created_at := now();
  else
    if old.status <> 'needs_info' then
      raise exception 'Your request can only be changed when more information is asked.'
        using errcode = '42501';
    end if;
    new.id := old.id;
    new.user_id := old.user_id;
    new.citizen_id := old.citizen_id;
    new.reviewed_by := old.reviewed_by;
    new.reviewed_at := old.reviewed_at;
    new.created_at := old.created_at;
    new.status := 'pending';                  -- sent again for review
  end if;
  new.status_note := null;
  new.phone := public.my_account_phone();   -- his own account, never typed
  new.national_id := public.normalize_national_id(new.national_id);
  new.full_name := btrim(new.full_name);
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists account_requests_guard on public.account_requests;
create trigger account_requests_guard
  before insert or update on public.account_requests
  for each row execute function public.account_requests_guard();

drop trigger if exists account_requests_status_history on public.account_requests;
create trigger account_requests_status_history
  after insert or update of status on public.account_requests
  for each row execute function public.log_status_change();

drop policy if exists "Admin reads account requests" on public.account_requests;
create policy "Admin reads account requests" on public.account_requests
  for select to authenticated using ((select public.is_admin()));

drop policy if exists "Person reads own request" on public.account_requests;
create policy "Person reads own request" on public.account_requests
  for select to authenticated using (user_id = (select auth.uid()));

drop policy if exists "Person sends own request" on public.account_requests;
create policy "Person sends own request" on public.account_requests
  for insert to authenticated with check (user_id = (select auth.uid()));

drop policy if exists "Person completes own request" on public.account_requests;
create policy "Person completes own request" on public.account_requests
  for update to authenticated
  using (user_id = (select auth.uid()) and status = 'needs_info')
  with check (user_id = (select auth.uid()));

-- -------------------------------------------------------- admin actions
create or replace function public._account_request_for_admin(p_request uuid)
returns public.account_requests
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.account_requests;
begin
  if not (select public.is_admin()) then
    raise exception 'Only the administrator can review account requests.' using errcode = '42501';
  end if;
  select * into r from public.account_requests where id = p_request for update;
  if not found then
    raise exception 'Account request not found.' using errcode = 'P0002';
  end if;
  return r;
end $$;
revoke all on function public._account_request_for_admin(uuid) from public, anon, authenticated;

create or replace function public.account_request_link(p_request uuid, p_citizen uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.account_requests := public._account_request_for_admin(p_request);
  c public.citizens;
begin
  if r.status = 'approved' then
    raise exception 'This request is already approved.' using errcode = '22023';
  elsif r.status = 'refused' then
    raise exception 'This request was refused. Re-open it first.' using errcode = '22023';
  end if;

  select * into c from public.citizens where id = p_citizen for update;
  if not found then
    raise exception 'Citizen not found.' using errcode = 'P0002';
  elsif c.archived_at is not null then
    raise exception 'An archived citizen cannot be linked to an account.' using errcode = '22023';
  elsif c.profile_id is not null and c.profile_id <> r.user_id then
    raise exception 'This citizen already has an app account.' using errcode = '23505';
  elsif exists (select 1 from public.citizens
                 where profile_id = r.user_id and id <> p_citizen) then
    raise exception 'This account is already linked to another citizen.' using errcode = '23505';
  end if;

  update public.citizens set profile_id = r.user_id where id = p_citizen;
  update public.profiles
     set awaiting_approval = false,
         full_name = c.full_name,
         phone = coalesce(nullif(phone, ''), r.phone)
   where id = r.user_id;
  update public.account_requests
     set status = 'approved', status_note = null, citizen_id = p_citizen,
         reviewed_by = auth.uid(), reviewed_at = now(), updated_at = now()
   where id = p_request;
  return p_citizen;
end $$;

create or replace function public.account_request_ask_info(p_request uuid, p_note text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.account_requests := public._account_request_for_admin(p_request);
begin
  if nullif(btrim(p_note), '') is null then
    raise exception 'Write what information is missing.' using errcode = '22023';
  elsif r.status not in ('pending', 'needs_info') then
    raise exception 'Only a request waiting for review can ask for more information.'
      using errcode = '22023';
  end if;
  update public.account_requests
     set status = 'needs_info', status_note = btrim(p_note),
         reviewed_by = auth.uid(), reviewed_at = now(), updated_at = now()
   where id = p_request;
end $$;

create or replace function public.account_request_refuse(p_request uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.account_requests := public._account_request_for_admin(p_request);
begin
  if nullif(btrim(p_reason), '') is null then
    raise exception 'Write the reason for refusing.' using errcode = '22023';
  elsif r.status not in ('pending', 'needs_info') then
    raise exception 'Only a request waiting for review can be refused.' using errcode = '22023';
  end if;
  update public.account_requests
     set status = 'refused', status_note = btrim(p_reason),
         reviewed_by = auth.uid(), reviewed_at = now(), updated_at = now()
   where id = p_request;
end $$;

create or replace function public.account_request_reopen(p_request uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.account_requests := public._account_request_for_admin(p_request);
begin
  if r.status <> 'refused' then
    raise exception 'Only a refused request can be re-opened.' using errcode = '22023';
  end if;
  update public.account_requests
     set status = 'pending', status_note = null,
         reviewed_by = auth.uid(), reviewed_at = now(), updated_at = now()
   where id = p_request;
end $$;

create or replace function public.account_request_unlink(p_request uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.account_requests := public._account_request_for_admin(p_request);
begin
  if nullif(btrim(p_reason), '') is null then
    raise exception 'Write why the link is removed.' using errcode = '22023';
  elsif r.status <> 'approved' then
    raise exception 'Only an approved request can be unlinked.' using errcode = '22023';
  end if;
  update public.citizens set profile_id = null
   where id = r.citizen_id and profile_id = r.user_id;
  update public.profiles set awaiting_approval = true where id = r.user_id;
  update public.account_requests
     set status = 'pending', status_note = btrim(p_reason), citizen_id = null,
         reviewed_by = auth.uid(), reviewed_at = now(), updated_at = now()
   where id = p_request;
end $$;

-- citizens that may be the person of a request
create or replace function public.account_request_matches(p_request uuid)
returns table (
  citizen_id       uuid,
  full_name        text,
  father_name      text,
  national_id      text,
  date_of_birth    date,
  phone            text,
  archived         boolean,
  has_account      boolean,
  same_national_id boolean,
  same_phone       boolean,
  similar_name     boolean
)
language plpgsql
stable
security invoker
set search_path = public, extensions
as $$
declare
  r public.account_requests;
  digits text;
begin
  if not (select public.is_admin()) then
    raise exception 'Only the administrator can review account requests.' using errcode = '42501';
  end if;
  select * into r from public.account_requests where id = p_request;
  if not found then
    raise exception 'Account request not found.' using errcode = 'P0002';
  end if;
  digits := right(regexp_replace(coalesce(r.phone, ''), '\D', '', 'g'), 8);

  return query
    select c.id, c.full_name, c.father_name, c.national_id, c.date_of_birth, c.phone,
           c.archived_at is not null,
           c.profile_id is not null and c.profile_id <> r.user_id,
           r.national_id is not null and c.national_id = r.national_id,
           length(digits) >= 7
             and right(regexp_replace(coalesce(c.phone, ''), '\D', '', 'g'), 8) = digits,
           similarity(lower(c.full_name), lower(r.full_name)) >= 0.45
      from public.citizens c
     where (r.national_id is not null and c.national_id = r.national_id)
        or (length(digits) >= 7
            and right(regexp_replace(coalesce(c.phone, ''), '\D', '', 'g'), 8) = digits)
        or similarity(lower(c.full_name), lower(r.full_name)) >= 0.45
     order by (r.national_id is not null and c.national_id = r.national_id) desc,
              similarity(lower(c.full_name), lower(r.full_name)) desc
     limit 10;
end $$;

revoke all on function public.account_request_link(uuid, uuid) from public, anon;
revoke all on function public.account_request_ask_info(uuid, text) from public, anon;
revoke all on function public.account_request_refuse(uuid, text) from public, anon;
revoke all on function public.account_request_reopen(uuid) from public, anon;
revoke all on function public.account_request_unlink(uuid, text) from public, anon;
revoke all on function public.account_request_matches(uuid) from public, anon;
grant execute on function public.account_request_link(uuid, uuid) to authenticated;
grant execute on function public.account_request_ask_info(uuid, text) to authenticated;
grant execute on function public.account_request_refuse(uuid, text) to authenticated;
grant execute on function public.account_request_reopen(uuid) to authenticated;
grant execute on function public.account_request_unlink(uuid, text) to authenticated;
grant execute on function public.account_request_matches(uuid) to authenticated;

commit;
