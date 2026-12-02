-- 11 Integrity rules: enforced in the database so no screen can bypass them (flowchart 20.9).
-- Trigger functions live in the private schema and cannot be called through the API.

create function private.set_updated_at() returns trigger language plpgsql set search_path = '' as $$
begin new.updated_at := now(); return new; end $$;

-- recorded_by always equals the signed-in user; it cannot be forged or changed.
create function private.stamp_recorded_by() returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'INSERT' then new.recorded_by := coalesce((select auth.uid()), new.recorded_by);
  elsif (select auth.uid()) is not null then new.recorded_by := old.recorded_by; end if;
  return new;
end $$;

-- Clinical corrections need a new reason (flowchart 14.8).
create function private.require_correction_reason() returns trigger language plpgsql set search_path = '' as $$
begin
  if coalesce(btrim(new.correction_reason), '') = '' or new.correction_reason is not distinct from old.correction_reason then
    raise exception 'A correction reason is required to change this record' using errcode = 'check_violation';
  end if;
  return new;
end $$;

-- Audit: arguments are the primary key columns and whether the table is clinical.
create function private.write_audit() returns trigger language plpgsql security definer set search_path = '' as $$
declare
  o jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end;
  n jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
  r jsonb := coalesce(n, o);
  keys text; changed text[]; log_id bigint; pid bigint;
begin
  select string_agg(r ->> k, '|' order by ord) into keys from unnest(string_to_array(tg_argv[0], ',')) with ordinality t(k, ord);
  if tg_op = 'UPDATE' then
    select array_agg(e.key order by e.key) into changed from jsonb_each(n) e where e.value is distinct from (o -> e.key) and e.key <> 'updated_at';
    if changed is null then return null; end if;
  end if;
  pid := case
    when tg_table_name = 'patients' then case when tg_op <> 'DELETE' then (r ->> 'id')::bigint end
    when r ? 'patient_id' then (r ->> 'patient_id')::bigint
    when r ? 'visit_id' then (select v.patient_id from public.visits v where v.id = (r ->> 'visit_id')::bigint)
    when r ? 'appointment_id' then (select a.patient_id from public.appointments a where a.id = (r ->> 'appointment_id')::bigint)
    when r ? 'consultation_id' then (select v.patient_id from public.consultations x join public.visits v on v.id = x.visit_id where x.id = (r ->> 'consultation_id')::bigint)
    when r ? 'physical_exam_id' then (select v.patient_id from public.physical_exams x join public.visits v on v.id = x.visit_id where x.id = (r ->> 'physical_exam_id')::bigint)
  end;
  insert into public.audit_logs (actor_user_id, actor_role, action, table_name, record_id, changed_fields, reason, is_clinical, patient_id)
  values ((select auth.uid()), coalesce(private.staff_role()::text, case when (select auth.uid()) is null then 'system' else 'patient' end),
          lower(tg_op)::public.audit_action, tg_table_name, keys, changed,
          coalesce(r ->> 'correction_reason', r ->> 'status_reason'), tg_argv[1]::boolean, pid)
  returning id into log_id;
  insert into public.audit_log_values values (log_id, o, n);
  return null;
end $$;

-- Patients ---------------------------------------------------------------
create function private.patients_before_write() returns trigger language plpgsql security definer set search_path = '' as $$
declare outside_caller boolean := (select auth.uid()) is not null and not private.is_staff();
begin
  if new.birthdate > private.rhu_today() then
    raise exception 'Birthdate cannot be in the future' using errcode = 'check_violation';
  end if;
  if tg_op = 'INSERT' then
    new.patient_no := 'P-' || lpad(nextval('private.patient_no_seq')::text, 6, '0');
    if outside_caller then
      new.registration_channel := 'online';
      new.date_of_registration := private.rhu_today();
      new.relationship_to_holder := coalesce(new.relationship_to_holder, 'self');
      if num_nonnulls(new.merged_into_patient_id, new.anonymized_at, new.archived_at, new.konsulta_facility, new.konsulta_address, new.atc_code) > 0 then
        raise exception 'Staff-only field' using errcode = 'insufficient_privilege';
      end if;
    end if;
  else
    if new.patient_no <> old.patient_no then
      raise exception 'The patient number is permanent' using errcode = 'insufficient_privilege';
    end if;
    if outside_caller and (
      (new.first_name, new.middle_name, new.last_name, new.suffix, new.birthdate, new.sex, new.account_user_id, new.relationship_to_holder,
       new.konsulta_facility, new.konsulta_address, new.atc_code, new.date_of_registration, new.registration_channel,
       new.merged_into_patient_id, new.anonymized_at, new.archived_at)
      is distinct from
      (old.first_name, old.middle_name, old.last_name, old.suffix, old.birthdate, old.sex, old.account_user_id, old.relationship_to_holder,
       old.konsulta_facility, old.konsulta_address, old.atc_code, old.date_of_registration, old.registration_channel,
       old.merged_into_patient_id, old.anonymized_at, old.archived_at)) then
      raise exception 'Name, birthdate, sex and record fields are corrected at the front desk' using errcode = 'insufficient_privilege';
    end if;
    if (new.merged_into_patient_id, new.anonymized_at, new.archived_at) is distinct from (old.merged_into_patient_id, old.anonymized_at, old.archived_at)
       and (select auth.uid()) is not null and not private.has_role('admin') then
      raise exception 'Only an admin may link, archive or anonymize a record' using errcode = 'insufficient_privilege';
    end if;
  end if;
  -- A minor needs a guardian (flowchart 2.13-2.14).
  if new.anonymized_at is null and new.birthdate > (private.rhu_today() - interval '18 years')::date
     and ((new.guardian_name is null and not new.missing_fields ? 'guardian_name')
       or (new.guardian_contact_number is null and not new.missing_fields ? 'guardian_contact_number')) then
    raise exception 'A parent or guardian name and contact number is required for patients below 18' using errcode = 'check_violation';
  end if;
  return new;
end $$;
create trigger patients_before_write before insert or update on public.patients for each row execute function private.patients_before_write();

create function private.patients_after_write() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.anonymized_at is null then
    insert into public.patient_duplicate_flags (patient_id, possible_match_id)
    select new.id, p.id from public.patients p
    where p.id <> new.id and lower(p.last_name) = lower(new.last_name) and lower(p.first_name) = lower(new.first_name)
      and p.birthdate = new.birthdate and p.merged_into_patient_id is null and p.anonymized_at is null
    on conflict do nothing;
  end if;
  -- A barangay correction moves today's visit on the map (flowchart 14.10); earlier visits keep where the patient lived then.
  if tg_op = 'UPDATE' and new.barangay_psgc10 is distinct from old.barangay_psgc10 then
    update public.visits set barangay_psgc10 = new.barangay_psgc10 where patient_id = new.id and visit_date = private.rhu_today();
  end if;
  return null;
end $$;
create trigger patients_after_write after insert or update on public.patients for each row execute function private.patients_after_write();

-- Appointments -----------------------------------------------------------
-- The upsert locks the counter row, so two people never get the same number.
create function private.next_queue_number(p_date date, p_prefix text) returns integer
language sql security definer set search_path = '' as $$
  insert into private.queue_counters as c (visit_date, queue_prefix, last_number) values (p_date, p_prefix, 1)
  on conflict (visit_date, queue_prefix) do update set last_number = c.last_number + 1 returning c.last_number
$$;
create function private.queue_label(p_prefix text, p_number integer) returns text
language sql immutable set search_path = '' as $$ select p_prefix || '-' || lpad(p_number::text, greatest(3, length(p_number::text)), '0') $$;

-- Minutes one patient of this service takes at this station: real average of the last 30 days once there are
-- 10 completed services, otherwise the configured minutes. Null when nothing is known.
create function private.step_minutes(p_service_id text, p_station_id text) returns numeric
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select case when count(*) >= 10 then avg(extract(epoch from q.completed_at - q.service_started_at) / 60) end
       from public.queue_entries q join public.visit_services vs on vs.id = q.visit_service_id
      where vs.service_id = p_service_id and q.station_id = p_station_id and q.status = 'completed'
        and q.completed_at > now() - interval '30 days' and not exists (select 1 from public.visits v where v.id = q.visit_id and v.outage_id is not null)),
    (select expected_minutes from public.service_stations where service_id = p_service_id and station_id = p_station_id),
    (select expected_service_minutes from public.stations where station_id = p_station_id))
$$;
-- Minutes between two patients of one service: its slowest station sets the pace.
create function private.service_interval(p_service_id text) returns numeric
language sql stable security definer set search_path = '' as $$
  select max(private.step_minutes(r.service_id, r.station_id) / s.servers)
    from public.service_stations r join public.stations s using (station_id) where r.service_id = p_service_id
$$;
-- Places in a slot: the configured capacity, or fewer when the service takes too long to fit that many.
create function private.slot_places(p_slot_id bigint, p_capacity integer) returns integer
language sql stable security definer set search_path = '' as $$
  select least(p_capacity, case when private.service_interval(sc.service_id) is null then p_capacity else greatest(1, floor(extract(epoch from sl.ends_at - sl.starts_at) / 60 / private.service_interval(sc.service_id))::integer) end)
    from public.schedule_slots sl join public.service_schedules sc on sc.id = sl.schedule_id where sl.id = p_slot_id
$$;
create function private.slot_turn(p_slot_id bigint, p_position integer, p_places integer) returns interval
language sql stable security definer set search_path = '' as $$
  select (sl.starts_at - time '00:00') + (p_position - 1) * coalesce(make_interval(secs => (private.service_interval(sc.service_id) * 60)::double precision), (sl.ends_at - sl.starts_at) / p_places)
    from public.schedule_slots sl join public.service_schedules sc on sc.id = sl.schedule_id where sl.id = p_slot_id
$$;

create function private.appointments_before_write() returns trigger language plpgsql security definer set search_path = '' as $$
declare
  outside_caller boolean := (select auth.uid()) is not null and not private.is_staff() and pg_trigger_depth() = 1;
  s record; o record; cap integer; n integer; window_days integer; moved boolean;
begin
  if tg_op = 'INSERT' then
    new.reference_no := 'IQ-' || lpad(nextval('private.reference_no_seq')::text, 6, '0');
    new.booking_channel := case when outside_caller then 'online'
                                when (select auth.uid()) is null then new.booking_channel
                                else 'front_desk' end::public.booking_channel;
    new.needs_reschedule := false; new.needs_reschedule_reason := null; new.reschedule_count := 0;
    new.checked_in_at := null; new.checked_in_by := null; new.cancelled_at := null; new.no_show_at := null; new.completed_at := null;
    if outside_caller and new.purpose_code is null then raise exception 'Choose the purpose of the visit' using errcode = 'check_violation'; end if;
    if new.status <> 'booked' then raise exception 'A new appointment starts as booked' using errcode = 'check_violation'; end if;
    if not exists (select 1 from public.patient_consents where patient_id = new.patient_id and consent_type = 'data_privacy' and is_granted and withdrawn_at is null) then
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
      or (old.status in ('no_show', 'cancelled') and new.status = 'booked')) then
      raise exception 'Invalid appointment status change: % to %', old.status, new.status using errcode = 'check_violation';
    end if;
    -- Reopening a closed booking takes a slot again, so it is checked like a new booking.
    moved := moved or (new.status = 'booked' and old.status in ('cancelled', 'no_show'));
    if new.status <> old.status then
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
    select (setting_value #>> '{}')::integer into window_days from public.system_settings where setting_key = 'booking_window_days';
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
create trigger appointments_before_write before insert or update on public.appointments for each row execute function private.appointments_before_write();

-- Visits -----------------------------------------------------------------
create function private.visits_before_write() returns trigger language plpgsql security definer set search_path = '' as $$
declare p record; a public.appointments;
begin
  if tg_op = 'INSERT' then
    select birthdate, sex, barangay_psgc10 into p from public.patients where id = new.patient_id;
    new.sex := p.sex; new.barangay_psgc10 := p.barangay_psgc10;
    new.age_years := extract(year from age(new.visit_date, p.birthdate));
    if new.appointment_id is not null then
      select * into a from public.appointments where id = new.appointment_id;
      if a.patient_id is distinct from new.patient_id or a.appointment_date <> new.visit_date or a.status not in ('checked_in', 'completed') then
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
  elsif (new.patient_id, new.visit_date, new.queue_prefix, new.queue_number, new.queue_label, new.appointment_id)
        is distinct from (old.patient_id, old.visit_date, old.queue_prefix, old.queue_number, old.queue_label, old.appointment_id)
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
create trigger visits_before_write before insert or update on public.visits for each row execute function private.visits_before_write();

-- Queue entries ----------------------------------------------------------
create function private.queue_entries_before_write() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    if new.status not in ('pending', 'waiting') and not exists (
         select 1 from public.visits v where v.id = new.visit_id and (v.outage_id is not null or v.is_emergency)) then
      raise exception 'A station step starts as pending or waiting' using errcode = 'check_violation';
    end if;
    if new.status = 'waiting' then new.queued_at := coalesce(new.queued_at, now()); new.original_queued_at := new.queued_at; new.line_at := coalesce(new.line_at, new.queued_at); end if;
    return new;
  end if;
  if (new.visit_id, new.station_id) is distinct from (old.visit_id, old.station_id) then
    raise exception 'A step cannot move; transfer it instead' using errcode = 'check_violation';
  end if;
  if new.status = old.status then
    if new.recall_count > old.recall_count then
      if old.status <> 'called' then raise exception 'Only a called patient can be recalled' using errcode = 'check_violation'; end if;
      new.recall_count := old.recall_count + 1; new.last_called_at := now();
    end if;
    return new;
  end if;
  if not (case old.status
      when 'pending'     then new.status in ('waiting', 'cancelled', 'not_needed', 'not_served')
      when 'waiting'     then new.status in ('called', 'pending', 'transferred', 'cancelled', 'not_needed', 'not_served')
      when 'called'      then new.status in ('in_service', 'skipped', 'waiting', 'transferred', 'cancelled', 'not_served')
      when 'in_service'  then new.status in ('completed', 'waiting', 'transferred', 'cancelled')
      when 'skipped'     then new.status in ('waiting', 'cancelled', 'not_served')
      when 'completed'   then new.status = 'waiting'
      when 'not_needed'  then new.status in ('pending', 'waiting')
      when 'transferred' then new.status = 'waiting'
      else false end) then
    raise exception 'Invalid queue status change: % to %', old.status, new.status using errcode = 'check_violation';
  end if;
  if old.status in ('completed', 'transferred', 'not_needed') and coalesce(btrim(new.status_reason), '') = '' then
    raise exception 'A reason is required to reopen a step' using errcode = 'check_violation';
  end if;
  case new.status
    when 'waiting' then
      new.queued_at := coalesce(new.queued_at, now());
      new.original_queued_at := coalesce(old.original_queued_at, new.queued_at);
      new.line_at := coalesce(new.line_at, new.queued_at);
      if old.status <> 'skipped' then
        new.called_at := null; new.last_called_at := null; new.service_started_at := null; new.completed_at := null; new.recall_count := 0;
      end if;
      new.closed_at := null;
    when 'called' then
      new.called_at := coalesce(old.called_at, now()); new.last_called_at := now();
    when 'in_service' then
      new.service_started_at := now(); new.served_by := coalesce((select auth.uid()), new.served_by);
    when 'completed' then new.completed_at := now();
    when 'skipped'   then new.skipped_at := now();
    when 'pending'   then new.closed_at := null;
    else new.closed_at := now();
  end case;
  return new;
end $$;
create trigger queue_entries_before_write before insert or update on public.queue_entries for each row execute function private.queue_entries_before_write();

create function private.queue_entries_after_write() returns trigger language plpgsql security definer set search_path = '' as $$
declare v record; ev public.queue_event_type;
begin
  if tg_op = 'INSERT' then
    if new.status = 'waiting' then ev := 'join'; end if;
  elsif new.status <> old.status then
    ev := case new.status when 'called' then 'call' when 'in_service' then 'start_service' when 'completed' then 'complete' when 'skipped' then 'skip'
            when 'transferred' then 'transfer' when 'cancelled' then 'cancel' when 'not_needed' then 'not_needed' when 'not_served' then 'not_served'
            when 'waiting' then case old.status when 'pending' then 'join' when 'skipped' then 'requeue' else 'correction' end
            else 'correction' end::public.queue_event_type;
  elsif new.recall_count > old.recall_count then ev := 'recall';
  end if;
  if ev is not null then
    insert into public.queue_events (queue_entry_id, event_type, from_status, to_status, reason, actor_user_id)
    values (new.id, ev, case when tg_op = 'UPDATE' then old.status end, new.status, new.status_reason, (select auth.uid()));
  end if;
  select visit_date, queue_label, initial_service_id, is_priority into v from public.visits where id = new.visit_id;
  if new.status in ('waiting', 'called', 'in_service') and v.queue_label is not null then
    insert into public.public_queue_board (queue_entry_id, queue_date, queue_label, station_id, service_id, status, is_priority, sort_key, called_at)
    values (new.id, v.visit_date, v.queue_label, new.station_id, v.initial_service_id, new.status, v.is_priority,
            case when v.is_priority then 0 else 1e11 end + extract(epoch from new.line_at), new.last_called_at)
    on conflict (queue_entry_id) do update set status = excluded.status, sort_key = excluded.sort_key, called_at = excluded.called_at, updated_at = now();
  else
    delete from public.public_queue_board where queue_entry_id = new.id;
  end if;
  return null;
end $$;
create trigger queue_entries_after_write after insert or update on public.queue_entries for each row execute function private.queue_entries_after_write();

create function private.visits_after_update() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.is_priority <> old.is_priority then
    update public.public_queue_board b
       set is_priority = new.is_priority, sort_key = case when new.is_priority then 0 else 1e11 end + extract(epoch from q.line_at), updated_at = now()
      from public.queue_entries q where q.id = b.queue_entry_id and q.visit_id = new.id;
  end if;
  -- The appointment follows its visit; health staff cannot edit appointments themselves.
  if new.status in ('completed', 'referred') and old.status <> new.status then
    update public.appointments set status = 'completed'
     where patient_id = new.patient_id and appointment_date = new.visit_date and status = 'checked_in';
  end if;
  return null;
end $$;
create trigger visits_after_update after update on public.visits for each row execute function private.visits_after_update();

create function private.sync_station_pause() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update public.stations s set is_paused = exists (select 1 from public.station_pauses p where p.station_id = s.station_id and p.resumed_at is null)
   where s.station_id = new.station_id;
  return null;
end $$;
create trigger sync_station_pause after insert or update on public.station_pauses for each row execute function private.sync_station_pause();

-- Schedule changes flag affected bookings 'Please reschedule' (flowchart 16.10-16.11).
create function private.flag_bookings_on_exception() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update public.appointments a set needs_reschedule = true, needs_reschedule_reason = new.reason
    from public.schedule_slots sl
   where sl.id = a.slot_id and a.status = 'booked' and a.appointment_date = new.exception_date
     and (new.service_id is null or new.service_id = a.service_id)
     and (new.exception_type <> 'special_hours' or sl.starts_at < new.opens_at or sl.ends_at > new.closes_at);
  return null;
end $$;
create trigger flag_bookings after insert or update on public.calendar_exceptions for each row execute function private.flag_bookings_on_exception();

create function private.flag_bookings_on_override() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if not new.is_open then
    update public.appointments set needs_reschedule = true, needs_reschedule_reason = new.reason
     where slot_id = new.slot_id and appointment_date = new.slot_date and status = 'booked';
  end if;
  return null;
end $$;
create trigger flag_bookings after insert or update on public.slot_overrides for each row execute function private.flag_bookings_on_override();

create function private.normalize_profile() returns trigger language plpgsql security definer set search_path = '' as $$
begin new.mobile_number := private.normalize_mobile(new.mobile_number); return new; end $$;
create trigger normalize_profile before insert or update on public.user_profiles for each row execute function private.normalize_profile();

create function private.flag_bookings_on_schedule() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update public.appointments a set needs_reschedule = true, needs_reschedule_reason = 'Schedule changed by the RHU'
    from public.schedule_slots sl join public.service_schedules sc on sc.id = sl.schedule_id join public.services sv on sv.service_id = sc.service_id
   where sl.id = a.slot_id and a.status = 'booked' and a.appointment_date >= private.rhu_today()
     and (not (sl.is_active and sc.is_active and sv.is_active) or a.appointment_date > coalesce(sc.effective_to, 'infinity'::date))
     and case tg_table_name when 'schedule_slots' then sl.id::text = to_jsonb(new) ->> 'id'
                            when 'service_schedules' then sc.id::text = to_jsonb(new) ->> 'id'
                            else sv.service_id = to_jsonb(new) ->> 'service_id' end;
  return null;
end $$;
create trigger flag_bookings after update of is_active on public.schedule_slots for each row execute function private.flag_bookings_on_schedule();
create trigger flag_bookings after update of is_active, effective_to on public.service_schedules for each row execute function private.flag_bookings_on_schedule();
create trigger flag_bookings after update of is_active on public.services for each row execute function private.flag_bookings_on_schedule();

-- Attach the shared triggers -----------------------------------------------
do $$
declare t record; pk text;
  clinical text[] := array['service_encounters','vital_signs','pedia_measurements','patient_health_profiles','patient_menstrual_histories',
    'patient_pregnancy_histories','patient_immunizations','philhealth_assessments','ncd_assessments','physical_exams','physical_exam_findings',
    'consultations','consultation_diagnoses','referrals','dispensings','patient_medical_history','patient_medications'];
  unaudited text[] := array['audit_logs','audit_log_values','queue_events','public_queue_board','simulated_visits','simulated_weekly_counts',
    'prediction_points','ref_who_wfa_lms','ref_who_lhfa_lms','ref_who_wfl_lms','ref_who_wfh_lms','ref_cvd_risk_sea','ts_disease_weekly_ph','ts_dengue_weekly_ph'];
begin
  for t in select c.oid, c.relname::text as relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' loop
    if exists (select 1 from pg_attribute where attrelid = t.oid and attname = 'updated_at') and t.relname <> 'public_queue_board' then
      execute format('create trigger set_updated_at before update on public.%I for each row execute function private.set_updated_at()', t.relname);
    end if;
    if exists (select 1 from pg_attribute where attrelid = t.oid and attname = 'recorded_by') then
      execute format('create trigger a_stamp_recorded_by before insert or update on public.%I for each row execute function private.stamp_recorded_by()', t.relname);
    end if;
    if exists (select 1 from pg_attribute where attrelid = t.oid and attname = 'correction_reason') then
      execute format('create trigger require_correction_reason before update on public.%I for each row execute function private.require_correction_reason()', t.relname);
    end if;
    if t.relname <> all (unaudited) then
      select string_agg(a.attname, ',' order by k.ord) into pk
        from pg_index i cross join lateral unnest(i.indkey::smallint[]) with ordinality k(attnum, ord)
        join pg_attribute a on a.attrelid = i.indrelid and a.attnum = k.attnum
       where i.indrelid = t.oid and i.indisprimary;
      execute format('create trigger z_audit after insert or update or delete on public.%I for each row execute function private.write_audit(%L, %L)',
                     t.relname, pk, (t.relname = any (clinical))::text);
    end if;
  end loop;
end $$;

-- Index every foreign key that does not already lead a full index.
do $$
declare f record;
begin
  for f in
    select r.relname, string_agg(quote_ident(a.attname), ', ' order by k.ord) as cols, string_agg(a.attname, '_' order by k.ord) as nm
      from pg_constraint c join pg_class r on r.oid = c.conrelid
      cross join lateral unnest(c.conkey) with ordinality k(attnum, ord)
      join pg_attribute a on a.attrelid = c.conrelid and a.attnum = k.attnum
     where c.contype = 'f' and c.connamespace = 'public'::regnamespace
       and not exists (select 1 from pg_index i where i.indrelid = c.conrelid and i.indpred is null and i.indkey[0] = c.conkey[1])
     group by c.oid, r.relname
  loop
    execute format('create index %I on public.%I (%s)', left(f.relname || '_' || f.nm || '_fk', 63), f.relname, f.cols);
  end loop;
end $$;
