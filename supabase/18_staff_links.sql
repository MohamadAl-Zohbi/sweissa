-- =====================================================================
-- 18_staff_links.sql  -  staff assignments point to EMPLOYEES
--
-- Employees are records in the admin system; they do not have app
-- accounts (only the administrator logs in). On live, these columns point
-- to app accounts (profiles), so nobody but the administrator could be
-- chosen. New optional columns point to the employees list instead:
--
--   tasks.assigned_employee               complaints.assigned_employee
--   citizen_transactions.assigned_employee
--   pen_appointments.assigned_employee    assets.assigned_employee
--   internal_works.responsible_employee   meetings.organizer_employee
--   meeting_attendees.employee_id         (attendee_name stays for people
--                                          who are not employees)
--
-- Existing rows are linked when their old app account belongs to exactly
-- one employee. The old columns are kept unchanged (nothing is lost).
-- "Who did it" columns (created_by, received_by, ...) stay on the
-- administrator's login - that is correct.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- One transaction. Re-runnable.
-- =====================================================================

begin;

do $$
begin
  if to_regclass('public.employees') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. public.employees is missing.';
  end if;
end $$;

do $$
declare
  -- table, new column, old column (profile)
  links constant text[][] := array[
    array['tasks',                'assigned_employee',    'assigned_to'],
    array['complaints',           'assigned_employee',    'assigned_to'],
    array['citizen_transactions', 'assigned_employee',    'assigned_to'],
    array['pen_appointments',     'assigned_employee',    'assigned_to'],
    array['assets',               'assigned_employee',    'assigned_to'],
    array['internal_works',       'responsible_employee', 'responsible_id'],
    array['meetings',             'organizer_employee',   'organizer_id'],
    array['meeting_attendees',    'employee_id',          'profile_id']
  ];
  l text[];
  n int;
begin
  foreach l slice 1 in array links loop
    execute format('alter table public.%I add column if not exists %I uuid', l[1], l[2]);
    if not exists (select 1 from pg_constraint where conname = l[1] || '_' || l[2] || '_fkey') then
      execute format(
        'alter table public.%I add constraint %I foreign key (%I) references public.employees (id) on delete set null',
        l[1], l[1] || '_' || l[2] || '_fkey', l[2]);
    end if;
    execute format('create index if not exists %I on public.%I (%I)', l[1] || '_' || l[2] || '_idx', l[1], l[2]);

    -- existing rows: the employee that has that app account (only if one)
    execute format(
      'update public.%1$I t set %2$I = e.id
         from public.employees e
        where t.%2$I is null and t.%3$I is not null and e.profile_id = t.%3$I
          and (select count(*) from public.employees e2 where e2.profile_id = t.%3$I) = 1',
      l[1], l[2], l[3]);
    get diagnostics n = row_count;
    if n > 0 then
      raise notice '%: linked % existing row(s) to their employee.', l[1], n;
    end if;
  end loop;
end $$;

commit;
