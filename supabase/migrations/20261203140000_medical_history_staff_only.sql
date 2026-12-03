-- 19 Medical history and medications are clinical information: health staff only (migration 12 also let the patient in).
-- Same rule as the other patient-level clinical tables. Safe to run again.
do $$ declare t text; rule text := 'private.health_staff_sees_patient(patient_id)'; begin
  foreach t in array array['patient_medical_history','patient_medications'] loop
    execute format('alter policy read on public.%I using (%s)', t, rule);
    execute format('alter policy add on public.%I with check (%s)', t, rule);
    execute format('alter policy edit on public.%I using (%s) with check (%s)', t, rule, rule);
    execute format('alter policy untick on public.%I using (%s)', t, rule);
  end loop;
end $$;
