-- =====================================================================
-- 24_hardening.sql  -  two small fixes from the Supabase security advisor
--
-- 1) Fixed search path for three functions (finance_status from 15, and
--    set_updated_at / protect_profile_role that were already on live).
--    A function without one could, in theory, pick up a look-alike object
--    from another schema. Nothing else about them changes.
--
-- 2) Trigger functions (invoices_before_write, handle_new_user,
--    log_status_change, ...) were callable through the API like normal
--    functions. Postgres refuses to run them outside a trigger, so this
--    was harmless - but they should not be offered at all. The call
--    permission is removed for the apps (anon / authenticated / public).
--    The triggers keep working: Postgres does not check this permission
--    when a trigger fires.
--
-- Nothing else changes: no table, no data, no access rule.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Run it after 20 (and again after any file that adds a trigger function).
-- One transaction. Re-runnable.
-- =====================================================================

begin;

-- 1) fixed search path (only for the functions that exist)
do $$
declare
  f text;
begin
  foreach f in array array[
    'public.finance_status(numeric,numeric)',
    'public.set_updated_at()',
    'public.protect_profile_role()'
  ] loop
    if to_regprocedure(f) is not null then
      execute format('alter function %s set search_path = public', f);
    end if;
  end loop;
end $$;

-- 2) trigger functions are not callable from the apps
do $$
declare
  r record;
  n int := 0;
begin
  for r in
    select p.oid::regprocedure as fn
      from pg_proc p
     where p.pronamespace = 'public'::regnamespace
       and p.prorettype = 'trigger'::regtype
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.fn);
    n := n + 1;
  end loop;
  raise notice '% trigger function(s) are no longer callable from the apps', n;
end $$;

commit;
