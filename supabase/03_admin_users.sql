-- =====================================================================
-- 03_admin_users.sql
-- Run in: Supabase Dashboard -> SQL Editor -> Run
-- Safe to run more than once.
-- =====================================================================

-- 1) "must change password on first login" flag
alter table public.profiles
  add column if not exists must_change_password boolean not null default false;

-- 1b) "is_active" flag (false = frozen account). Used by is_admin(),
--     the admin-users Edge Function and 06 / 07.
alter table public.profiles
  add column if not exists is_active boolean not null default true;

-- 2) Only two roles: 'admin' and 'user'
alter table public.profiles alter column role set default 'user';
update public.profiles set role = 'user' where role not in ('admin', 'user');

alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles
  add constraint profiles_role_check check (role in ('admin', 'user'));

-- 3) is_admin(): only active 'admin'
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid())
      and role = 'admin'
      and is_active = true
  );
$$;
