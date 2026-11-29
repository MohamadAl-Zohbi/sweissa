-- 07_device_lock.sql
-- "One account = one phone" (locked to the FIRST phone that logs in).
--   * First login links the phone to the profile.
--   * Login from any other phone is refused.
--   * Admin can "Reset device" so the next phone becomes the linked one.
-- Safe to run more than once. Run AFTER 06_freeze_sessions.sql.

-- 1) COLUMNS ------------------------------------------------------------------
alter table public.profiles add column if not exists device_id       text;
alter table public.profiles add column if not exists device_name     text;
alter table public.profiles add column if not exists device_bound_at timestamptz;


-- 2) USERS CANNOT CHANGE THE DEVICE COLUMNS THEMSELVES --------------------------
--    Only check_device() (below) and admins may change them.
create or replace function public.protect_device_columns()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is not null
     and not public.is_admin()
     and coalesce(current_setting('app.device_claim', true), '') <> 'on'
     and (new.device_id       is distinct from old.device_id
       or new.device_name     is distinct from old.device_name
       or new.device_bound_at is distinct from old.device_bound_at) then
    raise exception 'You are not allowed to change the linked device';
  end if;
  return new;
end;
$$;

drop trigger if exists protect_device_columns on public.profiles;
create trigger protect_device_columns
  before update on public.profiles
  for each row execute function public.protect_device_columns();


-- 3) check_device(device_id, device_name, claim) ----------------------------
--    Called by the users app:
--      * at LOGIN with p_claim = true  -> links this phone if none is linked
--      * every minute with p_claim = false -> only checks
--    Returns: 'ok' | 'other_device' | 'frozen' | 'no_profile'
--    (After an admin "Reset device", the old phone's background check
--     returns 'other_device', so it is logged out.)
drop function if exists public.check_device(text, text);
create or replace function public.check_device(
  p_device_id   text,
  p_device_name text    default null,
  p_claim       boolean default false
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_profile public.profiles%rowtype;
begin
  if auth.uid() is null then
    return 'no_profile';
  end if;

  if p_device_id is null or length(trim(p_device_id)) = 0 then
    raise exception 'device id is required';
  end if;

  select * into v_profile
    from public.profiles
   where id = (select auth.uid())
   for update;                       -- avoids two phones claiming at once

  if not found then
    return 'no_profile';
  end if;

  if v_profile.is_active is not true then
    return 'frozen';
  end if;

  if v_profile.device_id is null then
    if not p_claim then
      return 'other_device';          -- not linked: must log in again
    end if;
    perform set_config('app.device_claim', 'on', true);
    update public.profiles
       set device_id       = p_device_id,
           device_name     = left(p_device_name, 120),
           device_bound_at = now()
     where id = v_profile.id;
    return 'ok';
  end if;

  if v_profile.device_id = p_device_id then
    return 'ok';
  end if;

  return 'other_device';
end;
$$;

revoke all on function public.check_device(text, text, boolean) from public, anon;
grant execute on function public.check_device(text, text, boolean) to authenticated;


-- 4) admin_reset_device(user_id) --------------------------------------------
--    Admin app: unlink the phone so the user can log in on a new one.
create or replace function public.admin_reset_device(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'Only admins can reset a device';
  end if;

  update public.profiles
     set device_id = null, device_name = null, device_bound_at = null
   where id = p_user_id;
end;
$$;

revoke all on function public.admin_reset_device(uuid) from public, anon;
grant execute on function public.admin_reset_device(uuid) to authenticated;
