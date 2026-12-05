-- 28 Reports: leading diagnosis categories by sex and age group, and a data quality check.
-- Counts only. A cell below system_settings.small_count_threshold is not sent (is_suppressed), like the barangay map.
-- Every report here is for staff; the diagnosis categories only for health staff and admin, like the possible trends.

-- 1. Primary diagnosis category per sex and age group (age on the day of the visit). The filter is applied before counting.
create function private.diagnosis_counts(p_from date, p_to date, p_sex text default null, p_age_group text default null)
returns table (morbidity_id text, sex text, age_group text, cases bigint, is_suppressed boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.check_who(p_sex, p_age_group);
  return query
  select c.m, c.s, c.a, case when c.n >= coalesce(private.setting_int('small_count_threshold'), 0) then c.n end,
         c.n < coalesce(private.setting_int('small_count_threshold'), 0)
    from (select d.morbidity_id m, p.sex::text s, private.age_group_of(p.birthdate, v.visit_date) a, count(*) n
            from public.consultation_diagnoses d
            join public.consultations k on k.id = d.consultation_id
            join public.visits v on v.id = k.visit_id
            join public.patients p on p.id = v.patient_id
           where private.has_role('health_staff', 'admin') and d.is_primary and v.status <> 'cancelled'
             and v.visit_date between p_from and p_to
             and (p_sex is null or p.sex::text = p_sex)
             and (p_age_group is null or private.age_group_of(p.birthdate, v.visit_date) = p_age_group)
           group by 1, 2, 3) c;
end $$;

create function public.diagnosis_counts(p_from date, p_to date, p_sex text default null, p_age_group text default null)
returns table (morbidity_id text, sex text, age_group text, cases bigint, is_suppressed boolean)
language sql stable security invoker set search_path = '' as $$ select * from private.diagnosis_counts(p_from, p_to, p_sex, p_age_group) $$;

-- The same for a simulated dataset: [[category, sex, age group, cases], ...]. Staff only (row level security).
create function public.simulated_diagnosis_counts(p_dataset bigint, p_from date, p_to date, p_sex text default null, p_age_group text default null)
returns jsonb language sql stable security invoker set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_array(morbidity_id, sex, age_group, n) order by morbidity_id, sex, age_group), '[]') from (
    select morbidity_id, sex::text sex, age_group, count(*) n from public.simulated_visits
     where dataset_id = p_dataset and morbidity_id is not null and visit_date between p_from and p_to
       and (p_sex is null or sex::text = p_sex) and (p_age_group is null or age_group = p_age_group)
     group by 1, 2, 3) t
$$;

-- 2. What is missing from the records of a period, so the numbers can be trusted (or not). Totals only, no names.
--    The diagnosis items are null for staff who may not see diagnosis categories.
create function private.report_data_quality(p_from date, p_to date) returns jsonb
language sql stable security definer set search_path = '' as $$
  select case when not private.is_staff() then null else jsonb_build_object(
    'visits', (select count(*) from public.visits v where v.visit_date between p_from and p_to and v.status <> 'cancelled'),
    'no_barangay', (select count(*) from public.visits v where v.visit_date between p_from and p_to and v.status <> 'cancelled' and v.barangay_psgc10 is null),
    'steps_missing_times', (select count(*) from public.queue_entries q join public.visits v on v.id = q.visit_id
        where v.visit_date between p_from and p_to and v.status <> 'cancelled' and not v.is_emergency and v.outage_id is null
          and q.status = 'completed' and (q.original_queued_at is null or q.called_at is null or q.service_started_at is null or q.completed_at is null)),
    'consultations', case when private.has_role('health_staff', 'admin') then (select count(*) from public.consultations k
        join public.visits v on v.id = k.visit_id where v.visit_date between p_from and p_to and v.status <> 'cancelled') end,
    'consultations_without_diagnosis', case when private.has_role('health_staff', 'admin') then (select count(*) from public.consultations k
        join public.visits v on v.id = k.visit_id where v.visit_date between p_from and p_to and v.status <> 'cancelled'
          and not exists (select 1 from public.consultation_diagnoses d where d.consultation_id = k.id and d.is_primary)) end
  ) end
$$;
create function public.report_data_quality(p_from date, p_to date) returns jsonb
language sql stable security invoker set search_path = '' as $$ select private.report_data_quality(p_from, p_to) $$;

revoke all on function private.diagnosis_counts(date, date, text, text), public.diagnosis_counts(date, date, text, text),
  public.simulated_diagnosis_counts(bigint, date, date, text, text),
  private.report_data_quality(date, date), public.report_data_quality(date, date) from public, anon;
grant execute on function private.diagnosis_counts(date, date, text, text), public.diagnosis_counts(date, date, text, text),
  public.simulated_diagnosis_counts(bigint, date, date, text, text),
  private.report_data_quality(date, date), public.report_data_quality(date, date) to authenticated;
grant execute on function private.diagnosis_counts(date, date, text, text), private.report_data_quality(date, date) to service_role;

notify pgrst, 'reload schema';
