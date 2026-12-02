-- 09 Analytics. Simulated data has its own tables, so it can never mix with pilot records (flowchart Fig. 17, 19).

create table public.simulated_datasets (
  id          bigint generated always as identity primary key,
  name        text not null,
  kind        public.simulated_dataset_kind not null,
  file_name   text,
  description text,
  row_count   integer check (row_count >= 0),
  is_active   boolean not null default true,
  uploaded_by uuid references public.staff_profiles (user_id),
  uploaded_at timestamptz not null default now()
);
comment on table public.simulated_datasets is 'One row per uploaded simulated file. Everything that points here is SIMULATED.';

create table public.simulation_parameters (
  dataset_id bigint not null references public.simulated_datasets (id) on delete cascade,
  parameter  text not null,
  value      text not null,
  basis      text,
  primary key (dataset_id, parameter)
);
comment on table public.simulation_parameters is 'Sheet parameters of the SIMULATED workbook.';

create table public.simulated_visits (
  dataset_id      bigint not null references public.simulated_datasets (id) on delete cascade,
  ticket_no       text not null,
  visit_date      date not null,
  weekday         text not null,
  booking_type    text not null check (booking_type in ('Online appointment', 'Walk-in')),
  priority_group  text not null,
  sex             public.sex not null,
  age_years       smallint not null check (age_years between 0 and 130),
  age_group       text not null check (age_group in ('0-4', '5-9', '10-19', '20-59', '60+')),
  barangay_psgc10 text not null references public.ref_barangay (psgc10),
  barangay_name   text not null,
  service_id      text not null,
  service_name    text not null,
  needs_pharmacy  boolean not null,
  arrival         time not null,
  st1_start       time,
  st1_end         time,
  st1_wait_min    numeric(6,1) check (st1_wait_min >= 0),
  st2_start       time,
  st2_end         time,
  st2_wait_min    numeric(6,1) check (st2_wait_min >= 0),
  st3_start       time,
  st3_end         time,
  st3_wait_min    numeric(6,1) check (st3_wait_min >= 0),
  st4_start       time,
  st4_end         time,
  st4_wait_min    numeric(6,1) check (st4_wait_min >= 0),
  wait_before_consult_min numeric(6,1) check (wait_before_consult_min >= 0),
  total_wait_min  numeric(6,1) check (total_wait_min >= 0),
  time_in_rhu_min numeric(6,1) check (time_in_rhu_min >= 0),
  primary key (dataset_id, ticket_no)
);
create index simulated_visits_date_barangay_idx on public.simulated_visits (visit_date, barangay_psgc10);
comment on table public.simulated_visits is 'Same 29 columns as the visits sheet / CSV plus dataset_id. NOT REAL PATIENTS.';
comment on column public.simulated_visits.service_id is 'SV01-SV11 of the simulated file. Not linked to services, which hold the RHU Lucban list.';

create table public.simulated_weekly_counts (
  dataset_id      bigint not null references public.simulated_datasets (id) on delete cascade,
  barangay_psgc10 text not null references public.ref_barangay (psgc10),
  morbidity_id    text not null references public.ref_morbidity_fhsis42 (morbidity_id),
  year            smallint not null check (year between 1900 and 2100),
  week            smallint not null check (week between 1 and 53),
  cases           integer not null check (cases >= 0),
  primary key (dataset_id, barangay_psgc10, morbidity_id, year, week)
);
comment on table public.simulated_weekly_counts is 'Weekly simulated cases per barangay and diagnosis category; input of the forecast.';

create table public.prediction_runs (
  id              bigint generated always as identity primary key,
  dataset_id      bigint not null references public.simulated_datasets (id),
  morbidity_id    text not null references public.ref_morbidity_fhsis42 (morbidity_id),
  training_weeks  smallint not null check (training_weeks >= 0),
  test_weeks      smallint not null check (test_weeks >= 0),
  horizon_weeks   smallint not null check (horizon_weeks > 0),
  model_method    public.forecast_method not null check (model_method <> 'moving_average'),
  mae_moving_average numeric(12,4) check (mae_moving_average >= 0),
  mae_model       numeric(12,4) check (mae_model >= 0),
  selected_method public.forecast_method,
  parameters      jsonb not null default '{}'::jsonb,
  has_enough_data boolean not null,
  is_possible_increase boolean,
  output_label    text not null default 'Simulated data - possible trend for staff review - not a diagnosis',
  run_by          uuid references public.staff_profiles (user_id),
  run_at          timestamptz not null default now(),
  check (has_enough_data or selected_method is null),
  check (selected_method is null or selected_method in ('moving_average', model_method))
);
comment on table public.prediction_runs is 'One forecast: both methods, their MAE, and the method chosen.';

create table public.prediction_run_barangays (
  prediction_run_id bigint not null references public.prediction_runs (id) on delete cascade,
  barangay_psgc10   text not null references public.ref_barangay (psgc10),
  primary key (prediction_run_id, barangay_psgc10)
);
comment on table public.prediction_run_barangays is 'Barangay(s) included in the run (flowchart 19.1).';

create table public.prediction_points (
  prediction_run_id bigint not null references public.prediction_runs (id) on delete cascade,
  method   public.forecast_method not null,
  year     smallint not null check (year between 1900 and 2100),
  week     smallint not null check (week between 1 and 53),
  segment  text not null check (segment in ('train', 'test', 'forecast')),
  actual   numeric(12,2),
  forecast numeric(12,2),
  primary key (prediction_run_id, method, year, week)
);
comment on table public.prediction_points is 'Actual vs forecast series for the chart.';

create table public.report_exports (
  id           bigint generated always as identity primary key,
  report_type  text not null check (report_type in ('operational', 'barangay_map', 'prediction')),
  file_format  text not null check (file_format in ('pdf', 'xlsx', 'csv', 'print')),
  date_from    date,
  date_to      date,
  filters      jsonb not null default '{}'::jsonb,
  is_simulated boolean not null,
  recorded_by  uuid references public.user_profiles (user_id) on delete set null,
  exported_at  timestamptz not null default now(),
  check (date_to >= date_from)
);
comment on table public.report_exports is 'Who exported or printed which report.';
