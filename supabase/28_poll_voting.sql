-- 28_poll_voting.sql
-- Citizens vote in polls from the users app.
--
--   * only VERIFIED citizens vote (an account linked to a citizen record,
--     my_citizen_id()); guests and unverified accounts only see the polls
--   * ONE vote per person: the vote is tied to the citizen record (not the
--     account), and the database refuses a second vote
--       - normal poll: exactly one option, once
--       - "allow more than one vote" poll: several options, each once,
--         all in one go
--   * a vote is final (cannot be changed or taken back)
--   * the poll must be open, started and not ended
--   * voting goes only through cast_poll_vote(); the old direct insert rule
--     is removed
--   * results (counts per option) through poll_results(), for citizens who
--     already voted (so the results do not steer the vote)
--   * my_poll_votes(): what I voted, to show "You voted"
--
-- Run after 22 (it replaces the insert rule of 22). Safe to run again.
-- Old votes (before 28) keep citizen_id empty and are not checked.

alter table public.poll_votes
  add column if not exists citizen_id uuid
    references public.citizens(id) on delete set null;

-- the same person cannot pick the same option twice (any kind of poll)
create unique index if not exists poll_votes_one_per_option
  on public.poll_votes (poll_id, citizen_id, option_id)
  where citizen_id is not null;

create index if not exists poll_votes_citizen_idx
  on public.poll_votes (citizen_id);

-- votes only through the function below
drop policy if exists authenticated_vote on public.poll_votes;

-- ------------------------------------------------------------ cast a vote
create or replace function public.cast_poll_vote(p_poll uuid, p_options uuid[])
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_citizen uuid := public.my_citizen_id();
  v_poll    public.polls;
  v_opts    uuid[];
begin
  if v_citizen is null then
    raise exception 'Only verified citizens can vote.' using errcode = '42501';
  end if;

  select * into v_poll from public.polls where id = p_poll;
  if not found or v_poll.status <> 'open'
     or (v_poll.start_date is not null and v_poll.start_date > now())
     or (v_poll.end_date is not null and v_poll.end_date <= now()) then
    raise exception 'This poll is not open for voting.' using errcode = 'P0001';
  end if;

  select array_agg(distinct o) into v_opts
    from unnest(coalesce(p_options, '{}')) o where o is not null;
  if v_opts is null then
    raise exception 'Choose an option.' using errcode = 'P0001';
  end if;
  if not coalesce(v_poll.allow_multiple_votes, false)
     and cardinality(v_opts) > 1 then
    raise exception 'Choose only one option.' using errcode = 'P0001';
  end if;
  if (select count(*) from public.poll_options
       where poll_id = p_poll and id = any(v_opts)) <> cardinality(v_opts) then
    raise exception 'Choose an option of this poll.' using errcode = 'P0001';
  end if;

  -- one at a time per person and poll (two quick taps, two devices)
  perform pg_advisory_xact_lock(hashtextextended(p_poll::text || v_citizen::text, 28));
  if exists (select 1 from public.poll_votes
              where poll_id = p_poll and citizen_id = v_citizen) then
    raise exception 'You already voted in this poll.' using errcode = 'P0001';
  end if;

  insert into public.poll_votes (poll_id, option_id, profile_id, citizen_id)
  select p_poll, o, (select auth.uid()), v_citizen from unnest(v_opts) o;
end;
$$;

-- ------------------------------------------------------------ my votes
create or replace function public.my_poll_votes()
returns table (poll_id uuid, option_id uuid)
language sql
stable
security definer
set search_path = public
as $$
  select v.poll_id, v.option_id
    from public.poll_votes v
   where v.citizen_id = public.my_citizen_id();
$$;

-- ------------------------------------------------------------ results
-- Counts per option of an open poll, only for a citizen who voted in it.
-- voters = how many people voted (in a multi-choice poll one person can
-- count in several options).
drop function if exists public.poll_results(uuid);
create function public.poll_results(p_poll uuid)
returns table (option_id uuid, votes bigint, voters bigint)
language sql
stable
security definer
set search_path = public
as $$
  select o.id,
         (select count(*) from public.poll_votes v where v.option_id = o.id),
         (select count(distinct coalesce(v.citizen_id::text, v.profile_id::text, v.id::text))
            from public.poll_votes v where v.poll_id = p_poll)
    from public.poll_options o
    join public.polls p on p.id = o.poll_id
   where o.poll_id = p_poll
     and p.status = 'open'
     and exists (select 1 from public.poll_votes mv
                  where mv.poll_id = p_poll
                    and mv.citizen_id = public.my_citizen_id());
$$;

revoke all on function public.cast_poll_vote(uuid, uuid[]) from public, anon;
revoke all on function public.my_poll_votes()              from public, anon;
revoke all on function public.poll_results(uuid)           from public, anon;
grant execute on function public.cast_poll_vote(uuid, uuid[]) to authenticated;
grant execute on function public.my_poll_votes()              to authenticated;
grant execute on function public.poll_results(uuid)           to authenticated;
