-- 02 Reference data: one table per sheet of IntakeQueue_Final_Datasets.xlsx.
-- Column names follow the sheet headers (lower-cased) so the sheets can be imported later. All tables start EMPTY.

create table public.ref_barangay (
  psgc10        text primary key check (psgc10 ~ '^[0-9]{10}$'),
  barangay_name text not null unique,
  rhu_label     text,
  is_poblacion  boolean not null default false,
  urban_rural   text check (urban_rural in ('U', 'R')),
  pop_2020      integer check (pop_2020 >= 0),
  pop_2024      integer check (pop_2024 >= 0),
  area_sqkm     numeric(10,4) check (area_sqkm > 0),
  center_lat    numeric(9,6) check (center_lat between -90 and 90),
  center_lon    numeric(9,6) check (center_lon between -180 and 180),
  boundary_geojson jsonb,
  is_outside_luisiana boolean not null default false,
  sort_order    smallint not null default 0,
  is_active     boolean not null default true,
  updated_at    timestamptz not null default now()
);
create unique index ref_barangay_one_outside on public.ref_barangay (is_outside_luisiana) where is_outside_luisiana;
comment on table public.ref_barangay is 'Map key. 23 barangays of Luisiana plus Outside Luisiana (psgc10 0000000000). Sheet ref_barangay + luisiana_barangays.geojson.';
comment on column public.ref_barangay.rhu_label is 'Name as printed on the RHU list (photo 4), e.g. Zone 1.';
comment on column public.ref_barangay.boundary_geojson is 'GeoJSON geometry of the barangay; null for Outside Luisiana.';

create table public.ref_facility (
  facility_code       text primary key,
  facility_name       text not null,
  facility_type       text not null,
  ownership           text,
  street              text,
  building            text,
  barangay_psgc10     text references public.ref_barangay (psgc10),
  barangay            text,
  municipality_psgc10 text check (municipality_psgc10 ~ '^[0-9]{10}$'),
  zip_code            text,
  landline            text,
  email               text,
  updated_at          timestamptz not null default now()
);
comment on table public.ref_facility is 'DOH National Health Facility Registry record of the RHU. Sheet ref_facility.';

create table public.ref_morbidity_fhsis42 (
  morbidity_id      text primary key check (morbidity_id ~ '^M[0-9]{2}$'),
  fhsis_no          smallint not null unique check (fhsis_no > 0),
  disease_condition text not null unique,
  icd10_code        text,
  is_active         boolean not null default true,
  updated_at        timestamptz not null default now()
);
comment on table public.ref_morbidity_fhsis42 is 'Diagnosis categories (42 FHSIS diseases) chosen by health staff at Consultation. Sheet ref_morbidity_fhsis42.';
comment on column public.ref_morbidity_fhsis42.icd10_code is 'Optional grouping code (catalog D27). Not in the sheet.';

create table public.ref_who_wfa_lms (
  key text primary key, sex smallint not null check (sex in (1, 2)), sex_label text not null check (sex_label in ('Male', 'Female')),
  age_days smallint not null check (age_days >= 0),
  l numeric(8,4) not null, m numeric(8,4) not null, s numeric(8,5) not null,
  unique (sex, age_days)
);
create table public.ref_who_lhfa_lms (
  key text primary key, sex smallint not null check (sex in (1, 2)), sex_label text not null check (sex_label in ('Male', 'Female')),
  age_days smallint not null check (age_days >= 0),
  l numeric(8,4) not null, m numeric(8,4) not null, s numeric(8,5) not null,
  length_or_height text not null check (length_or_height in ('L', 'H')),
  unique (sex, age_days)
);
create table public.ref_who_wfl_lms (
  key text primary key, sex smallint not null check (sex in (1, 2)), sex_label text not null check (sex_label in ('Male', 'Female')),
  length_cm numeric(4,1) not null,
  l numeric(8,4) not null, m numeric(8,4) not null, s numeric(8,5) not null,
  unique (sex, length_cm)
);
create table public.ref_who_wfh_lms (
  key text primary key, sex smallint not null check (sex in (1, 2)), sex_label text not null check (sex_label in ('Male', 'Female')),
  height_cm numeric(4,1) not null,
  l numeric(8,4) not null, m numeric(8,4) not null, s numeric(8,5) not null,
  unique (sex, height_cm)
);
comment on table public.ref_who_wfa_lms  is 'WHO weight-for-age LMS by age in days. key = sex|age_days (1 male, 2 female).';
comment on table public.ref_who_lhfa_lms is 'WHO length/height-for-age LMS by age in days. key = sex|age_days.';
comment on table public.ref_who_wfl_lms  is 'WHO weight-for-length LMS, under 2 years. key = sex|length_cm.';
comment on table public.ref_who_wfh_lms  is 'WHO weight-for-height LMS, 2-5 years. key = sex|height_cm.';

create table public.ref_cvd_risk_sea (
  key                 text primary key,
  chart               text not null check (chart in ('Laboratory-based', 'Non-laboratory-based')),
  diabetes            text not null check (diabetes in ('Yes', 'No', 'Not used')),
  sex                 text not null check (sex in ('Men', 'Women')),
  smoking             text not null check (smoking in ('Smoker', 'Non-smoker')),
  age_band            text not null check (age_band in ('40-44','45-49','50-54','55-59','60-64','65-69','70-74')),
  sbp_band_mmhg       text not null check (sbp_band_mmhg in ('<120','120-139','140-159','160-179','≥180')),
  third_factor        text not null check (third_factor in ('Total cholesterol (mmol/L)', 'BMI (kg/m2)')),
  band                text not null,
  risk_10yr_pct       smallint not null check (risk_10yr_pct between 0 and 100),
  who_risk_level_2019 text not null check (who_risk_level_2019 in ('<5%','5% to <10%','10% to <20%','20% to <30%','>=30%')),
  rhu_form_band       text not null check (rhu_form_band in ('<10%','10% to <20%','20% to <30%','30% to <40%','>=40%')),
  unique (chart, diabetes, sex, smoking, age_band, sbp_band_mmhg, band)
);
comment on table public.ref_cvd_risk_sea is 'WHO 2019 Southeast Asia CVD risk charts. Shows a band only; staff decide the Risk Level.';

create table public.ts_disease_weekly_ph (
  year    smallint not null check (year between 1900 and 2100),
  week    smallint not null check (week between 1 and 53),
  disease text not null,
  cases   integer,
  source  text not null,
  primary key (disease, year, week)
);
comment on table public.ts_disease_weekly_ph is 'National weekly notifiable disease cases 2017-2023. Not Luisiana data.';
comment on column public.ts_disease_weekly_ph.cases is 'Raw value. The source has blanks and negative corrections, so it is nullable and has no minimum; clean before forecasting.';

create table public.ts_dengue_weekly_ph (
  year smallint not null check (year between 1900 and 2100),
  week smallint not null check (week between 1 and 53),
  cumulative_reported integer,
  weekly_computed     integer,
  weekly_imputed      integer not null,
  primary key (year, week)
);
comment on table public.ts_dengue_weekly_ph is 'National weekly dengue cases 2017-2022. State which column was used when reporting a forecast.';

create table public.fhsis_2024_luisiana (
  fhsis_2024_table text not null,
  indicator        text not null,
  luisiana_count   integer,
  luisiana_base    integer,
  luisiana_rate    numeric(10,2),
  laguna_count     integer,
  laguna_base      integer,
  laguna_rate      numeric(10,2),
  primary key (fhsis_2024_table, indicator)
);
comment on table public.fhsis_2024_luisiana is 'FHSIS 2024 indicators, Luisiana vs Laguna (background figures). Sheet fhsis_2024_luisiana.';

create table public.ref_data_source (
  sheet_or_file   text primary key,
  source_citation text not null,
  reference_file  text,
  grade           text not null
);
comment on table public.ref_data_source is 'Citation and credibility grade of every dataset. Sheet sources.';

-- Checklists printed on the RHU forms (photos 6 and 7)
create table public.ref_medical_condition (
  condition_code    text primary key,
  label             text not null unique,
  requires_specify  boolean not null default false,
  is_none_option    boolean not null default false,
  sort_order        smallint not null default 0,
  is_active         boolean not null default true,
  updated_at        timestamptz not null default now()
);
comment on table public.ref_medical_condition is 'Past medical / family history checklist (GUI Fig. 7, Patient Information sheet). 20 options incl. Others and None.';

create table public.ref_vaccine (
  vaccine_code  text primary key,
  label         text not null,
  vaccine_group public.vaccine_group not null,
  max_doses     smallint not null default 1 check (max_doses between 1 and 10),
  sort_order    smallint not null default 0,
  is_active     boolean not null default true,
  updated_at    timestamptz not null default now(),
  unique (vaccine_group, label)
);
comment on table public.ref_vaccine is 'Immunization checklist of the Patient Information sheet.';

create table public.ref_exam_finding (
  finding_code     text primary key,
  body_system      public.body_system not null,
  label            text not null,
  is_normal_option boolean not null default false,
  requires_specify boolean not null default false,
  sort_order       smallint not null default 0,
  is_active        boolean not null default true,
  updated_at       timestamptz not null default now(),
  unique (body_system, label)
);
comment on table public.ref_exam_finding is 'Pertinent Findings per System checklist, sections A to H.';
