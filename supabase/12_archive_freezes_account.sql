-- =====================================================================
-- 12_archive_freezes_account.sql
-- When a citizen record is archived, the citizen's app account is frozen
-- automatically - whichever way the record is archived (admin app, API,
-- SQL Editor):
--   * profiles.is_active = false   (no access to any data)
--   * the login is banned          (cannot log in)
--   * all sessions are ended       (logged out everywhere)
-- The administrator's account is never frozen (11_single_admin.sql); the
-- record is still archived.
-- Restoring the citizen does NOT unfreeze the account: the administrator
-- unfreezes it on purpose (citizen page or Users & accounts).
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 06, 09, 10, 11. One transaction. Re-runnable.
-- =====================================================================

begin;

do $$
begin
  if to_regclass('public.citizens') is null
     or to_regprocedure('public.revoke_user_sessions(uuid)') is null
     or to_regprocedure('public.profiles_protect_admin()') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. Run 06, 09, 10 and 11 first.';
  end if;
end $$;

create or replace function public.citizens_freeze_account_on_archive()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.archived_at is null or new.profile_id is null then
    return null;
  end if;
  if tg_op = 'UPDATE' and old.archived_at is not null then
    return null;                      -- was already archived
  end if;
  if exists (select 1 from public.profiles
              where id = new.profile_id and role = 'admin') then
    return null;                      -- the administrator is never frozen
  end if;

  update public.profiles set is_active = false where id = new.profile_id;
  update auth.users
     set banned_until = now() + interval '100 years'
   where id = new.profile_id;
  perform public.revoke_user_sessions(new.profile_id);
  return null;
end;
$$;

revoke all on function public.citizens_freeze_account_on_archive() from public, anon, authenticated;

drop trigger if exists citizens_freeze_account_on_archive on public.citizens;
create trigger citizens_freeze_account_on_archive
  after insert or update of archived_at on public.citizens
  for each row execute function public.citizens_freeze_account_on_archive();

-- citizens that are ALREADY archived but still have an active account
do $$
declare
  r record;
  n int := 0;
begin
  for r in
    select c.profile_id
      from public.citizens c
      join public.profiles p on p.id = c.profile_id
     where c.archived_at is not null
       and p.is_active = true
       and p.role <> 'admin'
  loop
    update public.profiles set is_active = false where id = r.profile_id;
    update auth.users set banned_until = now() + interval '100 years' where id = r.profile_id;
    perform public.revoke_user_sessions(r.profile_id);
    n := n + 1;
  end loop;
  if n > 0 then
    raise notice 'Froze % account(s) of citizens that were already archived.', n;
  end if;
end $$;

commit;
