-- =====================================================================
-- 09_citizens.sql  -  STEP 1: the citizens table  (revision 2)
--
-- citizens = the municipality's official records of residents.
-- profiles = app login accounts (this file only READS profiles).
-- A citizen MAY be linked to one app account through profile_id.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires: 01_profiles.sql (role protection), 03_admin_users.sql
-- (is_admin with is_active), 06_freeze_sessions.sql (is_active_user).
--
-- HOW IT BEHAVES
--   * Everything runs in ONE transaction: it either fully succeeds or
--     changes nothing.
--   * It first CHECKS the database (section 0). If anything unsafe is
--     found - duplicates, orphan links, wrong column types, unknown access
--     rules, missing security functions - it STOPS, lists every problem
--     and changes nothing. Fix them and run again.
--   * Safe to run more than once.
--
-- ACCESS RULES
--   * Active admins: read, add, edit and ARCHIVE citizens.
--   * Nobody can permanently delete a citizen from the apps (archive
--     instead). Only the database owner can, from the SQL Editor.
--   * A citizen cannot read the table directly. The users app calls
--     public.my_citizen_record(), which returns only their own, active,
--     non-archived record WITHOUT internal notes or audit columns.
--   * Guests: no access.
-- =====================================================================

begin;


-- ---------------------------------------------------------------------
-- HELPER: national ID normalization (also used by the checks below)
--   * converts Arabic-Indic digits (٠-٩ and ۰-۹) to 0-9
--   * removes ALL whitespace, also inside the value, plus invisible
--     characters (non-breaking space, zero-width, BOM)
--   * upper-cases letters
--   * keeps every other character (digits, letters, '-', '/', ...)
--   '' -> null
-- ---------------------------------------------------------------------
create or replace function public.normalize_national_id(p text)
returns text
language sql
immutable
parallel safe
set search_path = public
as $$
  select nullif(
    upper(
      regexp_replace(
        translate(p, '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹', '01234567890123456789'),
        '[[:space:]' || chr(160) || chr(8203) || chr(8204) || chr(8205)
          || chr(8206) || chr(8207) || chr(8288) || chr(65279) || ']+',
        '',
        'g'
      )
    ),
    ''
  );
$$;


-- =====================================================================
-- 0) PRE-FLIGHT CHECKS  (stop on any blocking problem)
-- =====================================================================
do $$
declare
  blocking text[] := '{}';
  warnings text[] := '{}';
  known_policies text[] := array[
    -- policies created by this file
    'Admins read citizens', 'Admins add citizens', 'Admins edit citizens',
    -- policies created by earlier drafts / 08_admin_access.sql (replaced)
    'Admin full access', 'Citizen reads own record',
    -- live project: admin-only, but it also allows DELETE -> replaced
    'admin_full_access'
  ];
  expected jsonb := jsonb_build_object(
    'id', 'uuid', 'profile_id', 'uuid', 'full_name', 'text',
    'father_name', 'text', 'mother_name', 'text', 'national_id', 'text',
    'date_of_birth', 'date', 'gender', 'text', 'phone', 'text',
    'email', 'text', 'address', 'text', 'neighborhood', 'text',
    'family_members', 'integer', 'notes', 'text',
    'created_at', 'timestamp with time zone',
    'updated_at', 'timestamp with time zone',
    'created_by', 'uuid', 'updated_by', 'uuid',
    'archived_at', 'timestamp with time zone', 'archived_by', 'uuid',
    'archive_reason', 'text'
  );
  col text;
  dt text;
  n bigint;
  r record;
begin
  -- 0.1 security functions this file depends on -----------------------
  if to_regprocedure('public.is_admin()') is null then
    blocking := blocking || 'public.is_admin() is missing - run 03_admin_users.sql first.'::text;
  elsif pg_get_functiondef('public.is_admin()'::regprocedure) !~* 'is_active' then
    blocking := blocking || 'public.is_admin() does not check that the admin account is active - run 03_admin_users.sql first.'::text;
  end if;

  if to_regprocedure('public.is_active_user()') is null then
    blocking := blocking || 'public.is_active_user() is missing - run 06_freeze_sessions.sql first.'::text;
  end if;

  -- 0.2 profiles: target of every link --------------------------------
  if to_regclass('public.profiles') is null then
    blocking := blocking || 'public.profiles does not exist.'::text;
  else
    select data_type into dt from information_schema.columns
     where table_schema = 'public' and table_name = 'profiles' and column_name = 'id';
    if dt is distinct from 'uuid' then
      blocking := blocking || format('profiles.id is %s, expected uuid.', coalesce(dt, 'missing'));
    end if;

    if not exists (
      select 1 from pg_constraint
       where conrelid = 'public.profiles'::regclass and contype in ('p', 'u')
         and conkey = array[(select attnum from pg_attribute
                              where attrelid = 'public.profiles'::regclass
                                and attname = 'id')]::smallint[]
    ) then
      blocking := blocking || 'profiles.id is not a primary key / unique.'::text;
    end if;

    if not exists (select 1 from information_schema.columns
                    where table_schema = 'public' and table_name = 'profiles'
                      and column_name = 'is_active') then
      blocking := blocking || 'profiles.is_active is missing - run 03_admin_users.sql first.'::text;
    end if;

    -- users must not be able to change their own role
    if not exists (
      select 1
        from pg_trigger t
        join pg_proc p on p.oid = t.tgfoid
       where t.tgrelid = 'public.profiles'::regclass
         and not t.tgisinternal
         and t.tgenabled <> 'D'
         and p.prosrc ~* 'new\.role\s+is\s+distinct\s+from\s+old\.role'
    ) then
      blocking := blocking || 'No active trigger stops users from changing their own role on profiles - run section 4 of 01_profiles.sql first.'::text;
    end if;
  end if;

  -- 0.3 existing citizens table (only if it already exists) ------------
  if to_regclass('public.citizens') is not null then

    -- column types
    for col in select jsonb_object_keys(expected) loop
      select data_type into dt from information_schema.columns
       where table_schema = 'public' and table_name = 'citizens' and column_name = col;
      if dt is not null and dt <> expected ->> col then
        blocking := blocking || format('citizens.%s is %s, expected %s.', col, dt, expected ->> col);
      end if;
    end loop;

    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'citizens'
                  and column_name = 'profile_id' and data_type = 'uuid') then
      -- links to accounts that do not exist
      for r in execute
        'select c.id, c.profile_id
           from public.citizens c
           left join public.profiles p on p.id = c.profile_id
          where c.profile_id is not null and p.id is null
          limit 20'
      loop
        blocking := blocking || format('Citizen %s links to a missing profile %s.', r.id, r.profile_id);
      end loop;

      -- one account linked to several citizens
      for r in execute
        'select profile_id, array_agg(id) as ids
           from public.citizens
          where profile_id is not null
          group by profile_id having count(*) > 1
          limit 20'
      loop
        blocking := blocking || format('Profile %s is linked to several citizens: %s.', r.profile_id, r.ids);
      end loop;
    end if;

    -- the same national ID used twice (after normalization)
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'citizens'
                  and column_name = 'national_id' and data_type = 'text') then
      for r in execute
        'select public.normalize_national_id(national_id) as nid, array_agg(id) as ids
           from public.citizens
          where public.normalize_national_id(national_id) is not null
          group by 1 having count(*) > 1
          limit 20'
      loop
        blocking := blocking || format('National ID %s is used by several citizens: %s.', r.nid, r.ids);
      end loop;
    end if;

    -- access rules this file does not know (they could give extra access)
    for r in
      select policyname, cmd, roles::text as roles
        from pg_policies
       where schemaname = 'public' and tablename = 'citizens'
         and policyname <> all (known_policies)
    loop
      blocking := blocking || format(
        'Unknown policy "%s" (%s for %s) on citizens. Review it; if it is not needed run: drop policy "%s" on public.citizens;',
        r.policyname, r.cmd, r.roles, r.policyname);
    end loop;

    -- not blocking: reported only
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'citizens'
                  and column_name = 'full_name') then
      execute 'select count(*) from public.citizens where full_name is null or btrim(full_name) = '''''
        into n;
      if n > 0 then
        warnings := warnings || format('%s citizen(s) have no full name.', n);
      end if;
    end if;
    if exists (select 1 from information_schema.columns
                where table_schema = 'public' and table_name = 'citizens'
                  and column_name = 'gender') then
      execute 'select count(*) from public.citizens where gender is not null and gender not in (''male'', ''female'')'
        into n;
      if n > 0 then
        warnings := warnings || format('%s citizen(s) have a gender other than male/female.', n);
      end if;
    end if;
  end if;

  foreach col in array warnings loop
    raise warning 'citizens: %', col;
  end loop;

  if array_length(blocking, 1) > 0 then
    raise exception using
      message = 'MIGRATION STOPPED - nothing was changed. Problems found:' || chr(10)
                || ' - ' || array_to_string(blocking, chr(10) || ' - '),
      hint    = 'Fix the problems above, then run this file again.';
  end if;
end $$;


-- =====================================================================
-- 1) TABLE
-- =====================================================================
create table if not exists public.citizens (
  id         uuid primary key default gen_random_uuid(),
  full_name  text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.citizens
  add column if not exists profile_id     uuid,
  add column if not exists full_name      text,
  add column if not exists father_name    text,
  add column if not exists mother_name    text,
  add column if not exists national_id    text,
  add column if not exists date_of_birth  date,
  add column if not exists gender         text,
  add column if not exists phone          text,
  add column if not exists email          text,
  add column if not exists address        text,
  add column if not exists neighborhood   text,
  add column if not exists family_members integer,
  add column if not exists notes          text,
  add column if not exists created_at     timestamptz not null default now(),
  add column if not exists updated_at     timestamptz not null default now(),
  add column if not exists created_by     uuid,
  add column if not exists updated_by     uuid,
  add column if not exists archived_at    timestamptz,
  add column if not exists archived_by    uuid,
  add column if not exists archive_reason text;

comment on table  public.citizens is 'Official municipal records of residents. Optional link to one app account (profile_id). Archived, never deleted.';
comment on column public.citizens.profile_id     is 'App account of this citizen (optional; one account = at most one citizen).';
comment on column public.citizens.national_id    is 'Stored normalized (see normalize_national_id).';
comment on column public.citizens.notes          is 'INTERNAL administrative notes. Never shown to the citizen.';
comment on column public.citizens.created_by     is 'Admin who created the record (set automatically).';
comment on column public.citizens.updated_by     is 'Admin who last changed the record (set automatically).';
comment on column public.citizens.archived_at    is 'Set = archived (hidden from the citizen). Replaces deletion.';


-- =====================================================================
-- 2) NORMALIZE EXISTING NATIONAL IDs  (duplicates were ruled out in 0)
-- =====================================================================
do $$
declare
  n bigint;
begin
  update public.citizens
     set national_id = public.normalize_national_id(national_id)
   where national_id is distinct from public.normalize_national_id(national_id);
  get diagnostics n = row_count;
  if n > 0 then
    raise notice 'citizens: normalized % national ID(s).', n;
  end if;
end $$;


-- =====================================================================
-- 3) LINKS TO profiles  (ON DELETE SET NULL: deleting an account never
--    deletes the citizen or their records; it only clears the link)
-- =====================================================================
do $$
declare
  col text;
  con record;
begin
  foreach col in array array['profile_id', 'created_by', 'updated_by', 'archived_by'] loop
    -- replace any link on this column that is not "SET NULL -> profiles"
    for con in
      select c.conname
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any (c.conkey)
       where c.conrelid = 'public.citizens'::regclass
         and c.contype = 'f'
         and a.attname = col
         and (c.confdeltype <> 'n' or c.confrelid <> 'public.profiles'::regclass)
    loop
      execute format('alter table public.citizens drop constraint %I', con.conname);
      raise notice 'citizens: replaced foreign key % on %.', con.conname, col;
    end loop;

    if not exists (
      select 1
        from pg_constraint c
        join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any (c.conkey)
       where c.conrelid = 'public.citizens'::regclass
         and c.contype = 'f'
         and a.attname = col
    ) then
      execute format(
        'alter table public.citizens add constraint %I foreign key (%I) '
        'references public.profiles (id) on delete set null',
        'citizens_' || col || '_fkey', col);
    end if;
  end loop;
end $$;


-- =====================================================================
-- 4) VALUE RULES
--    NOT VALID = enforced for new and edited rows; existing rows that
--    break a rule are reported in section 0 and do not stop the script.
-- =====================================================================
do $$
declare
  rule record;
begin
  for rule in
    select * from (values
      ('citizens_full_name_check',
       'check (full_name is not null and btrim(full_name) <> '''')'),
      ('citizens_gender_check',
       'check (gender is null or gender in (''male'', ''female'', ''other''))'),
      ('citizens_family_members_check',
       'check (family_members is null or family_members >= 0)'),
      ('citizens_date_of_birth_check',
       'check (date_of_birth is null or date_of_birth <= current_date)'),
      ('citizens_national_id_normalized_check',
       'check (national_id is null or national_id = public.normalize_national_id(national_id))'),
      ('citizens_archive_check',
       'check (archived_at is not null or (archived_by is null and archive_reason is null))')
    ) as t(name, def)
  loop
    if not exists (select 1 from pg_constraint
                    where conrelid = 'public.citizens'::regclass
                      and conname = rule.name) then
      execute format('alter table public.citizens add constraint %I %s not valid',
                     rule.name, rule.def);
    end if;
  end loop;
end $$;


-- =====================================================================
-- 5) UNIQUENESS  (conflicts were checked in section 0, so these succeed;
--    if a conflict appears anyway, the whole migration is rolled back)
-- =====================================================================
-- one app account -> at most one citizen
create unique index if not exists citizens_profile_id_key
  on public.citizens (profile_id)
  where profile_id is not null;

-- one national ID -> one citizen (values are stored normalized)
create unique index if not exists citizens_national_id_key
  on public.citizens (national_id)
  where national_id is not null;

-- an older draft of this file created a strict "same person" index:
-- replaced by duplicate WARNINGS (section 6)
drop index if exists public.citizens_same_person_key;


-- =====================================================================
-- 6) DUPLICATE DETECTION (warnings, not blocking)
--    Same full name + father's name + date of birth = possibly the same
--    person. Two real people can match, so this never blocks saving.
-- =====================================================================
create index if not exists citizens_person_lookup_idx
  on public.citizens (lower(btrim(full_name)), date_of_birth);

-- possible duplicates in the existing data (admins only, through RLS)
create or replace view public.citizens_possible_duplicates
with (security_invoker = true)
as
select a.id            as citizen_id,
       b.id            as possible_duplicate_id,
       a.full_name,
       a.father_name,
       a.date_of_birth
  from public.citizens a
  join public.citizens b
    on a.id < b.id
   and lower(btrim(a.full_name)) = lower(btrim(b.full_name))
   and lower(btrim(coalesce(a.father_name, ''))) = lower(btrim(coalesce(b.father_name, '')))
   and a.date_of_birth = b.date_of_birth
 where a.archived_at is null
   and b.archived_at is null;

-- used by the dashboard BEFORE saving, to warn "this person may exist"
create or replace function public.find_possible_duplicate_citizens(
  p_full_name     text,
  p_father_name   text,
  p_date_of_birth date,
  p_exclude_id    uuid default null
)
returns table (id uuid, full_name text, father_name text, date_of_birth date, national_id text)
language sql
stable
security invoker
set search_path = public
as $$
  select c.id, c.full_name, c.father_name, c.date_of_birth, c.national_id
    from public.citizens c
   where c.archived_at is null
     and c.id is distinct from p_exclude_id
     and lower(btrim(c.full_name)) = lower(btrim(p_full_name))
     and lower(btrim(coalesce(c.father_name, ''))) = lower(btrim(coalesce(p_father_name, '')))
     and c.date_of_birth = p_date_of_birth
   limit 10;
$$;

-- report possible duplicates already in the data
do $$
declare
  n bigint;
begin
  select count(*) into n from public.citizens_possible_duplicates;
  if n > 0 then
    raise warning 'citizens: % possible duplicate pair(s) (same name, father and birth date). See view public.citizens_possible_duplicates.', n;
  end if;
end $$;


-- =====================================================================
-- 7) INDEXES FOR LISTS AND SEARCH
-- =====================================================================
create index if not exists citizens_created_at_idx   on public.citizens (created_at desc);
create index if not exists citizens_neighborhood_idx on public.citizens (neighborhood);
create index if not exists citizens_phone_idx        on public.citizens (phone);
create index if not exists citizens_archived_at_idx  on public.citizens (archived_at);

-- fast "contains" search on names (the dashboard search uses ILIKE).
-- Optional: skipped with a notice if pg_trgm is not available.
do $$
begin
  create extension if not exists pg_trgm with schema extensions;
  create index if not exists citizens_full_name_trgm_idx
    on public.citizens using gin (full_name extensions.gin_trgm_ops);
exception when others then
  raise notice 'citizens: name search index skipped (%).', sqlerrm;
end $$;


-- =====================================================================
-- 8) AUTOMATIC VALUES + AUDIT (done by the database, cannot be faked)
-- =====================================================================
create or replace function public.citizens_before_write()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  uid uuid := (select auth.uid());
begin
  new.full_name   := btrim(new.full_name);
  new.national_id := public.normalize_national_id(new.national_id);
  new.phone       := nullif(btrim(new.phone), '');
  new.email       := nullif(lower(btrim(new.email)), '');

  if tg_op = 'INSERT' then
    new.created_at := now();
    new.updated_at := now();
    new.created_by := coalesce(uid, new.created_by);
    new.updated_by := new.created_by;
    if new.archived_at is not null then
      new.archived_by := coalesce(uid, new.archived_by);
    end if;
  else
    -- creation info can never change ...
    new.created_at := old.created_at;
    -- ... except that the link is cleared when that account is deleted
    -- (ON DELETE SET NULL). Putting the old id back would leave a link to
    -- a deleted account and block every later edit of the record.
    if not (new.created_by is null
            and not exists (select 1 from public.profiles p where p.id = old.created_by)) then
      new.created_by := old.created_by;
    end if;
    new.updated_at := now();
    new.updated_by := coalesce(uid, new.updated_by);

    -- archive / restore
    if old.archived_at is null and new.archived_at is not null then
      new.archived_by := coalesce(uid, new.archived_by);
    elsif new.archived_at is null then
      new.archived_by    := null;
      new.archive_reason := null;
    elsif not (new.archived_by is null
               and not exists (select 1 from public.profiles p where p.id = old.archived_by)) then
      new.archived_by := old.archived_by;   -- stays as it was (same rule as created_by)
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists citizens_before_write on public.citizens;
create trigger citizens_before_write
  before insert or update on public.citizens
  for each row execute function public.citizens_before_write();


-- =====================================================================
-- 9) ACCESS RULES (Row Level Security + privileges)
-- =====================================================================
alter table public.citizens enable row level security;

-- policies from earlier drafts / 08_admin_access.sql, and the live
-- project's admin_full_access (it allowed DELETE: citizens are archived)
drop policy if exists "Admin full access"        on public.citizens;
drop policy if exists "Citizen reads own record" on public.citizens;
drop policy if exists admin_full_access          on public.citizens;

drop policy if exists "Admins read citizens" on public.citizens;
create policy "Admins read citizens"
  on public.citizens for select to authenticated
  using (public.is_admin());

drop policy if exists "Admins add citizens" on public.citizens;
create policy "Admins add citizens"
  on public.citizens for insert to authenticated
  with check (public.is_admin());

drop policy if exists "Admins edit citizens" on public.citizens;
create policy "Admins edit citizens"
  on public.citizens for update to authenticated
  using (public.is_admin())
  with check (public.is_admin());

-- no DELETE policy and no DELETE privilege: records are archived instead
revoke all on public.citizens from anon, authenticated;
grant select, insert, update on public.citizens to authenticated;

revoke all on public.citizens_possible_duplicates from anon, authenticated;
grant select on public.citizens_possible_duplicates to authenticated;

revoke all on function public.find_possible_duplicate_citizens(text, text, date, uuid) from public, anon;
grant execute on function public.find_possible_duplicate_citizens(text, text, date, uuid) to authenticated;


-- =====================================================================
-- 10) THE CITIZEN'S OWN RECORD (for the users app)
--     Only: logged in + account active + linked + not archived.
--     Internal notes and audit/archive columns are never returned.
-- =====================================================================
create or replace function public.my_citizen_record()
returns table (
  id             uuid,
  full_name      text,
  father_name    text,
  mother_name    text,
  national_id    text,
  date_of_birth  date,
  gender         text,
  phone          text,
  email          text,
  address        text,
  neighborhood   text,
  family_members integer
)
language sql
stable
security definer
set search_path = public
as $$
  select c.id, c.full_name, c.father_name, c.mother_name, c.national_id,
         c.date_of_birth, c.gender, c.phone, c.email, c.address,
         c.neighborhood, c.family_members
    from public.citizens c
   where c.profile_id = (select auth.uid())
     and c.archived_at is null
     and public.is_active_user();
$$;

revoke all on function public.my_citizen_record() from public, anon;
grant execute on function public.my_citizen_record() to authenticated;


commit;
