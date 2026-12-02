-- =====================================================================
-- 13_citizen_submissions.sql
-- Citizens can submit complaints and suggestions from the users app.
--
-- The problem on the live project: the rules citizen_create_complaints /
-- citizen_create_suggestions check the citizens table, which citizens are
-- not allowed to read - so the check could never pass.
--
-- Now:
--   * my_citizen_id() (safe function) returns the logged-in person's own
--     citizen record - only if the account is active, the temporary
--     password was changed and the record is not archived.
--   * A citizen may ADD a complaint / suggestion only for their own record,
--     and only as a new one: they cannot set the status, assign it, or
--     write the resolution / admin response.
--   * A citizen may READ their own complaints / suggestions (to follow the
--     status), never anyone else's. No editing, no deleting.
--   * The administrator keeps full access (admin_full_access).
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 09 and 10. One transaction. Re-runnable.
-- =====================================================================

begin;

do $$
begin
  if to_regprocedure('public.is_ready_user()') is null
     or not exists (select 1 from information_schema.columns
                     where table_schema = 'public' and table_name = 'citizens'
                       and column_name = 'archived_at')
     or to_regclass('public.complaints') is null
     or to_regclass('public.citizen_suggestions') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. Run 09 and 10 first.';
  end if;
end $$;


-- ---------------------------------------------------------------------
-- The logged-in person's own citizen record (null = none / not allowed)
-- ---------------------------------------------------------------------
create or replace function public.my_citizen_id()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select c.id
    from public.citizens c
   where c.profile_id = (select auth.uid())
     and c.archived_at is null
     and public.is_ready_user()
   limit 1;
$$;

revoke all on function public.my_citizen_id() from public, anon;
grant execute on function public.my_citizen_id() to authenticated;


-- ---------------------------------------------------------------------
-- complaints
-- ---------------------------------------------------------------------
drop policy if exists citizen_create_complaints on public.complaints;
create policy citizen_create_complaints
  on public.complaints for insert to authenticated
  with check (
    citizen_id is not null
    and citizen_id = public.my_citizen_id()
    and coalesce(status, 'pending') = 'pending'
    and assigned_to is null
    and resolution is null
    and resolved_at is null
  );

drop policy if exists citizen_read_own_complaints on public.complaints;
create policy citizen_read_own_complaints
  on public.complaints for select to authenticated
  using (citizen_id is not null and citizen_id = public.my_citizen_id());


-- ---------------------------------------------------------------------
-- citizen_suggestions
-- ---------------------------------------------------------------------
drop policy if exists citizen_create_suggestions on public.citizen_suggestions;
create policy citizen_create_suggestions
  on public.citizen_suggestions for insert to authenticated
  with check (
    citizen_id is not null
    and citizen_id = public.my_citizen_id()
    and coalesce(status, 'open') = 'open'
    and admin_response is null
  );

drop policy if exists citizen_read_own_suggestions on public.citizen_suggestions;
create policy citizen_read_own_suggestions
  on public.citizen_suggestions for select to authenticated
  using (citizen_id is not null and citizen_id = public.my_citizen_id());

grant select, insert on public.complaints, public.citizen_suggestions to authenticated;

commit;
