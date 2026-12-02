-- 13 Report views, the few functions the screens need, and Realtime.
-- Views use security_invoker, so row level security applies to the person reading them.

create view public.v_queue_waiting_times with (security_invoker = true) as
select q.id as queue_entry_id, v.id as visit_id, v.visit_date, q.station_id, v.initial_service_id as service_id, v.visit_source, q.status,
       q.original_queued_at, q.called_at, q.service_started_at, q.completed_at,
       extract(epoch from q.called_at - q.original_queued_at) / 60 as queue_wait_min,
       extract(epoch from q.completed_at - q.service_started_at) / 60 as service_min
  from public.queue_entries q join public.visits v on v.id = q.visit_id
 where not v.is_emergency and v.outage_id is null;
comment on view public.v_queue_waiting_times is 'Queue wait (queued to called) and service time. Excludes emergencies and outage records.';

create view public.v_visit_total_times with (security_invoker = true) as
select v.id as visit_id, v.visit_date, v.initial_service_id as service_id, v.visit_source, v.arrived_at, v.completed_at,
       extract(epoch from v.completed_at - v.arrived_at) / 60 as total_time_min
  from public.visits v where v.status = 'completed' and not v.is_emergency and v.outage_id is null and v.reopened_at is null;
comment on view public.v_visit_total_times is 'Total time: check-in to visit completed.';

create view public.v_simulated_daily_summary with (security_invoker = true) as
select dataset_id, visit_date, count(*) as patients, avg(total_wait_min) as mean_total_wait_min, max(total_wait_min) as max_total_wait_min,
       avg(wait_before_consult_min) as mean_wait_before_consult_min, avg(time_in_rhu_min) as mean_time_in_rhu_min
  from public.simulated_visits group by 1, 2;
comment on view public.v_simulated_daily_summary is 'SIMULATED. Same columns as sheet daily_summary.';

create view public.v_simulated_barangay_counts with (security_invoker = true) as
select d.id as dataset_id, b.psgc10, b.barangay_name, b.pop_2024, count(s.ticket_no) as visits,
       case when b.pop_2024 > 0 then count(s.ticket_no) * 1000.0 / b.pop_2024 end as visits_per_1000_residents,
       count(s.ticket_no) filter (where s.service_name like 'AFHF%') as afhf_visits
  from public.simulated_datasets d cross join public.ref_barangay b
  left join public.simulated_visits s on s.dataset_id = d.id and s.barangay_psgc10 = b.psgc10
 where d.kind = 'visits' group by 1, 2, 3, 4;
comment on view public.v_simulated_barangay_counts is 'SIMULATED. Same columns as sheet barangay_map_counts.';

create view public.queue_board with (security_invoker = true) as
select b.queue_label, b.is_priority, s.name as station_name, b.status, b.called_at, s.is_paused, b.sort_key
  from public.public_queue_board b join public.stations s using (station_id)
 where b.queue_date = (now() at time zone 'Asia/Manila')::date;
comment on view public.queue_board is 'Waiting-area display, today only, readable without login. No names, no patient IDs, no priority group.';
grant select on public.queue_board to anon, authenticated;

create view public.my_queue_status with (security_invoker = true) as
select v.patient_id, v.id as visit_id, v.queue_label, v.status as visit_status, q.station_id, s.name as station_name, s.is_paused, q.status as step_status, q.called_at,
       case when q.status = 'waiting' then (select count(*) from public.public_queue_board o
          where o.station_id = b.station_id and o.queue_date = b.queue_date and o.status = 'waiting' and o.sort_key < b.sort_key) end as patients_ahead
  from public.visits v join public.patients p on p.id = v.patient_id and p.account_user_id = (select auth.uid())
  left join public.queue_entries q on q.visit_id = v.id and q.status in ('waiting', 'called', 'in_service')
  left join public.stations s on s.station_id = q.station_id
  left join public.public_queue_board b on b.queue_entry_id = q.id
 where v.visit_date = (now() at time zone 'Asia/Manila')::date;
comment on view public.my_queue_status is 'Live queue card on the patient phone (GUI): own and family visits today, with patients ahead.';
grant select on public.my_queue_status to authenticated;

grant select on public.v_queue_waiting_times, public.v_visit_total_times,
  public.v_simulated_daily_summary, public.v_simulated_barangay_counts to authenticated;

-- Slots left: patients cannot read other people's bookings, so only a number and the estimated turn are returned.
create function private.slot_availability(p_service_id text, p_date date)
returns table (slot_id bigint, starts_at time, ends_at time, slots_left integer, estimated_time time)
language sql stable security definer set search_path = '' as $$
  select sl.id, sl.starts_at, sl.ends_at, greatest(private.slot_places(sl.id, coalesce(ov.online_capacity, sl.online_capacity)) - count(a.id), 0)::integer,
         (select time '00:00' + private.slot_turn(sl.id, min(g), private.slot_places(sl.id, coalesce(ov.online_capacity, sl.online_capacity)))
            from generate_series(1, private.slot_places(sl.id, coalesce(ov.online_capacity, sl.online_capacity))) g
           where not exists (select 1 from public.appointments x where x.slot_id = sl.id and x.appointment_date = p_date and x.slot_position = g
                              and x.status in ('booked', 'checked_in', 'completed')))
    from public.schedule_slots sl join public.service_schedules sc on sc.id = sl.schedule_id
    join public.services sv on sv.service_id = sc.service_id
    left join public.slot_overrides ov on ov.slot_id = sl.id and ov.slot_date = p_date
    left join public.appointments a on a.slot_id = sl.id and a.appointment_date = p_date and a.status in ('booked', 'checked_in', 'completed')
   where private.is_active_user() and sc.service_id = p_service_id and sc.weekday = extract(isodow from p_date)
     and sl.is_active and sc.is_active and sv.is_active and coalesce(ov.is_open, true)
     and p_date between sc.effective_from and coalesce(sc.effective_to, 'infinity'::date)
     and (p_date + sl.starts_at) > (now() at time zone 'Asia/Manila')
     and not exists (select 1 from public.rhu_hours h where h.weekday = sc.weekday and not h.is_open)
     and not exists (select 1 from public.calendar_exceptions x where x.exception_date = p_date and (x.service_id is null or x.service_id = p_service_id)
                      and (x.exception_type <> 'special_hours' or sl.starts_at < x.opens_at or sl.ends_at > x.closes_at))
   group by sl.id, ov.online_capacity order by sl.starts_at
$$;
create function public.get_slot_availability(p_service_id text, p_date date)
returns table (slot_id bigint, starts_at time, ends_at time, slots_left integer, estimated_time time)
language sql stable security invoker set search_path = '' as $$ select * from private.slot_availability(p_service_id, p_date) $$;

revoke execute on function private.slot_availability(text, date), public.get_slot_availability(text, date) from public, anon;
grant execute on function private.slot_availability(text, date), public.get_slot_availability(text, date) to authenticated;

-- Realtime: subscribers still pass row level security.
alter publication supabase_realtime add table public.public_queue_board, public.queue_entries, public.visits, public.appointments, public.stations, public.service_disruptions;
