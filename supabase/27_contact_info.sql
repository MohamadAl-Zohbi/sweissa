-- =====================================================================
-- 27_contact_info.sql  -  contact details for the users app
--
-- The users app shows a "Contact the municipality" page from the
-- municipality settings (one row, readable by everybody - 08). Besides
-- name, logo, phone, email, address, website and description, the admin
-- can now fill in:
--
--   whatsapp           WhatsApp number of the municipality
--   opening_hours      e.g. "Monday-Friday 8:00-14:00"
--   latitude/longitude the building on the map (the app opens Maps)
--   emergency_numbers  one per line, "Name: number",
--                      e.g. "Civil defense: 125"
--
-- Only the administrator can change them (existing rules).
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 08. One transaction. Re-runnable.
-- =====================================================================

begin;

do $$
begin
  if to_regclass('public.municipality_settings') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. The municipality_settings table is missing.';
  end if;
end $$;

alter table public.municipality_settings
  add column if not exists whatsapp          text,
  add column if not exists opening_hours     text,
  add column if not exists latitude          double precision,
  add column if not exists longitude         double precision,
  add column if not exists emergency_numbers text;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'municipality_settings_location_check') then
    alter table public.municipality_settings add constraint municipality_settings_location_check
      check ((latitude is null or latitude between -90 and 90)
         and (longitude is null or longitude between -180 and 180));
  end if;
end $$;

comment on column public.municipality_settings.emergency_numbers is
  'One per line, "Name: number" (e.g. "Civil defense: 125"). Shown in the users app.';

commit;
