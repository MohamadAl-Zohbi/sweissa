-- =====================================================================
-- 36_device_move.sql  -  move an account to a new device with a WhatsApp code
--
-- One account = one device (07_device_lock.sql). On the web a "device" is
-- one browser, and iPhone Safari forgets a site after 7 days without a
-- visit, so people often come back as a "new device". Instead of calling
-- the administration every time, the person moves the account himself:
--   1. logs in on the new device with his number and password
--   2. gets a 6-digit code on the account's WhatsApp number
--   3. types it -> the new device becomes the linked one; the old device
--      is logged out by its next check (check_device -> 'other_device')
--
-- Used only by the Edge Function "signup" (service role). The person has
-- already logged in with his password (so the password is checked by the
-- normal login); the function only acts for that logged-in account:
--   phone_code_issue(phone, 'device', ip)  same codes as 35; refused when
--       no account uses the number, it is the administrator's account,
--       the account is frozen, or the account already moved 3 times in
--       the last 30 days (then: contact the administration)
--   device_move(user, device_id, device_name) -> 'ok' | 'same' |
--       'limit' | 'frozen' | 'not_allowed' | 'no_profile'
--
--   end_other_sessions(user, keep_session) -> after a move, the old
--       device's login ends at once (it cannot renew its session)
--
--   public.device_moves   every move (from / to device, when); the admin
--       reads it, nobody writes it except device_move(). The admin's own
--       "Reset device" (07) is not a move and is not counted.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 07, 35. Run after 35. Safe to run again.
-- =====================================================================

begin;

do $$
begin
  if to_regprocedure('public.check_device(text, text, boolean)') is null
     or to_regprocedure('public.phone_code_check(text, text, text)') is null
     or to_regprocedure('public.phone_reset_account(text)') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. Run 07 and 35 first.';
  end if;
end $$;

-- ------------------------------------------------------------ code purpose
alter table private.phone_codes drop constraint if exists phone_codes_purpose_check;
alter table private.phone_codes add constraint phone_codes_purpose_check
  check (purpose in ('signup', 'reset', 'device'));

-- ------------------------------------------------------------ the moves
create table if not exists public.device_moves (
  id               bigint generated always as identity primary key,
  user_id          uuid not null references public.profiles (id) on delete cascade,
  from_device_id   text,
  from_device_name text,
  to_device_id     text not null,
  to_device_name   text,
  moved_at         timestamptz not null default now()
);
create index if not exists device_moves_user_idx on public.device_moves (user_id, moved_at desc);

alter table public.device_moves enable row level security;
revoke all on public.device_moves from public, anon, authenticated;
grant select on public.device_moves to authenticated;
drop policy if exists "Admin reads device moves" on public.device_moves;
create policy "Admin reads device moves"
  on public.device_moves for select to authenticated
  using ((select public.is_admin()));

-- moves of an account in the last 30 days
create or replace function public.device_moves_recent(p_user uuid)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select count(*)::integer from public.device_moves
   where user_id = p_user and moved_at > now() - interval '30 days';
$$;
revoke all on function public.device_moves_recent(uuid) from public, anon, authenticated;
grant execute on function public.device_moves_recent(uuid) to service_role;

-- ------------------------------------------------------------ new code (35 + 'device')
create or replace function public.phone_code_issue(
  p_phone   text,
  p_purpose text,
  p_ip      text default null
)
returns text
language plpgsql
volatile
security definer
set search_path = public, extensions, private
as $$
declare
  v_phone text := public.login_phone(p_phone);
  v_code  text;
  v_user  uuid;
begin
  if p_purpose is null or p_purpose not in ('signup', 'reset', 'device') then
    raise exception 'Unknown purpose.' using errcode = '22023';
  end if;
  if v_phone is null or length(v_phone) not between 10 and 15 then
    raise exception 'This phone number is not valid.' using errcode = '22023';
  end if;
  if p_purpose = 'signup' and public.login_phone_taken(v_phone) then
    raise exception 'This number already has an account. Log in instead.' using errcode = '23505';
  end if;
  if p_purpose = 'reset' and public.phone_reset_account(v_phone) is null then
    if public.login_phone_taken(v_phone) then
      raise exception 'The password of this account cannot be reset here.' using errcode = '42501';
    end if;
    raise exception 'No account uses this number. Create an account instead.' using errcode = 'P0002';
  end if;
  if p_purpose = 'device' then
    v_user := public.phone_reset_account(v_phone);
    if v_user is null then
      if public.login_phone_taken(v_phone) then
        raise exception 'This account cannot be moved here.' using errcode = '42501';
      end if;
      raise exception 'No account uses this number. Create an account instead.' using errcode = 'P0002';
    end if;
    if not exists (select 1 from public.profiles where id = v_user and is_active is true) then
      raise exception 'This account is frozen. Please contact the administration.' using errcode = '42501';
    end if;
    if public.device_moves_recent(v_user) >= 3 then
      raise exception 'This account was moved to a new device 3 times in 30 days. Please contact the administration.' using errcode = 'P0001';
    end if;
  end if;

  -- one request at a time per number
  perform pg_advisory_xact_lock(hashtextextended('code' || v_phone, 35));
  if exists (select 1 from private.phone_codes
              where phone = v_phone and purpose = p_purpose
                and created_at > now() - interval '60 seconds') then
    raise exception 'Wait a minute before asking for a new code.' using errcode = 'P0001';
  end if;
  if (select count(*) from private.phone_codes
       where phone = v_phone and created_at > now() - interval '24 hours') >= 5 then
    raise exception 'Too many codes for this number today. Please try again tomorrow.' using errcode = 'P0001';
  end if;
  if p_ip is not null and (select count(*) from private.phone_codes
       where ip = p_ip and created_at > now() - interval '1 hour') >= 20 then
    raise exception 'Too many codes from this connection. Please try again later.' using errcode = 'P0001';
  end if;

  -- older codes of the number stop working
  update private.phone_codes set used_at = now()
   where phone = v_phone and purpose = p_purpose and used_at is null;
  delete from private.phone_codes where created_at < now() - interval '7 days';

  v_code := lpad(((('x' || encode(gen_random_bytes(4), 'hex'))::bit(32)::bigint) % 1000000)::text, 6, '0');
  insert into private.phone_codes (phone, purpose, code_hash, ip, expires_at)
  values (v_phone, p_purpose, crypt(v_code, gen_salt('bf', 8)), p_ip, now() + interval '10 minutes');
  return v_code;
end;
$$;
revoke all on function public.phone_code_issue(text, text, text) from public, anon, authenticated;
grant execute on function public.phone_code_issue(text, text, text) to service_role;

-- ------------------------------------------------------------ the move
-- Called by the Edge Function after the password AND the code were checked.
create or replace function public.device_move(
  p_user        uuid,
  p_device_id   text,
  p_device_name text default null
)
returns text
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_profile public.profiles%rowtype;
begin
  if p_device_id is null or length(trim(p_device_id)) = 0 or length(p_device_id) > 200 then
    raise exception 'device id is required' using errcode = '22023';
  end if;

  select * into v_profile from public.profiles where id = p_user for update;
  if not found then
    return 'no_profile';
  end if;
  if v_profile.role = 'admin' then
    return 'not_allowed';
  end if;
  if v_profile.is_active is not true then
    return 'frozen';
  end if;
  if v_profile.device_id = p_device_id then
    return 'same';                     -- already this device: nothing to move
  end if;
  if public.device_moves_recent(p_user) >= 3 then
    return 'limit';
  end if;

  perform set_config('app.device_claim', 'on', true);
  update public.profiles
     set device_id       = p_device_id,
         device_name     = left(p_device_name, 120),
         device_bound_at = now()
   where id = p_user;
  insert into public.device_moves
    (user_id, from_device_id, from_device_name, to_device_id, to_device_name)
  values
    (p_user, v_profile.device_id, v_profile.device_name, p_device_id, left(p_device_name, 120));
  return 'ok';
end;
$$;
revoke all on function public.device_move(uuid, text, text) from public, anon, authenticated;
grant execute on function public.device_move(uuid, text, text) to service_role;

-- after a move: every other login of the account ends now (the old device
-- cannot renew its session); the new device's own session is kept
create or replace function public.end_other_sessions(p_user uuid, p_keep uuid)
returns void
language sql
volatile
security definer
set search_path = public
as $$
  delete from auth.sessions where user_id = p_user and id is distinct from p_keep;
$$;
revoke all on function public.end_other_sessions(uuid, uuid) from public, anon, authenticated;
grant execute on function public.end_other_sessions(uuid, uuid) to service_role;

commit;
