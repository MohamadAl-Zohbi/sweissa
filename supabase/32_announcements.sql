-- 32_announcements.sql
-- The administrator sends a short announcement ("water cut on Monday in
-- Centre") that arrives as a notification in the users app
-- (26_notifications.sql).
--
--   * only the administrator sends (send_announcement); nobody writes the
--     table directly
--   * title 3-120 characters, text 3-1000 characters
--   * audience:
--       - everybody: every ACTIVE users-app account (citizens, verified or
--         not; never the administrator / staff)
--       - one neighbourhood: active accounts linked to a citizen of that
--         neighbourhood (not archived)
--   * an announcement is kept with how many accounts received it; it cannot
--     be changed or deleted afterwards (the notifications are already out)
--
-- Run after 31. Safe to run again.

create table if not exists public.announcements (
  id            uuid primary key default gen_random_uuid(),
  title         text not null,
  body          text not null,
  neighborhood  text,                -- null = everybody
  recipients    integer not null default 0,
  sent_by       uuid references public.profiles(id) on delete set null,
  created_at    timestamptz not null default now()
);

create index if not exists announcements_created_idx on public.announcements (created_at desc);
create index if not exists announcements_sent_by_idx on public.announcements (sent_by);

alter table public.announcements enable row level security;
revoke all on public.announcements from anon, authenticated;
grant select on public.announcements to authenticated;

drop policy if exists "Admin reads announcements" on public.announcements;
create policy "Admin reads announcements" on public.announcements
  for select to authenticated using ((select public.is_admin()));

-- the notification kinds (the full list, the same in 26, 29, 30, 31, 32 and 34)
alter table public.notifications drop constraint if exists notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in
  ('report_status', 'new_bill', 'payment', 'new_fee', 'request_status',
   'bill_cancelled', 'payment_cancelled', 'fee_exempted', 'appointment',
   'proof_rejected', 'bill_due_soon', 'bill_overdue', 'fee_due_soon',
   'fee_overdue', 'announcement', 'service_request'));

-- ------------------------------------------------------------ send one
-- returns how many accounts received it
create or replace function public.send_announcement(
  p_title        text,
  p_body         text,
  p_neighborhood text default null
)
returns integer
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_title text := nullif(trim(coalesce(p_title, '')), '');
  v_body  text := nullif(trim(coalesce(p_body, '')), '');
  v_area  text := nullif(trim(coalesce(p_neighborhood, '')), '');
  v_id    uuid;
  v_count integer;
begin
  if not public.is_admin() then
    raise exception 'Only the administrator can send announcements.' using errcode = '42501';
  end if;
  if v_title is null or length(v_title) < 3 or length(v_title) > 120 then
    raise exception 'The title must be 3 to 120 characters.' using errcode = '22023';
  end if;
  if v_body is null or length(v_body) < 3 or length(v_body) > 1000 then
    raise exception 'The text must be 3 to 1000 characters.' using errcode = '22023';
  end if;
  if v_area is not null and not exists (
       select 1 from public.citizens
        where neighborhood = v_area and archived_at is null and profile_id is not null) then
    raise exception 'Nobody in this neighbourhood has the app.' using errcode = 'P0001';
  end if;

  insert into public.announcements (title, body, neighborhood, sent_by)
  values (v_title, v_body, v_area, (select auth.uid()))
  returning id into v_id;

  insert into public.notifications (profile_id, kind, data)
  select p.id, 'announcement', jsonb_build_object(
           'announcement_id', v_id, 'title', v_title, 'body', v_body,
           'neighborhood', v_area)
    from public.profiles p
   where p.role = 'user'
     and p.is_active
     and (v_area is null or exists (
           select 1 from public.citizens c
            where c.profile_id = p.id and c.archived_at is null
              and c.neighborhood = v_area));
  get diagnostics v_count = row_count;

  update public.announcements set recipients = v_count where id = v_id;
  return v_count;
end;
$$;

revoke all on function public.send_announcement(text, text, text) from public, anon;
grant execute on function public.send_announcement(text, text, text) to authenticated;
