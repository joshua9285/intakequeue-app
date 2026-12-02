-- 08 Clinical records: staff-only sections of the RHU forms (photos 5-8). Every field is optional unless stated.
-- Written by health staff assigned to a station of the visit. Patients, front desk and admin have no access.

create table public.service_encounters (
  id             bigint generated always as identity primary key,
  queue_entry_id bigint unique references public.queue_entries (id),
  visit_id       bigint not null references public.visits (id),
  service_notes  text,
  recorded_by    uuid references public.user_profiles (user_id) on delete set null,
  correction_reason text,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
comment on table public.service_encounters is 'What happened at one station (GUI Fig. 14 "Record service").';

create table public.vital_signs (
  id             bigint generated always as identity primary key,
  visit_id       bigint not null unique references public.visits (id),
  temperature_c  numeric(4,1) check (temperature_c between 30 and 45),
  respiratory_rate smallint check (respiratory_rate between 5 and 120),
  heart_rate     smallint check (heart_rate between 20 and 300),
  o2_saturation  numeric(4,1) check (o2_saturation between 40 and 100),
  bp1_systolic   smallint check (bp1_systolic between 40 and 300),
  bp1_diastolic  smallint check (bp1_diastolic between 20 and 200),
  bp2_systolic   smallint check (bp2_systolic between 40 and 300),
  bp2_diastolic  smallint check (bp2_diastolic between 20 and 200),
  height_cm      numeric(5,1) check (height_cm between 20 and 250),
  weight_kg      numeric(5,2) check (weight_kg between 0.3 and 400),
  waist_cm       numeric(5,1) check (waist_cm between 15 and 250),
  muac_cm        numeric(4,1) check (muac_cm between 4 and 80),
  recorded_by    uuid references public.user_profiles (user_id) on delete set null,
  correction_reason text,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  check ((bp1_systolic is null) = (bp1_diastolic is null)),
  check (bp1_systolic > bp1_diastolic),
  check ((bp2_systolic is null) = (bp2_diastolic is null)),
  check (bp2_systolic > bp2_diastolic)
);
comment on table public.vital_signs is 'Vital Signs slip (photo 8), station 1. Ranges only catch typing errors.';

create table public.pedia_measurements (
  id             bigint generated always as identity primary key,
  visit_id       bigint not null unique references public.visits (id),
  measured_position text check (measured_position in ('L', 'H')),
  body_length_cm numeric(5,1) check (body_length_cm between 20 and 150),
  head_circumference_cm numeric(4,1) check (head_circumference_cm between 15 and 70),
  hip_cm         numeric(5,1) check (hip_cm > 0),
  limb_cm        numeric(5,1) check (limb_cm > 0),
  waist_cm       numeric(5,1) check (waist_cm > 0),
  muac_cm        numeric(4,1) check (muac_cm > 0),
  weight_for_age_z    numeric(5,2),
  height_for_age_z    numeric(5,2),
  weight_for_length_z numeric(5,2),
  weight_for_height_z numeric(5,2),
  z_scores_confirmed_by uuid references public.staff_profiles (user_id),
  recorded_by    uuid references public.user_profiles (user_id) on delete set null,
  correction_reason text,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
comment on table public.pedia_measurements is 'Body measurements 0-24 months and Pedia Z-score 0-60 months. The system may compute z-scores; staff confirm.';

create table public.patient_health_profiles (
  patient_id       bigint primary key references public.patients (id),
  blood_type       text check (blood_type in ('A+','A-','B+','B-','AB+','AB-','O+','O-','unknown')),
  has_family_planning_access boolean,
  recorded_by      uuid references public.user_profiles (user_id) on delete set null,
  correction_reason text,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
comment on table public.patient_health_profiles is 'Blood type and "With access to family planning counselling".';

create table public.patient_menstrual_histories (
  id                bigint generated always as identity primary key,
  patient_id        bigint not null references public.patients (id),
  visit_id          bigint references public.visits (id),
  menarche_age_years smallint check (menarche_age_years between 5 and 25),
  pads_per_day      smallint check (pads_per_day between 0 and 50),
  interval_cycle_days smallint check (interval_cycle_days between 1 and 365),
  period_duration_days smallint check (period_duration_days between 1 and 60),
  onset_sexual_intercourse_age_years smallint check (onset_sexual_intercourse_age_years between 0 and 120),
  last_menstrual_period_age_years smallint check (last_menstrual_period_age_years between 5 and 80),
  lmp_date          date,
  birth_control_method text,
  is_menopause      boolean,
  recorded_by       uuid references public.user_profiles (user_id) on delete set null,
  correction_reason text,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);
comment on table public.patient_menstrual_histories is 'Menstrual History section; a new row each time it is taken.';

create table public.patient_pregnancy_histories (
  id                bigint generated always as identity primary key,
  patient_id        bigint not null references public.patients (id),
  visit_id          bigint references public.visits (id),
  gravida           smallint check (gravida between 0 and 30),
  parity            smallint check (parity between 0 and 30),
  type_of_delivery  text,
  full_term_count   smallint check (full_term_count between 0 and 30),
  premature_count   smallint check (premature_count between 0 and 30),
  abortion_count    smallint check (abortion_count between 0 and 30),
  living_children_count smallint check (living_children_count between 0 and 30),
  has_pregnancy_induced_hypertension boolean,
  recorded_by       uuid references public.user_profiles (user_id) on delete set null,
  correction_reason text,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);
comment on table public.patient_pregnancy_histories is 'Pregnancy History section; a new row each time it is taken.';

create table public.patient_immunizations (
  id           bigint generated always as identity primary key,
  patient_id   bigint not null references public.patients (id),
  visit_id     bigint references public.visits (id),
  vaccine_code text not null references public.ref_vaccine (vaccine_code),
  dose_number  smallint not null default 1 check (dose_number between 1 and 10),
  date_given   date,
  remarks      text,
  recorded_by  uuid references public.user_profiles (user_id) on delete set null,
  correction_reason text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (patient_id, vaccine_code, dose_number)
);
comment on table public.patient_immunizations is 'Immunization section: one row per ticked dose.';

create table public.philhealth_assessments (
  id                 bigint generated always as identity primary key,
  visit_id           bigint not null unique references public.visits (id),
  membership_found   public.philhealth_membership not null default 'unknown',
  is_verified        boolean not null default false,
  health_assessment_done boolean not null default false,
  photo_consent_given boolean,
  remarks            text,
  recorded_by        uuid references public.user_profiles (user_id) on delete set null,
  correction_reason  text,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);
comment on table public.philhealth_assessments is 'Station 2: PhilHealth Check Utility, health assessment, photo consent. Status only; no photo is stored.';

create table public.ncd_assessments (
  id                  bigint generated always as identity primary key,
  visit_id            bigint not null unique references public.visits (id),
  smoking             public.yes_no_quit,
  packs_per_year      numeric(6,1) check (packs_per_year >= 0),
  stopped_smoking     text check (stopped_smoking in ('more_than_a_year', 'less_than_a_year')),
  alcohol             public.yes_no_quit,
  bottles_per_day     numeric(5,1) check (bottles_per_day >= 0),
  excessive_alcohol   boolean,
  sexually_active     boolean,
  illicit_drugs       boolean,
  eats_processed_food_weekly boolean,
  vegetables_3_servings_daily boolean,
  fruits_2_to_3_servings_daily boolean,
  physical_activity_2_5_hours boolean,
  diagnosed_hypertension public.yes_no_unknown,
  hypertension_with_meds boolean,
  diagnosed_diabetes  public.yes_no_unknown,
  diabetes_with_meds  boolean,
  has_polyphagia      boolean,
  has_polydipsia      boolean,
  has_polyuria        boolean,
  fbs_rbs             numeric(6,2),
  fbs_rbs_type        text check (fbs_rbs_type in ('FBS', 'RBS')),
  fbs_rbs_unit        text check (fbs_rbs_unit in ('mg/dL', 'mmol/L')),
  fbs_rbs_date        date,
  total_cholesterol   numeric(6,2),
  total_cholesterol_unit text check (total_cholesterol_unit in ('mg/dL', 'mmol/L')),
  total_cholesterol_date date,
  urine_ketone        text,
  urine_ketone_date   date,
  urine_protein       text,
  urine_protein_date  date,
  has_angina_or_heart_attack boolean,
  q1_chest_pain       boolean,
  q2_center_or_left_chest_arm boolean,
  q3_when_hurrying_or_uphill boolean,
  q4_stops_walking    boolean,
  q5_relieved_by_rest_or_tablet boolean,
  q6_gone_within_10_min boolean,
  q7_lasted_30_min_or_more boolean,
  has_stroke_or_tia   boolean,
  q8_stroke_symptoms  boolean,
  suggested_risk_level public.ncd_risk_level,
  risk_level          public.ncd_risk_level,
  manage_lifestyle    boolean,
  manage_medication   boolean,
  recorded_by         uuid references public.user_profiles (user_id) on delete set null,
  correction_reason   text,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  check (hypertension_with_meds is null or coalesce(diagnosed_hypertension = 'yes', false)),
  check (diabetes_with_meds is null or coalesce(diagnosed_diabetes = 'yes', false))
);
comment on table public.ncd_assessments is 'NCD High-Risk Assessment (photo 6), 20 years and above.';
comment on column public.ncd_assessments.suggested_risk_level is 'From ref_cvd_risk_sea. risk_level is what the health worker decided.';

create table public.physical_exams (
  id               bigint generated always as identity primary key,
  visit_id         bigint not null unique references public.visits (id),
  visual_acuity_right text,
  visual_acuity_left  text,
  general_survey   public.general_survey,
  remarks          text,
  recorded_by      uuid references public.user_profiles (user_id) on delete set null,
  correction_reason text,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
comment on table public.physical_exams is 'Pertinent Physical Exam Findings: visual acuity, general survey, remarks. Measurements are in vital_signs.';

create table public.physical_exam_findings (
  physical_exam_id bigint not null references public.physical_exams (id) on delete cascade,
  finding_code     text not null references public.ref_exam_finding (finding_code),
  specify          text,
  primary key (physical_exam_id, finding_code)
);
comment on table public.physical_exam_findings is 'One row per ticked box of Pertinent Findings per System (A-H).';

create table public.consultations (
  id               bigint generated always as identity primary key,
  visit_id         bigint not null unique references public.visits (id),
  subjective       text,
  objective        text,
  assessment       text,
  plan_actions_taken text,
  medicine_prescribed boolean,
  recorded_by      uuid references public.user_profiles (user_id) on delete set null,
  correction_reason text,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
comment on table public.consultations is 'Consultation Record S/O/A and Plan (photo 5), station 3.';

create table public.consultation_diagnoses (
  id              bigint generated always as identity primary key,
  consultation_id bigint not null references public.consultations (id) on delete cascade,
  morbidity_id    text not null references public.ref_morbidity_fhsis42 (morbidity_id),
  icd10_code      text,
  is_primary      boolean not null default true,
  remarks         text,
  recorded_by     uuid references public.user_profiles (user_id) on delete set null,
  correction_reason text,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  unique (consultation_id, morbidity_id)
);
create unique index consultation_diagnoses_one_primary on public.consultation_diagnoses (consultation_id) where is_primary;
comment on table public.consultation_diagnoses is 'Diagnosis category selected by the health professional (flowchart 12.10).';

create table public.referrals (
  id                bigint generated always as identity primary key,
  visit_id          bigint not null references public.visits (id),
  referred_to_facility text not null,
  reason            text not null,
  referred_at       timestamptz not null default now(),
  recorded_by       uuid references public.user_profiles (user_id) on delete set null,
  correction_reason text,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);
comment on table public.referrals is 'Referral to another facility; ends the visit (flowchart 12.16-12.17).';

create table public.dispensings (
  id           bigint generated always as identity primary key,
  visit_id     bigint not null unique references public.visits (id),
  is_dispensed boolean not null,
  dispensed_at timestamptz not null default now(),
  remarks      text,
  recorded_by  uuid references public.user_profiles (user_id) on delete set null,
  correction_reason text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);
comment on table public.dispensings is 'Station 4: records only that dispensing took place. No inventory or e-prescription.';
