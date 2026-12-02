-- =====================================================================
-- 10_profiles_security.sql  -  security fixes for app accounts (profiles)
--
-- Fixes:
--   A) A logged-in user could change security fields of their OWN profile
--      with a direct API request (is_active, must_change_password, ...).
--      -> A frozen user / frozen admin with a still-valid token could
--         re-activate themselves.
--   B) mark_password_changed() cleared "must change password" without
--      checking that the password was really changed.
--   C) Protected municipal records were available before the mandatory
--      password change.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires: 01, 03, 05, 06, 07 and 09_citizens.sql.
-- One transaction: it fully succeeds or changes nothing.
-- Safe to run more than once.
-- =====================================================================

begin;


-- =====================================================================
-- 0) PRE-FLIGHT CHECKS
-- =====================================================================
do $$
declare
  blocking text[] := '{}';
  col text;
  r record;
  known_policies text[] := array[
    'Read own profile or admin reads all',        -- 01
    'Update own profile or admin updates all',    -- 01
    'Admin deletes profiles',                     -- 01
    'Admin inserts profiles',                     -- 02 (admins only)
    -- live project (kept; the triggers below protect the security fields)
    'admin_full_access', 'profile_read_own', 'profile_update_own', 'Read own profile'
  ];
begin
  if to_regclass('public.profiles') is null then
    blocking := blocking || 'public.profiles does not exist.'::text;
  else
    foreach col in array array['id', 'role', 'is_active', 'must_change_password'] loop
      if not exists (select 1 from information_schema.columns
                      where table_schema = 'public' and table_name = 'profiles'
                        and column_name = col) then
        blocking := blocking || format('profiles.%s is missing (run 03_admin_users.sql).', col);
      end if;
    end loop;

    -- every rule on profiles must be known: an unknown one could open access
    for r in
      select policyname, cmd, roles::text as roles
        from pg_policies
       where schemaname = 'public' and tablename = 'profiles'
         and policyname <> all (known_policies)
    loop
      blocking := blocking || format(
        'Unknown policy "%s" (%s for %s) on profiles. Review it before running this file.',
        r.policyname, r.cmd, r.roles);
    end loop;
  end if;

  if to_regprocedure('public.is_admin()') is null
     or pg_get_functiondef('public.is_admin()'::regprocedure) !~* 'is_active' then
    blocking := blocking || 'public.is_admin() missing or does not check is_active (run 03).'::text;
  end if;

  if to_regclass('public.citizens') is null
     or to_regprocedure('public.my_citizen_record()') is null then
    blocking := blocking || 'Run 09_citizens.sql first.'::text;
  end if;

  if array_length(blocking, 1) > 0 then
    raise exception using
      message = 'MIGRATION STOPPED - nothing was changed. Problems found:' || chr(10)
                || ' - ' || array_to_string(blocking, chr(10) || ' - '),
      hint    = 'Fix the problems above, then run this file again.';
  end if;
end $$;


-- =====================================================================
-- 1) WHO IS CALLING?
--    Requests from the apps run as 'anon' or 'authenticated'.
--    Everything else is trusted server-side code:
--      service_role  -> the admin-users Edge Function
--      postgres      -> SQL Editor and SECURITY DEFINER functions
--      supabase_auth_admin -> the Auth server
-- =====================================================================
create or replace function public.is_trusted_context()
returns boolean
language sql
stable
set search_path = public
as $$
  select current_user not in ('anon', 'authenticated');
$$;


-- =====================================================================
-- 2) A) PROTECT SECURITY FIELDS OF profiles
--    * App users may change ONLY these fields of their own profile:
--        full_name, avatar_url, email, address (and updated_at)
--      Device columns stay controlled by protect_device_columns (07).
--    * Everything else (role, is_active, must_change_password, phone,
--      id, created_at, and any column added later) is blocked.
--    * An active admin may change OTHER users' profiles, but not the
--      security fields of their own profile (no self-unfreeze, no
--      self-promotion, no clearing their own password flag).
--    * Trusted server-side code (Edge Function, SECURITY DEFINER
--      functions, SQL Editor) is not affected.
-- =====================================================================
create or replace function public.profiles_protect_security()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  self_editable constant text[] := array['full_name', 'avatar_url', 'email', 'address', 'updated_at'];
  guarded_elsewhere constant text[] := array['device_id', 'device_name', 'device_bound_at'];
  changed text[];
begin
  if public.is_trusted_context() then
    return new;
  end if;

  -- an active admin changing SOMEONE ELSE's profile
  if public.is_admin() and old.id is distinct from (select auth.uid()) then
    return new;
  end if;

  select array_agg(k order by k) into changed
    from jsonb_object_keys(to_jsonb(new)) as t(k)
   where k <> all (self_editable)
     and k <> all (guarded_elsewhere)
     and (to_jsonb(new) -> k) is distinct from (to_jsonb(old) -> k);

  if changed is not null then
    raise exception 'You are not allowed to change: %', array_to_string(changed, ', ')
      using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_protect_security on public.profiles;
create trigger profiles_protect_security
  before update on public.profiles
  for each row execute function public.profiles_protect_security();

-- Inserting profiles is only done by trusted code (the new-user trigger
-- and the Edge Function). Block it from the apps even if a policy is
-- added by mistake later.
create or replace function public.profiles_block_app_insert()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if not public.is_trusted_context() then
    raise exception 'Profiles are created by the server only.' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_block_app_insert on public.profiles;
create trigger profiles_block_app_insert
  before insert on public.profiles
  for each row execute function public.profiles_block_app_insert();


-- =====================================================================
-- 3) B) "MUST CHANGE PASSWORD" CAN ONLY BE CLEARED AFTER A REAL CHANGE
--    When an admin sets a temporary password (create user / reset
--    password), the flag must_change_password becomes true. At that
--    moment we keep a copy of the stored password HASH (never the
--    password) in a private table nobody can reach from the API.
--    mark_password_changed() only clears the flag if the hash is now
--    different, i.e. the user really changed the password.
-- =====================================================================
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists private.temp_password_snapshots (
  user_id            uuid primary key references auth.users (id) on delete cascade,
  encrypted_password text not null,
  created_at         timestamptz not null default now()
);
revoke all on private.temp_password_snapshots from public, anon, authenticated;

create or replace function public.profiles_snapshot_temp_password()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  if new.must_change_password then
    insert into private.temp_password_snapshots (user_id, encrypted_password)
    select u.id, coalesce(u.encrypted_password, '')
      from auth.users u
     where u.id = new.id
    on conflict (user_id) do update
      set encrypted_password = excluded.encrypted_password,
          created_at         = now();
  else
    delete from private.temp_password_snapshots where user_id = new.id;
  end if;
  return null;
end;
$$;

revoke all on function public.profiles_snapshot_temp_password() from public, anon, authenticated;

drop trigger if exists profiles_snapshot_temp_password on public.profiles;
create trigger profiles_snapshot_temp_password
  after insert or update of must_change_password on public.profiles
  for each row execute function public.profiles_snapshot_temp_password();

-- accounts that already have a temporary password
insert into private.temp_password_snapshots (user_id, encrypted_password)
select p.id, coalesce(u.encrypted_password, '')
  from public.profiles p
  join auth.users u on u.id = p.id
 where p.must_change_password
on conflict (user_id) do nothing;

create or replace function public.mark_password_changed()
returns void
language plpgsql
security definer
set search_path = public, private
as $$
declare
  uid uuid := (select auth.uid());
  current_hash text;
  temp_hash text;
begin
  if uid is null then
    raise exception 'Not logged in.' using errcode = '42501';
  end if;

  select encrypted_password into current_hash from auth.users where id = uid;
  select encrypted_password into temp_hash
    from private.temp_password_snapshots where user_id = uid;

  if temp_hash is not null and current_hash is not distinct from temp_hash then
    raise exception 'The temporary password has not been changed yet.'
      using errcode = 'P0001';
  end if;

  update public.profiles set must_change_password = false where id = uid;
end;
$$;

revoke all on function public.mark_password_changed() from public, anon;
grant execute on function public.mark_password_changed() to authenticated;


-- =====================================================================
-- 4) C) NO PROTECTED RECORDS BEFORE THE MANDATORY PASSWORD CHANGE
--    is_ready_user() = logged in + account active + no pending
--    temporary password. Use it for every citizen-facing record.
-- =====================================================================
create or replace function public.is_ready_user()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select p.is_active = true and p.must_change_password = false
       from public.profiles p
      where p.id = (select auth.uid())),
    false);
$$;

revoke all on function public.is_ready_user() from public, anon;
grant execute on function public.is_ready_user() to authenticated;

-- 09's function, now also requiring the password change
create or replace function public.my_citizen_record()
returns table (
  id             uuid,
  full_name      text,
  father_name    text,
  mother_name    text,
  national_id    text,
  date_of_birth  date,
  gender         text,
  phone          text,
  email          text,
  address        text,
  neighborhood   text,
  family_members integer
)
language sql
stable
security definer
set search_path = public
as $$
  select c.id, c.full_name, c.father_name, c.mother_name, c.national_id,
         c.date_of_birth, c.gender, c.phone, c.email, c.address,
         c.neighborhood, c.family_members
    from public.citizens c
   where c.profile_id = (select auth.uid())
     and c.archived_at is null
     and public.is_ready_user();
$$;

revoke all on function public.my_citizen_record() from public, anon;
grant execute on function public.my_citizen_record() to authenticated;


commit;
