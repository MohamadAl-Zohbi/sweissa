-- =====================================================================
-- 01_profiles.sql
-- Run this in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- =====================================================================

-- 1) PROFILES TABLE ----------------------------------------------------
create table if not exists public.profiles (
  id                uuid primary key references auth.users (id) on delete cascade,
  full_name         text,
  phone             text unique,          -- used as the username
  email             text,                 -- optional real email (future email login)
  address           text,
  role              text not null default 'user' check (role in ('admin', 'user')),
  is_council_member boolean not null default false,
  created_at        timestamptz not null default now()
);


-- 2) HELPER: is the current logged-in user an admin? --------------------
-- security definer = runs with owner rights, so it can read profiles
-- without triggering the RLS policies below (avoids infinite recursion).
create or replace function public.is_admin()
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'admin'
  );
$$;


-- 3) AUTO-CREATE A PROFILE WHEN A NEW AUTH USER IS CREATED ---------------
-- Phone is taken from the sign-up metadata, or from the hidden email
-- (e.g. 70123456@app.local -> 70123456).
-- Role is ALWAYS 'user' here; an admin must be promoted manually.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, phone, address)
  values (
    new.id,
    new.raw_user_meta_data ->> 'full_name',
    coalesce(
      new.raw_user_meta_data ->> 'phone',
      case when new.email like '%@app.local' then split_part(new.email, '@', 1) end
    ),
    new.raw_user_meta_data ->> 'address'
  );
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();


-- 4) STOP NORMAL USERS FROM MAKING THEMSELVES ADMIN / COUNCIL MEMBER ------
-- (auth.uid() is null when you run SQL from the dashboard, so you can
--  still change roles from the SQL Editor.)
create or replace function public.protect_profile_columns()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if new.role is distinct from old.role
       or new.is_council_member is distinct from old.is_council_member
       or new.phone is distinct from old.phone then
      raise exception 'You are not allowed to change role, council status or phone';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists protect_profile_columns on public.profiles;
create trigger protect_profile_columns
  before update on public.profiles
  for each row execute function public.protect_profile_columns();


-- 5) ROW LEVEL SECURITY (who can read / change which rows) ----------------
alter table public.profiles enable row level security;

drop policy if exists "Read own profile or admin reads all" on public.profiles;
create policy "Read own profile or admin reads all"
  on public.profiles for select
  to authenticated
  using (id = auth.uid() or public.is_admin());

drop policy if exists "Update own profile or admin updates all" on public.profiles;
create policy "Update own profile or admin updates all"
  on public.profiles for update
  to authenticated
  using (id = auth.uid() or public.is_admin())
  with check (id = auth.uid() or public.is_admin());

drop policy if exists "Admin deletes profiles" on public.profiles;
create policy "Admin deletes profiles"
  on public.profiles for delete
  to authenticated
  using (public.is_admin());
