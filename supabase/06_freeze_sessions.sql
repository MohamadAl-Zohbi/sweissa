-- 06_freeze_sessions.sql
-- Makes "freeze account" take effect for users who are already logged in.
-- Safe to run more than once.

-- 1) Delete all sessions of a user, so their login cannot be renewed.
--    Called by the admin-users Edge Function (service role) on freeze.
--    Apps can NOT call it.
create or replace function public.revoke_user_sessions(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = auth, public
as $$
begin
  delete from auth.refresh_tokens where user_id = p_user_id::text;
  delete from auth.sessions       where user_id = p_user_id;
end;
$$;

revoke all on function public.revoke_user_sessions(uuid) from public, anon, authenticated;
grant execute on function public.revoke_user_sessions(uuid) to service_role;


-- 2) Is the logged-in user active? Used by the users app to log out
--    frozen accounts. Returns null if there is no profile.
create or replace function public.my_account_active()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select is_active from public.profiles where id = (select auth.uid());
$$;

revoke all on function public.my_account_active() from public, anon;
grant execute on function public.my_account_active() to authenticated;


-- 3) Helper for FUTURE features' RLS policies, e.g.
--      create policy "Active users insert complaints" on public.complaints
--        for insert to authenticated with check (public.is_active_user());
--    A frozen user then cannot read/write that data even with a valid token.
create or replace function public.is_active_user()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.my_account_active(), false);
$$;

revoke all on function public.is_active_user() from public, anon;
grant execute on function public.is_active_user() to authenticated;
