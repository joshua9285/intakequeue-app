-- 12 Row level security. Deny by default; each table gets only the grants and policies below.
--   patient      own records and family members only, never staff-entered clinical records
--   front_desk   registration, booking, check-in, queue; no clinical records
--   health_staff queue and records of visits that pass through their assigned station(s)
--   admin        accounts, configuration, duplicates, audit; no clinical values
--   anon         landing page, registration lists and the public display only

grant usage on schema private to authenticated;
revoke all on all tables in schema private from public, anon, authenticated;
revoke execute on all functions in schema private from public, anon, authenticated;
grant execute on function private.staff_role(), private.is_staff(), private.has_role(public.staff_role[]), private.is_active_user(), private.at_station(text), private.can_diagnose(),
  private.owns_patient(bigint), private.owns_visit(bigint), private.can_access_visit(bigint), private.health_staff_sees_patient(bigint), private.rhu_today() to authenticated;

revoke all on all tables in schema public from anon, authenticated;
do $$ declare t text; begin
  for t in select relname from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- Lists ------------------------------------------------------------------------
do $$ declare t text; begin
  -- Readable before login
  foreach t in array array['ref_barangay','ref_facility','services','stations','consent_notices','rhu_hours','public_queue_board'] loop
    execute format('grant select on public.%I to anon, authenticated', t);
    execute format('create policy read_public on public.%I for select to anon, authenticated using (true)', t);
  end loop;
  -- For signed-in, active users
  foreach t in array array['ref_medical_condition','visit_purposes','service_stations','service_schedules','schedule_slots','slot_overrides','calendar_exceptions','priority_groups'] loop
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy read_signed_in on public.%I for select to authenticated using ((select private.is_active_user()))', t);
  end loop;
  -- For staff
  foreach t in array array['ref_morbidity_fhsis42','ref_vaccine','ref_exam_finding','ref_who_wfa_lms','ref_who_lhfa_lms','ref_who_wfl_lms','ref_who_wfh_lms',
      'ref_cvd_risk_sea','ts_disease_weekly_ph','ts_dengue_weekly_ph','fhsis_2024_luisiana','ref_data_source','system_settings',
      'simulated_datasets','simulation_parameters','simulated_visits','simulated_weekly_counts'] loop
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy read_staff on public.%I for select to authenticated using ((select private.is_staff()))', t);
  end loop;
  -- Admin manages all of the above (the display board is written by trigger only)
  foreach t in array array['ref_barangay','ref_facility','services','stations','consent_notices','rhu_hours','ref_medical_condition','visit_purposes','service_stations',
      'service_schedules','schedule_slots','slot_overrides','calendar_exceptions','priority_groups','ref_morbidity_fhsis42','ref_vaccine','ref_exam_finding',
      'ref_who_wfa_lms','ref_who_lhfa_lms','ref_who_wfl_lms','ref_who_wfh_lms','ref_cvd_risk_sea','ts_disease_weekly_ph','ts_dengue_weekly_ph',
      'fhsis_2024_luisiana','ref_data_source','system_settings','simulated_datasets','simulation_parameters','simulated_visits','simulated_weekly_counts'] loop
    execute format('grant insert, update, delete on public.%I to authenticated', t);
    execute format('create policy admin_insert on public.%I for insert to authenticated with check ((select private.has_role(''admin'')))', t);
    execute format('create policy admin_update on public.%I for update to authenticated using ((select private.has_role(''admin''))) with check ((select private.has_role(''admin'')))', t);
    execute format('create policy admin_delete on public.%I for delete to authenticated using ((select private.has_role(''admin'')))', t);
  end loop;
end $$;

-- Accounts ---------------------------------------------------------------------
grant select, update on public.user_profiles to authenticated;
create policy read on public.user_profiles for select to authenticated using (user_id = (select auth.uid()) or (select private.has_role('admin')));
create policy admin_update on public.user_profiles for update to authenticated
  using ((select private.has_role('admin'))) with check ((select private.has_role('admin')));

grant select, update on public.staff_profiles to authenticated;
create policy read on public.staff_profiles for select to authenticated using (user_id = (select auth.uid()) or (select private.is_staff()));
create policy admin_update on public.staff_profiles for update to authenticated
  using ((select private.has_role('admin'))) with check ((select private.has_role('admin')));

grant select, insert, update on public.staff_station_assignments to authenticated;
create policy read on public.staff_station_assignments for select to authenticated using ((select private.is_staff()));
create policy admin_insert on public.staff_station_assignments for insert to authenticated with check ((select private.has_role('admin')));
create policy admin_update on public.staff_station_assignments for update to authenticated
  using ((select private.has_role('admin'))) with check ((select private.has_role('admin')));

-- Patients and intake ------------------------------------------------------------
grant select, insert, update on public.patients to authenticated;
create policy read on public.patients for select to authenticated using (
  (account_user_id = (select auth.uid()) and archived_at is null and (select private.is_active_user()))
  or (select private.has_role('front_desk', 'admin')) or private.health_staff_sees_patient(id));
create policy add on public.patients for insert to authenticated with check (
  (account_user_id = (select auth.uid()) and (select private.is_active_user())) or (select private.has_role('front_desk', 'admin')));
create policy edit on public.patients for update to authenticated
  using ((account_user_id = (select auth.uid()) and archived_at is null and (select private.is_active_user())) or (select private.has_role('front_desk', 'admin')))
  with check ((account_user_id = (select auth.uid()) and (select private.is_active_user())) or (select private.has_role('front_desk', 'admin')));

grant select, insert on public.patient_consents to authenticated;
grant update (withdrawn_at, withdrawal_reason, withdrawal_recorded_by) on public.patient_consents to authenticated;
create policy read on public.patient_consents for select to authenticated using (
  private.owns_patient(patient_id) or (select private.has_role('front_desk', 'admin')) or private.health_staff_sees_patient(patient_id));
create policy add on public.patient_consents for insert to authenticated with check (
  (private.owns_patient(patient_id) and withdrawn_at is null and channel = 'online' and interviewer_staff_id is null)
  or (select private.has_role('front_desk', 'admin')));
create policy withdraw on public.patient_consents for update to authenticated
  using ((select private.has_role('front_desk', 'admin'))) with check (withdrawal_recorded_by = (select auth.uid()));

grant select, update on public.patient_duplicate_flags to authenticated;
create policy admin_read on public.patient_duplicate_flags for select to authenticated using ((select private.has_role('admin')));
create policy admin_update on public.patient_duplicate_flags for update to authenticated
  using ((select private.has_role('admin'))) with check ((select private.has_role('admin')));

do $$ declare t text; rule text := '(private.owns_patient(patient_id) or private.health_staff_sees_patient(patient_id))'; begin
  foreach t in array array['patient_medical_history','patient_medications'] loop
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    execute format('create policy read on public.%I for select to authenticated using (%s)', t, rule);
    execute format('create policy add on public.%I for insert to authenticated with check (%s)', t, rule);
    execute format('create policy edit on public.%I for update to authenticated using (%s) with check (%s)', t, rule, rule);
    execute format('create policy untick on public.%I for delete to authenticated using (%s)', t, rule);
  end loop;
end $$;

-- Appointments ---------------------------------------------------------------------
grant select, insert, update on public.appointments to authenticated;
create policy read on public.appointments for select to authenticated using (
  private.owns_patient(patient_id) or (select private.has_role('front_desk', 'admin')) or private.health_staff_sees_patient(patient_id));
create policy add on public.appointments for insert to authenticated
  with check (private.owns_patient(patient_id) or (select private.has_role('front_desk', 'admin')));
create policy edit on public.appointments for update to authenticated
  using (private.owns_patient(patient_id) or (select private.has_role('front_desk', 'admin')))
  with check (private.owns_patient(patient_id) or (select private.has_role('front_desk', 'admin')));

-- Visits and queue -------------------------------------------------------------------
-- Visits and queue change only through the functions of migration 14, never by direct writes.
grant select on public.visits to authenticated;
create policy read on public.visits for select to authenticated using (
  private.owns_patient(patient_id) or (select private.has_role('front_desk', 'admin')) or private.can_access_visit(id));

do $$ declare t text; rule text := '((select private.has_role(''front_desk'', ''admin'')) or private.can_access_visit(visit_id))'; begin
  foreach t in array array['visit_services','queue_entries'] loop
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy read on public.%I for select to authenticated using (private.owns_visit(visit_id) or %s)', t, rule);
  end loop;
end $$;

grant select on public.queue_events to authenticated;
create policy read on public.queue_events for select to authenticated using (
  (select private.has_role('front_desk', 'admin')) or exists (
    select 1 from public.queue_entries q where q.id = queue_entry_id and private.can_access_visit(q.visit_id)));

grant select, insert, update on public.station_pauses to authenticated;
create policy read on public.station_pauses for select to authenticated using ((select private.is_staff()));
create policy add on public.station_pauses for insert to authenticated
  with check ((select private.has_role('front_desk', 'admin')) or ((select private.is_staff()) and private.at_station(station_id)));
create policy edit on public.station_pauses for update to authenticated
  using ((select private.has_role('front_desk', 'admin')) or ((select private.is_staff()) and private.at_station(station_id)))
  with check ((select private.has_role('front_desk', 'admin')) or ((select private.is_staff()) and private.at_station(station_id)));

-- Anyone may see that the queue is delayed, but not which visit caused it. Written by functions only.
grant select (id, kind, station_id, blocks_calls, starts_at, expected_end_at, ended_at, public_message) on public.service_disruptions to anon, authenticated;
create policy read_public on public.service_disruptions for select to anon, authenticated using (true);

grant select, insert, update on public.system_outages to authenticated;
create policy read on public.system_outages for select to authenticated using ((select private.is_staff()));
create policy add on public.system_outages for insert to authenticated with check ((select private.has_role('front_desk', 'admin')));
create policy edit on public.system_outages for update to authenticated
  using ((select private.has_role('front_desk', 'admin'))) with check ((select private.has_role('front_desk', 'admin')));

-- Clinical records: health staff of the visit. Only the author may correct an entry. --------
do $$ declare t text; begin
  foreach t in array array['service_encounters','vital_signs','pedia_measurements','philhealth_assessments','ncd_assessments','physical_exams',
      'dispensings'] loop
    execute format('grant select, insert, update on public.%I to authenticated', t);
    execute format('create policy read on public.%I for select to authenticated using (private.can_access_visit(visit_id))', t);
    execute format('create policy add on public.%I for insert to authenticated with check (private.can_access_visit(visit_id))', t);
    execute format('create policy edit on public.%I for update to authenticated using (recorded_by = (select auth.uid()) and private.can_access_visit(visit_id)) with check (recorded_by = (select auth.uid()) and private.can_access_visit(visit_id))', t);
  end loop;
  -- Consultation, diagnosis and referral: only professionals an admin allowed to diagnose.
  foreach t in array array['consultations','referrals'] loop
    execute format('grant select, insert, update on public.%I to authenticated', t);
    execute format('create policy read on public.%I for select to authenticated using (private.can_access_visit(visit_id))', t);
    execute format('create policy add on public.%I for insert to authenticated with check ((select private.can_diagnose()) and private.can_access_visit(visit_id))', t);
    execute format('create policy edit on public.%I for update to authenticated using (recorded_by = (select auth.uid()) and (select private.can_diagnose()) and private.can_access_visit(visit_id)) with check (recorded_by = (select auth.uid()) and (select private.can_diagnose()) and private.can_access_visit(visit_id))', t);
  end loop;
  foreach t in array array['patient_health_profiles','patient_menstrual_histories','patient_pregnancy_histories','patient_immunizations'] loop
    execute format('grant select, insert, update on public.%I to authenticated', t);
    execute format('create policy read on public.%I for select to authenticated using (private.health_staff_sees_patient(patient_id))', t);
    execute format('create policy add on public.%I for insert to authenticated with check (private.health_staff_sees_patient(patient_id))', t);
    execute format('create policy edit on public.%I for update to authenticated using (private.health_staff_sees_patient(patient_id)) with check (private.health_staff_sees_patient(patient_id))', t);
  end loop;
end $$;

do $$ declare t record; begin
  for t in select * from (values
      ('consultation_diagnoses', 'public.consultations',  'consultation_id',  'recorded_by = (select auth.uid()) and (select private.can_diagnose()) and '),
      ('physical_exam_findings', 'public.physical_exams', 'physical_exam_id', '')) v(child, parent, fk, author) loop
    execute format('grant select, insert, update on public.%I to authenticated', t.child);
    execute format('create policy read on public.%I for select to authenticated using (exists (select 1 from %s p where p.id = %I and private.can_access_visit(p.visit_id)))', t.child, t.parent, t.fk);
    execute format('create policy add on public.%I for insert to authenticated with check (%s exists (select 1 from %s p where p.id = %I and private.can_access_visit(p.visit_id)))', t.child,
      case t.child when 'consultation_diagnoses' then '(select private.can_diagnose()) and' else '' end, t.parent, t.fk);
    execute format('create policy edit on public.%I for update to authenticated using (%s exists (select 1 from %s p where p.id = %I and private.can_access_visit(p.visit_id))) with check (%s exists (select 1 from %s p where p.id = %I and private.can_access_visit(p.visit_id)))',
      t.child, t.author, t.parent, t.fk, t.author, t.parent, t.fk);
  end loop;
end $$;
grant delete on public.physical_exam_findings to authenticated;
create policy untick on public.physical_exam_findings for delete to authenticated using (exists (
  select 1 from public.physical_exams e where e.id = physical_exam_id and e.recorded_by = (select auth.uid()) and private.can_access_visit(e.visit_id)));

-- Analytics ----------------------------------------------------------------------------
grant select, insert on public.prediction_runs, public.prediction_run_barangays, public.prediction_points to authenticated;
create policy read_staff on public.prediction_runs for select to authenticated using ((select private.is_staff()));
create policy read_staff on public.prediction_run_barangays for select to authenticated using ((select private.is_staff()));
create policy read_staff on public.prediction_points for select to authenticated using ((select private.is_staff()));
create policy add on public.prediction_runs for insert to authenticated with check ((select private.is_staff()) and run_by = (select auth.uid()));
create policy add on public.prediction_run_barangays for insert to authenticated with check (exists (
  select 1 from public.prediction_runs r where r.id = prediction_run_id and r.run_by = (select auth.uid())));
create policy add on public.prediction_points for insert to authenticated with check (exists (
  select 1 from public.prediction_runs r where r.id = prediction_run_id and r.run_by = (select auth.uid())));

grant select, insert on public.report_exports to authenticated;
create policy read on public.report_exports for select to authenticated using (recorded_by = (select auth.uid()) or (select private.has_role('admin')));
create policy add on public.report_exports for insert to authenticated with check ((select private.is_staff()));

-- Governance -----------------------------------------------------------------------------
grant select, insert, update on public.data_privacy_requests to authenticated;
create policy read on public.data_privacy_requests for select to authenticated using ((select private.has_role('admin')) or private.owns_patient(patient_id));
create policy add on public.data_privacy_requests for insert to authenticated with check ((select private.has_role('admin'))
  or (private.owns_patient(patient_id) and requested_by = (select auth.uid()) and status = 'received' and completed_at is null and completed_by is null
      and identity_verified_by is null and identity_verified_at is null));
create policy admin_update on public.data_privacy_requests for update to authenticated
  using ((select private.has_role('admin'))) with check ((select private.has_role('admin')));

grant select on public.audit_logs, public.audit_log_values to authenticated;
create policy admin_read on public.audit_logs for select to authenticated using ((select private.has_role('admin')));
create policy admin_read on public.audit_log_values for select to authenticated using (
  (select private.has_role('admin')) and exists (select 1 from public.audit_logs l where l.id = audit_log_id and not l.is_clinical));
