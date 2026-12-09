-- =====================================================================
-- 13_citizen_submissions.sql  -  everyone can report a problem
--
-- From the users app, anyone can send a problem report (a complaint):
--
--   GUEST (not logged in, or logged in but not verified yet)
--     * the report is marked from_guest = true: "sent by an unregistered
--       person", linked to no citizen
--     * optional phone number (reporter_phone) so the municipality can
--       call back; text only, no photo
--     * he cannot read reports afterwards (he has no verified account)
--
--   VERIFIED CITIZEN (my_citizen_id(), 15_finance.sql)
--     * the report is linked to HIS citizen record
--     * optionally one photo, uploaded into his own folder of the private
--       bucket: private-files / complaints/c/<his account id>/...
--       (images only, max 5 MB; he can see only his own files)
--     * he reads HIS OWN reports, to follow the status and the answer
--
-- Nobody can set the status, assign the report or write the answer from
-- the app: the admin does that with the buttons of the admin app
-- (17_request_workflows.sql). No editing, no deleting.
--
-- Protection (enforced by the database for every request):
--   * guests: at most 3 reports per connection (IP) per 24 hours and 300
--     guest reports in total per 24 hours. The IP is stored only as a
--     scrambled value (reporter_ip_hash), never in clear.
--   * verified citizens: at most 10 reports per 24 hours
--   * title 3-150 characters, description 5-2000, phone 7-15 digits
--
-- Suggestions are NOT open to citizens: the old live rule that tried to
-- allow it (citizen_create_suggestions) is removed.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 14, 15 and 17. Then run 20 and 24 again (they cover every
-- rule and trigger function). One transaction. Re-runnable.
-- =====================================================================

begin;

do $$
begin
  if to_regprocedure('public.my_citizen_id()') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. Run 15_finance.sql first.';
  end if;
  if to_regprocedure('public.complaints_workflow()') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. Run 17_request_workflows.sql first.';
  end if;
  if not exists (select 1 from storage.buckets where id = 'private-files') then
    raise exception 'MIGRATION STOPPED - nothing was changed. Run 14_storage.sql first.';
  end if;
end $$;


-- ---------------------------------------------------------------------
-- new columns (existing reports: from_guest = false, nothing else)
-- ---------------------------------------------------------------------
alter table public.complaints
  add column if not exists from_guest       boolean not null default false,
  add column if not exists reporter_phone   text,
  add column if not exists reporter_ip_hash text;

comment on column public.complaints.from_guest is
  'Sent from the users app by someone without a verified account (no citizen record).';
comment on column public.complaints.reporter_phone is
  'Optional phone given by a guest so the municipality can call back.';
comment on column public.complaints.reporter_ip_hash is
  'Scrambled network address of a guest report (only to limit spam).';

create index if not exists complaints_guest_recent_idx
  on public.complaints (reporter_ip_hash, created_at) where from_guest;


-- ---------------------------------------------------------------------
-- who may send what (the guard below also checks and fills fields)
-- ---------------------------------------------------------------------
drop policy if exists citizen_create_complaints on public.complaints;
create policy citizen_create_complaints
  on public.complaints for insert to authenticated
  with check (
    citizen_id is not null
    and citizen_id = (select public.my_citizen_id())
    and not from_guest
    and coalesce(status, 'pending') = 'pending'
    and assigned_to is null and assigned_employee is null
    and resolution is null and resolved_at is null
    and (attachment_url is null
         or attachment_url like 'private-files/complaints/c/' || (select auth.uid())::text || '/%')
  );

-- guests (not logged in)
drop policy if exists guest_create_complaints on public.complaints;
create policy guest_create_complaints
  on public.complaints for insert to anon
  with check (
    citizen_id is null
    and from_guest
    and coalesce(status, 'pending') = 'pending'
    and assigned_to is null and assigned_employee is null
    and resolution is null and resolved_at is null
    and attachment_url is null
  );

-- logged-in people who are not verified yet (no citizen record): they
-- report like a guest; a verified citizen cannot hide as unregistered
drop policy if exists unverified_create_complaints on public.complaints;
create policy unverified_create_complaints
  on public.complaints for insert to authenticated
  with check (
    citizen_id is null
    and from_guest
    and (select public.my_citizen_id()) is null
    and coalesce(status, 'pending') = 'pending'
    and assigned_to is null and assigned_employee is null
    and resolution is null and resolved_at is null
    and attachment_url is null
  );

drop policy if exists citizen_read_own_complaints on public.complaints;
create policy citizen_read_own_complaints
  on public.complaints for select to authenticated
  using (citizen_id is not null and citizen_id = (select public.my_citizen_id()));

grant insert on public.complaints to anon;
grant select, insert on public.complaints to authenticated;


-- ---------------------------------------------------------------------
-- guard for reports sent from the apps: fills the fields, checks the
-- lengths and the limits. Trusted code (SQL Editor, server) and the
-- admin are not limited.
-- SECURITY DEFINER so it can count reports the caller cannot read; the
-- caller is therefore taken from the request (auth.role()).
-- ---------------------------------------------------------------------
drop trigger if exists complaints_citizen_limit on public.complaints;
drop function if exists public.complaints_citizen_limit();

create or replace function public.complaints_submission_guard()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_role text := coalesce(auth.role(), '');
  v_ip   text;
begin
  if v_role not in ('anon', 'authenticated') or (select public.is_admin()) then
    return new;                                 -- server / SQL Editor / admin
  end if;

  new.title := btrim(coalesce(new.title, ''));
  new.description := btrim(coalesce(new.description, ''));
  if length(new.title) < 3 or length(new.title) > 150 then
    raise exception 'The title must have 3 to 150 characters.' using errcode = '22023';
  end if;
  if length(new.description) < 5 or length(new.description) > 2000 then
    raise exception 'The description must have 5 to 2000 characters.' using errcode = '22023';
  end if;
  new.created_at := now();

  if new.from_guest then
    new.reporter_phone := nullif(regexp_replace(coalesce(new.reporter_phone, ''), '[^0-9+]', '', 'g'), '');
    if new.reporter_phone is not null
       and length(regexp_replace(new.reporter_phone, '\D', '', 'g')) not between 7 and 15 then
      raise exception 'The phone number is not valid.' using errcode = '22023';
    end if;
    -- the caller's network address, scrambled (never stored in clear)
    v_ip := btrim(split_part(coalesce(
              current_setting('request.headers', true)::json ->> 'x-forwarded-for',
              current_setting('request.headers', true)::json ->> 'x-real-ip', ''), ',', 1));
    new.reporter_ip_hash := encode(digest('sweissa:' || v_ip, 'sha256'), 'hex');
    if (select count(*) from public.complaints
         where from_guest and reporter_ip_hash = new.reporter_ip_hash
           and created_at > now() - interval '24 hours') >= 3 then
      raise exception 'Too many reports from this connection. Please try again tomorrow.'
        using errcode = '42501';
    end if;
    if (select count(*) from public.complaints
         where from_guest and created_at > now() - interval '24 hours') >= 300 then
      raise exception 'Too many reports today. Please try again later.' using errcode = '42501';
    end if;
  else
    new.reporter_phone := null;
    new.reporter_ip_hash := null;
    if (select count(*) from public.complaints
         where citizen_id = new.citizen_id
           and created_at > now() - interval '24 hours') >= 10 then
      raise exception 'You can send at most 10 reports per day. Please try again tomorrow.'
        using errcode = '42501';
    end if;
  end if;
  return new;
end $$;

drop trigger if exists complaints_submission_guard on public.complaints;
create trigger complaints_submission_guard
  before insert on public.complaints
  for each row execute function public.complaints_submission_guard();


-- ---------------------------------------------------------------------
-- suggestions: not open to citizens (remove the old live rules)
-- ---------------------------------------------------------------------
drop policy if exists citizen_create_suggestions on public.citizen_suggestions;
drop policy if exists citizen_read_own_suggestions on public.citizen_suggestions;


-- ---------------------------------------------------------------------
-- photo of a verified citizen's report: his own folder, images, 5 MB
-- ---------------------------------------------------------------------
drop policy if exists "Citizen uploads report photo" on storage.objects;
create policy "Citizen uploads report photo"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'private-files'
    and name like 'complaints/c/' || (select auth.uid())::text || '/%'
    and (select public.my_citizen_id()) is not null
    and lower(name) ~ '\.(jpe?g|png|webp)$'
    and coalesce((metadata ->> 'size')::bigint, 0) <= 5242880
  );

drop policy if exists "Citizen reads own report photos" on storage.objects;
create policy "Citizen reads own report photos"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'private-files'
    and name like 'complaints/c/' || (select auth.uid())::text || '/%'
    and (select public.my_citizen_id()) is not null
  );

commit;
