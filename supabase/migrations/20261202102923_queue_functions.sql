-- 14 Operations. Screens call these instead of writing to visits and queue tables.
-- Each private function checks the caller's role first; the public functions at the end are thin wrappers.

-- Helpers -------------------------------------------------------------------
create function private.require_desk() returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.has_role('front_desk', 'admin') then
    raise exception 'Front desk or admin only' using errcode = 'insufficient_privilege';
  end if;
end $$;

create function private.require_station(p_station_id text) returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.has_role('front_desk', 'admin') and not (private.has_role('health_staff') and private.at_station(p_station_id)) then
    raise exception 'Not assigned to this station' using errcode = 'insufficient_privilege';
  end if;
end $$;

create function private.require_reason(p_reason text) returns void language plpgsql immutable set search_path = '' as $$
begin
  if coalesce(btrim(p_reason), '') = '' then raise exception 'A reason is required' using errcode = 'check_violation'; end if;
end $$;

create function private.setting_int(p_key text) returns integer language sql stable security definer set search_path = '' as $$
  select (setting_value #>> '{}')::integer from public.system_settings where setting_key = p_key
$$;

-- Locks the step and checks the caller may act on it today.
create function private.lock_entry(p_entry_id bigint) returns public.queue_entries
language plpgsql security definer set search_path = '' as $$
declare e public.queue_entries;
begin
  select * into e from public.queue_entries where id = p_entry_id for update;
  if not found then raise exception 'Queue entry not found' using errcode = 'no_data_found'; end if;
  perform private.require_station(e.station_id);
  if not exists (select 1 from public.visits v where v.id = e.visit_id and v.visit_date = private.rhu_today()) and not private.has_role('admin') then
    raise exception 'Only an admin may change an earlier day' using errcode = 'insufficient_privilege';
  end if;
  return e;
end $$;

-- Puts the first pending step in line, unless the patient is already waiting, called, being served or skipped.
create function private.activate_next_step(p_visit_id bigint) returns boolean
language plpgsql security definer set search_path = '' as $$
declare n bigint;
begin
  if exists (select 1 from public.queue_entries where visit_id = p_visit_id and status in ('waiting', 'called', 'in_service', 'skipped')) then return true; end if;
  select id into n from public.queue_entries where visit_id = p_visit_id and status = 'pending' order by step_order, id limit 1;
  if n is null then return false; end if;
  update public.queue_entries set status = 'waiting', queued_at = now() where id = n;
  return true;
end $$;

-- Copies the station route of a service into the visit. Stations still ahead are not repeated;
-- vital signs and assessment are done once per visit.
create function private.add_route(p_visit_id bigint, p_service_id text) returns void
language plpgsql security definer set search_path = '' as $$
declare vs bigint;
begin
  if not exists (select 1 from public.services where service_id = p_service_id and is_active) then
    raise exception 'This service is not available' using errcode = 'check_violation';
  end if;
  insert into public.visit_services (visit_id, service_id, sequence)
  select p_visit_id, p_service_id, coalesce(max(sequence), 0) + 1 from public.visit_services where visit_id = p_visit_id
  returning id into vs;
  if not exists (select 1 from public.service_stations where service_id = p_service_id) then
    raise exception 'This service has no station route yet' using errcode = 'check_violation';
  end if;
  insert into public.queue_entries (visit_id, visit_service_id, station_id, step_order)
  select p_visit_id, vs, r.station_id, r.step_order
    from public.service_stations r join public.stations st on st.station_id = r.station_id and st.is_active
   where r.service_id = p_service_id and not exists (
     select 1 from public.queue_entries q where q.visit_id = p_visit_id and q.station_id = r.station_id
        and (q.status in ('pending', 'waiting', 'called', 'in_service', 'skipped')
             or (q.status = 'completed' and st.station_kind in ('vital_signs', 'assessment'))));
end $$;

create function private.set_priority(p_visit_id bigint, p_group text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_group is not null and not exists (select 1 from public.priority_groups where priority_group_code = p_group and is_active) then
    raise exception 'Unknown priority group' using errcode = 'check_violation';
  end if;
  update public.visits set is_priority = p_group is not null, priority_group_code = p_group,
         priority_confirmed_by = case when p_group is not null then (select auth.uid()) end,
         priority_confirmed_at = case when p_group is not null then now() end
   where id = p_visit_id;
end $$;

-- One visit per patient per day: reuses today's visit and number when there is one (flowchart 10.1-10.2).
create function private.open_visit(p_patient_id bigint, p_service_id text, p_appointment_id bigint, p_priority_group text, p_visit_type public.visit_type, p_reason text, p_purpose text)
returns public.visits language plpgsql security definer set search_path = '' as $$
declare v public.visits; is_new boolean := false; due timestamptz;
begin
  -- The lock makes two desks registering the same patient take turns.
  perform 1 from public.patients where id = p_patient_id and archived_at is null and merged_into_patient_id is null for update;
  if not found then raise exception 'Patient record not found or archived' using errcode = 'no_data_found'; end if;
  if not exists (select 1 from public.patient_consents where patient_id = p_patient_id and consent_type = 'data_privacy' and is_granted and withdrawn_at is null) then
    raise exception 'Record the data privacy consent first' using errcode = 'check_violation';
  end if;
  select * into v from public.visits where patient_id = p_patient_id and visit_date = private.rhu_today() and not is_emergency and status <> 'cancelled' for update;
  if found then
    if v.outage_id is not null then raise exception 'This visit was encoded from paper' using errcode = 'check_violation'; end if;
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

-- Delays -------------------------------------------------------------------
-- Unknown end = the rest of that day. A closure of several days belongs in calendar_exceptions.
create function private.disruption_end(d public.service_disruptions) returns timestamptz
language sql stable set search_path = '' as $$
  select coalesce(d.ended_at,
                  least(case when d.expected_end_at is not null then date_trunc('minute', greatest(d.expected_end_at, now())) end,
                        ((d.starts_at at time zone 'Asia/Manila')::date + 1)::timestamp at time zone 'Asia/Manila'))
$$;

-- Does this disruption hold up the station? One emergency does not stop a station that serves several patients at once.
create function private.disruption_affects(d public.service_disruptions, p_station_id text) returns boolean
language sql stable security definer set search_path = '' as $$
  select (d.station_id is null or d.station_id = p_station_id)
     and (d.blocks_calls or (select servers from public.stations where station_id = p_station_id) = 1)
$$;

-- Recomputes the booked turns of one day after a disruption. Patients keep their order; free time later in the day
-- absorbs the delay; turns return to normal if the disruption ends early. Past closing time: Please reschedule.
create function private.refresh_delays(p_date date) returns integer
language plpgsql security definer set search_path = '' as $$
declare a record; d public.service_disruptions; t timestamptz; e timestamptz; closes timestamptz; cur jsonb := '{}'; n integer := 0; msg text; late boolean; h record;
begin
  if not exists (select 1 from public.service_disruptions where (starts_at at time zone 'Asia/Manila')::date <= p_date
                  and (private.disruption_end(service_disruptions.*) at time zone 'Asia/Manila') > p_date)
     and not exists (select 1 from public.appointments where appointment_date = p_date and status = 'booked' and expected_at <> booked_turn_at) then return 0; end if;
  perform set_config('intakequeue.refreshing', '1', true);
  select * into h from public.rhu_hours where weekday = extract(isodow from p_date);
  for a in
    select x.id, x.service_id, x.booked_turn_at, x.expected_at, x.delay_message, x.needs_reschedule, x.needs_reschedule_reason, sc.ends_at,
           (select r.station_id from public.service_stations r where r.service_id = x.service_id order by r.step_order limit 1) as st
      from public.appointments x join public.schedule_slots sl on sl.id = x.slot_id join public.service_schedules sc on sc.id = sl.schedule_id
     where x.appointment_date = p_date and x.status = 'booked' order by x.booked_turn_at, x.id for update of x
  loop
    msg := null;
    t := greatest(a.booked_turn_at, (cur ->> a.st)::timestamptz);
    for d in select * from public.service_disruptions s where a.st is not null and private.disruption_affects(s, a.st) and s.starts_at <= t + interval '1 day' order by s.starts_at loop
      e := private.disruption_end(d);
      if t >= date_trunc('minute', d.starts_at) and t < e then
        t := e; msg := d.public_message;
        -- People already checked in and waiting go first.
        if cur ->> a.st is null and p_date = private.rhu_today() and d.ended_at is null then
          t := t + coalesce((select make_interval(secs => (sum(coalesce(private.step_minutes(b.service_id, a.st), 0)) * 60 / max(s.servers))::double precision)
            from public.public_queue_board b join public.stations s using (station_id) where b.station_id = a.st and b.queue_date = p_date and b.status = 'waiting'), interval '0');
        end if;
      end if;
    end loop;
    if t > a.booked_turn_at and h.lunch_start is not null and (t at time zone 'Asia/Manila')::time >= h.lunch_start and (t at time zone 'Asia/Manila')::time < h.lunch_end then
      t := (p_date + h.lunch_end) at time zone 'Asia/Manila';
    end if;
    if a.st is not null and t > a.booked_turn_at then
      msg := coalesce(msg, a.delay_message, 'The queue is delayed.');
      cur := cur || jsonb_build_object(a.st, t + make_interval(secs => (coalesce(private.step_minutes(a.service_id, a.st), 0) * 60
               / (select servers from public.stations where station_id = a.st))::double precision));
    end if;
    closes := (p_date + a.ends_at) at time zone 'Asia/Manila';
    late := t >= closes and t > a.booked_turn_at;
    if t <> a.expected_at or late <> (a.needs_reschedule and a.needs_reschedule_reason = 'Delayed past closing time') then
      update public.appointments set expected_at = t, delay_message = msg,
        needs_reschedule = case when late then true when a.needs_reschedule_reason = 'Delayed past closing time' then false else needs_reschedule end,
        needs_reschedule_reason = case when late and not a.needs_reschedule then 'Delayed past closing time'
                                       when not late and a.needs_reschedule_reason = 'Delayed past closing time' then null else needs_reschedule_reason end
       where id = a.id;
      n := n + 1;
    end if;
  end loop;
  perform set_config('intakequeue.refreshing', '', true);
  return n;
end $$;

create function private.start_disruption(p_kind public.disruption_kind, p_public_message text, p_station_id text default null,
  p_expected_minutes integer default null, p_blocks_calls boolean default true) returns public.service_disruptions
language plpgsql security definer set search_path = '' as $$
declare d public.service_disruptions;
begin
  if p_station_id is null then
    if not private.is_staff() then raise exception 'Staff only' using errcode = 'insufficient_privilege'; end if;
  else perform private.require_station(p_station_id); end if;
  insert into public.service_disruptions (kind, station_id, blocks_calls, expected_end_at, public_message)
  values (p_kind, p_station_id, p_blocks_calls, now() + make_interval(mins => p_expected_minutes), p_public_message) returning * into d;
  perform private.refresh_delays(private.rhu_today());
  return d;
end $$;

-- p_expected_minutes: still going on, new estimate from now. Null: it is over.
create function private.update_disruption(p_id bigint, p_expected_minutes integer default null) returns public.service_disruptions
language plpgsql security definer set search_path = '' as $$
declare d public.service_disruptions;
begin
  if not private.is_staff() then raise exception 'Staff only' using errcode = 'insufficient_privilege'; end if;
  update public.service_disruptions set
    ended_at = case when p_expected_minutes is null then now() end,
    expected_end_at = case when p_expected_minutes is null then expected_end_at else now() + make_interval(mins => p_expected_minutes) end
   where id = p_id and ended_at is null returning * into d;
  if not found then raise exception 'This disruption is already over' using errcode = 'check_violation'; end if;
  perform private.refresh_delays(private.rhu_today());
  return d;
end $$;

create function private.refresh_today() returns integer language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_staff() then raise exception 'Staff only' using errcode = 'insufficient_privilege'; end if;
  return private.refresh_delays(private.rhu_today());
end $$;

-- Someone who books during a disruption gets the adjusted time at once.
create function private.appointments_after_booking() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.appointment_date = private.rhu_today() then perform private.refresh_delays(new.appointment_date); end if;
  return null;
end $$;
create trigger appointments_after_booking after insert or update of slot_id, appointment_date on public.appointments
  for each row execute function private.appointments_after_booking();

-- Front desk (flowchart Fig. 8-10, 13) --------------------------------------------
create function private.check_in_appointment(p_appointment_id bigint, p_priority_group text default null) returns public.visits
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
  return private.open_visit(a.patient_id, a.service_id, a.id, p_priority_group, a.visit_type, a.reason_for_consultation, a.purpose_code);
end $$;

create function private.register_walk_in(p_patient_id bigint, p_service_id text, p_priority_group text default null,
  p_visit_type public.visit_type default null, p_reason text default null, p_purpose_code text default null) returns public.visits
language plpgsql security definer set search_path = '' as $$
declare cap integer; used integer;
begin
  perform private.require_desk();
  -- The service row lock keeps two desks from both taking the last walk-in place.
  perform 1 from public.services where service_id = p_service_id and is_active for update;
  if not found then raise exception 'This service is not available' using errcode = 'check_violation'; end if;
  select sum(walk_in_capacity) into cap from public.service_schedules
   where service_id = p_service_id and is_active and weekday = extract(isodow from private.rhu_today())
     and private.rhu_today() between effective_from and coalesce(effective_to, 'infinity'::date);
  if cap is null or exists (select 1 from public.calendar_exceptions x where x.exception_date = private.rhu_today()
       and (x.service_id is null or x.service_id = p_service_id) and x.exception_type <> 'special_hours') then
    raise exception 'This service is not offered today' using errcode = 'check_violation';
  end if;
  select count(*) into used from public.visits where visit_date = private.rhu_today() and initial_service_id = p_service_id
     and visit_source = 'walk_in' and not is_emergency and status <> 'cancelled';
  if used >= cap and not exists (select 1 from public.visits where patient_id = p_patient_id and visit_date = private.rhu_today() and not is_emergency and status <> 'cancelled') then
    raise exception 'The walk-in limit for today is reached' using errcode = 'check_violation';
  end if;
  return private.open_visit(p_patient_id, p_service_id, null, p_priority_group, p_visit_type, p_reason, p_purpose_code);
end $$;

create function private.set_visit_priority(p_visit_id bigint, p_priority_group text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_desk();
  perform private.set_priority(p_visit_id, p_priority_group);
end $$;

create function private.record_emergency(p_patient_id bigint, p_service_id text, p_station_id text default null, p_expected_minutes integer default null,
  p_arrived_at timestamptz default now()) returns public.visits
language plpgsql security definer set search_path = '' as $$
declare v public.visits; a public.appointments;
begin
  if not private.is_staff() then raise exception 'Staff only' using errcode = 'insufficient_privilege'; end if;
  -- An urgent booking the patient was told not to wait for is used now, so it does not end up as a no-show.
  select * into a from public.appointments where patient_id = p_patient_id and service_id = p_service_id and is_urgent and status = 'booked'
     and appointment_date = private.rhu_today() order by expected_at limit 1 for update;
  if found then update public.appointments set status = 'checked_in' where id = a.id; end if;
  update public.appointments set status = 'cancelled', cancellation_reason = 'Came at once as an urgent case'
   where patient_id = p_patient_id and service_id = p_service_id and is_urgent and status = 'booked' and appointment_date > private.rhu_today();
  insert into public.visits (patient_id, appointment_id, initial_service_id, visit_source, is_emergency, arrived_at, purpose_code, reason_for_consultation)
  values (p_patient_id, a.id, p_service_id, 'walk_in', true, p_arrived_at, a.purpose_code, a.reason_for_consultation) returning * into v;
  insert into public.visit_services (visit_id, service_id) values (v.id, p_service_id);
  -- Staff are busy with the emergency: the line behind it is delayed until the emergency visit is closed.
  if p_expected_minutes is not null then
    insert into public.service_disruptions (kind, station_id, blocks_calls, expected_end_at, public_message, visit_id)
    values ('emergency', p_station_id, false, now() + make_interval(mins => p_expected_minutes), 'An emergency is being attended. Times may move.', v.id);
    perform private.refresh_delays(private.rhu_today());
  end if;
  return v;
end $$;

create function private.encode_outage_visit(p_patient_id bigint, p_service_id text, p_outage_id bigint, p_visit_date date, p_paper_queue_no text,
  p_arrived_at timestamptz, p_completed_at timestamptz default null) returns public.visits
language plpgsql security definer set search_path = '' as $$
declare v public.visits;
begin
  perform private.require_desk();
  if p_visit_date > private.rhu_today() then raise exception 'The visit date is in the future' using errcode = 'check_violation'; end if;
  insert into public.visits (patient_id, initial_service_id, visit_source, outage_id, visit_date, paper_queue_no, arrived_at, completed_at, status, closed_at)
  values (p_patient_id, p_service_id, 'walk_in', p_outage_id, p_visit_date, p_paper_queue_no, p_arrived_at, p_completed_at,
          case when p_completed_at is null then 'incomplete' else 'completed' end::public.visit_status,
          case when p_completed_at is null then now() end) returning * into v;
  insert into public.visit_services (visit_id, service_id, status, completed_at)
  values (v.id, p_service_id, case when p_completed_at is null then 'requested' else 'completed' end::public.visit_service_status, p_completed_at);
  return v;
end $$;

-- left, incomplete or cancelled; completing an emergency is also done here.
create function private.close_visit(p_visit_id bigint, p_status public.visit_status, p_reason text) returns public.visits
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
  update public.queue_entries set status = case when p_status = 'incomplete' then 'not_served' else 'cancelled' end::public.queue_status, status_reason = p_reason
   where visit_id = p_visit_id and status in ('pending', 'waiting', 'called', 'skipped');
  update public.queue_entries set status = 'cancelled', status_reason = p_reason where visit_id = p_visit_id and status = 'in_service';
  update public.visit_services set status = case when p_status = 'completed' then 'completed' else 'cancelled' end::public.visit_service_status,
         completed_at = case when p_status = 'completed' then now() end
   where visit_id = p_visit_id and status = 'requested';
  update public.visits set status = p_status, closing_reason = p_reason where id = p_visit_id returning * into v;
  update public.service_disruptions set ended_at = now() where visit_id = p_visit_id and ended_at is null;
  if found then perform private.refresh_delays(private.rhu_today()); end if;
  return v;
end $$;

-- Station (flowchart Fig. 11-14) ----------------------------------------------------
create function private.call_next_patient(p_station_id text) returns setof public.queue_entries
language plpgsql security definer set search_path = '' as $$
declare next_id bigint;
begin
  perform private.require_station(p_station_id);
  if exists (select 1 from public.stations where station_id = p_station_id and is_paused) then
    raise exception 'This station is paused' using errcode = 'check_violation';
  end if;
  if exists (select 1 from public.service_disruptions d where d.blocks_calls and d.ended_at is null and (d.starts_at at time zone 'Asia/Manila')::date = private.rhu_today()
              and (d.station_id is null or d.station_id = p_station_id)) then
    raise exception 'Calling is stopped until the disruption is ended' using errcode = 'check_violation';
  end if;
  perform private.refresh_delays(private.rhu_today());
  -- Priority first, then place in line. Only patients who have checked in can be called. SKIP LOCKED: two staff never call the same patient.
  select q.id into next_id from public.queue_entries q join public.visits v on v.id = q.visit_id
   where q.station_id = p_station_id and q.status = 'waiting' and v.visit_date = private.rhu_today() and v.status = 'active'
   order by v.is_priority desc, q.line_at, q.id limit 1 for update of q skip locked;
  return query update public.queue_entries set status = 'called' where id = next_id and status = 'waiting' returning *;
end $$;

create function private.recall_patient(p_entry_id bigint) returns public.queue_entries
language plpgsql security definer set search_path = '' as $$
declare e public.queue_entries; lim integer := private.setting_int('recall_limit');
begin
  e := private.lock_entry(p_entry_id);
  if lim is not null and e.recall_count >= lim then raise exception 'Recall limit reached; mark as skipped' using errcode = 'check_violation'; end if;
  update public.queue_entries set recall_count = recall_count + 1 where id = e.id returning * into e;
  return e;
end $$;

create function private.skip_patient(p_entry_id bigint) returns public.queue_entries
language plpgsql security definer set search_path = '' as $$
declare e public.queue_entries;
begin
  e := private.lock_entry(p_entry_id);
  update public.queue_entries set status = 'skipped' where id = e.id returning * into e;
  return e;
end $$;

-- Back in line. p_original_position = true undoes a wrong skip (14.4); false joins at the end (11.18).
create function private.requeue_patient(p_entry_id bigint, p_original_position boolean, p_reason text) returns public.queue_entries
language plpgsql security definer set search_path = '' as $$
declare e public.queue_entries;
begin
  perform private.require_reason(p_reason);
  e := private.lock_entry(p_entry_id);
  if e.status not in ('skipped', 'called') then raise exception 'Only a called or skipped patient can return to the line' using errcode = 'check_violation'; end if;
  update public.queue_entries set status = 'waiting', status_reason = p_reason,
         queued_at = case when p_original_position then e.original_queued_at else now() end,
         line_at = case when p_original_position then e.line_at else now() end
   where id = e.id returning * into e;
  return e;
end $$;

create function private.start_service(p_entry_id bigint) returns public.queue_entries
language plpgsql security definer set search_path = '' as $$
declare e public.queue_entries;
begin
  e := private.lock_entry(p_entry_id);
  update public.queue_entries set status = 'in_service' where id = e.id returning * into e;
  return e;
end $$;

-- Finishes the step, then moves the patient to the next station or completes the visit (12.13-12.24).
create function private.complete_step(p_entry_id bigint) returns public.visits
language plpgsql security definer set search_path = '' as $$
declare e public.queue_entries; v public.visits; k public.station_kind;
begin
  e := private.lock_entry(p_entry_id);
  select station_kind into k from public.stations where station_id = e.station_id;
  if k = 'consultation' and exists (select 1 from public.visit_services vs join public.services s using (service_id)
       where vs.visit_id = e.visit_id and vs.status = 'requested' and s.requires_diagnosis) then
    if not exists (select 1 from public.consultations c join public.consultation_diagnoses d on d.consultation_id = c.id and d.is_primary where c.visit_id = e.visit_id) then
      raise exception 'Record the diagnosis category first' using errcode = 'check_violation';
    end if;
  end if;
  update public.queue_entries set status = 'completed' where id = e.id;
  if k = 'consultation' and exists (select 1 from public.consultations where visit_id = e.visit_id and medicine_prescribed is false) then
    update public.queue_entries q set status = 'not_needed', status_reason = 'No medicine prescribed'
      from public.stations s where s.station_id = q.station_id and s.station_kind = 'pharmacy' and q.visit_id = e.visit_id and q.status = 'pending';
  end if;
  if not private.activate_next_step(e.visit_id) then
    update public.visit_services set status = 'completed', completed_at = now() where visit_id = e.visit_id and status = 'requested';
    update public.visits set status = 'completed', completed_at = now() where id = e.visit_id;
  end if;
  select * into v from public.visits where id = e.visit_id;
  return v;
end $$;

-- Wrong station: same queue number, joins the correct one (11.12).
create function private.transfer_patient(p_entry_id bigint, p_to_station_id text, p_reason text) returns public.queue_entries
language plpgsql security definer set search_path = '' as $$
declare e public.queue_entries; n public.queue_entries;
begin
  perform private.require_reason(p_reason);
  e := private.lock_entry(p_entry_id);
  if e.station_id = p_to_station_id or not exists (select 1 from public.stations where station_id = p_to_station_id and is_active) then
    raise exception 'Choose another active station' using errcode = 'check_violation';
  end if;
  update public.queue_entries set status = 'transferred', status_reason = p_reason where id = e.id;
  update public.queue_entries set status = 'waiting', queued_at = now()
   where visit_id = e.visit_id and station_id = p_to_station_id and status in ('pending', 'skipped') returning * into n;
  if not found then
    insert into public.queue_entries (visit_id, visit_service_id, station_id, step_order, status)
    values (e.visit_id, e.visit_service_id, p_to_station_id, e.step_order, 'waiting') returning * into n;
  end if;
  update public.queue_entries set transferred_to_entry_id = n.id where id = e.id;
  return n;
end $$;

-- Station closed: moves everyone waiting, order kept (13.14).
create function private.move_waiting_patients(p_from_station_id text, p_to_station_id text, p_reason text) returns integer
language plpgsql security definer set search_path = '' as $$
declare e record; n integer := 0; t public.queue_entries;
begin
  perform private.require_desk();
  for e in select q.id, q.queued_at, q.line_at from public.queue_entries q join public.visits v on v.id = q.visit_id
            where q.station_id = p_from_station_id and q.status = 'waiting' and v.visit_date = private.rhu_today()
            order by q.line_at for update of q loop
    t := private.transfer_patient(e.id, p_to_station_id, p_reason);
    update public.queue_entries set queued_at = e.queued_at, original_queued_at = e.queued_at, line_at = e.line_at where id = t.id;
    n := n + 1;
  end loop;
  return n;
end $$;

-- Undo a wrong Complete or Transfer (14.1, 14.5-14.6): same day and own entry, or admin.
create function private.reopen_step(p_entry_id bigint, p_reason text) returns public.queue_entries
language plpgsql security definer set search_path = '' as $$
declare e public.queue_entries;
begin
  perform private.require_reason(p_reason);
  e := private.lock_entry(p_entry_id);
  if e.status not in ('completed', 'transferred') then raise exception 'Only a completed or transferred step can be reopened' using errcode = 'check_violation'; end if;
  if not private.has_role('admin') and e.served_by is not null and e.served_by <> (select auth.uid()) then
    raise exception 'Another person''s entry is corrected by the admin' using errcode = 'insufficient_privilege';
  end if;
  if exists (select 1 from public.queue_entries where visit_id = e.visit_id and status in ('called', 'in_service')) then
    raise exception 'The next station already called this patient' using errcode = 'check_violation';
  end if;
  if e.transferred_to_entry_id is not null then
    update public.queue_entries set status = 'cancelled', status_reason = p_reason where id = e.transferred_to_entry_id and status = 'waiting';
  end if;
  update public.queue_entries set status = 'pending' where visit_id = e.visit_id and status = 'waiting';
  update public.visit_services s set status = 'requested', completed_at = null from public.visits v
   where v.id = s.visit_id and v.id = e.visit_id and v.status = 'completed' and s.status = 'completed';
  update public.visits set status = 'active' where id = e.visit_id and status = 'completed';
  update public.queue_entries set status = 'waiting', queued_at = coalesce(original_queued_at, now()), status_reason = p_reason, transferred_to_entry_id = null
   where id = e.id returning * into e;
  return e;
end $$;

create function private.add_visit_service(p_visit_id bigint, p_service_id text) returns public.visits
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
  perform private.add_route(p_visit_id, p_service_id);
  perform private.activate_next_step(p_visit_id);
  return v;
end $$;

create function private.refer_patient(p_visit_id bigint, p_facility text, p_reason text) returns public.visits
language plpgsql security definer set search_path = '' as $$
declare v public.visits;
begin
  if not private.can_diagnose() or not private.can_access_visit(p_visit_id) then
    raise exception 'Not allowed for this visit' using errcode = 'insufficient_privilege';
  end if;
  select * into v from public.visits where id = p_visit_id for update;
  if v.status is distinct from 'active' then raise exception 'This visit is closed' using errcode = 'check_violation'; end if;
  insert into public.referrals (visit_id, referred_to_facility, reason) values (p_visit_id, p_facility, p_reason);
  update public.queue_entries set status = 'completed' where visit_id = p_visit_id and status = 'in_service';
  update public.queue_entries set status = 'cancelled', status_reason = 'Referred' where visit_id = p_visit_id and status in ('pending', 'waiting', 'called', 'skipped');
  update public.visit_services set status = 'completed', completed_at = now() where visit_id = p_visit_id and status = 'requested';
  update public.visits set status = 'referred' where id = p_visit_id returning * into v;
  return v;
end $$;

-- Closing (flowchart Fig. 15) ---------------------------------------------------------
create function private.mark_no_shows(p_date date default private.rhu_today()) returns integer
language plpgsql security definer set search_path = '' as $$
declare n integer; cutoff integer := private.setting_int('no_show_cutoff_minutes');
begin
  perform private.require_desk();
  if p_date > private.rhu_today() then raise exception 'That date has not come yet' using errcode = 'check_violation'; end if;
  if p_date = private.rhu_today() and cutoff is null then return 0; end if;
  perform private.refresh_delays(p_date);
  update public.appointments set status = 'no_show'
   where appointment_date = p_date and status = 'booked' and not needs_reschedule
     and (p_date < private.rhu_today() or now() > expected_at + make_interval(mins => cutoff));
  get diagnostics n = row_count;
  return n;
end $$;

create function private.close_day(p_date date default private.rhu_today()) returns integer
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
    perform private.close_visit(v.id, 'incomplete', 'End of day');
    n := n + 1;
  end loop;
  update public.appointments set status = 'no_show' where appointment_date = p_date and status = 'booked' and not needs_reschedule;
  return n;
end $$;

-- Accounts and privacy (flowchart Fig. 17) ----------------------------------------------
create function private.update_my_login(p_username text, p_mobile_number text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_active_user() then raise exception 'Not signed in' using errcode = 'insufficient_privilege'; end if;
  if nullif(btrim(p_username), '') is null and exists (select 1 from public.staff_profiles where user_id = (select auth.uid())) then
    raise exception 'Staff need a username' using errcode = 'check_violation';
  end if;
  update public.user_profiles set username = nullif(btrim(p_username), ''), mobile_number = p_mobile_number where user_id = (select auth.uid());
end $$;

-- Email, mobile number or username to the account's email. SERVER ONLY (service_role): if anyone could call it,
-- strangers could look up patients' emails. The login Edge Function calls it and then checks the password.
create function private.resolve_login_email(p_identifier text) returns text
language sql stable security definer set search_path = '' as $$
  select a.email from auth.users a join public.user_profiles u on u.user_id = a.id
   where u.is_active and (lower(a.email) = lower(btrim(p_identifier))
      or u.mobile_number = private.normalize_mobile(p_identifier)
      or lower(u.username) = lower(btrim(p_identifier))) limit 1
$$;

-- Carries out a verified request. Erasing keeps anonymous counts by barangay and service.
-- Clinical notes stay until the RHU Data Protection Officer sets the record-keeping rule.
create function private.complete_privacy_request(p_request_id bigint, p_notes text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare r public.data_privacy_requests; pid bigint; acct uuid;
begin
  if not private.has_role('admin') then raise exception 'Admin only' using errcode = 'insufficient_privilege'; end if;
  select * into r from public.data_privacy_requests where id = p_request_id for update;
  if not found or r.status <> 'identity_verified' then raise exception 'Verify the identity first' using errcode = 'check_violation'; end if;
  pid := r.patient_id;
  update public.data_privacy_requests set status = 'completed', completed_by = (select auth.uid()), completed_at = now(), notes = coalesce(p_notes, notes) where id = r.id;
  if r.request_type not in ('withdraw_consent', 'erase_data') then return; end if;
  if exists (select 1 from public.visits where patient_id = pid and status = 'active') then
    raise exception 'The patient has an active visit' using errcode = 'check_violation';
  end if;
  update public.patient_consents set withdrawn_at = now(), withdrawal_reason = 'Privacy request', withdrawal_recorded_by = (select auth.uid())
   where patient_id = pid and withdrawn_at is null;
  update public.appointments set status = 'cancelled', cancellation_reason = 'Privacy request' where patient_id = pid and status = 'booked';
  select account_user_id into acct from public.patients where id = pid;
  update public.patients set archived_at = coalesce(archived_at, now()) where id = pid;
  -- The login closes only when no other family member still uses it.
  if acct is not null and not exists (select 1 from public.patients where account_user_id = acct and archived_at is null)
     and not exists (select 1 from public.staff_profiles where user_id = acct) then
    update public.user_profiles set is_active = false, deactivated_at = now(), deactivation_reason = 'Privacy request' where user_id = acct;
  end if;
  if r.request_type = 'withdraw_consent' then return; end if;

  delete from public.patient_medical_history where patient_id = pid;
  delete from public.patient_medications where patient_id = pid;
  update public.patients set anonymized_at = now(), account_user_id = null, relationship_to_holder = null, first_name = null, middle_name = null, last_name = null,
    suffix = null, birthdate = null, civil_status = null, occupation = null, education = null, religion = null, spouse_name = null, mothers_maiden_name = null,
    contact_number = null, email = null, street_purok = null, outside_address = null, guardian_name = null, guardian_contact_number = null,
    guardian_relationship = null, alternate_contact_name = null, alternate_contact_number = null, alternate_contact_relationship = null,
    philhealth_no = null, konsulta_facility = null, konsulta_address = null, atc_code = null, is_pwd = null, pwd_id_no = null, disability_type = null,
    missing_fields = '{}' where id = pid;
  update public.appointments set reason_for_consultation = null, stated_patient_no = null, cancellation_reason = null where patient_id = pid;
  update public.visits set reason_for_consultation = null where patient_id = pid;
  update public.patient_consents set granted_by_name = null, granted_by_relationship = null where patient_id = pid;
  delete from public.patient_duplicate_flags where pid in (patient_id, possible_match_id);
  update public.data_privacy_requests set requested_by_name = 'Erased', requested_by_relationship = null where patient_id = pid;
  if acct is not null then update public.user_profiles set mobile_number = null, username = null where user_id = acct and not is_active; end if;
  -- Last, so the changes above are blanked too.
  update public.audit_log_values x set old_values = '{"redacted": true}', new_values = '{"redacted": true}'
    from public.audit_logs l where l.id = x.audit_log_id
     and (l.patient_id = pid or (l.table_name = 'user_profiles' and l.record_id = acct::text and not exists (select 1 from public.user_profiles where user_id = acct and is_active)));
end $$;

create function private.service_known(p_station_id text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.service_stations where station_id = p_station_id and expected_minutes is not null)
      or exists (select 1 from public.stations where station_id = p_station_id and expected_service_minutes is not null)
$$;

-- Estimated turns for the caller's own bookings and visits today. Adds up the minutes of every person ahead, each by
-- their own service (medicine is short, a birth is long), the rest of the service going on now, and any disruption.
create function private.my_queue_estimates()
returns table (patient_id bigint, queue_label text, status text, station_id text, people_ahead bigint, booked_for timestamptz, estimated_turn timestamptz, message text)
language sql stable security definer set search_path = '' as $$
  with due as (
    select a.id, a.patient_id, a.queue_label, a.service_id, a.booked_turn_at, a.expected_at, a.delay_message,
           (select r.station_id from public.service_stations r where r.service_id = a.service_id order by r.step_order limit 1) as station_id
      from public.appointments a where a.appointment_date = private.rhu_today() and a.status = 'booked'),
  mine as (
    select d.patient_id, d.queue_label, 'booked' as status, d.station_id, d.booked_turn_at, d.expected_at as line_at, 1e11 + extract(epoch from d.expected_at) as sort_key, d.delay_message
      from due d where private.owns_patient(d.patient_id)
    union all
    select v.patient_id, v.queue_label, q.status::text, q.station_id, a.booked_turn_at, q.line_at, b.sort_key, null
      from public.queue_entries q join public.visits v on v.id = q.visit_id join public.public_queue_board b on b.queue_entry_id = q.id
      left join public.appointments a on a.id = v.appointment_id
     where v.visit_date = private.rhu_today() and q.status = 'waiting' and private.owns_patient(v.patient_id)),
  people as (
    select m.queue_label as me, o.queue_label as other, private.step_minutes(o.service_id, o.station_id) as mins
      from mine m join public.public_queue_board o on o.station_id = m.station_id and o.queue_date = private.rhu_today() and o.status = 'waiting' and o.sort_key < m.sort_key
    union all
    select m.queue_label, d.queue_label, private.step_minutes(d.service_id, d.station_id)
      from mine m join due d on d.station_id = m.station_id and d.expected_at >= now() and m.sort_key > 1e11 and d.expected_at < m.line_at and d.queue_label <> m.queue_label),
  total as (
    select m.*, (select count(*) from people p where p.me = m.queue_label) as n,
           (coalesce((select sum(p.mins) from people p where p.me = m.queue_label), 0)
            + coalesce((select sum(greatest(private.step_minutes(o.service_id, o.station_id) - extract(epoch from now() - coalesce(q.service_started_at, now())) / 60, 0))
                from public.public_queue_board o join public.queue_entries q on q.id = o.queue_entry_id
               where o.station_id = m.station_id and o.queue_date = private.rhu_today() and o.status in ('called', 'in_service')), 0)) / s.servers as mins,
           (private.service_known(m.station_id)) as known,
           (select max(private.disruption_end(d)) from public.service_disruptions d where d.ended_at is null and (d.starts_at at time zone 'Asia/Manila')::date = private.rhu_today() and private.disruption_affects(d, m.station_id)) as blocked_until,
           exists (select 1 from public.service_disruptions d where d.ended_at is null and d.expected_end_at is null and (d.starts_at at time zone 'Asia/Manila')::date = private.rhu_today() and private.disruption_affects(d, m.station_id)) as unknown_end,
           (select max(d.public_message) from public.service_disruptions d where d.ended_at is null and (d.starts_at at time zone 'Asia/Manila')::date = private.rhu_today() and private.disruption_affects(d, m.station_id)) as msg
      from mine m left join public.stations s on s.station_id = m.station_id)
  select t.patient_id, t.queue_label, t.status, t.station_id, t.n, t.booked_turn_at,
         case when t.unknown_end then null
              when t.status = 'booked' then greatest(t.line_at, greatest(now(), t.blocked_until) + make_interval(secs => (coalesce(t.mins, 0) * 60)::double precision))
              when t.known then greatest(now(), t.blocked_until) + make_interval(secs => (coalesce(t.mins, 0) * 60)::double precision) end,
         coalesce(t.msg, t.delay_message)
    from total t
$$;

-- Reports: counts only, so staff who cannot open the records can still see totals (flowchart Fig. 18-19).
create function private.daily_visit_metrics(p_from date, p_to date)
returns table (visit_date date, service_id text, station_id text, visits bigint, avg_wait_minutes numeric, avg_service_minutes numeric)
language sql stable security definer set search_path = '' as $$
  select v.visit_date, v.initial_service_id, q.station_id, count(distinct v.id),
         round(avg(extract(epoch from q.called_at - q.original_queued_at) / 60), 1),
         round(avg(extract(epoch from q.completed_at - q.service_started_at) / 60), 1)
    from public.visits v join public.queue_entries q on q.visit_id = v.id
   where private.is_staff() and v.visit_date between p_from and p_to and not v.is_emergency and v.outage_id is null and v.status <> 'cancelled'
   group by 1, 2, 3
$$;

create function private.barangay_service_counts(p_from date, p_to date)
returns table (barangay_psgc10 text, service_id text, patients bigint, is_suppressed boolean)
language sql stable security definer set search_path = '' as $$
  select c.b, c.s, case when c.n >= coalesce(private.setting_int('small_count_threshold'), 0) then c.n end, c.n < coalesce(private.setting_int('small_count_threshold'), 0)
    from (select v.barangay_psgc10 b, s.service_id s, count(distinct v.patient_id) n
            from public.visits v join public.visit_services s on s.visit_id = v.id and s.status <> 'cancelled'
           where private.is_staff() and v.visit_date between p_from and p_to and v.status <> 'cancelled' group by 1, 2) c
$$;

create function private.weekly_case_counts(p_from date, p_to date)
returns table (week_start date, barangay_psgc10 text, morbidity_id text, cases bigint, is_suppressed boolean)
language sql stable security definer set search_path = '' as $$
  select c.w, c.b, c.m, case when c.n >= coalesce(private.setting_int('small_count_threshold'), 0) then c.n end, c.n < coalesce(private.setting_int('small_count_threshold'), 0)
    from (select date_trunc('week', v.visit_date)::date w, v.barangay_psgc10 b, d.morbidity_id m, count(*) n
            from public.consultation_diagnoses d join public.consultations k on k.id = d.consultation_id join public.visits v on v.id = k.visit_id
           where private.has_role('health_staff', 'admin') and d.is_primary and v.status <> 'cancelled' and v.visit_date between p_from and p_to group by 1, 2, 3) c
$$;

-- Public wrappers -------------------------------------------------------------------------
do $$
declare f record; call_args text;
begin
  for f in select p.oid, p.proname, pg_get_function_arguments(p.oid) as args, pg_get_function_identity_arguments(p.oid) as ids, pg_get_function_result(p.oid) as res,
                  p.proargnames, p.pronargs, p.proretset
             from pg_proc p where p.pronamespace = 'private'::regnamespace and p.proname = any (array[
      'check_in_appointment','register_walk_in','set_visit_priority','record_emergency','encode_outage_visit','close_visit','call_next_patient','recall_patient',
      'skip_patient','requeue_patient','start_service','complete_step','transfer_patient','move_waiting_patients','reopen_step','add_visit_service','refer_patient',
      'mark_no_shows','close_day','my_queue_estimates','start_disruption','update_disruption','refresh_today','update_my_login','complete_privacy_request','daily_visit_metrics','barangay_service_counts','weekly_case_counts'])
  loop
    select string_agg(quote_ident(n), ', ' order by o) into call_args from unnest(f.proargnames[1:f.pronargs]) with ordinality t(n, o);
    execute format('create function public.%I(%s) returns %s language sql security invoker set search_path = '''' as $w$ select %s private.%I(%s) $w$',
      f.proname, f.args, f.res, case when f.res = 'void' then '' else '* from' end, f.proname, call_args);
    execute format('revoke execute on function public.%I(%s) from public, anon', f.proname, f.ids);
    execute format('grant execute on function public.%I(%s), private.%I(%s) to authenticated', f.proname, f.ids, f.proname, f.ids);
  end loop;
end $$;

create function public.resolve_login_email(p_identifier text) returns text
language sql stable security invoker set search_path = '' as $$ select private.resolve_login_email(p_identifier) $$;
revoke execute on function public.resolve_login_email(text), private.resolve_login_email(text) from public, anon, authenticated;

-- Internal helpers stay internal.
revoke execute on function private.refresh_delays(date), private.disruption_end(public.service_disruptions), private.disruption_affects(public.service_disruptions, text),
  private.next_queue_number(date, text), private.require_desk(), private.require_station(text), private.require_reason(text), private.setting_int(text), private.lock_entry(bigint),
  private.activate_next_step(bigint), private.add_route(bigint, text), private.set_priority(bigint, text),
  private.open_visit(bigint, text, bigint, text, public.visit_type, text, text) from public, anon, authenticated;

-- Server-side code (Edge Functions, imports) uses service_role.
grant usage on schema private to service_role;
grant all on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to service_role;
grant execute on all functions in schema public to service_role;
grant execute on all functions in schema private to service_role;
