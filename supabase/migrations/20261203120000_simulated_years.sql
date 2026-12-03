-- 18 Simulated visits of several years (tens of thousands of rows): the database adds them up for the reports,
-- so the browser never downloads every visit. Safe to run again.
-- All functions are security invoker: row level security (staff only) still decides what is read.

alter table public.simulated_visits add column if not exists morbidity_id text references public.ref_morbidity_fhsis42 (morbidity_id);
comment on column public.simulated_visits.morbidity_id is 'SIMULATED diagnosis category, for the weekly counts of the forecast.';
comment on column public.simulated_visits.service_id is 'SV01-SV11 of the first simulated file; S01-S24 (services) from the 2020-2026 dataset on.';
alter table public.simulated_datasets add column if not exists counted_from bigint references public.simulated_datasets (id) on delete set null;
comment on column public.simulated_datasets.counted_from is 'Weekly counts only: the simulated visits they were counted from, if any.';
create index if not exists simulated_visits_dataset_date_idx on public.simulated_visits (dataset_id, visit_date);
create index if not exists simulated_visits_morbidity_idx on public.simulated_visits (dataset_id, morbidity_id, visit_date) where morbidity_id is not null;

-- Everything the dashboard shows for a period, service and station.
create or replace function public.simulated_dashboard(p_dataset bigint, p_from date, p_to date, p_service text default null, p_station text default null)
returns jsonb language sql stable security invoker set search_path = '' as $$
  with period as materialized (
    select * from public.simulated_visits where dataset_id = p_dataset and visit_date between p_from and p_to
  ), v as materialized (
    select * from period
     where (p_service is null or service_id = p_service)
       and (p_station is null or case p_station when 'ST1' then st1_start when 'ST2' then st2_start when 'ST3' then st3_start when 'ST4' then st4_start end is not null)
  ), s as materialized (
    select x.* from v cross join lateral (values
      ('ST1', st1_wait_min, st1_start, st1_end), ('ST2', st2_wait_min, st2_start, st2_end),
      ('ST3', st3_wait_min, st3_start, st3_end), ('ST4', st4_wait_min, st4_start, st4_end)) x (station, wait, a, b)
     where x.a is not null
  )
  select jsonb_build_object(
    'patients', (select count(*) from v),
    'booked', (select count(*) from v where booking_type <> 'Walk-in'),
    'total', (select round(avg(time_in_rhu_min), 2) from v),
    'wait', (select round(avg(wait), 2) from s),
    'stations', (select coalesce(jsonb_agg(jsonb_build_array(station, n, wait, service)), '[]') from (
        select station, count(*) n, round(avg(wait), 2) wait, round(avg(extract(epoch from b - a) / 60), 2) service from s group by 1) t),
    'days', (select coalesce(jsonb_agg(jsonb_build_array(visit_date, n) order by visit_date), '[]') from (select visit_date, count(*) n from v group by 1) t),
    'hours', (select coalesce(jsonb_agg(jsonb_build_array(h, n) order by h), '[]') from (select extract(hour from arrival)::int h, count(*) n from v group by 1) t),
    'by_service', (select coalesce(jsonb_agg(jsonb_build_array(service_name, n) order by n desc, service_name), '[]') from (select service_name, count(*) n from v group by 1) t),
    'services', (select coalesce(jsonb_agg(jsonb_build_array(service_id, service_name) order by service_name), '[]') from (select distinct service_id, service_name from period) t))
$$;

-- [barangay, service, patients] for the map.
create or replace function public.simulated_barangay_counts(p_dataset bigint, p_from date, p_to date)
returns jsonb language sql stable security invoker set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_array(barangay_psgc10, service_name, n)), '[]') from (
    select barangay_psgc10, service_name, count(*) n from public.simulated_visits
     where dataset_id = p_dataset and visit_date between p_from and p_to group by 1, 2) t
$$;

-- [year, month, service, patients, last day] to compare the years.
create or replace function public.simulated_months(p_dataset bigint)
returns jsonb language sql stable security invoker set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_array(y, m, service_name, n, last_day) order by y, m), '[]') from (
    select extract(year from visit_date)::int y, extract(month from visit_date)::int m, service_name, count(*) n, max(visit_date) last_day
      from public.simulated_visits where dataset_id = p_dataset group by 1, 2, 3) t
$$;

-- [barangay, category, year, week, cases] that train the forecast.
create or replace function public.simulated_weekly(p_dataset bigint)
returns jsonb language sql stable security invoker set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_array(barangay_psgc10, morbidity_id, year, week, cases)), '[]')
    from public.simulated_weekly_counts where dataset_id = p_dataset
$$;

-- [date, cases] of one category, from the visits the weekly counts were counted from. Empty when there are none.
create or replace function public.simulated_daily_cases(p_dataset bigint, p_category text, p_barangay text default null)
returns jsonb language sql stable security invoker set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_array(visit_date, n) order by visit_date), '[]') from (
    select s.visit_date, count(*) n
      from public.simulated_datasets d
      join public.simulated_visits s on s.dataset_id = d.counted_from
      join public.ref_morbidity_fhsis42 m on m.morbidity_id = s.morbidity_id
      join public.ref_barangay b on b.psgc10 = s.barangay_psgc10
     where d.id = p_dataset and m.disease_condition = p_category and (p_barangay is null or b.rhu_label = p_barangay)
     group by 1) t
$$;

do $$
declare f text;
begin
  foreach f in array array['simulated_dashboard(bigint, date, date, text, text)', 'simulated_barangay_counts(bigint, date, date)',
      'simulated_months(bigint)', 'simulated_weekly(bigint)', 'simulated_daily_cases(bigint, text, text)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
notify pgrst, 'reload schema';
