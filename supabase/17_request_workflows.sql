-- =====================================================================
-- 17_request_workflows.sql  -  status rules + history for complaints,
--                              transactions (papers / services),
--                              suggestions and appointments
--
-- Complaints   pending -> reviewing -> in_progress -> resolved
--              (rejected possible before resolved; resolved / rejected can
--              be reopened)
--   * resolving or rejecting needs a written answer (resolution)
--   * resolved_at is set automatically, and cleared when reopened
--
-- Transactions pending -> processing -> approved -> completed
--              (rejected possible before completed)
--   * NEW column status_note: the reason / message that goes with the
--     current status (e.g. why it was rejected). Rejecting needs one.
--   * "completed" (the paper was handed over) only after "approved"
--   * completed_at is set automatically, and cleared when it changes back
--
-- Suggestions  open -> reviewing -> accepted -> implemented
--              (rejected possible before implemented; rejected can be
--              reopened)
--   * rejecting needs a response to the citizen (admin_response)
--   * "implemented" only after "accepted"
--   * updated_at is kept up to date
--
-- Appointments pending -> confirmed -> completed  (or cancelled)
--   * NEW column status_note (as for transactions). Cancelling needs one.
--   * "completed" only after "confirmed", and not before the day itself
--
-- History: every status change of these tables is written to the new
-- table status_history (who, when, from -> to, note), by the database
-- itself - the app cannot write or change it. Only the administrator
-- can read it.
--
-- Run in: Supabase Dashboard -> SQL Editor -> New query -> Run
-- Requires 03 (is_admin). One transaction. Re-runnable.
-- =====================================================================

begin;

do $$
begin
  if to_regprocedure('public.is_admin()') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. public.is_admin() is missing.';
  end if;
  if to_regclass('public.complaints') is null or to_regclass('public.citizen_transactions') is null
     or to_regclass('public.citizen_suggestions') is null or to_regclass('public.pen_appointments') is null then
    raise exception 'MIGRATION STOPPED - nothing was changed. A request table is missing.';
  end if;
end $$;


-- ---------------------------------------------------------------- columns
alter table public.citizen_transactions add column if not exists status_note text;
alter table public.pen_appointments add column if not exists status_note text;


-- ---------------------------------------------------------------- history
create table if not exists public.status_history (
  id          bigint generated always as identity primary key,
  table_name  text not null,
  record_id   uuid not null,
  old_status  text,
  new_status  text not null,
  note        text,
  changed_by  uuid references public.profiles (id) on delete set null,
  changed_at  timestamptz not null default now()
);
create index if not exists status_history_record_idx
  on public.status_history (table_name, record_id, changed_at);

alter table public.status_history enable row level security;
drop policy if exists "Admin reads status history" on public.status_history;
create policy "Admin reads status history"
  on public.status_history for select to authenticated
  using (public.is_admin());
-- no insert / update / delete rules: only the trigger below writes it
revoke insert, update, delete on public.status_history from anon, authenticated;

create or replace function public.log_status_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_new jsonb := to_jsonb(new);
  v_note text;
begin
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then
    return null;
  end if;
  v_note := coalesce(
    v_new ->> 'status_note',
    case when tg_table_name = 'complaints' and new.status in ('resolved', 'rejected')
         then v_new ->> 'resolution' end,
    case when tg_table_name = 'citizen_suggestions'
              and new.status in ('accepted', 'rejected', 'implemented')
         then v_new ->> 'admin_response' end);
  insert into public.status_history (table_name, record_id, old_status, new_status, note, changed_by)
  values (tg_table_name, new.id,
          case when tg_op = 'UPDATE' then old.status end,
          coalesce(new.status, 'pending'), v_note, auth.uid());
  return null;
end;
$$;


-- ---------------------------------------------------------------- complaints
create or replace function public.complaints_workflow()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  v_changed boolean := tg_op = 'INSERT' or new.status is distinct from old.status;
begin
  if not v_changed then
    return new;
  end if;
  if new.status in ('resolved', 'rejected')
     and nullif(trim(coalesce(new.resolution, '')), '') is null then
    raise exception 'Write the answer to the citizen (what was done, or why it is rejected).';
  end if;
  if new.status = 'resolved' then
    new.resolved_at := now();
  else
    new.resolved_at := null;
  end if;
  -- reopened: the old answer stays in the history, a new one will be written
  if tg_op = 'UPDATE' and old.status in ('resolved', 'rejected')
     and new.status not in ('resolved', 'rejected')
     and new.resolution is not distinct from old.resolution then
    new.resolution := null;
  end if;
  return new;
end;
$$;

drop trigger if exists complaints_workflow on public.complaints;
create trigger complaints_workflow
  before insert or update on public.complaints
  for each row execute function public.complaints_workflow();

drop trigger if exists complaints_status_history on public.complaints;
create trigger complaints_status_history
  after insert or update of status on public.complaints
  for each row execute function public.log_status_change();


-- ---------------------------------------------------------------- transactions
create or replace function public.transactions_workflow()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  v_changed boolean := tg_op = 'INSERT' or new.status is distinct from old.status;
begin
  if not v_changed then
    return new;
  end if;
  -- a note belongs to one status: a status change without a new note
  -- clears the old one (it stays in the history)
  if tg_op = 'UPDATE' and new.status_note is not distinct from old.status_note then
    new.status_note := null;
  end if;
  if new.status = 'rejected'
     and nullif(trim(coalesce(new.status_note, '')), '') is null then
    raise exception 'Write the reason for rejecting (the citizen will see it).';
  end if;
  if tg_op = 'UPDATE' and new.status = 'completed' and old.status <> 'approved' then
    raise exception 'Approve the transaction before marking it completed.';
  end if;
  if new.status = 'completed' then
    new.completed_at := now();
  else
    new.completed_at := null;
  end if;
  return new;
end;
$$;

drop trigger if exists transactions_workflow on public.citizen_transactions;
create trigger transactions_workflow
  before insert or update on public.citizen_transactions
  for each row execute function public.transactions_workflow();

drop trigger if exists transactions_status_history on public.citizen_transactions;
create trigger transactions_status_history
  after insert or update of status on public.citizen_transactions
  for each row execute function public.log_status_change();


-- ---------------------------------------------------------------- suggestions
create or replace function public.suggestions_workflow()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if tg_op = 'UPDATE' then
    new.updated_at := now();
  end if;
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then
    return new;
  end if;
  if new.status = 'rejected'
     and nullif(trim(coalesce(new.admin_response, '')), '') is null then
    raise exception 'Write the response to the citizen (why it is not taken).';
  end if;
  if tg_op = 'UPDATE' and new.status = 'implemented' and old.status <> 'accepted' then
    raise exception 'Accept the suggestion before marking it implemented.';
  end if;
  -- reopened after a rejection: the old response stays in the history
  if tg_op = 'UPDATE' and old.status = 'rejected'
     and new.admin_response is not distinct from old.admin_response then
    new.admin_response := null;
  end if;
  return new;
end;
$$;

drop trigger if exists suggestions_workflow on public.citizen_suggestions;
create trigger suggestions_workflow
  before insert or update on public.citizen_suggestions
  for each row execute function public.suggestions_workflow();

drop trigger if exists suggestions_status_history on public.citizen_suggestions;
create trigger suggestions_status_history
  after insert or update of status on public.citizen_suggestions
  for each row execute function public.log_status_change();


-- ---------------------------------------------------------------- appointments
create or replace function public.appointments_workflow()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then
    return new;
  end if;
  if tg_op = 'UPDATE' and new.status_note is not distinct from old.status_note then
    new.status_note := null;
  end if;
  if new.status = 'cancelled'
     and nullif(trim(coalesce(new.status_note, '')), '') is null then
    raise exception 'Write the reason for cancelling (the citizen will see it).';
  end if;
  if tg_op = 'UPDATE' and new.status = 'completed' then
    if old.status <> 'confirmed' then
      raise exception 'Confirm the appointment before marking it completed.';
    end if;
    if new.appointment_date > current_date then
      raise exception 'This appointment is on %; it cannot be completed before that day.', new.appointment_date;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists appointments_workflow on public.pen_appointments;
create trigger appointments_workflow
  before insert or update on public.pen_appointments
  for each row execute function public.appointments_workflow();

drop trigger if exists appointments_status_history on public.pen_appointments;
create trigger appointments_status_history
  after insert or update of status on public.pen_appointments
  for each row execute function public.log_status_change();

commit;
