-- 20 Four small fixes found by supabase/tests. Safe to run again.

-- 1. The consent time of someone who is not staff is always the time it was saved, so it cannot be backdated.
--    Staff may enter an earlier time: a paper consent typed in after an outage.
create or replace function private.stamp_consent_time() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select auth.uid()) is not null and not private.is_staff() then new.consented_at := now(); end if;
  return new;
end $$;
revoke execute on function private.stamp_consent_time() from public, anon, authenticated;
drop trigger if exists stamp_consent_time on public.patient_consents;
create trigger stamp_consent_time before insert on public.patient_consents
  for each row execute function private.stamp_consent_time();

-- 2. Staff name only themselves as the interviewer of a consent.
alter policy add on public.patient_consents with check (
  (private.owns_patient(patient_id) and withdrawn_at is null and channel = 'online' and interviewer_staff_id is null)
  or ((select private.has_role('front_desk', 'admin')) and (interviewer_staff_id is null or interviewer_staff_id = (select auth.uid()))));

-- 3. Only the author corrects an exam finding or a history taken at a visit, like the other clinical records.
--    patient_health_profiles (blood type) is one shared row per patient, so any health staff of the patient may still
--    correct it, with a reason; the audit log records who.
do $$ declare t text; mine text := 'recorded_by = (select auth.uid()) and private.health_staff_sees_patient(patient_id)';
  exam text := 'exists (select 1 from public.physical_exams p where p.id = physical_exam_id and p.recorded_by = (select auth.uid()) and private.can_access_visit(p.visit_id))'; begin
  foreach t in array array['patient_menstrual_histories','patient_pregnancy_histories'] loop
    execute format('alter policy edit on public.%I using (%s) with check (%s)', t, mine, mine);
  end loop;
  execute format('alter policy add on public.physical_exam_findings with check (%s)', exam);
  execute format('alter policy edit on public.physical_exam_findings using (%s) with check (%s)', exam, exam);
end $$;

-- 4. A rejected staff account is not an active user, so it no longer reads schedules.
create or replace function private.is_active_user() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.user_profiles where user_id = (select auth.uid()) and is_active)
     and not exists (select 1 from public.staff_profiles where user_id = (select auth.uid()) and approval_status = 'rejected')
$$;
