-- 33_push.sql
-- Push notifications: every notification (26_notifications.sql) also pops
-- up on the citizen's phone / browser, through Firebase Cloud Messaging.
--
--   * push_devices: the devices that asked for push (one Firebase token
--     each), with the language of the app on that device (ar / en)
--       - only a logged-in users-app account registers ITS device
--         (register_push_device); at most 10 devices per account (the
--         oldest is dropped); a token moves to whoever registers it last
--         (a shared phone / browser)
--       - logout / "turn off" removes it (unregister_push_device)
--       - the account reads its own devices; nobody writes the table
--         directly
--   * after notifications are added (one statement: a single bill or an
--     announcement to everybody), their ids are sent in groups of 500 to
--     the Edge Function "send-push" with pg_net (in the background: the
--     insert never waits and never fails because of push)
--   * where to send: the function address and a shared secret, kept in
--     Supabase Vault (set_push_config, run once by the database owner).
--     Not set = push is off, everything else works as before.
--
-- Needs pg_net (Supabase: Database > Extensions). Run after 32. Safe to
-- run again.

create extension if not exists pg_net;

create table if not exists public.push_devices (
  token       text primary key,
  profile_id  uuid not null references public.profiles(id) on delete cascade,
  platform    text not null default 'web' check (platform in ('web', 'android', 'ios')),
  lang        text not null default 'ar' check (lang in ('ar', 'en')),
  created_at  timestamptz not null default now(),
  last_seen   timestamptz not null default now()
);

create index if not exists push_devices_profile_idx on public.push_devices (profile_id);

alter table public.push_devices enable row level security;
revoke all on public.push_devices from anon, authenticated;
grant select on public.push_devices to authenticated;

drop policy if exists "Own push devices" on public.push_devices;
create policy "Own push devices" on public.push_devices
  for select to authenticated using (profile_id = (select auth.uid()));

-- ------------------------------------------------------------ the app
create or replace function public.register_push_device(
  p_token    text,
  p_platform text default 'web',
  p_lang     text default 'ar'
)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_me    uuid := (select auth.uid());
  v_token text := trim(coalesce(p_token, ''));
begin
  if v_me is null or not exists (
       select 1 from public.profiles where id = v_me and role = 'user' and is_active) then
    raise exception 'Log in to turn on notifications.' using errcode = '42501';
  end if;
  if length(v_token) < 20 or length(v_token) > 4096 then
    raise exception 'This device cannot get notifications.' using errcode = '22023';
  end if;
  if coalesce(p_platform, '') not in ('web', 'android', 'ios') then
    raise exception 'This device cannot get notifications.' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('push' || v_me::text, 33));
  insert into public.push_devices (token, profile_id, platform, lang)
  values (v_token, v_me, p_platform, case when p_lang = 'en' then 'en' else 'ar' end)
  on conflict (token) do update
     set profile_id = excluded.profile_id, platform = excluded.platform,
         lang = excluded.lang, last_seen = now();

  -- at most 10 devices per account
  delete from public.push_devices
   where profile_id = v_me
     and token in (select token from public.push_devices
                    where profile_id = v_me
                    order by last_seen desc offset 10);
end;
$$;

create or replace function public.unregister_push_device(p_token text)
returns void
language sql
volatile
security definer
set search_path = public
as $$
  delete from public.push_devices
   where token = p_token and profile_id = (select auth.uid());
$$;

revoke all on function public.register_push_device(text, text, text) from public, anon;
revoke all on function public.unregister_push_device(text)           from public, anon;
grant execute on function public.register_push_device(text, text, text) to authenticated;
grant execute on function public.unregister_push_device(text)           to authenticated;

-- ------------------------------------------------------------ settings
-- Run once (SQL Editor, database owner):
--   select public.set_push_config('https://<project>.supabase.co/functions/v1/send-push', '<secret>');
-- The same secret goes into the Edge Function secret PUSH_WEBHOOK_SECRET.
-- set_push_config(null, null) turns push off.
create or replace function public.set_push_config(p_url text, p_secret text)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_name text;
  v_value text;
begin
  foreach v_name in array array['push_function_url', 'push_webhook_secret'] loop
    v_value := case v_name when 'push_function_url' then p_url else p_secret end;
    delete from vault.secrets where name = v_name;
    if nullif(trim(coalesce(v_value, '')), '') is not null then
      perform vault.create_secret(v_value, v_name);
    end if;
  end loop;
end;
$$;

revoke all on function public.set_push_config(text, text) from public, anon, authenticated;

-- ------------------------------------------------------------ the trigger
create or replace function public.push_new_notifications()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_url    text;
  v_secret text;
  v_ids    bigint[];
  v_from   integer := 1;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'push_function_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'push_webhook_secret';
  if v_url is null or v_secret is null then
    return null;  -- push is off
  end if;

  -- only for ACTIVE accounts that have a device (a frozen account keeps
  -- its notifications in the app, but nothing pops up on a phone)
  select array_agg(n.id order by n.id) into v_ids
    from new_rows n
   where exists (select 1 from public.push_devices d
                   join public.profiles p on p.id = d.profile_id and p.is_active
                  where d.profile_id = n.profile_id);
  if v_ids is null then
    return null;
  end if;

  while v_from <= array_length(v_ids, 1) loop
    perform net.http_post(
      url     := v_url,
      body    := jsonb_build_object('ids', to_jsonb(v_ids[v_from : v_from + 499])),
      headers := jsonb_build_object('Content-Type', 'application/json',
                                    'x-push-secret', v_secret),
      timeout_milliseconds := 10000);
    v_from := v_from + 500;
  end loop;
  return null;
exception when others then
  -- push must never stop a notification from being saved
  raise warning 'push not sent: %', sqlerrm;
  return null;
end;
$$;

revoke execute on function public.push_new_notifications() from public, anon, authenticated;

drop trigger if exists push_new_notifications on public.notifications;
create trigger push_new_notifications
  after insert on public.notifications
  referencing new table as new_rows
  for each statement execute function public.push_new_notifications();
