-- =====================================================================
-- 11_single_admin.sql  -  Sweissa has exactly ONE administrator
--
--   1) Reconcile profiles with the documented schema (avatar_url,
--      updated_at).
--   2) At most one admin, ever. No admin can be created from the apps.
--   3) The admin cannot be deleted, frozen (also not banned in Auth) or
--      demoted - not even by the server.
--   4) No public self-registration: Auth may only create an account that
--      the admin-users Edge Function announced a moment before.
--   5) Admin password recovery from the SQL Editor (the login emails are
--      not real, so e-mail recovery is impossible).
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 01, 03, 05, 06, 07, 09, 10. One transaction. Re-runnable.
-- The existing administrator account is kept as it is.
--
-- EMERGENCY OVERRIDE (SQL Editor only - the apps cannot set it):
--   begin;
--   set local app.allow_admin_change = 'on';
--   ... change / replace the admin ...
--   commit;
-- =====================================================================

begin;


-- =====================================================================
-- 0) PRE-FLIGHT CHECKS
-- =====================================================================
do $$
declare
  blocking text[] := '{}';
  admins   text;
  n        int;
  dt       text;
begin
  if to_regprocedure('public.is_trusted_context()') is null
     or to_regprocedure('public.mark_password_changed()') is null then
    blocking := blocking || 'Run 10_profiles_security.sql first.'::text;
  end if;
  if to_regprocedure('public.revoke_user_sessions(uuid)') is null then
    blocking := blocking || 'Run 06_freeze_sessions.sql first.'::text;
  end if;

  select count(*), string_agg(format('%s (%s)', id, coalesce(phone, 'no phone')), ', ')
    into n, admins
    from public.profiles where role = 'admin';
  if n > 1 then
    blocking := blocking || format(
      'There are %s administrators: %s. Sweissa has one administrator: keep one and '
      'change the others to role ''user'' first.', n, admins);
  elsif n = 0 then
    raise warning 'No administrator account exists yet. Promote one in the SQL Editor '
                  '(see the EMERGENCY OVERRIDE note at the top of this file).';
  end if;

  foreach dt in array array['avatar_url:text', 'updated_at:timestamp with time zone'] loop
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'profiles'
                  and column_name = split_part(dt, ':', 1)
                  and data_type <> split_part(dt, ':', 2)) then
      blocking := blocking || format('profiles.%s exists with an unexpected type.', split_part(dt, ':', 1));
    end if;
  end loop;

  if array_length(blocking, 1) > 0 then
    raise exception using
      message = 'MIGRATION STOPPED - nothing was changed. Problems found:' || chr(10)
                || ' - ' || array_to_string(blocking, chr(10) || ' - '),
      hint    = 'Fix the problems above, then run this file again.';
  end if;
end $$;


-- =====================================================================
-- 1) RECONCILE profiles WITH THE DOCUMENTED SCHEMA
-- =====================================================================
alter table public.profiles
  add column if not exists avatar_url text,
  add column if not exists updated_at timestamptz not null default now();

-- keep an existing set_updated_at() (the live project has one)
do $$
begin
  if to_regprocedure('public.set_updated_at()') is null then
    create function public.set_updated_at()
    returns trigger
    language plpgsql
    set search_path = public
    as $f$
    begin
      new.updated_at := now();
      return new;
    end;
    $f$;
  end if;

  -- add the trigger only if profiles has none using set_updated_at yet
  if not exists (
    select 1 from pg_trigger t
     where t.tgrelid = 'public.profiles'::regclass
       and not t.tgisinternal
       and t.tgfoid = 'public.set_updated_at()'::regprocedure
  ) then
    create trigger profiles_set_updated_at
      before update on public.profiles
      for each row execute function public.set_updated_at();
  end if;
end $$;


-- =====================================================================
-- 2) + 3) ONE ADMINISTRATOR, PROTECTED
-- =====================================================================
-- the database itself refuses a second admin row
create unique index if not exists profiles_single_admin
  on public.profiles (role)
  where role = 'admin';

create or replace function public.profiles_protect_admin()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if coalesce(current_setting('app.allow_admin_change', true), '') = 'on' then
    return coalesce(new, old);
  end if;

  if tg_op = 'DELETE' then
    if old.role = 'admin' then
      raise exception 'The administrator account cannot be deleted.' using errcode = '42501';
    end if;
    return old;
  end if;

  if new.role = 'admin' and (tg_op = 'INSERT' or old.role is distinct from 'admin') then
    raise exception 'Sweissa has one administrator. New administrator accounts cannot be created.'
      using errcode = '42501';
  end if;

  if tg_op = 'UPDATE' and old.role = 'admin' then
    if new.role is distinct from 'admin' then
      raise exception 'The administrator account cannot be demoted.' using errcode = '42501';
    end if;
    if new.is_active is distinct from true then
      raise exception 'The administrator account cannot be frozen.' using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_protect_admin on public.profiles;
create trigger profiles_protect_admin
  before insert or update or delete on public.profiles
  for each row execute function public.profiles_protect_admin();

-- also refuse to BAN the admin's login (Auth "freeze")
create or replace function public.auth_protect_admin()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if coalesce(current_setting('app.allow_admin_change', true), '') = 'on' then
    return new;
  end if;
  if new.banned_until is not null and new.banned_until > now()
     and exists (select 1 from public.profiles where id = new.id and role = 'admin') then
    raise exception 'The administrator account cannot be frozen.' using errcode = '42501';
  end if;
  return new;
end;
$$;

revoke all on function public.auth_protect_admin() from public, anon, authenticated;

drop trigger if exists auth_protect_admin on auth.users;
create trigger auth_protect_admin
  before update of banned_until on auth.users
  for each row execute function public.auth_protect_admin();


-- =====================================================================
-- 4) NO PUBLIC SELF-REGISTRATION
--    The admin-users Edge Function calls allow_account_creation(email)
--    right before it creates a login. Auth may only insert a user whose
--    email was announced in the last 2 minutes. A public sign-up has no
--    announcement and is refused by the database, even if "Allow new
--    users to sign up" is left on in the Supabase settings.
--    (SQL Editor inserts, e.g. by a developer, are not affected.)
-- =====================================================================
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists private.account_creation_allowlist (
  email      text primary key,
  expires_at timestamptz not null
);
revoke all on private.account_creation_allowlist from public, anon, authenticated;

create or replace function public.allow_account_creation(p_email text)
returns void
language sql
security definer
set search_path = private
as $$
  delete from private.account_creation_allowlist where expires_at < now();
  insert into private.account_creation_allowlist (email, expires_at)
  values (lower(btrim(p_email)), now() + interval '2 minutes')
  on conflict (email) do update set expires_at = excluded.expires_at;
$$;

revoke all on function public.allow_account_creation(text) from public, anon, authenticated;
grant execute on function public.allow_account_creation(text) to service_role;

create or replace function public.auth_block_self_signup()
returns trigger
language plpgsql
security definer
set search_path = public, private
as $$
begin
  -- only the Auth server is checked; SQL Editor inserts are allowed
  if session_user is distinct from 'supabase_auth_admin' then
    return new;
  end if;

  delete from private.account_creation_allowlist
   where email = lower(new.email) and expires_at >= now();
  if found then
    return new;
  end if;

  raise exception 'Self-registration is disabled. Accounts are created by the municipality.'
    using errcode = '42501';
end;
$$;

revoke all on function public.auth_block_self_signup() from public, anon, authenticated;

drop trigger if exists auth_block_self_signup on auth.users;
create trigger auth_block_self_signup
  before insert on auth.users
  for each row execute function public.auth_block_self_signup();


-- =====================================================================
-- 5) ADMIN PASSWORD RECOVERY  (SQL Editor only)
--      select public.recover_admin_password('a-new-temporary-password');
--    Sets a temporary password, un-bans the login, logs out every device
--    and forces a password change at the next login.
-- =====================================================================
create or replace function public.recover_admin_password(p_new_password text)
returns text
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_id uuid;
begin
  if p_new_password is null or length(p_new_password) < 8 then
    raise exception 'Use at least 8 characters.';
  end if;

  select id into v_id from public.profiles where role = 'admin';
  if v_id is null then
    raise exception 'There is no administrator account.';
  end if;

  update auth.users
     set encrypted_password = extensions.crypt(p_new_password, extensions.gen_salt('bf')),
         banned_until       = null,
         updated_at         = now()
   where id = v_id;

  update public.profiles
     set must_change_password = true, is_active = true
   where id = v_id;

  perform public.revoke_user_sessions(v_id);
  return 'Done. Log in to the admin app with this temporary password; '
         'you will be asked to choose a new one.';
end;
$$;

-- nobody from the apps or the server may call it - SQL Editor only
revoke all on function public.recover_admin_password(text) from public, anon, authenticated, service_role;


commit;
