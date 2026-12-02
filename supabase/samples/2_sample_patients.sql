-- SAMPLE DATA, NOT REAL PATIENTS. Run 1_setup.sql first. delete_samples.sql removes it all.
-- 10 random rows (Python random, seed 2026) of the 520 in IntakeQueue_SIMULATED_Test_Data.xlsx, sheet visits.
-- The sheet has no names: names, birthdates (from the age) and contact numbers here are made up.
begin;

-- A. The exact rows, for the analytics.
insert into public.simulated_datasets (name, kind, file_name, description, row_count)
select 'SIMULATED sample (10 of 520 visits)', 'visits', 'IntakeQueue_SIMULATED_Test_Data.xlsx', 'Not real patients. 10 random rows for building the screens.', 10
 where not exists (select 1 from public.simulated_datasets where name = 'SIMULATED sample (10 of 520 visits)');
insert into public.simulated_visits (dataset_id, ticket_no, visit_date, weekday, booking_type, priority_group, sex, age_years, age_group, barangay_psgc10, barangay_name, service_id, service_name, needs_pharmacy, arrival, st1_start, st1_end, st1_wait_min, st2_start, st2_end, st2_wait_min, st3_start, st3_end, st3_wait_min, st4_start, st4_end, st4_wait_min, wait_before_consult_min, total_wait_min, time_in_rhu_min) values
  ((select id from public.simulated_datasets where name = 'SIMULATED sample (10 of 520 visits)'), 'Q-20261102-003', '2026-11-02', 'Monday', 'Walk-in', 'Senior citizen', 'F', 78, '60+', '0403412002', 'Barangay Zone I', 'SV01', 'General consultation', true, '07:51', '07:51', '07:56', 0, '07:57', '08:04', 0, '08:10', '08:17', 5.8, '08:18', '08:22', 0, 19, 5.8, 30.8),
  ((select id from public.simulated_datasets where name = 'SIMULATED sample (10 of 520 visits)'), 'Q-20261105-026', '2026-11-05', 'Thursday', 'Walk-in', 'None', 'M', 4, '0-4', '0403412013', 'San Isidro', 'SV01', 'General consultation', false, '13:36', '13:36', '13:38', 0, '13:42', '13:48', 3.4, '14:08', '14:16', 18.8, null, null, null, 32, 22.1, 40),
  ((select id from public.simulated_datasets where name = 'SIMULATED sample (10 of 520 visits)'), 'Q-20261106-010', '2026-11-06', 'Friday', 'Walk-in', 'Senior citizen', 'F', 84, '60+', '0403412010', 'San Antonio', 'SV01', 'General consultation', true, '09:04', '09:04', '09:07', 0, '09:08', '09:13', 0, '09:14', '09:22', 0, '09:23', '09:26', 0, 10.4, 0, 21.7),
  ((select id from public.simulated_datasets where name = 'SIMULATED sample (10 of 520 visits)'), 'Q-20261112-010', '2026-11-12', 'Thursday', 'Walk-in', 'None', 'M', 10, '10-19', '0403412011', 'San Buenaventura', 'SV01', 'General consultation', true, '08:29', '08:30', '08:33', 1.6, '08:49', '08:54', 14.8, '09:16', '09:25', 20.4, '09:26', '09:29', 0, 46.8, 36.8, 59.9),
  ((select id from public.simulated_datasets where name = 'SIMULATED sample (10 of 520 visits)'), 'Q-20261113-001', '2026-11-13', 'Friday', 'Online appointment', 'Senior citizen', 'F', 60, '60+', '0403412008', 'Barangay Zone VII', 'SV01', 'General consultation', true, '07:32', '07:32', '07:36', 0, '07:37', '07:42', 0, '07:42', '07:50', 0, '07:51', '07:53', 0, 10.1, 0, 20.9),
  ((select id from public.simulated_datasets where name = 'SIMULATED sample (10 of 520 visits)'), 'Q-20261118-007', '2026-11-18', 'Wednesday', 'Walk-in', 'Senior citizen', 'M', 79, '60+', '0000000000', 'Outside Luisiana', 'SV01', 'General consultation', false, '08:32', '08:32', '08:37', 0, '08:41', '08:47', 2.6, '08:54', '09:03', 6, null, null, null, 22.2, 8.6, 30.3),
  ((select id from public.simulated_datasets where name = 'SIMULATED sample (10 of 520 visits)'), 'Q-20261124-003', '2026-11-24', 'Tuesday', 'Online appointment', 'Senior citizen', 'F', 78, '60+', '0403412013', 'San Isidro', 'SV01', 'General consultation', false, '08:02', '08:02', '08:05', 0, '08:07', '08:13', 0, '08:18', '08:31', 3.6, null, null, null, 15.7, 3.6, 28.1),
  ((select id from public.simulated_datasets where name = 'SIMULATED sample (10 of 520 visits)'), 'Q-20261124-024', '2026-11-24', 'Tuesday', 'Walk-in', 'None', 'F', 2, '0-4', '0403412006', 'Barangay Zone V', 'SV01', 'General consultation', false, '14:03', '14:03', '14:07', 0, '14:11', '14:16', 2.2, '14:31', '14:39', 13.9, null, null, null, 28.1, 16.2, 35.7),
  ((select id from public.simulated_datasets where name = 'SIMULATED sample (10 of 520 visits)'), 'Q-20261127-004', '2026-11-27', 'Friday', 'Walk-in', 'None', 'F', 58, '20-59', '0403412012', 'San Diego', 'SV01', 'General consultation', true, '08:04', '08:04', '08:07', 0, '08:08', '08:16', 0, '08:17', '08:30', 0, '08:31', '08:35', 0, 13.8, 0, 31),
  ((select id from public.simulated_datasets where name = 'SIMULATED sample (10 of 520 visits)'), 'Q-20261127-016', '2026-11-27', 'Friday', 'Walk-in', 'None', 'F', 54, '20-59', '0403412011', 'San Buenaventura', 'SV01', 'General consultation', true, '13:48', '13:48', '13:51', 0, '13:51', '13:57', 0, '13:59', '14:08', 0, '14:10', '14:12', 0, 10.7, 0, 23.8)
on conflict do nothing;

-- B. The same 10 as patients, marked by their @sample.invalid email.
insert into public.patients (email, first_name, last_name, birthdate, sex, barangay_psgc10, outside_address, contact_number,
  guardian_name, guardian_contact_number, guardian_relationship, is_pwd)
select v.e, v.f, v.l, v.b, v.s::public.sex, v.br, v.o, v.c, v.g, v.gc, v.gr, v.pwd from (values
  ('sample01@sample.invalid', 'Althea', 'Sample', date '1948-08-30', 'F', '0403412002', null::text, '09170000001', null, null, null, null::boolean),
  ('sample02@sample.invalid', 'Benjie', 'Sample', date '2022-08-07', 'M', '0403412013', null::text, '09170000002', 'Guardian Sample', '09170000002', 'Parent', null::boolean),
  ('sample03@sample.invalid', 'Carmela', 'Sample', date '1942-07-15', 'F', '0403412010', null::text, '09170000003', null, null, null, null::boolean),
  ('sample04@sample.invalid', 'Dario', 'Sample', date '2016-06-22', 'M', '0403412011', null::text, '09170000004', 'Guardian Sample', '09170000004', 'Parent', null::boolean),
  ('sample05@sample.invalid', 'Elena', 'Sample', date '1966-05-30', 'F', '0403412008', null::text, '09170000005', null, null, null, null::boolean),
  ('sample06@sample.invalid', 'Florante', 'Sample', date '1947-05-07', 'M', '0000000000', 'Cavinti, Laguna', '09170000006', null, null, null, null::boolean),
  ('sample07@sample.invalid', 'Gloria', 'Sample', date '1948-04-14', 'F', '0403412013', null::text, '09170000007', null, null, null, null::boolean),
  ('sample08@sample.invalid', 'Hazel', 'Sample', date '2024-03-22', 'F', '0403412006', null::text, '09170000008', 'Guardian Sample', '09170000008', 'Parent', null::boolean),
  ('sample09@sample.invalid', 'Imelda', 'Sample', date '1968-02-28', 'F', '0403412012', null::text, '09170000009', null, null, null, null::boolean),
  ('sample10@sample.invalid', 'Josefa', 'Sample', date '1972-02-05', 'F', '0403412011', null::text, '09170000010', null, null, null, null::boolean)
) v(e, f, l, b, s, br, o, c, g, gc, gr, pwd)
where not exists (select 1 from public.patients p where p.email = v.e);

insert into public.patient_consents (patient_id, notice_id, consent_type, is_granted, granted_by_name, granted_by_relationship, channel)
select p.id, (select id from public.consent_notices where consent_type = 'data_privacy' order by id desc limit 1), 'data_privacy', true,
       coalesce(p.guardian_name, p.first_name || ' ' || p.last_name), case when p.guardian_name is null then 'self' else 'guardian' end, 'front_desk'
  from public.patients p
 where p.email like '%@sample.invalid' and not exists (select 1 from public.patient_consents c where c.patient_id = p.id);

-- C. Their finished visits, on the dates and times of the sheet. Queue numbers are only issued for today,
--    so each visit is made as today's and then moved to its date.
do $$
declare
  r record; v_id bigint; q record; k integer; t0 timestamptz; prev timestamptz; st timestamptz; en timestamptz;
  admin_id uuid := (select user_id from public.staff_profiles where role = 'admin' and approval_status = 'approved' order by created_at limit 1);
begin
  if admin_id is null then raise exception 'An approved admin is needed first'; end if;
  for r in select * from (values
    ('sample01@sample.invalid', date '2026-11-02', 'S01', 'senior'::text, 3, time '07:51', time '07:51', time '07:56', time '07:57', time '08:04', time '08:10', time '08:17', time '08:18', time '08:22'),
    ('sample02@sample.invalid', date '2026-11-05', 'S01', null::text, 26, time '13:36', time '13:36', time '13:38', time '13:42', time '13:48', time '14:08', time '14:16', null::time, null::time),
    ('sample03@sample.invalid', date '2026-11-06', 'S01', 'senior'::text, 10, time '09:04', time '09:04', time '09:07', time '09:08', time '09:13', time '09:14', time '09:22', time '09:23', time '09:26'),
    ('sample04@sample.invalid', date '2026-11-12', 'S01', null::text, 10, time '08:29', time '08:30', time '08:33', time '08:49', time '08:54', time '09:16', time '09:25', time '09:26', time '09:29'),
    ('sample05@sample.invalid', date '2026-11-13', 'S01', 'senior'::text, 1, time '07:32', time '07:32', time '07:36', time '07:37', time '07:42', time '07:42', time '07:50', time '07:51', time '07:53'),
    ('sample06@sample.invalid', date '2026-11-18', 'S01', 'senior'::text, 7, time '08:32', time '08:32', time '08:37', time '08:41', time '08:47', time '08:54', time '09:03', null::time, null::time),
    ('sample07@sample.invalid', date '2026-11-24', 'S01', 'senior'::text, 3, time '08:02', time '08:02', time '08:05', time '08:07', time '08:13', time '08:18', time '08:31', null::time, null::time),
    ('sample08@sample.invalid', date '2026-11-24', 'S01', null::text, 24, time '14:03', time '14:03', time '14:07', time '14:11', time '14:16', time '14:31', time '14:39', null::time, null::time),
    ('sample09@sample.invalid', date '2026-11-27', 'S01', null::text, 4, time '08:04', time '08:04', time '08:07', time '08:08', time '08:16', time '08:17', time '08:30', time '08:31', time '08:35'),
    ('sample10@sample.invalid', date '2026-11-27', 'S01', null::text, 16, time '13:48', time '13:48', time '13:51', time '13:51', time '13:57', time '13:59', time '14:08', time '14:10', time '14:12')
  ) v(email, d, service_id, prio, num, arrival, s1, e1, s2, e2, s3, e3, s4, e4)
  loop
    continue when exists (select 1 from public.visits x join public.patients p on p.id = x.patient_id where p.email = r.email and x.visit_date = r.d);
    t0 := (r.d + r.arrival) at time zone 'Asia/Manila';
    insert into public.visits (patient_id, initial_service_id, visit_source, visit_type, reason_for_consultation, is_priority, priority_group_code, priority_confirmed_by)
    select id, r.service_id, 'walk_in', 'new', 'Sample visit', r.prio is not null, r.prio, case when r.prio is not null then admin_id end
      from public.patients where email = r.email returning id into v_id;
    perform private.add_route(v_id, r.service_id);
    prev := t0;
    for q in select * from public.queue_entries where visit_id = v_id order by step_order loop
      k := substr(q.station_id, 3)::integer;
      st := (r.d + (array[r.s1, r.s2, r.s3, r.s4])[k]) at time zone 'Asia/Manila';
      en := (r.d + (array[r.e1, r.e2, r.e3, r.e4])[k]) at time zone 'Asia/Manila';
      if st is null then
        update public.queue_entries set status = 'not_needed', status_reason = 'No medicine prescribed' where id = q.id;
        update public.queue_entries set closed_at = prev where id = q.id;
        update public.queue_events set occurred_at = prev where queue_entry_id = q.id;
      else
        update public.queue_entries set status = 'waiting' where id = q.id;
        update public.queue_entries set status = 'called' where id = q.id;
        update public.queue_entries set status = 'in_service' where id = q.id;
        update public.queue_entries set status = 'completed' where id = q.id;
        -- The sheet's times are whole minutes, so a step can look like it starts before the last one ended.
        prev := least(prev, st);
        update public.queue_entries set queued_at = prev, original_queued_at = prev, line_at = prev,
               called_at = st, last_called_at = st, service_started_at = st, completed_at = en where id = q.id;
        update public.queue_events set occurred_at = case event_type when 'join' then prev when 'complete' then en else st end where queue_entry_id = q.id;
        prev := en;
      end if;
    end loop;
    update public.visit_services set status = 'completed', completed_at = prev where visit_id = v_id;
    update public.visits set status = 'completed', arrived_at = t0, completed_at = prev,
           priority_confirmed_at = case when is_priority then t0 end,
           visit_date = r.d, queue_number = r.num, queue_label = private.queue_label(queue_prefix, r.num),
           age_years = extract(year from age(r.d, (select birthdate from public.patients where id = patient_id)))
     where id = v_id;
  end loop;
  -- Give back the numbers borrowed from today.
  update private.queue_counters c set last_number = (select coalesce(max(n), 0) from (
      select queue_number n from public.visits where visit_date = c.visit_date and queue_prefix = c.queue_prefix
      union all select queue_number from public.appointments where appointment_date = c.visit_date and queue_prefix = c.queue_prefix) x)
   where c.visit_date = private.rhu_today();
end $$;

-- D. Three bookings on the next weekday, for the check-in page.
insert into public.appointments (patient_id, service_id, slot_id, appointment_date, starts_at, booking_channel, purpose_code)
select p.id, 'S01', sl.id, n.d, sl.starts_at, 'online', 'checkup'
  from (select private.rhu_today() + case extract(isodow from private.rhu_today()) when 5 then 3 when 6 then 2 else 1 end as d) n
  join public.service_schedules sc on sc.service_id = 'S01' and sc.weekday = extract(isodow from n.d)
  join public.schedule_slots sl on sl.schedule_id = sc.id and sl.starts_at = '08:00'
  join public.patients p on p.email in ('sample08@sample.invalid', 'sample09@sample.invalid', 'sample10@sample.invalid')
 where not exists (select 1 from public.appointments a where a.patient_id = p.id);

commit;
