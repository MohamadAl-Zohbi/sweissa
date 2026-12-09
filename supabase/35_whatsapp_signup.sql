-- =====================================================================
-- 35_whatsapp_signup.sql  -  sign up / forgot password with a WhatsApp code
--
-- A person without an account signs up himself:
--   1. types his WhatsApp number -> a 6-digit code is sent to it on
--      WhatsApp (WaAPI, by the Edge Function "signup")
--   2. types the code, his name and a password -> his login is created
--      ("<number>@app.local", like every account) and he is logged in
--   3. the account WAITS for the admin (profiles.awaiting_approval,
--      22_account_requests.sql): he fills the account request (name,
--      father's name, national ID...), the admin checks it and links it
--      to his citizen record (or asks for more / refuses). Until then he
--      sees no personal data, cannot vote, cannot request anything.
--
-- The codes (this file), used only by the Edge Function (service role):
--   phone_code_issue(phone, purpose, ip)  -> a new code (plain, to send);
--       only the hash is kept. Refused when:
--         - the number is not valid
--         - signup: the number already has an account ("log in instead")
--         - less than 60 seconds since the last code for this number
--         - 5 codes for this number in 24 hours
--         - 20 codes from this connection (IP) in one hour
--       a new code replaces the older ones of the number
--   phone_code_check(phone, purpose, code) -> 'ok' | 'wrong' |
--       'expired' | 'too_many'. A code is good for 10 minutes and 5
--       tries, and is used once.
--
-- Forgot password (users app): the same codes with purpose 'reset'.
--   phone_code_issue(phone, 'reset', ip) is refused when no account uses
--   the number, or when it is the administrator's account (his password
--   is never reset by a WhatsApp message).
--   phone_reset_account(phone)  -> the account to reset (null: none/admin)
--   end_all_sessions(user)      -> after the reset, every phone that was
--                                  logged in with the old password is out
--
-- The ID photo of the account request: an account that waits for the
-- admin uploads it to private-files/account-requests/<his user id>/
-- (images, 5 MB); the request may only point at his own photo.
--
-- The self sign-up block (11_single_admin.sql) stays: the Edge Function
-- announces the login (allow_account_creation) right before creating it,
-- exactly like the admin's "create account".
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 11, 22, 23. Safe to run again.
-- =====================================================================

create extension if not exists pgcrypto with schema extensions;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists private.phone_codes (
  id          bigint generated always as identity primary key,
  phone       text not null,                 -- login_phone() form: 96170123456
  purpose     text not null,
  code_hash   text not null,
  attempts    integer not null default 0,
  ip          text,
  created_at  timestamptz not null default now(),
  expires_at  timestamptz not null,
  used_at     timestamptz
);
create index if not exists phone_codes_phone_idx on private.phone_codes (phone, purpose, created_at desc);
create index if not exists phone_codes_ip_idx on private.phone_codes (ip, created_at desc);
revoke all on private.phone_codes from public, anon, authenticated;
alter table private.phone_codes drop constraint if exists phone_codes_purpose_check;
alter table private.phone_codes add constraint phone_codes_purpose_check
  check (purpose in ('signup', 'reset'));

-- ------------------------------------------------------------ reset: whose account
create or replace function public.phone_reset_account(p_phone text)
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select u.id
    from auth.users u
    join public.profiles p on p.id = u.id
   where u.phone = public.login_phone(p_phone)
     and u.email like '%@app.local'
     and p.role <> 'admin'
   limit 1;
$$;
revoke all on function public.phone_reset_account(text) from public, anon, authenticated;
grant execute on function public.phone_reset_account(text) to service_role;

-- after a password reset: log the account out everywhere
create or replace function public.end_all_sessions(p_user uuid)
returns void
language sql
volatile
security definer
set search_path = public
as $$
  delete from auth.sessions where user_id = p_user;
$$;
revoke all on function public.end_all_sessions(uuid) from public, anon, authenticated;
grant execute on function public.end_all_sessions(uuid) to service_role;

-- ------------------------------------------------------------ new code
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
begin
  if p_purpose is null or p_purpose not in ('signup', 'reset') then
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

-- ------------------------------------------------------------ check
create or replace function public.phone_code_check(
  p_phone   text,
  p_purpose text,
  p_code    text
)
returns text
language plpgsql
volatile
security definer
set search_path = public, extensions, private
as $$
declare
  v_phone text := public.login_phone(p_phone);
  v_row   private.phone_codes%rowtype;
begin
  select * into v_row from private.phone_codes
   where phone = v_phone and purpose = p_purpose and used_at is null
   order by created_at desc
   limit 1
   for update;
  if not found or v_row.expires_at < now() then
    return 'expired';
  end if;
  if v_row.attempts >= 5 then
    return 'too_many';
  end if;
  if crypt(coalesce(trim(p_code), ''), v_row.code_hash) <> v_row.code_hash then
    update private.phone_codes set attempts = attempts + 1 where id = v_row.id;
    return case when v_row.attempts + 1 >= 5 then 'too_many' else 'wrong' end;
  end if;
  update private.phone_codes set used_at = now() where id = v_row.id;
  return 'ok';
end;
$$;

revoke all on function public.phone_code_issue(text, text, text) from public, anon, authenticated;
revoke all on function public.phone_code_check(text, text, text) from public, anon, authenticated;
grant execute on function public.phone_code_issue(text, text, text) to service_role;
grant execute on function public.phone_code_check(text, text, text) to service_role;

-- ------------------------------------------------------------ ID photo
-- The account request may carry a photo of his ID card, uploaded first to
-- private-files/account-requests/<his user id>/... (images, 5 MB). Only an
-- account that waits for the admin may upload; the admin reads all (14).
drop policy if exists "Waiting account uploads ID photo" on storage.objects;
create policy "Waiting account uploads ID photo"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'private-files'
    and name like 'account-requests/' || (select auth.uid())::text || '/%'
    and exists (select 1 from public.profiles
                 where id = (select auth.uid()) and awaiting_approval)
    and lower(name) ~ '\.(jpe?g|png|webp)$'
    and coalesce((metadata ->> 'size')::bigint, 0) <= 5242880
  );

-- the request may only point at a photo in his own folder
-- (a helper that can see the files: he cannot list them himself)
create or replace function public._id_photo_exists(p_path text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  -- answers only about his own folder
  select p_path like 'private-files/account-requests/' || (select auth.uid())::text || '/%'
     and exists (select 1 from storage.objects o
                  where o.bucket_id = 'private-files'
                    and o.name = substr(p_path, length('private-files/') + 1));
$$;
revoke execute on function public._id_photo_exists(text) from public, anon;
grant execute on function public._id_photo_exists(text) to authenticated;

create or replace function public.account_requests_photo_check()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if public.is_trusted_context() or new.id_photo is null then
    return new;
  end if;
  if tg_op = 'UPDATE' and new.id_photo is not distinct from old.id_photo then
    return new;
  end if;
  if new.id_photo not like 'private-files/account-requests/' || (select auth.uid())::text || '/%'
     or new.id_photo like '%..%'
     or not public._id_photo_exists(new.id_photo) then
    raise exception 'Attach the photo of your ID again.' using errcode = '22023';
  end if;
  return new;
end $$;
revoke execute on function public.account_requests_photo_check() from public, anon, authenticated;

-- runs after account_requests_guard (triggers run in name order)
drop trigger if exists account_requests_photo_check on public.account_requests;
create trigger account_requests_photo_check
  before insert or update on public.account_requests
  for each row execute function public.account_requests_photo_check();
