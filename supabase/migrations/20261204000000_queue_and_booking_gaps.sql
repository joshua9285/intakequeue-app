-- 24 Queue and booking gaps found in the full database check before the pilot. Safe to run again.
-- Every function keeps its name and parameters, so the screens do not change.

-- One person, one record ------------------------------------------------------------------------
-- Linked records (duplicates an admin confirmed) belong to one person: the record that is kept and those linked to it.
create or replace function private.kept_patient(p_patient_id bigint) returns bigint
language sql stable security definer set search_path = '' as $$
  select coalesce(merged_into_patient_id, id) from public.patients where id = p_patient_id
$$;
create or replace function private.same_person(p_patient_id bigint) returns setof bigint
language sql stable security definer set search_path = '' as $$
  select private.kept_patient(p_patient_id)
  union
  select id from public.patients where merged_into_patient_id = private.kept_patient(p_patient_id)
$$;

-- A setting that is not a number counts as not set, so a typing mistake in Settings cannot stop booking or calling.
create or replace function private.setting_int(p_key text) returns integer language sql stable security definer set search_path = '' as $$
  select case when jsonb_typeof(setting_value) = 'number' then (setting_value #>> '{}')::numeric::integer end
    from public.system_settings where setting_key = p_key
$$;
alter table public.system_settings drop constraint if exists system_settings_whole_numbers;
alter table public.system_settings add constraint system_settings_whole_numbers
  check (jsonb_typeof(setting_value) <> 'number' or setting_value::text ~ '^[0-9]{1,5}$');

-- Bookings ----------------------------------------------------------------------------------------
-- 1. Only the patient's own family is booked, and never under a linked or closed record.
-- 2. A booking already used for a visit cannot be opened again.
-- 3. A booked patient who was served on paper during an outage is not a no-show (see encode_outage_visit).
create or replace function private.appointments_before_write() returns trigger language plpgsql security definer set search_path = '' as $$
declare
  outside_caller boolean := (select auth.uid()) is not null and not private.is_staff() and pg_trigger_depth() = 1;
  paper boolean := coalesce(current_setting('intakequeue.paper', true), '') = '1';
  p record; s record; o record; cap integer; window_days integer; moved boolean;
begin
  if tg_op = 'INSERT' then
    if outside_caller and not private.owns_patient(new.patient_id) then
      raise exception 'Book only for yourself or your family members' using errcode = 'insufficient_privilege';
    end if;
    select merged_into_patient_id, archived_at into p from public.patients where id = new.patient_id;
    if p.merged_into_patient_id is not null then
      raise exception 'This record was linked to another patient record. Please ask the front desk.' using errcode = 'check_violation';
    elsif p.archived_at is not null then
      raise exception 'This patient record is closed. Please ask the front desk.' using errcode = 'check_violation';
    end if;
    new.reference_no := 'IQ-' || lpad(nextval('private.reference_no_seq')::text, 6, '0');
    new.booking_channel := case when outside_caller then 'online'
                                when (select auth.uid()) is null then new.booking_channel
                                else 'front_desk' end::public.booking_channel;
    new.needs_reschedule := false; new.needs_reschedule_reason := null; new.reschedule_count := 0;
    new.checked_in_at := null; new.checked_in_by := null; new.cancelled_at := null; new.no_show_at := null; new.completed_at := null;
    if outside_caller and new.purpose_code is null then raise exception 'Choose the purpose of the visit' using errcode = 'check_violation'; end if;
    if new.status <> 'booked' then raise exception 'A new appointment starts as booked' using errcode = 'check_violation'; end if;
    if not exists (select 1 from public.patient_consents where patient_id in (select private.same_person(new.patient_id))
                    and consent_type = 'data_privacy' and is_granted and withdrawn_at is null) then
      raise exception 'Give the data privacy consent before booking' using errcode = 'check_violation';
    end if;
    moved := true;
  else
    if (new.reference_no, new.patient_id) is distinct from (old.reference_no, old.patient_id) then
      raise exception 'Reference number and patient cannot change' using errcode = 'check_violation';
    end if;
    if outside_caller and (old.status <> 'booked' or new.status not in ('booked', 'cancelled')
        or (new.checked_in_at, new.checked_in_by, new.no_show_at, new.completed_at, new.booking_channel, new.is_urgent,
            new.needs_reschedule, new.needs_reschedule_reason, new.reschedule_count)
           is distinct from
           (old.checked_in_at, old.checked_in_by, old.no_show_at, old.completed_at, old.booking_channel, old.is_urgent,
            old.needs_reschedule, old.needs_reschedule_reason, old.reschedule_count)) then
      raise exception 'Patients may only reschedule or cancel an upcoming appointment' using errcode = 'insufficient_privilege';
    end if;
    moved := (new.slot_id, new.appointment_date, new.service_id) is distinct from (old.slot_id, old.appointment_date, old.service_id);
    if moved and (old.status <> 'booked' or new.status <> 'booked') then
      raise exception 'Only a booked appointment can be rescheduled' using errcode = 'check_violation';
    end if;
    if new.status <> old.status and not (
         (old.status = 'booked' and new.status in ('checked_in', 'cancelled', 'no_show'))
      or (old.status = 'checked_in' and new.status in ('completed', 'booked', 'cancelled'))
      or (old.status in ('no_show', 'cancelled') and new.status = 'booked')
      or (paper and old.status in ('booked', 'no_show') and new.status in ('checked_in', 'completed'))) then
      raise exception 'Invalid appointment status change: % to %', old.status, new.status using errcode = 'check_violation';
    end if;
    if new.status = 'booked' and old.status <> 'booked' and exists (select 1 from public.visits where appointment_id = new.id) then
      raise exception 'This booking was already used for a visit. Register the patient as a walk-in.' using errcode = 'check_violation';
    end if;
    -- Reopening a closed booking takes a slot again, so it is checked like a new booking.
    moved := moved or (new.status = 'booked' and old.status in ('cancelled', 'no_show'));
    if new.status <> old.status and paper then
      new.no_show_at := null;   -- the other times come from the paper log
    elsif new.status <> old.status then
      case new.status
        when 'cancelled'  then new.cancelled_at := now();
        when 'no_show'    then new.no_show_at   := now();
        when 'completed'  then new.completed_at := now();
        when 'checked_in' then
          if new.appointment_date <> private.rhu_today() then
            raise exception 'Check-in is only possible on the appointment date' using errcode = 'check_violation';
          end if;
          new.checked_in_at := now(); new.checked_in_by := (select auth.uid());
        when 'booked' then new.checked_in_at := null; new.checked_in_by := null; new.cancelled_at := null; new.no_show_at := null;
      end case;
    end if;
    if not moved then new.starts_at := old.starts_at; end if;
    new.slot_position := old.slot_position; new.booked_turn_at := old.booked_turn_at;
    if coalesce(current_setting('intakequeue.refreshing', true), '') <> '1' then
      new.expected_at := old.expected_at; new.delay_message := old.delay_message;
    end if;
    new.queue_prefix := old.queue_prefix; new.queue_number := old.queue_number; new.queue_label := old.queue_label;
  end if;

  new.is_urgent := exists (select 1 from public.visit_purposes where purpose_code = new.purpose_code and is_urgent)
                or exists (select 1 from public.services where service_id = new.service_id and is_urgent);
  if moved then
    -- The row lock makes simultaneous bookings of one slot take turns.
    select sl.starts_at, sl.ends_at, sl.online_capacity, sl.is_active as slot_active, sc.service_id, sc.weekday, sc.is_active as sched_active,
           sc.effective_from, sc.effective_to, sv.is_active as service_active, sv.is_online_bookable
      into s
      from public.schedule_slots sl
      join public.service_schedules sc on sc.id = sl.schedule_id
      join public.services sv on sv.service_id = sc.service_id
     where sl.id = new.slot_id for update of sl;
    if not found or s.service_id <> new.service_id or not (s.slot_active and s.sched_active and s.service_active)
       or s.weekday <> extract(isodow from new.appointment_date)
       or new.appointment_date < s.effective_from or new.appointment_date > coalesce(s.effective_to, 'infinity'::date)
       or (outside_caller and not s.is_online_bookable) then
      raise exception 'This service is not available in that slot' using errcode = 'check_violation';
    end if;
    if (new.appointment_date + s.starts_at) <= (now() at time zone 'Asia/Manila') then
      raise exception 'That time has already passed' using errcode = 'check_violation';
    end if;
    window_days := private.setting_int('booking_window_days');
    if window_days is not null and new.appointment_date > private.rhu_today() + window_days then
      raise exception 'That date is outside the booking window' using errcode = 'check_violation';
    end if;
    if exists (select 1 from public.calendar_exceptions x where x.exception_date = new.appointment_date
                and (x.service_id is null or x.service_id = new.service_id)
                and (x.exception_type <> 'special_hours' or s.starts_at < x.opens_at or s.ends_at > x.closes_at))
       or exists (select 1 from public.rhu_hours h where h.weekday = s.weekday and not h.is_open) then
      raise exception 'The RHU or the service is closed on that date' using errcode = 'check_violation';
    end if;
    select ov.is_open, ov.online_capacity into o from public.slot_overrides ov where ov.slot_id = new.slot_id and ov.slot_date = new.appointment_date;
    if found and not o.is_open then raise exception 'That time slot is closed on that date' using errcode = 'check_violation'; end if;
    -- Booking takes the first free place in the slot: already in line, with an estimated turn.
    cap := private.slot_places(new.slot_id, coalesce(o.online_capacity, s.online_capacity));
    select min(g) into new.slot_position from generate_series(1, cap) g
     where not exists (select 1 from public.appointments a where a.slot_id = new.slot_id and a.appointment_date = new.appointment_date
                        and a.slot_position = g and a.status in ('booked', 'checked_in', 'completed') and a.id is distinct from new.id);
    if new.slot_position is null then raise exception 'That time slot is full' using errcode = 'check_violation'; end if;
    new.starts_at := s.starts_at;
    new.booked_turn_at := (new.appointment_date + private.slot_turn(new.slot_id, new.slot_position, cap)) at time zone 'Asia/Manila';
    new.expected_at := new.booked_turn_at; new.delay_message := null;
    if tg_op = 'INSERT' or (new.appointment_date, new.service_id) is distinct from (old.appointment_date, old.service_id) then
      select queue_prefix into new.queue_prefix from public.services where service_id = new.service_id;
      new.queue_number := private.next_queue_number(new.appointment_date, new.queue_prefix);
      new.queue_label := private.queue_label(new.queue_prefix, new.queue_number);
    end if;
    if tg_op = 'UPDATE' then
      new.reschedule_count := old.reschedule_count + 1; new.needs_reschedule := false; new.needs_reschedule_reason := null;
    end if;
  end if;
  return new;
end $$;

-- 4. The screens book, move and cancel. Check-in, no-show and completion happen only inside the functions: there the
--    current user is the owner of the function, and it is 'authenticated' only when the app writes to the table itself.
create or replace function private.appointments_direct_write() returns trigger language plpgsql set search_path = '' as $$
begin
  if current_user = 'authenticated' and new.status <> old.status and not (old.status = 'booked' and new.status = 'cancelled')
     and not (old.status in ('cancelled', 'no_show') and new.status = 'booked') then
    raise exception 'Check-in, no-show and completion are done by the front desk functions' using errcode = 'insufficient_privilege';
  end if;
  return new;
end $$;
drop trigger if exists a_direct_write on public.appointments;
create trigger a_direct_write before update on public.appointments for each row execute function private.appointments_direct_write();
revoke update on public.appointments from authenticated;
grant update (slot_id, appointment_date, status, cancellation_reason) on public.appointments to authenticated;

-- 5. 'Please reschedule' follows the schedule both ways. Before, only a closed day, a closed slot or a schedule switched off
--    marked bookings, and nothing took the mark away when the RHU changed its mind.
create or replace function private.booking_problem(a public.appointments) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select x.reason from public.calendar_exceptions x where x.exception_date = a.appointment_date and (x.service_id is null or x.service_id = a.service_id)
        and (x.exception_type <> 'special_hours' or sl.starts_at < x.opens_at or sl.ends_at > x.closes_at) order by x.id limit 1),
    (select ov.reason from public.slot_overrides ov where ov.slot_id = a.slot_id and ov.slot_date = a.appointment_date and not ov.is_open),
    (select 'The RHU is closed on that day' from public.rhu_hours h where h.weekday = extract(isodow from a.appointment_date) and not h.is_open),
    case when not (sl.is_active and sc.is_active and sv.is_active) or sc.service_id <> a.service_id or sl.starts_at <> a.starts_at
           or sc.weekday <> extract(isodow from a.appointment_date) or a.appointment_date < sc.effective_from
           or a.appointment_date > coalesce(sc.effective_to, 'infinity'::date) then 'Schedule changed by the RHU' end,
    case when a.slot_position > coalesce((select ov.online_capacity from public.slot_overrides ov where ov.slot_id = a.slot_id and ov.slot_date = a.appointment_date),
                                         sl.online_capacity) then 'Fewer places in that time slot' end)
    from public.schedule_slots sl join public.service_schedules sc on sc.id = sl.schedule_id join public.services sv on sv.service_id = sc.service_id
   where sl.id = a.slot_id
$$;
create or replace function private.recheck_bookings() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  -- 'Delayed past closing time' belongs to refresh_delays; a closed day or slot is the stronger reason.
  update public.appointments a set needs_reschedule = c.problem is not null, needs_reschedule_reason = c.problem
    from (select x.id, private.booking_problem(x) as problem from public.appointments x
           where x.status = 'booked' and x.appointment_date >= private.rhu_today()) c
   where c.id = a.id and a.needs_reschedule_reason is distinct from c.problem
     and (c.problem is not null or a.needs_reschedule_reason is distinct from 'Delayed past closing time');
  return null;
end $$;
do $$
declare t text;
begin
  foreach t in array array['calendar_exceptions', 'slot_overrides', 'schedule_slots', 'service_schedules', 'services', 'rhu_hours'] loop
    execute format('drop trigger if exists flag_bookings on public.%I', t);
    execute format('drop trigger if exists recheck_bookings on public.%I', t);
    execute format('create trigger recheck_bookings after insert or update or delete on public.%I for each statement execute function private.recheck_bookings()', t);
  end loop;
end $$;
drop function if exists private.flag_bookings_on_exception(), private.flag_bookings_on_override(), private.flag_bookings_on_schedule();

-- Visits ------------------------------------------------------------------------------------------
-- 6. A booking made under a linked record opens the visit under the record that is kept.
-- 7. A patient seen on paper in the morning who comes back the same day gets a queue number then.
create or replace function private.visits_before_write() returns trigger language plpgsql security definer set search_path = '' as $$
declare p record; a public.appointments;
begin
  if tg_op = 'INSERT' then
    select birthdate, sex, barangay_psgc10 into p from public.patients where id = new.patient_id;
    new.sex := p.sex; new.barangay_psgc10 := p.barangay_psgc10;
    new.age_years := extract(year from age(new.visit_date, p.birthdate));
    if new.appointment_id is not null then
      select * into a from public.appointments where id = new.appointment_id;
      if private.kept_patient(a.patient_id) is distinct from private.kept_patient(new.patient_id)
         or a.appointment_date <> new.visit_date or a.status not in ('checked_in', 'completed') then
        raise exception 'The appointment must belong to this patient, be for this date and be checked in' using errcode = 'check_violation';
      end if;
      new.visit_source := case a.booking_channel when 'online' then 'online_appointment' else 'front_desk_appointment' end::public.visit_source;
    end if;
    new.queue_prefix := null; new.queue_number := null; new.queue_label := null;
    if not new.is_emergency and new.outage_id is null then
      if new.visit_date <> private.rhu_today() then raise exception 'A queue number is only issued for today' using errcode = 'check_violation'; end if;
      if a.queue_number is not null then
        new.queue_prefix := a.queue_prefix; new.queue_number := a.queue_number;   -- reserved at booking
      else
        select queue_prefix into new.queue_prefix from public.services where service_id = new.initial_service_id;
        new.queue_number := private.next_queue_number(new.visit_date, new.queue_prefix);
      end if;
      new.queue_label := private.queue_label(new.queue_prefix, new.queue_number);
    end if;
  elsif ((new.patient_id, new.visit_date, new.appointment_id) is distinct from (old.patient_id, old.visit_date, old.appointment_id)
         or (old.queue_number is not null
             and (new.queue_prefix, new.queue_number, new.queue_label) is distinct from (old.queue_prefix, old.queue_number, old.queue_label)))
        and (select auth.uid()) is not null and not private.has_role('admin') then
    raise exception 'The patient, date and queue number of a visit cannot change' using errcode = 'check_violation';
  end if;
  if new.is_priority and (tg_op = 'INSERT' or not old.is_priority) then
    new.priority_confirmed_by := coalesce((select auth.uid()), new.priority_confirmed_by); new.priority_confirmed_at := now();
  end if;
  if tg_op = 'UPDATE' and new.status <> old.status then
    if new.status = 'completed' then new.completed_at := coalesce(new.completed_at, now());
    elsif new.status = 'active' then new.completed_at := null; new.closed_at := null;
    else new.closed_at := coalesce(new.closed_at, now()); end if;
  end if;
  return new;
end $$;

-- 8. Which bookings follow the visit: its own, and any other booking of the same person checked in today for a regular visit.
--    An emergency never completes the booking of the regular visit, and the other way around.
-- 9. A visit closed by a referral also ends the delay its emergency caused.
create or replace function private.visits_after_update() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.is_priority <> old.is_priority then
    update public.public_queue_board b
       set is_priority = new.is_priority, sort_key = case when new.is_priority then 0 else 1e11 end + extract(epoch from q.line_at), updated_at = now()
      from public.queue_entries q where q.id = b.queue_entry_id and q.visit_id = new.id;
  end if;
  -- The appointment follows its visit; health staff cannot edit appointments themselves.
  -- Left and incomplete stay 'checked in': the patient did come.
  if new.status <> old.status and new.status in ('completed', 'referred', 'cancelled') then
    update public.appointments a set status = case when new.status = 'cancelled' then 'cancelled' else 'completed' end::public.appointment_status,
           cancellation_reason = case when new.status = 'cancelled' then coalesce(new.closing_reason, 'The visit was cancelled') end
     where a.status = 'checked_in' and a.appointment_date = new.visit_date
       and (a.id = new.appointment_id
         or (not new.is_emergency and a.patient_id in (select private.same_person(new.patient_id))
             and not exists (select 1 from public.visits o where o.appointment_id = a.id and o.id <> new.id)));
  end if;
  if old.status = 'active' and new.status <> 'active' then
    update public.service_disruptions set ended_at = now() where visit_id = new.id and ended_at is null;
    if found then perform private.refresh_delays(private.rhu_today()); end if;
  end if;
  return null;
end $$;

-- 10. The same service asked for again: still open = say the number the patient already has; done or cancelled = open it again.
--     Before, a patient who came back the same day for the same service could not be registered at all.
create or replace function private.add_route(p_visit_id bigint, p_service_id text) returns void
language plpgsql security definer set search_path = '' as $$
declare vs public.visit_services; label text;
begin
  if not exists (select 1 from public.services where service_id = p_service_id and is_active) then
    raise exception 'This service is not available' using errcode = 'check_violation';
  end if;
  if not exists (select 1 from public.service_stations where service_id = p_service_id) then
    raise exception 'This service has no station route yet' using errcode = 'check_violation';
  end if;
  select * into vs from public.visit_services where visit_id = p_visit_id and service_id = p_service_id for update;
  if vs.status = 'requested' and exists (select 1 from public.queue_entries where visit_id = p_visit_id
       and status in ('pending', 'waiting', 'called', 'in_service', 'skipped')) then
    select queue_label into label from public.visits where id = p_visit_id;
    raise exception 'This patient is already registered for this service today. Their queue number is %.', label using errcode = 'check_violation';
  elsif vs.id is not null then
    update public.visit_services set status = 'requested', completed_at = null where id = vs.id;
  else
    insert into public.visit_services (visit_id, service_id, sequence)
    select p_visit_id, p_service_id, coalesce(max(sequence), 0) + 1 from public.visit_services where visit_id = p_visit_id
    returning * into vs;
  end if;
  insert into public.queue_entries (visit_id, visit_service_id, station_id, step_order)
  select p_visit_id, vs.id, r.station_id, r.step_order
    from public.service_stations r join public.stations st on st.station_id = r.station_id and st.is_active
   where r.service_id = p_service_id and not exists (
     select 1 from public.queue_entries q where q.visit_id = p_visit_id and q.station_id = r.station_id
        and (q.status in ('pending', 'waiting', 'called', 'in_service', 'skipped')
             or (q.status = 'completed' and st.station_kind in ('vital_signs', 'assessment'))));
end $$;

create or replace function private.open_visit(p_patient_id bigint, p_service_id text, p_appointment_id bigint, p_priority_group text, p_visit_type public.visit_type, p_reason text, p_purpose text)
returns public.visits language plpgsql security definer set search_path = '' as $$
declare v public.visits; is_new boolean := false; due timestamptz; person bigint[]; pfx text; num integer;
begin
  -- The lock makes two desks registering the same patient take turns.
  perform 1 from public.patients where id = p_patient_id and archived_at is null and merged_into_patient_id is null for update;
  if not found then raise exception 'Patient record not found or archived' using errcode = 'no_data_found'; end if;
  person := array(select private.same_person(p_patient_id));
  if not exists (select 1 from public.patient_consents where patient_id = any (person) and consent_type = 'data_privacy' and is_granted and withdrawn_at is null) then
    raise exception 'Record the data privacy consent first' using errcode = 'check_violation';
  end if;
  select * into v from public.visits where patient_id = any (person) and visit_date = private.rhu_today() and not is_emergency and status <> 'cancelled'
   order by id limit 1 for update;
  if found then
    if v.queue_number is null then   -- seen on paper earlier today: back in the system with a number
      select a.queue_prefix, a.queue_number into pfx, num from public.appointments a where a.id = p_appointment_id;
      if num is null then
        select s.queue_prefix into pfx from public.services s where s.service_id = p_service_id;
        num := private.next_queue_number(v.visit_date, pfx);
      end if;
      update public.visits set queue_prefix = pfx, queue_number = num, queue_label = private.queue_label(pfx, num) where id = v.id;
    end if;
    if v.status <> 'active' then
      update public.visits set status = 'active', reopened_at = now(), closing_reason = null where id = v.id;
    end if;
  else
    insert into public.visits (patient_id, appointment_id, initial_service_id, visit_source, visit_type, reason_for_consultation, purpose_code)
    values (p_patient_id, p_appointment_id, p_service_id, 'walk_in', p_visit_type, p_reason, p_purpose) returning * into v;
    is_new := true;
  end if;
  perform private.add_route(v.id, p_service_id);
  if p_priority_group is not null then perform private.set_priority(v.id, p_priority_group); end if;
  if not private.activate_next_step(v.id) then
    raise exception 'No station is left for this service' using errcode = 'check_violation';
  end if;
  -- A booked patient who arrives on time keeps the place booked; a late one joins when they arrive.
  if is_new and p_appointment_id is not null then
    select expected_at into due from public.appointments where id = p_appointment_id;
    if now() <= due + make_interval(mins => coalesce(private.setting_int('late_grace_minutes'), 0)) then
      update public.queue_entries set line_at = due where visit_id = v.id and status = 'waiting';
    end if;
  end if;
  select * into v from public.visits where id = v.id;
  return v;
end $$;

create or replace function private.check_in_appointment(p_appointment_id bigint, p_priority_group text default null) returns public.visits
language plpgsql security definer set search_path = '' as $$
declare a public.appointments; cutoff integer := private.setting_int('no_show_cutoff_minutes');
begin
  perform private.require_desk();
  perform private.refresh_delays(private.rhu_today());
  select * into a from public.appointments where id = p_appointment_id for update;
  if not found or a.status <> 'booked' or a.appointment_date <> private.rhu_today() then
    raise exception 'This booking is not for today or is no longer booked; serve as walk-in' using errcode = 'check_violation';
  end if;
  if cutoff is not null and (now() at time zone 'Asia/Manila') > a.expected_at at time zone 'Asia/Manila' + make_interval(mins => cutoff) then
    raise exception 'Past the no-show cutoff; mark as no-show and serve as walk-in' using errcode = 'check_violation';
  end if;
  update public.appointments set status = 'checked_in' where id = a.id;
  return private.open_visit(private.kept_patient(a.patient_id), a.service_id, a.id, p_priority_group, a.visit_type, a.reason_for_consultation, a.purpose_code);
end $$;

-- 11. Walk-ins follow the RHU opening days, like bookings.
create or replace function private.register_walk_in(p_patient_id bigint, p_service_id text, p_priority_group text default null,
  p_visit_type public.visit_type default null, p_reason text default null, p_purpose_code text default null) returns public.visits
language plpgsql security definer set search_path = '' as $$
declare cap integer; used integer;
begin
  perform private.require_desk();
  -- The service row lock keeps two desks from both taking the last walk-in place.
  perform 1 from public.services where service_id = p_service_id and is_active for update;
  if not found then raise exception 'This service is not available' using errcode = 'check_violation'; end if;
  if exists (select 1 from public.rhu_hours h where h.weekday = extract(isodow from private.rhu_today()) and not h.is_open) then
    raise exception 'The RHU is closed today' using errcode = 'check_violation';
  end if;
  select sum(walk_in_capacity) into cap from public.service_schedules
   where service_id = p_service_id and is_active and weekday = extract(isodow from private.rhu_today())
     and private.rhu_today() between effective_from and coalesce(effective_to, 'infinity'::date);
  if cap is null or exists (select 1 from public.calendar_exceptions x where x.exception_date = private.rhu_today()
       and (x.service_id is null or x.service_id = p_service_id) and x.exception_type <> 'special_hours') then
    raise exception 'This service is not offered today' using errcode = 'check_violation';
  end if;
  select count(*) into used from public.visits where visit_date = private.rhu_today() and initial_service_id = p_service_id
     and visit_source = 'walk_in' and not is_emergency and status <> 'cancelled';
  if used >= cap and not exists (select 1 from public.visits where patient_id in (select private.same_person(p_patient_id))
       and visit_date = private.rhu_today() and not is_emergency and status <> 'cancelled') then
    raise exception 'The walk-in limit for today is reached' using errcode = 'check_violation';
  end if;
  return private.open_visit(p_patient_id, p_service_id, null, p_priority_group, p_visit_type, p_reason, p_purpose_code);
end $$;

-- 12. An emergency and a paper visit never wait in line, but their stations are listed as 'not needed', so the health staff
--     of those stations can open the visit and record the vital signs or the diagnosis category.
create or replace function private.add_steps_outside_queue(p_visit_id bigint, p_visit_service_id bigint, p_service_id text, p_station_id text, p_reason text) returns void
language sql security definer set search_path = '' as $$
  insert into public.queue_entries (visit_id, visit_service_id, station_id, step_order, status, status_reason, closed_at)
  select p_visit_id, p_visit_service_id, x.station_id, min(x.step_order), 'not_needed', p_reason, now()
    from (select r.station_id, r.step_order from public.service_stations r where r.service_id = p_service_id
          union all select s.station_id, s.step_order from public.stations s where s.station_id = p_station_id) x
   group by x.station_id
$$;

create or replace function private.record_emergency(p_patient_id bigint, p_service_id text, p_station_id text default null, p_expected_minutes integer default null,
  p_arrived_at timestamptz default now()) returns public.visits
language plpgsql security definer set search_path = '' as $$
declare v public.visits; a public.appointments; vs bigint; person bigint[];
begin
  if not private.is_staff() then raise exception 'Staff only' using errcode = 'insufficient_privilege'; end if;
  -- No consent is asked in an emergency (RA 10173 Sec. 13: to protect life and health), but the record must be an open one.
  if not exists (select 1 from public.patients where id = p_patient_id and archived_at is null and merged_into_patient_id is null) then
    raise exception 'Patient record not found or archived' using errcode = 'no_data_found';
  end if;
  if p_arrived_at > now() or (p_arrived_at at time zone 'Asia/Manila')::date <> private.rhu_today() then
    raise exception 'The arrival time must be earlier today' using errcode = 'check_violation';
  end if;
  person := array(select private.same_person(p_patient_id));
  -- An urgent booking the patient was told not to wait for is used now, so it does not end up as a no-show.
  select * into a from public.appointments where patient_id = any (person) and service_id = p_service_id and is_urgent and status = 'booked'
     and appointment_date = private.rhu_today() order by expected_at limit 1 for update;
  if found then update public.appointments set status = 'checked_in' where id = a.id; end if;
  update public.appointments set status = 'cancelled', cancellation_reason = 'Came at once as an urgent case'
   where patient_id = any (person) and service_id = p_service_id and is_urgent and status = 'booked' and appointment_date > private.rhu_today();
  insert into public.visits (patient_id, appointment_id, initial_service_id, visit_source, is_emergency, arrived_at, purpose_code, reason_for_consultation)
  values (p_patient_id, a.id, p_service_id, 'walk_in', true, p_arrived_at, a.purpose_code, a.reason_for_consultation) returning * into v;
  insert into public.visit_services (visit_id, service_id) values (v.id, p_service_id) returning id into vs;
  perform private.add_steps_outside_queue(v.id, vs, p_service_id, p_station_id, 'Emergency, served outside the queue');
  -- Staff are busy with the emergency: the line behind it is delayed until the emergency visit is closed.
  if p_expected_minutes is not null then
    insert into public.service_disruptions (kind, station_id, blocks_calls, expected_end_at, public_message, visit_id)
    values ('emergency', p_station_id, false, now() + make_interval(mins => p_expected_minutes), 'An emergency is being attended. Times may move.', v.id);
    perform private.refresh_delays(private.rhu_today());
  end if;
  return v;
end $$;

-- 13. A paper visit: same checks as a normal entry, its times must make sense, and the patient's booking of that day and
--     service is used, so a patient who came during the outage is not counted as a no-show.
create or replace function private.encode_outage_visit(p_patient_id bigint, p_service_id text, p_outage_id bigint, p_visit_date date, p_paper_queue_no text,
  p_arrived_at timestamptz, p_completed_at timestamptz default null) returns public.visits
language plpgsql security definer set search_path = '' as $$
declare v public.visits; a public.appointments; vs bigint; person bigint[];
begin
  perform private.require_desk();
  if p_visit_date > private.rhu_today() then raise exception 'The visit date is in the future' using errcode = 'check_violation'; end if;
  perform 1 from public.patients where id = p_patient_id and archived_at is null and merged_into_patient_id is null for update;
  if not found then raise exception 'Patient record not found or archived' using errcode = 'no_data_found'; end if;
  person := array(select private.same_person(p_patient_id));
  if not exists (select 1 from public.patient_consents where patient_id = any (person) and consent_type = 'data_privacy' and is_granted and withdrawn_at is null) then
    raise exception 'Record the data privacy consent first' using errcode = 'check_violation';
  end if;
  if not exists (select 1 from public.system_outages o where o.id = p_outage_id
       and p_visit_date between (o.started_at at time zone 'Asia/Manila')::date and (coalesce(o.ended_at, now()) at time zone 'Asia/Manila')::date) then
    raise exception 'The visit date is not a day of that outage' using errcode = 'check_violation';
  end if;
  if (p_arrived_at at time zone 'Asia/Manila')::date <> p_visit_date or p_arrived_at > now() then
    raise exception 'The time in must be on the visit date and not in the future' using errcode = 'check_violation';
  end if;
  if p_completed_at <= p_arrived_at or p_completed_at > now() then
    raise exception 'The time done must be after the time in and not in the future' using errcode = 'check_violation';
  end if;
  select * into v from public.visits where patient_id = any (person) and visit_date = p_visit_date and not is_emergency and status <> 'cancelled' limit 1;
  if found then
    raise exception 'This patient already has a visit on that day (%). Check the paper log for a repeated line.',
      coalesce('queue number ' || v.queue_label, 'paper number ' || v.paper_queue_no) using errcode = 'check_violation';
  end if;
  select * into a from public.appointments where patient_id = any (person) and service_id = p_service_id and appointment_date = p_visit_date
     and status in ('booked', 'no_show') order by status, id limit 1 for update;
  if found then
    perform set_config('intakequeue.paper', '1', true);
    update public.appointments set status = case when p_completed_at is null then 'checked_in' else 'completed' end::public.appointment_status,
           checked_in_at = p_arrived_at, checked_in_by = (select auth.uid()), completed_at = p_completed_at where id = a.id;
    perform set_config('intakequeue.paper', '', true);
  end if;
  insert into public.visits (patient_id, appointment_id, initial_service_id, visit_source, outage_id, visit_date, paper_queue_no, arrived_at, completed_at, status, closed_at)
  values (p_patient_id, a.id, p_service_id, 'walk_in', p_outage_id, p_visit_date, p_paper_queue_no, p_arrived_at, p_completed_at,
          case when p_completed_at is null then 'incomplete' else 'completed' end::public.visit_status,
          case when p_completed_at is null then now() end) returning * into v;
  insert into public.visit_services (visit_id, service_id, status, completed_at)
  values (v.id, p_service_id, case when p_completed_at is null then 'requested' else 'completed' end::public.visit_service_status, p_completed_at) returning id into vs;
  perform private.add_steps_outside_queue(v.id, vs, p_service_id, null, 'Served on paper during an outage');
  return v;
end $$;

-- 14. Closing a visit, in one place. A service still counts as availed when only an optional station (Pharmacy) was left:
--     before, a patient who was consulted and went home without passing the Pharmacy disappeared from the barangay map.
create or replace function private.service_given(vs public.visit_services) returns boolean
language sql stable security definer set search_path = '' as $$
  with needed as (
    select r.station_id, st.station_kind from public.service_stations r join public.stations st on st.station_id = r.station_id and st.is_active
     where r.service_id = vs.service_id and not r.is_optional)
  select exists (select 1 from needed) and not exists (
    select 1 from needed n where not exists (
      select 1 from public.queue_entries q where q.visit_id = vs.visit_id and q.station_id = n.station_id and q.status = 'completed'
         and (n.station_kind in ('vital_signs', 'assessment') or q.completed_at >= vs.created_at)))
$$;
create or replace function private.end_visit(p_visit_id bigint, p_status public.visit_status, p_reason text) returns public.visits
language plpgsql security definer set search_path = '' as $$
declare v public.visits;
begin
  update public.visit_services s set status = c.result, completed_at = case when c.result = 'completed' then now() end
    from (select x.id, case when p_status = 'completed' or (p_status in ('left', 'incomplete') and private.service_given(x))
                            then 'completed' else 'cancelled' end::public.visit_service_status as result
            from public.visit_services x where x.visit_id = p_visit_id and x.status = 'requested') c
   where s.id = c.id;
  update public.queue_entries set status_reason = p_reason,
         status = case when p_status = 'incomplete' and status <> 'in_service' then 'not_served' else 'cancelled' end::public.queue_status
   where visit_id = p_visit_id and status in ('pending', 'waiting', 'called', 'skipped', 'in_service');
  update public.visits set status = p_status, closing_reason = p_reason where id = p_visit_id returning * into v;
  return v;
end $$;

create or replace function private.close_visit(p_visit_id bigint, p_status public.visit_status, p_reason text) returns public.visits
language plpgsql security definer set search_path = '' as $$
declare v public.visits;
begin
  if not private.has_role('front_desk', 'admin') and not private.can_access_visit(p_visit_id) then
    raise exception 'Not allowed for this visit' using errcode = 'insufficient_privilege';
  end if;
  perform private.require_reason(p_reason);
  select * into v from public.visits where id = p_visit_id for update;
  if v.status is distinct from 'active' or p_status not in ('left', 'incomplete', 'cancelled', 'completed') or (p_status = 'completed' and not v.is_emergency) then
    raise exception 'This visit cannot be closed that way' using errcode = 'check_violation';
  end if;
  return private.end_visit(p_visit_id, p_status, p_reason);
end $$;

-- 15. A step is put back in line only while its visit is of today and not closed. Before, reopening a step of a closed visit
--     showed a number on the display that nobody could call.
create or replace function private.reopen_step(p_entry_id bigint, p_reason text) returns public.queue_entries
language plpgsql security definer set search_path = '' as $$
declare e public.queue_entries; v public.visits;
begin
  perform private.require_reason(p_reason);
  e := private.lock_entry(p_entry_id);
  if e.status not in ('completed', 'transferred') then raise exception 'Only a completed or transferred step can be reopened' using errcode = 'check_violation'; end if;
  if not private.has_role('admin') and e.served_by is not null and e.served_by <> (select auth.uid()) then
    raise exception 'Another person''s entry is corrected by the admin' using errcode = 'insufficient_privilege';
  end if;
  select * into v from public.visits where id = e.visit_id for update;
  if v.visit_date <> private.rhu_today() then
    raise exception 'A visit of an earlier day cannot be put back in line' using errcode = 'check_violation';
  end if;
  if v.status not in ('active', 'completed') then
    raise exception 'This visit is closed. Register the patient again at the front desk.' using errcode = 'check_violation';
  end if;
  if exists (select 1 from public.queue_entries where visit_id = e.visit_id and status in ('called', 'in_service')) then
    raise exception 'The next station already called this patient' using errcode = 'check_violation';
  end if;
  -- Only a step added by the transfer is cancelled; a step of the route waits for its turn again.
  if e.transferred_to_entry_id is not null then
    update public.queue_entries q set status = 'cancelled', status_reason = p_reason where q.id = e.transferred_to_entry_id and q.status = 'waiting'
       and not exists (select 1 from public.queue_events x where x.queue_entry_id = q.id and x.from_status = 'pending');
  end if;
  update public.queue_entries set status = 'pending' where visit_id = e.visit_id and status = 'waiting';
  if v.status = 'completed' then
    update public.visit_services set status = 'requested', completed_at = null where visit_id = e.visit_id and status = 'completed';
    update public.visits set status = 'active' where id = e.visit_id;
  end if;
  update public.queue_entries set status = 'waiting', queued_at = coalesce(original_queued_at, now()), status_reason = p_reason, transferred_to_entry_id = null
   where id = e.id returning * into e;
  return e;
end $$;

-- 16. A visit without a queue number (an emergency) has no line to add a service to.
create or replace function private.add_visit_service(p_visit_id bigint, p_service_id text) returns public.visits
language plpgsql security definer set search_path = '' as $$
declare v public.visits;
begin
  if not private.has_role('front_desk', 'admin') and not private.can_access_visit(p_visit_id) then
    raise exception 'Not allowed for this visit' using errcode = 'insufficient_privilege';
  end if;
  select * into v from public.visits where id = p_visit_id for update;
  if v.status is distinct from 'active' or v.visit_date <> private.rhu_today() then
    raise exception 'A service can only be added to an active visit today' using errcode = 'check_violation';
  end if;
  if v.queue_label is null then
    raise exception 'This visit has no queue number. Register the patient as a walk-in for another service.' using errcode = 'check_violation';
  end if;
  perform private.add_route(p_visit_id, p_service_id);
  perform private.activate_next_step(p_visit_id);
  return v;
end $$;

-- 17. Health staff extend or end a delay of their own station or of the whole RHU, as with starting one.
create or replace function private.update_disruption(p_id bigint, p_expected_minutes integer default null) returns public.service_disruptions
language plpgsql security definer set search_path = '' as $$
declare d public.service_disruptions;
begin
  if not private.is_staff() then raise exception 'Staff only' using errcode = 'insufficient_privilege'; end if;
  select * into d from public.service_disruptions where id = p_id and ended_at is null for update;
  if not found then raise exception 'This disruption is already over' using errcode = 'check_violation'; end if;
  if d.station_id is not null then perform private.require_station(d.station_id); end if;
  update public.service_disruptions set
    ended_at = case when p_expected_minutes is null then now() end,
    expected_end_at = case when p_expected_minutes is null then expected_end_at else now() + make_interval(mins => p_expected_minutes) end
   where id = p_id returning * into d;
  perform private.refresh_delays(private.rhu_today());
  return d;
end $$;

-- 18. A station is not switched off while today's patients still have to pass it.
create or replace function private.stations_before_update() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.is_active and not new.is_active and exists (
       select 1 from public.queue_entries q join public.visits v on v.id = q.visit_id
        where q.station_id = new.station_id and v.status = 'active' and v.visit_date = private.rhu_today()
          and q.status in ('pending', 'waiting', 'called', 'in_service', 'skipped')) then
    raise exception 'Patients still have to pass this station today. Switch it off after the day is closed.';
  end if;
  return new;
end $$;
drop trigger if exists stations_before_update on public.stations;
create trigger stations_before_update before update of is_active on public.stations for each row execute function private.stations_before_update();

-- Closing the day (flowchart Fig. 15) ----------------------------------------------------------------
-- 19. No-shows, in one place. Today: past the cutoff. An earlier day: everyone still booked.
--     A booking the RHU asked to move ('Please reschedule') is not a no-show.
create or replace function private.apply_no_shows(p_date date) returns integer
language plpgsql security definer set search_path = '' as $$
declare n integer; cutoff integer := private.setting_int('no_show_cutoff_minutes');
begin
  if p_date > private.rhu_today() or (p_date = private.rhu_today() and cutoff is null) then return 0; end if;
  perform private.refresh_delays(p_date);
  update public.appointments set status = 'no_show'
   where appointment_date = p_date and status = 'booked' and not needs_reschedule
     and (p_date < private.rhu_today() or now() > expected_at + make_interval(mins => cutoff));
  get diagnostics n = row_count;
  return n;
end $$;

create or replace function private.mark_no_shows(p_date date default private.rhu_today()) returns integer
language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_desk();
  if p_date > private.rhu_today() then raise exception 'That date has not come yet' using errcode = 'check_violation'; end if;
  return private.apply_no_shows(p_date);
end $$;

create or replace function private.close_day(p_date date default private.rhu_today()) returns integer
language plpgsql security definer set search_path = '' as $$
declare v record; n integer := 0;
begin
  perform private.require_desk();
  if p_date > private.rhu_today() then raise exception 'That date has not come yet' using errcode = 'check_violation'; end if;
  if exists (select 1 from public.queue_entries q join public.visits x on x.id = q.visit_id
              where x.visit_date = p_date and x.status = 'active' and q.status = 'in_service') then
    raise exception 'A patient is still being served' using errcode = 'check_violation';
  end if;
  for v in select id from public.visits where visit_date = p_date and status = 'active' and not is_emergency for update loop
    perform private.end_visit(v.id, 'incomplete', 'End of day');
    n := n + 1;
  end loop;
  update public.appointments set status = 'no_show' where appointment_date = p_date and status = 'booked' and not needs_reschedule;
  return n;
end $$;

-- 20. "Nothing stays open overnight": what the desk did not close is closed after midnight. An emergency counts as completed.
create or replace function private.close_earlier_days() returns integer
language plpgsql security definer set search_path = '' as $$
declare v record; n integer := 0;
begin
  update public.service_disruptions d set ended_at = private.disruption_end(d)
   where d.ended_at is null and (d.starts_at at time zone 'Asia/Manila')::date < private.rhu_today();
  for v in select id, is_emergency from public.visits where status = 'active' and visit_date < private.rhu_today() for update loop
    perform private.end_visit(v.id, case when v.is_emergency then 'completed' else 'incomplete' end::public.visit_status, 'Left open at the end of the day');
    n := n + 1;
  end loop;
  update public.appointments set status = 'no_show' where status = 'booked' and appointment_date < private.rhu_today() and not needs_reschedule;
  return n;
end $$;
create index if not exists visits_active_idx on public.visits (visit_date) where status = 'active';

-- 21. The scheduled check of the flowchart, run every few minutes by the job of migration 27 (pg_cron). It is not open to the app.
create or replace function private.scheduled_check() returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.close_earlier_days();
  perform private.refresh_delays(private.rhu_today());
  -- While the RHU works on paper nobody can be checked in, so nobody is marked absent.
  if not exists (select 1 from public.system_outages where ended_at is null and started_at <= now()) then
    perform private.apply_no_shows(private.rhu_today());
  end if;
end $$;

-- 22. One outage at a time is open.
create unique index if not exists system_outages_one_open on public.system_outages ((ended_at is null)) where ended_at is null;

-- Internal helpers stay internal ------------------------------------------------------------------
revoke execute on function private.kept_patient(bigint), private.same_person(bigint), private.setting_int(text), private.appointments_direct_write(),
  private.booking_problem(public.appointments), private.recheck_bookings(), private.add_steps_outside_queue(bigint, bigint, text, text, text),
  private.service_given(public.visit_services), private.end_visit(bigint, public.visit_status, text), private.stations_before_update(),
  private.apply_no_shows(date), private.close_earlier_days(), private.scheduled_check() from public, anon, authenticated;
grant execute on all functions in schema private to service_role;
notify pgrst, 'reload schema';
