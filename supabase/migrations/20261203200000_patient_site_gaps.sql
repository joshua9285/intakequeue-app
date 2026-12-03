-- 21 Two small answers for the patient site. Safe to run again. Each returns only yes or no, never a name or a reason.

-- 1. "Possible existing record" (GUI Fig. 25): is someone with this name and birthdate already registered?
--    Only a logged-in, active account may ask, and the answer is yes or no. The system never merges people: an admin
--    decides later (patient_duplicate_flags), so a real namesake can still continue.
create or replace function private.possible_existing_record(p_first_name text, p_last_name text, p_birthdate date) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.is_active_user() and exists (
    select 1 from public.patients p
    where lower(p.first_name) = lower(btrim(p_first_name)) and lower(p.last_name) = lower(btrim(p_last_name))
      and p.birthdate = p_birthdate and p.merged_into_patient_id is null and p.anonymized_at is null)
$$;
create or replace function public.possible_existing_record(p_first_name text, p_last_name text, p_birthdate date) returns boolean
language sql stable security invoker set search_path = '' as $$
  select private.possible_existing_record(p_first_name, p_last_name, p_birthdate)
$$;
revoke all on function private.possible_existing_record(text, text, date), public.possible_existing_record(text, text, date) from public, anon;
grant execute on function private.possible_existing_record(text, text, date), public.possible_existing_record(text, text, date) to authenticated;

-- 2. Is the RHU working on paper right now (an outage is open)? Patients and the waiting-room screen may ask, logged in or
--    not. The outage log itself (reason, who recorded it) stays staff only.
--    The one function here that is open to anon on purpose, so the logic sits in it: anon cannot enter the private schema.
create or replace function public.rhu_working_on_paper() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.system_outages where ended_at is null and started_at <= now())
$$;
revoke all on function public.rhu_working_on_paper() from public;
grant execute on function public.rhu_working_on_paper() to anon, authenticated;

notify pgrst, 'reload schema';
