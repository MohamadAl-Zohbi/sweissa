-- =====================================================================
-- 23_account_phones.sql  -  every login account gets its real phone
--
-- Accounts log in with "70123456@app.local" + password: Supabase itself
-- does not know their phone. WhatsApp / SMS codes (later: Sign up,
-- Forgot password) find the account BY ITS PHONE FIELD - an account
-- without it would get a second, empty account. So:
--
--   * every "<digits>@app.local" account gets auth phone = the same
--     number in international form, without "+" (as Supabase stores it):
--       76333333     -> 96176333333
--       03222222     -> 9613222222   (local leading 0 dropped)
--       0096170...   -> 96170...     (leading 00 dropped)
--       96170123456  -> 96170123456  (already international)
--       37063651636  -> 37063651636  (10+ digits: already international,
--                                     e.g. a foreign number; Lebanese
--                                     numbers are only 7-8 digits)
--     marked as confirmed (the municipality created the account).
--   * new accounts and phone changes keep it automatically (trigger),
--     so the admin-users Edge Function needs no change.
--   * login_email(number): the login of the account with that number
--     typed in ANY form ("03 222 222", "3222222", "+961 3 222 222"),
--     so people reach their account however they write their number.
--
-- Nothing changes for the users: login stays phone + password, the
-- "@app.local" login and the passwords are untouched.
--
-- STOPS (nothing changed) if two accounts are the same number written
-- differently (e.g. 03222222 and 3222222): Supabase allows one account
-- per phone. Merge or correct them first.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 11. Run before 08 and 20. One transaction. Re-runnable.
-- =====================================================================

begin;

-- "70 123 456" / "03222222" / "+961 70..." -> "96170123456"
create or replace function public.login_phone(p text)
returns text
language sql
immutable
parallel safe
set search_path = public
as $$
  select case
    when d = '' then null
    when d like '00%' then substr(d, 3)
    when length(d) >= 10 then d            -- already international (961..., 370...)
    when d like '0%' then '961' || substr(d, 2)
    else '961' || d
  end
  from (select regexp_replace(coalesce(p, ''), '[^0-9]', '', 'g') as d) x;
$$;

do $$
declare
  dup text;
begin
  if to_regprocedure('public.auth_block_self_signup()') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. Run 11_single_admin.sql first.';
  end if;

  -- two accounts that become the same phone
  select string_agg(format('%s (%s)', ph, emails), '; ') into dup
    from (select public.login_phone(split_part(email, '@', 1)) ph,
                 string_agg(email, ', ' order by email) emails
            from auth.users
           where email like '%@app.local'
           group by 1
          having count(*) > 1) d;
  if dup is not null then
    raise exception 'MIGRATION STOPPED - nothing was changed. These accounts are the same phone number written differently: %. Correct or merge them first.', dup;
  end if;

  -- an account whose phone field already holds another account's number
  select string_agg(format('%s already has %s', o.email, o.phone), '; ') into dup
    from auth.users u
    join auth.users o on o.id <> u.id
                     and o.phone = public.login_phone(split_part(u.email, '@', 1))
   where u.email like '%@app.local';
  if dup is not null then
    raise exception 'MIGRATION STOPPED - nothing was changed. Phone already used by another account: %.', dup;
  end if;
end $$;

-- keep the phone in step with the "@app.local" login
create or replace function public.auth_sync_login_phone()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  ph text;
begin
  if new.email is null or new.email not like '%@app.local' then
    return new;
  end if;
  ph := public.login_phone(split_part(new.email, '@', 1));
  if ph is distinct from new.phone then
    if exists (select 1 from auth.users where phone = ph and id <> new.id) then
      raise exception 'This phone number is already used.' using errcode = '23505';
    end if;
    new.phone := ph;
    new.phone_confirmed_at := now();
  elsif new.phone_confirmed_at is null then
    new.phone_confirmed_at := now();
  end if;
  return new;
end $$;
revoke all on function public.auth_sync_login_phone() from public, anon, authenticated;

drop trigger if exists auth_sync_login_phone on auth.users;
create trigger auth_sync_login_phone
  before insert or update of email on auth.users
  for each row execute function public.auth_sync_login_phone();

-- for the admin-users Edge Function (server only): is this number, in any
-- writing, already the phone of another account? -> a clear message
-- instead of "Database error creating new user"
create or replace function public.login_phone_taken(p_phone text, p_except uuid default null)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from auth.users
                  where phone = public.login_phone(p_phone)
                    and (p_except is null or id <> p_except));
$$;
revoke all on function public.login_phone_taken(text, uuid) from public, anon, authenticated;
grant execute on function public.login_phone_taken(text, uuid) to service_role;

-- LOGIN WITH THE NUMBER IN ANY FORM: "03 222 222", "3222222" and
-- "+961 3 222 222" all lead to the same account. The apps ask for the
-- login name first, then log in with it and the password as before.
-- No account for that number: the usual "<digits>@app.local" (the login
-- then simply fails with "wrong phone number or password").
create or replace function public.login_email(p_phone text)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select u.email from auth.users u
      where u.phone = public.login_phone(p_phone)
        and u.email like '%@app.local'
      limit 1),
    nullif(regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'), '') || '@app.local');
$$;
revoke all on function public.login_email(text) from public;
grant execute on function public.login_email(text) to anon, authenticated;

-- the accounts that exist now (fires the trigger: email "changes" to itself)
update auth.users
   set email = email
 where email like '%@app.local'
   and (phone is distinct from public.login_phone(split_part(email, '@', 1))
        or phone_confirmed_at is null);

do $$
declare
  n int;
begin
  select count(*) into n from auth.users
   where email like '%@app.local'
     and phone is distinct from public.login_phone(split_part(email, '@', 1));
  if n > 0 then
    raise exception 'MIGRATION STOPPED - nothing was changed. % account(s) did not get their phone.', n;
  end if;
  select count(*) into n from auth.users where email like '%@app.local';
  raise notice '% login account(s) have their phone', n;
end $$;

commit;
