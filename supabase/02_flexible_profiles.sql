-- !!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!
-- OBSOLETE - DO NOT RUN.
-- This file DROPS public.profiles (all users are lost) and builds a design
-- (random profiles.id + auth_user_id) that the apps and the "admin-users"
-- Edge Function no longer use. Everything from 03_admin_users.sql on
-- expects profiles.id = auth.users.id (the 01_profiles.sql design).
-- Kept only for history.
-- !!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!
-- =====================================================================
-- 02_flexible_profiles.sql
-- Rebuilds "profiles" so a profile can exist WITHOUT a login.
-- A login can be attached later (by phone) with set_password(...)
-- or when the person signs up in the app.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- WARNING: this deletes all rows currently in public.profiles.
-- =====================================================================


-- 0) CLEAN UP THE OLD VERSION -------------------------------------------
drop trigger  if exists on_auth_user_created on auth.users;
drop table    if exists public.profiles cascade;
drop function if exists public.handle_new_user() cascade;
drop function if exists public.protect_profile_columns() cascade;
drop function if exists public.is_admin() cascade;
drop function if exists public.create_user(text, text, text, text, text, boolean) cascade;


-- 1) PROFILES TABLE -------------------------------------------------------
create table public.profiles (
  id                uuid primary key default gen_random_uuid(),
  auth_user_id      uuid unique references auth.users (id) on delete set null, -- login (optional)
  full_name         text,
  phone             text unique,          -- used as the username
  email             text,                 -- optional real email (future email login)
  address           text,
  role              text not null default 'user' check (role in ('admin', 'user')),
  is_council_member boolean not null default false,
  created_at        timestamptz not null default now()
);


-- 2) HELPER: is the current logged-in user an admin? -----------------------
create or replace function public.is_admin()
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.profiles
    where auth_user_id = auth.uid() and role = 'admin'
  );
$$;


-- 3) WHEN A LOGIN IS CREATED: LINK IT TO THE PROFILE WITH THE SAME PHONE ---
--    (or create a new profile if none exists)
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_phone text := coalesce(
    new.raw_user_meta_data ->> 'phone',
    case when new.email like '%@app.local' then split_part(new.email, '@', 1) end
  );
begin
  update public.profiles
     set auth_user_id = new.id
   where phone = v_phone
     and auth_user_id is null;

  if not found then
    insert into public.profiles (auth_user_id, full_name, phone, address)
    values (
      new.id,
      new.raw_user_meta_data ->> 'full_name',
      v_phone,
      new.raw_user_meta_data ->> 'address'
    );
  end if;

  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();


-- 4) NORMAL USERS CANNOT CHANGE THEIR ROLE / COUNCIL / PHONE / LOGIN LINK ---
-- (auth.uid() is null in the SQL Editor, so you can still change anything there.)
create or replace function public.protect_profile_columns()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if new.role              is distinct from old.role
    or new.is_council_member is distinct from old.is_council_member
    or new.phone             is distinct from old.phone
    or new.auth_user_id      is distinct from old.auth_user_id then
      raise exception 'You are not allowed to change role, council status, phone or login';
    end if;
  end if;
  return new;
end;
$$;

create trigger protect_profile_columns
  before update on public.profiles
  for each row execute function public.protect_profile_columns();


-- 5) ROW LEVEL SECURITY ------------------------------------------------------
alter table public.profiles enable row level security;

create policy "Read own profile or admin reads all"
  on public.profiles for select to authenticated
  using (auth_user_id = auth.uid() or public.is_admin());

create policy "Admin inserts profiles"
  on public.profiles for insert to authenticated
  with check (public.is_admin());

create policy "Update own profile or admin updates all"
  on public.profiles for update to authenticated
  using (auth_user_id = auth.uid() or public.is_admin())
  with check (auth_user_id = auth.uid() or public.is_admin());

create policy "Admin deletes profiles"
  on public.profiles for delete to authenticated
  using (public.is_admin());


-- 6) set_password(phone, password) -------------------------------------------
-- Gives an existing profile a login (or changes its password if it has one).
--   select public.set_password('71615283', '123456');
create or replace function public.set_password(p_phone text, p_password text)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_phone   text := regexp_replace(p_phone, '[^0-9]', '', 'g');
  v_email   text := v_phone || '@app.local';
  v_profile public.profiles%rowtype;
  v_auth_id uuid;
begin
  select * into v_profile from public.profiles where phone = v_phone;
  if not found then
    raise exception 'No profile with phone %. Insert the profile first.', v_phone;
  end if;

  if length(p_password) < 6 then
    raise exception 'Password must be at least 6 characters';
  end if;

  select id into v_auth_id from auth.users where email = v_email;

  if v_auth_id is not null then
    -- login already exists: change password and make sure it is linked
    update auth.users
       set encrypted_password = crypt(p_password, gen_salt('bf')),
           email_confirmed_at = coalesce(email_confirmed_at, now()),
           updated_at = now()
     where id = v_auth_id;

    update public.profiles set auth_user_id = v_auth_id where id = v_profile.id;
  else
    -- create a new login; the trigger links it to the profile by phone
    v_auth_id := gen_random_uuid();

    insert into auth.users (
      instance_id, id, aud, role, email, encrypted_password,
      email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
      created_at, updated_at,
      confirmation_token, recovery_token, email_change_token_new, email_change
    ) values (
      '00000000-0000-0000-0000-000000000000', v_auth_id, 'authenticated', 'authenticated',
      v_email, crypt(p_password, gen_salt('bf')),
      now(),
      '{"provider":"email","providers":["email"]}',
      jsonb_build_object('phone', v_phone),
      now(), now(),
      '', '', '', ''
    );

    insert into auth.identities (
      id, user_id, provider_id, identity_data, provider,
      last_sign_in_at, created_at, updated_at
    ) values (
      gen_random_uuid(), v_auth_id, v_auth_id::text,
      jsonb_build_object('sub', v_auth_id::text, 'email', v_email, 'email_verified', true),
      'email', now(), now(), now()
    );
  end if;

  return v_profile.id;
end;
$$;

-- Only usable from the SQL Editor, never from the apps
revoke execute on function public.set_password(text, text) from public, anon, authenticated;


-- =====================================================================
-- HOW TO USE
--
--   -- 1) add a person (no login)
--   insert into public.profiles (full_name, phone, address, role)
--   values ('Mohamad Zohbi', '71615283', 'Sweissa', 'admin');
--
--   -- 2) give them a login (optional)
--   select public.set_password('71615283', '123456');
-- =====================================================================
