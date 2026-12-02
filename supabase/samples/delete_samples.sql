-- Removes the SAMPLE DATA of 2_sample_patients.sql and 3_queue_today.sql. Run before pilot testing.
-- Keeps 1_setup.sql (stations, services, settings). The audit log keeps its history.
-- If a screen saved clinical notes for a sample patient, this stops with an error and deletes nothing.
begin;
create temp table sp on commit drop as select id from public.patients where email like '%@sample.invalid';
create temp table sv on commit drop as select id from public.visits where patient_id in (select id from sp);
delete from public.queue_events where queue_entry_id in (select id from public.queue_entries where visit_id in (select id from sv));
update public.queue_entries set transferred_to_entry_id = null where visit_id in (select id from sv) and transferred_to_entry_id is not null;
delete from public.queue_entries where visit_id in (select id from sv);
delete from public.visit_services where visit_id in (select id from sv);
delete from public.visits where id in (select id from sv);
delete from public.appointments where patient_id in (select id from sp);
delete from public.patient_duplicate_flags where patient_id in (select id from sp) or possible_match_id in (select id from sp);
delete from public.patient_consents where patient_id in (select id from sp);
delete from public.patients where id in (select id from sp);
delete from public.simulated_datasets where name = 'SIMULATED sample (10 of 520 visits)';
commit;
