-- 29_citizen_appointments.sql
-- Citizens ask for an appointment in the users app; the admin decides
-- (Appointments page, workflow of 17_request_workflows.sql).
--
--   * only VERIFIED citizens (my_citizen_id()) can ask
--   * a request arrives as 'pending', marked "Requested in the app"
--       - subject 3-150 characters, details at most 1000
--       - preferred date: from tomorrow up to 60 days ahead
--       - preferred time: between 07:00 and 18:00
--       - at most 3 upcoming appointments (pending / confirmed) per person
--       - at most 5 requests in 24 hours per person
--   * the admin confirms it (and may move the date / time), completes it,
--     or cancels it with a reason the citizen sees
--   * the citizen can cancel his own upcoming appointment (reason optional)
--   * the citizen is notified when the admin confirms, moves, completes or
--     cancels it, and when the admin books one for him
--   * the citizen reads and writes ONLY through the functions below (he
--     never sees the internal notes); no table access is added
--
-- Run after 26 (notifications). Safe to run again.

alter table public.pen_appointments
  add column if not exists requested_in_app boolean not null default false,
  add column if not exists cancelled_by_citizen boolean not null default false;

-- the notification kinds (the full list, the same in 26, 29, 30, 31, 32 and 34)
alter table public.notifications drop constraint if exists notifications_kind_check;
alter table public.notifications add constraint notifications_kind_check check (kind in
  ('report_status', 'new_bill', 'payment', 'new_fee', 'request_status',
   'bill_cancelled', 'payment_cancelled', 'fee_exempted', 'appointment',
   'proof_rejected', 'bill_due_soon', 'bill_overdue', 'fee_due_soon',
   'fee_overdue', 'announcement', 'service_request'));

-- ------------------------------------------------------------ ask for one
create or replace function public.request_appointment(
  p_subject text,
  p_description text,
  p_date date,
  p_time time
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_citizen uuid := public.my_citizen_id();
  v_subject text := nullif(trim(coalesce(p_subject, '')), '');
  v_details text := nullif(trim(coalesce(p_description, '')), '');
  v_id uuid;
begin
  if v_citizen is null then
    raise exception 'Only verified citizens can ask for an appointment.' using errcode = '42501';
  end if;
  if v_subject is null or length(v_subject) < 3 or length(v_subject) > 150 then
    raise exception 'The subject must be 3 to 150 characters.' using errcode = '22023';
  end if;
  if length(coalesce(v_details, '')) > 1000 then
    raise exception 'The details can be at most 1000 characters.' using errcode = '22023';
  end if;
  if p_date is null or p_date <= current_date or p_date > current_date + 60 then
    raise exception 'Choose a day from tomorrow up to 60 days ahead.' using errcode = '22023';
  end if;
  if p_time is null or p_time < time '07:00' or p_time > time '18:00' then
    raise exception 'Choose a time between 07:00 and 18:00.' using errcode = '22023';
  end if;

  -- one at a time per person (two quick taps, two devices)
  perform pg_advisory_xact_lock(hashtextextended('appointment' || v_citizen::text, 29));
  if (select count(*) from public.pen_appointments
       where citizen_id = v_citizen
         and status in ('pending', 'confirmed')
         and appointment_date >= current_date) >= 3 then
    raise exception 'You already have 3 upcoming appointments.' using errcode = 'P0001';
  end if;
  if (select count(*) from public.pen_appointments
       where citizen_id = v_citizen and requested_in_app
         and created_at > now() - interval '24 hours') >= 5 then
    raise exception 'Too many appointment requests today. Please try again tomorrow.' using errcode = 'P0001';
  end if;

  insert into public.pen_appointments
    (citizen_id, appointment_date, appointment_time, subject, description,
     status, requested_in_app)
  values (v_citizen, p_date, p_time, v_subject, v_details, 'pending', true)
  returning id into v_id;
  return v_id;
end;
$$;

-- ------------------------------------------------------------ my appointments
create or replace function public.my_appointments()
returns table (
  id uuid,
  appointment_date date,
  appointment_time time,
  subject text,
  description text,
  status text,
  status_note text,
  with_name text,
  requested_in_app boolean,
  cancelled_by_citizen boolean,
  created_at timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select a.id, a.appointment_date, a.appointment_time, a.subject, a.description,
         a.status, a.status_note, e.full_name, a.requested_in_app,
         a.cancelled_by_citizen, a.created_at
    from public.pen_appointments a
    left join public.employees e on e.id = a.assigned_employee
   where a.citizen_id = public.my_citizen_id()
   order by a.appointment_date desc, a.appointment_time desc;
$$;

-- ------------------------------------------------------------ cancel mine
create or replace function public.cancel_my_appointment(p_id uuid, p_reason text default null)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_citizen uuid := public.my_citizen_id();
  v_reason text := nullif(trim(coalesce(p_reason, '')), '');
begin
  if v_citizen is null then
    raise exception 'Only verified citizens can ask for an appointment.' using errcode = '42501';
  end if;
  if length(coalesce(v_reason, '')) > 500 then
    raise exception 'The reason can be at most 500 characters.' using errcode = '22023';
  end if;
  update public.pen_appointments
     set status = 'cancelled',
         cancelled_by_citizen = true,
         status_note = coalesce(v_reason, 'Cancelled by the citizen.')
   where id = p_id
     and citizen_id = v_citizen
     and status in ('pending', 'confirmed')
     and appointment_date >= current_date;
  if not found then
    raise exception 'This appointment cannot be cancelled any more.' using errcode = 'P0001';
  end if;
end;
$$;

revoke all on function public.request_appointment(text, text, date, time) from public, anon;
revoke all on function public.my_appointments()                          from public, anon;
revoke all on function public.cancel_my_appointment(uuid, text)          from public, anon;
grant execute on function public.request_appointment(text, text, date, time) to authenticated;
grant execute on function public.my_appointments()                          to authenticated;
grant execute on function public.cancel_my_appointment(uuid, text)          to authenticated;

-- reopened by the admin: it is no longer "cancelled by the citizen"
create or replace function public.appointments_reopen()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.status <> 'cancelled' then
    new.cancelled_by_citizen := false;
  end if;
  return new;
end;
$$;

drop trigger if exists appointments_reopen on public.pen_appointments;
create trigger appointments_reopen
  before update of status on public.pen_appointments
  for each row execute function public.appointments_reopen();

revoke execute on function public.appointments_reopen() from public, anon, authenticated;

-- ------------------------------------------------------------ notify him
-- (not for what he did himself: his request, his own cancellation)
create or replace function public.notify_appointment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.citizen_id is null then
    return null;
  end if;
  if tg_op = 'INSERT' then
    if new.requested_in_app then
      return null;
    end if;
  elsif new.status is not distinct from old.status
        and new.appointment_date is not distinct from old.appointment_date
        and new.appointment_time is not distinct from old.appointment_time then
    return null;
  elsif new.status = 'cancelled' and new.cancelled_by_citizen then
    return null;
  end if;
  perform public._notify_citizen(new.citizen_id, 'appointment', jsonb_build_object(
    'appointment_id', new.id,
    'status', new.status,
    'date', new.appointment_date,
    'time', to_char(new.appointment_time, 'HH24:MI'),
    'subject', new.subject,
    'note', new.status_note,
    'moved', tg_op = 'UPDATE' and new.status is not distinct from old.status));
  return null;
end;
$$;

drop trigger if exists notify_appointment on public.pen_appointments;
create trigger notify_appointment
  after insert or update on public.pen_appointments
  for each row execute function public.notify_appointment();

revoke execute on function public.notify_appointment() from public, anon, authenticated;
