-- =====================================================================
-- 20_rls_speed.sql  -  access rules are checked once per request,
--                      not once per row
--
-- Every access rule (RLS policy) asks "is this the administrator?"
-- (is_admin()) or "which citizen is this?" (my_citizen_id()). Written as
-- a plain call, Postgres runs that function again for EVERY row of the
-- table: with 3,000 complaints the complaints list took ~2 seconds for
-- 25 rows, and it grows with the table.
--
-- Written as (SELECT is_admin()), Postgres runs it ONCE per request and
-- reuses the answer (Supabase's recommended form). The answer cannot
-- change during one request, so WHO CAN SEE OR CHANGE WHAT IS EXACTLY
-- THE SAME: only the wording of each rule changes; names, roles and
-- commands of the rules are untouched.
--
-- Rewrites every rule in public and on storage.objects that calls
-- is_admin(), my_citizen_id() or auth.uid() without the SELECT around it.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Run it LAST (after 08 and after any file that creates rules).
-- One transaction. Re-runnable (a rule already rewritten is skipped).
-- =====================================================================

begin;

-- rule texts are read and written with this search path, so names are
-- shown and read back the same way
set local search_path = public;

do $$
begin
  if to_regprocedure('public.is_admin()') is null
     or to_regprocedure('public.my_citizen_id()') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. Run 08 and 15_finance.sql first.';
  end if;
end $$;

do $$
declare
  -- a call of one of the functions that is not already "SELECT <call>"
  -- (and not the end of a longer name)
  pat constant text :=
    '(?<!SELECT )(?<![[:alnum:]_.])((?:public\.)?(?:is_admin|my_citizen_id)|auth\.uid)\(\)';
  p record;
  q text;
  w text;
  n int := 0;
begin
  for p in
    select schemaname, tablename, policyname, qual, with_check
      from pg_policies
     where schemaname = 'public'
        or (schemaname = 'storage' and tablename = 'objects')
  loop
    q := regexp_replace(p.qual, pat, '( SELECT \1() )', 'g');
    w := regexp_replace(p.with_check, pat, '( SELECT \1() )', 'g');
    if q is distinct from p.qual or w is distinct from p.with_check then
      execute format('alter policy %I on %I.%I', p.policyname, p.schemaname, p.tablename)
           || case when q is not null then format(' using (%s)', q) else '' end
           || case when w is not null then format(' with check (%s)', w) else '' end;
      n := n + 1;
    end if;
  end loop;
  raise notice '% access rule(s) rewritten', n;

  if exists (
    select 1 from pg_policies
     where (schemaname = 'public' or (schemaname = 'storage' and tablename = 'objects'))
       and (coalesce(qual, '') || ' ' || coalesce(with_check, '')) ~ pat
  ) then
    raise exception 'MIGRATION STOPPED - a rule still calls a function per row; nothing was changed.';
  end if;
end $$;

commit;
