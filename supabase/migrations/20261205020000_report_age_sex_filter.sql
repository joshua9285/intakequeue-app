-- 27 Reports: filter the dashboard and the barangay map by sex and age group.
-- The filter is applied in the database, before anything is counted, so a small count is hidden after filtering
-- (system_settings.small_count_threshold), and the screens never receive age or sex of any patient.
-- Age is the age on the day of the visit. The five bands are the ones of the simulated datasets, so one filter works for both:
-- 0-4, 5-9, 10-19 (adolescent clinic), 20-59, 60+.

create function private.age_group_of(p_birthdate date, p_on date) returns text
language sql immutable set search_path = '' as $$
  select case
    when p_birthdate is null then null
    when extract(year from age(p_on, p_birthdate)) < 5 then '0-4'
    when extract(year from age(p_on, p_birthdate)) < 10 then '5-9'
    when extract(year from age(p_on, p_birthdate)) < 20 then '10-19'
    when extract(year from age(p_on, p_birthdate)) < 60 then '20-59'
    else '60+'
  end
$$;

create function private.check_who(p_sex text, p_age_group text) returns void
language plpgsql immutable set search_path = '' as $$
begin
  if p_sex is not null and p_sex not in ('M', 'F') then
    raise exception 'Unknown sex filter' using errcode = 'invalid_parameter_value';
  end if;
  if p_age_group is not null and p_age_group not in ('0-4', '5-9', '10-19', '20-59', '60+') then
    raise exception 'Unknown age group' using errcode = 'invalid_parameter_value';
  end if;
end $$;

-- The two-argument versions are replaced by ones with the filter (empty means everyone).
drop function public.report_visits(date, date), private.report_visits(date, date);
drop function public.barangay_service_counts(date, date), private.barangay_service_counts(date, date);

create function private.report_visits(p_from date, p_to date, p_sex text default null, p_age_group text default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare r jsonb;
begin
  perform private.check_who(p_sex, p_age_group);
  r := (
    select coalesce(jsonb_agg(jsonb_build_object(
        'date', v.visit_date, 'service_id', v.initial_service_id, 'service', s.name, 'booked', v.visit_source <> 'walk_in', 'status', v.status,
        'emergency', v.is_emergency, 'outage', v.outage_id is not null, 'arrived_at', v.arrived_at,
        'total', case when v.status = 'completed' and v.reopened_at is null then round(extract(epoch from v.completed_at - v.arrived_at) / 60, 2) end,
        'steps', (select coalesce(jsonb_agg(jsonb_build_object('station', q.station_id, 'status', q.status,
                      'wait', round(extract(epoch from q.called_at - q.original_queued_at) / 60, 2),
                      'service', round(extract(epoch from q.completed_at - q.service_started_at) / 60, 2)) order by q.id), '[]')
                    from public.queue_entries q where q.visit_id = v.id and q.status not in ('pending', 'not_needed'))) order by v.id), '[]')
      from public.visits v join public.services s on s.service_id = v.initial_service_id
      join public.patients p on p.id = v.patient_id
     where private.is_staff() and v.visit_date between p_from and p_to and v.status <> 'cancelled'
       and (p_sex is null or p.sex::text = p_sex)
       and (p_age_group is null or private.age_group_of(p.birthdate, v.visit_date) = p_age_group));
  -- A filtered group smaller than the privacy limit is not sent at all, like a small count on the map.
  if (p_sex is not null or p_age_group is not null) and jsonb_array_length(r) < coalesce(private.setting_int('small_count_threshold'), 0) then
    return '[]'::jsonb;
  end if;
  return r;
end $$;

create function private.barangay_service_counts(p_from date, p_to date, p_sex text default null, p_age_group text default null)
returns table (barangay_psgc10 text, service_id text, patients bigint, is_suppressed boolean)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.check_who(p_sex, p_age_group);
  return query
  select c.b, c.s, case when c.n >= coalesce(private.setting_int('small_count_threshold'), 0) then c.n end, c.n < coalesce(private.setting_int('small_count_threshold'), 0)
    from (select v.barangay_psgc10 b, s.service_id s, count(distinct coalesce(p.merged_into_patient_id, p.id)) n
            from public.visits v join public.patients p on p.id = v.patient_id
            join public.visit_services s on s.visit_id = v.id and s.status <> 'cancelled'
           where private.is_staff() and v.visit_date between p_from and p_to and v.status <> 'cancelled'
             and (p_sex is null or p.sex::text = p_sex)
             and (p_age_group is null or private.age_group_of(p.birthdate, v.visit_date) = p_age_group)
           group by 1, 2) c;
end $$;

create function public.report_visits(p_from date, p_to date, p_sex text default null, p_age_group text default null) returns jsonb
language sql stable security invoker set search_path = '' as $$ select private.report_visits(p_from, p_to, p_sex, p_age_group) $$;
create function public.barangay_service_counts(p_from date, p_to date, p_sex text default null, p_age_group text default null)
returns table (barangay_psgc10 text, service_id text, patients bigint, is_suppressed boolean)
language sql stable security invoker set search_path = '' as $$ select * from private.barangay_service_counts(p_from, p_to, p_sex, p_age_group) $$;

revoke all on function private.report_visits(date, date, text, text), public.report_visits(date, date, text, text),
  private.barangay_service_counts(date, date, text, text), public.barangay_service_counts(date, date, text, text),
  private.age_group_of(date, date), private.check_who(text, text) from public, anon;
grant execute on function private.report_visits(date, date, text, text), public.report_visits(date, date, text, text),
  private.barangay_service_counts(date, date, text, text), public.barangay_service_counts(date, date, text, text),
  private.age_group_of(date, date), private.check_who(text, text) to authenticated;
grant execute on function private.report_visits(date, date, text, text), private.barangay_service_counts(date, date, text, text),
  private.age_group_of(date, date), private.check_who(text, text) to service_role;

-- The same filter for the simulated datasets (they carry sex and age group). The signatures change, so the old ones go.
drop function public.simulated_dashboard(bigint, date, date, text, text);
drop function public.simulated_barangay_counts(bigint, date, date);
create function public.simulated_dashboard(p_dataset bigint, p_from date, p_to date, p_service text default null, p_station text default null,
  p_sex text default null, p_age_group text default null)
returns jsonb language sql stable security invoker set search_path = '' as $$
  with v as not materialized (
    select * from public.simulated_visits
     where dataset_id = p_dataset and visit_date between p_from and p_to
       and (p_service is null or service_id = p_service)
       and (p_sex is null or sex::text = p_sex) and (p_age_group is null or age_group = p_age_group)
       and (p_station is null or case p_station when 'ST1' then st1_start when 'ST2' then st2_start when 'ST3' then st3_start when 'ST4' then st4_start end is not null)
  ), one as (
    select count(*) n, count(*) filter (where booking_type <> 'Walk-in') booked, round(avg(time_in_rhu_min), 2) total,
           count(st1_start) n1, sum(st1_wait_min) filter (where st1_start is not null) w1, count(st1_wait_min) filter (where st1_start is not null) c1, round(avg(extract(epoch from st1_end - st1_start) / 60), 2) s1,
           count(st2_start) n2, sum(st2_wait_min) filter (where st2_start is not null) w2, count(st2_wait_min) filter (where st2_start is not null) c2, round(avg(extract(epoch from st2_end - st2_start) / 60), 2) s2,
           count(st3_start) n3, sum(st3_wait_min) filter (where st3_start is not null) w3, count(st3_wait_min) filter (where st3_start is not null) c3, round(avg(extract(epoch from st3_end - st3_start) / 60), 2) s3,
           count(st4_start) n4, sum(st4_wait_min) filter (where st4_start is not null) w4, count(st4_wait_min) filter (where st4_start is not null) c4, round(avg(extract(epoch from st4_end - st4_start) / 60), 2) s4
      from v
  ), g as materialized (   -- one pass for the three groupings: k = 3 by day, 5 by hour, 6 by service
    select visit_date d, extract(hour from arrival)::int h, service_name s, count(*) n, grouping(visit_date, extract(hour from arrival)::int, service_name) k
      from v group by grouping sets ((visit_date), (extract(hour from arrival)::int), (service_name))
  )
  select jsonb_build_object(
    'patients', one.n, 'booked', one.booked, 'total', one.total,
    'wait', round((coalesce(w1, 0) + coalesce(w2, 0) + coalesce(w3, 0) + coalesce(w4, 0)) / nullif(c1 + c2 + c3 + c4, 0), 2),
    'stations', (select coalesce(jsonb_agg(jsonb_build_array(st, x.n, round(w / nullif(c, 0), 2), x.s) order by st), '[]') from (values
        ('ST1', n1, w1, c1, s1), ('ST2', n2, w2, c2, s2), ('ST3', n3, w3, c3, s3), ('ST4', n4, w4, c4, s4)) x (st, n, w, c, s) where x.n > 0),
    'days', (select coalesce(jsonb_agg(jsonb_build_array(d, n) order by d), '[]') from g where k = 3),
    'hours', (select coalesce(jsonb_agg(jsonb_build_array(h, n) order by h), '[]') from g where k = 5),
    'by_service', (select coalesce(jsonb_agg(jsonb_build_array(s, n) order by n desc, s), '[]') from g where k = 6),
    'services', (select coalesce(jsonb_agg(jsonb_build_array(service_id, service_name) order by service_name), '[]') from (
        select service_id, service_name from public.simulated_visits where dataset_id = p_dataset and visit_date between p_from and p_to group by 1, 2) t))
    from one
$$;
create function public.simulated_barangay_counts(p_dataset bigint, p_from date, p_to date, p_sex text default null, p_age_group text default null)
returns jsonb language sql stable security invoker set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_array(barangay_psgc10, service_name, n)), '[]') from (
    select barangay_psgc10, service_name, count(*) n from public.simulated_visits
     where dataset_id = p_dataset and visit_date between p_from and p_to
       and (p_sex is null or sex::text = p_sex) and (p_age_group is null or age_group = p_age_group)
     group by 1, 2) t
$$;
revoke all on function public.simulated_dashboard(bigint, date, date, text, text, text, text), public.simulated_barangay_counts(bigint, date, date, text, text) from public, anon;
grant execute on function public.simulated_dashboard(bigint, date, date, text, text, text, text), public.simulated_barangay_counts(bigint, date, date, text, text) to authenticated;

notify pgrst, 'reload schema';
