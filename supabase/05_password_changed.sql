-- 05_password_changed.sql
-- Lets a logged-in user clear their OWN "must_change_password" flag
-- after they change their password in the users app.
--   select public.mark_password_changed();
-- Safe to run more than once.

create or replace function public.mark_password_changed()
returns void
language sql
security definer
set search_path = public
as $$
  update public.profiles
     set must_change_password = false
   where id = (select auth.uid());
$$;

revoke all on function public.mark_password_changed() from public, anon;
grant execute on function public.mark_password_changed() to authenticated;
