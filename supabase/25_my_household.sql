-- =====================================================================
-- 25_my_household.sql  -  every citizen belongs to a household, and sees
--                         it in the users app
--
--   citizens.household_id    NEW, optional: the household the citizen
--                            lives in (one household per citizen)
--   citizens.household_role  NEW, optional: head / spouse / child /
--                            parent / sibling / other
--
-- Rules (database, for everybody):
--   * the head of a household is always a member of it: when a head is
--     chosen he is put into the household (role "head") - unless he
--     belongs to ANOTHER household: then it stops with a clear message
--   * the head cannot be moved out of his household (choose another head
--     first)
--   * existing heads are linked to their household by this file
--
-- Users app (verified citizen; same rules as his other data -
-- my_citizen_id(), 15_finance.sql). Citizens cannot read the households
-- or citizens tables themselves (internal notes); these functions return
-- only safe fields:
--   my_household()          his household: number, address, neighborhood,
--                           members, housing / ownership, head's name,
--                           his own relation, is he the head
--   my_household_members()  names and relations of the members of HIS
--                           household (archived records left out)
--
-- Household fees are still billed to (and shown to) the head only.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 15. Run before 20 and 24. One transaction. Re-runnable.
-- =====================================================================

begin;

do $$
begin
  if to_regprocedure('public.my_citizen_id()') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. Run 15_finance.sql first.';
  end if;
end $$;


-- ---------------------------------------------------------------- columns
alter table public.citizens
  add column if not exists household_id   uuid,
  add column if not exists household_role text;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'citizens_household_id_fkey') then
    alter table public.citizens add constraint citizens_household_id_fkey
      foreign key (household_id) references public.households (id) on delete set null;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'citizens_household_role_check') then
    alter table public.citizens add constraint citizens_household_role_check
      check (household_role is null
             or household_role in ('head', 'spouse', 'child', 'parent', 'sibling', 'other'));
  end if;
end $$;
create index if not exists citizens_household_id_idx on public.citizens (household_id);

comment on column public.citizens.household_id is 'The household the citizen lives in (optional).';
comment on column public.citizens.household_role is 'Relation in the household: head, spouse, child, parent, sibling, other.';


-- ---------------------------------------------------------------- existing heads
update public.citizens c
   set household_id = h.id,
       household_role = 'head'
  from public.households h
 where h.head_of_household = c.id
   and c.household_id is null;


-- ---------------------------------------------------------------- rules
-- the head is a member of his household
create or replace function public.households_head_is_member()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_other text;
begin
  if new.head_of_household is null
     or (tg_op = 'UPDATE' and new.head_of_household is not distinct from old.head_of_household) then
    return null;
  end if;
  select h.household_number into v_other
    from public.citizens c join public.households h on h.id = c.household_id
   where c.id = new.head_of_household and c.household_id <> new.id;
  if found then
    raise exception 'This person lives in household %. Move him to this household first.', v_other
      using errcode = '22023';
  end if;
  -- the previous head stays a member, but is no longer "head"
  if tg_op = 'UPDATE' and old.head_of_household is not null then
    update public.citizens set household_role = null
     where id = old.head_of_household and household_role = 'head';
  end if;
  update public.citizens
     set household_id = new.id, household_role = 'head'
   where id = new.head_of_household;
  return null;
end $$;

drop trigger if exists households_head_is_member on public.households;
create trigger households_head_is_member
  after insert or update of head_of_household on public.households
  for each row execute function public.households_head_is_member();

-- the head cannot leave his household
create or replace function public.citizens_head_stays()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_number text;
begin
  if new.household_id is not distinct from old.household_id then
    return new;
  end if;
  select h.household_number into v_number
    from public.households h
   where h.id = old.household_id and h.head_of_household = old.id;
  if found then
    raise exception 'This person is the head of household %. Choose another head first.', v_number
      using errcode = '22023';
  end if;
  return new;
end $$;

drop trigger if exists citizens_head_stays on public.citizens;
create trigger citizens_head_stays
  before update of household_id on public.citizens
  for each row execute function public.citizens_head_stays();


-- ---------------------------------------------------------------- users app
-- (the first version of this file returned only the head's household)
drop function if exists public.my_household();

create or replace function public.my_household()
returns table (
  household_number  text,
  address           text,
  neighborhood      text,
  number_of_members integer,
  housing_type      text,
  ownership_type    text,
  head_name         text,
  my_role           text,
  i_am_head         boolean
)
language sql
stable
security definer
set search_path = public
as $$
  select h.household_number, h.address, h.neighborhood, h.number_of_members,
         h.housing_type, h.ownership_type,
         head.full_name,
         me.household_role,
         h.head_of_household = me.id
    from public.citizens me
    join public.households h on h.id = me.household_id
    left join public.citizens head on head.id = h.head_of_household
   where me.id = public.my_citizen_id();
$$;

create or replace function public.my_household_members()
returns table (
  full_name      text,
  household_role text,
  is_head        boolean,
  is_me          boolean
)
language sql
stable
security definer
set search_path = public
as $$
  select c.full_name, c.household_role,
         c.id = h.head_of_household,
         c.id = me.id
    from public.citizens me
    join public.households h on h.id = me.household_id
    join public.citizens c on c.household_id = h.id and c.archived_at is null
   where me.id = public.my_citizen_id()
   order by (c.id = h.head_of_household) desc, c.full_name;
$$;

revoke all on function public.my_household() from public, anon;
revoke all on function public.my_household_members() from public, anon;
grant execute on function public.my_household() to authenticated;
grant execute on function public.my_household_members() to authenticated;

commit;
