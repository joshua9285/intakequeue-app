-- 05 Patients, consent, and the patient-level sections of the RHU Patient Information sheet.

create sequence private.patient_no_seq;

create table public.patients (
  id                  bigint generated always as identity primary key,
  patient_no          text not null unique,
  account_user_id     uuid references public.user_profiles (user_id) on delete set null,
  relationship_to_holder public.relationship_to_holder,
  -- Personal details
  first_name          text,
  middle_name         text,
  last_name           text,
  suffix              text,
  birthdate           date,
  sex                 public.sex,
  civil_status        public.civil_status,
  occupation          text,
  education           text,
  religion            text,
  spouse_name         text,
  mothers_maiden_name text,
  -- Contact and address
  contact_number      text,
  email               text,
  barangay_psgc10     text references public.ref_barangay (psgc10),
  street_purok        text,
  outside_address     text,
  guardian_name       text,
  guardian_contact_number text,
  guardian_relationship   text,
  alternate_contact_name         text,
  alternate_contact_number       text,
  alternate_contact_relationship text,
  -- PhilHealth and PWD
  philhealth_membership public.philhealth_membership not null default 'unknown',
  philhealth_no       text,
  konsulta_facility   text,
  konsulta_address    text,
  atc_code            text,
  is_pwd              boolean,
  pwd_id_no           text,
  disability_type     text,
  -- Record keeping
  missing_fields      jsonb not null default '{}'::jsonb,
  date_of_registration date not null default private.rhu_today(),
  registration_channel public.registration_channel not null default 'front_desk',
  merged_into_patient_id bigint references public.patients (id),
  anonymized_at       timestamptz,
  archived_at         timestamptz,
  recorded_by         uuid references public.user_profiles (user_id) on delete set null,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  constraint patients_required_fields check (
    anonymized_at is not null or (
      btrim(coalesce(first_name, '')) <> '' and btrim(coalesce(last_name, '')) <> '' and sex is not null
      and (birthdate       is not null or missing_fields ? 'birthdate')
      and (barangay_psgc10 is not null or missing_fields ? 'barangay_psgc10')
      and (contact_number  is not null or missing_fields ? 'contact_number'))),
  constraint patients_anonymized_empty check (
    anonymized_at is null or num_nonnulls(first_name, middle_name, last_name, suffix, birthdate, contact_number, email, street_purok,
      spouse_name, mothers_maiden_name, guardian_name, guardian_contact_number, alternate_contact_name,
      alternate_contact_number, philhealth_no, pwd_id_no, outside_address, account_user_id) = 0),
  constraint patients_missing_fields_object check (jsonb_typeof(missing_fields) = 'object'),
  constraint patients_contact_format   check (contact_number ~ '^(09[0-9]{9}|\+639[0-9]{9}|0[2-8][0-9]{7,9})$'),
  constraint patients_email_format     check (email ~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$'),
  constraint patients_pwd_details      check (is_pwd is true or (pwd_id_no is null and disability_type is null)),
  constraint patients_philhealth_no    check (philhealth_no ~ '^[0-9]{2}-?[0-9]{9}-?[0-9]$'),
  constraint patients_not_merged_self  check (merged_into_patient_id <> id)
);
create index patients_name_birthdate_idx on public.patients (lower(last_name), lower(first_name), birthdate);
create unique index patients_one_self_per_account on public.patients (account_user_id)
  where relationship_to_holder = 'self' and merged_into_patient_id is null;
comment on table public.patients is 'One row per person, including family members under one login. Age is computed from birthdate, never stored.';
comment on column public.patients.patient_no is 'Permanent patient ID, assigned by the database. Never derived from the name.';
comment on column public.patients.account_user_id is 'Login that manages this record; null for walk-ins without an account.';
comment on column public.patients.missing_fields is 'Explains empty fields: {"birthdate":"unknown","contact_number":"not_provided"}. Keeps unknown distinct from blank.';
comment on column public.patients.outside_address is 'Town or city when the barangay is Outside Luisiana.';
comment on column public.patients.merged_into_patient_id is 'Set by an admin after duplicate review; never set automatically.';

create function private.owns_patient(p_patient_id bigint) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.patients p join public.user_profiles u on u.user_id = p.account_user_id
                 where p.id = p_patient_id and p.account_user_id = (select auth.uid()) and u.is_active and p.archived_at is null)
$$;

create table public.consent_notices (
  id             bigint generated always as identity primary key,
  consent_type   public.consent_type not null,
  version        text not null,
  language       text not null default 'en' check (language in ('en', 'fil')),
  title          text not null,
  body           text not null,
  effective_from date not null,
  effective_to   date,
  created_at     timestamptz not null default now(),
  unique (consent_type, version, language)
);
comment on table public.consent_notices is 'Text shown before consent (RA 10173; RHU consent form photo 6).';

create table public.patient_consents (
  id             bigint generated always as identity primary key,
  patient_id     bigint not null references public.patients (id),
  notice_id      bigint references public.consent_notices (id),
  consent_type   public.consent_type not null,
  is_granted     boolean not null,
  granted_by_name text,
  granted_by_relationship text,
  interviewer_staff_id uuid references public.staff_profiles (user_id),
  channel        public.registration_channel not null,
  consented_at   timestamptz not null default now(),
  withdrawn_at   timestamptz,
  withdrawal_reason text,
  withdrawal_recorded_by uuid references public.staff_profiles (user_id),
  recorded_by    uuid references public.user_profiles (user_id) on delete set null,
  check (withdrawn_at is null or (withdrawn_at >= consented_at and withdrawal_recorded_by is not null))
);
create unique index patient_consents_current_key on public.patient_consents (patient_id, consent_type) where withdrawn_at is null and is_granted;
comment on table public.patient_consents is 'GUI Fig. 2 and 8. Withdrawal is done in person and recorded by staff.';

create table public.patient_duplicate_flags (
  id                bigint generated always as identity primary key,
  patient_id        bigint not null references public.patients (id),
  possible_match_id bigint not null references public.patients (id),
  status            public.duplicate_status not null default 'open',
  detected_at       timestamptz not null default now(),
  reviewed_by       uuid references public.staff_profiles (user_id),
  reviewed_at       timestamptz,
  review_note       text,
  check (patient_id <> possible_match_id),
  check (status = 'open' or reviewed_at is not null)
);
create unique index patient_duplicate_flags_pair_key on public.patient_duplicate_flags
  (least(patient_id, possible_match_id), greatest(patient_id, possible_match_id));
comment on table public.patient_duplicate_flags is 'Same name and birthdate. An admin decides; the system never merges (flowchart 16.12-16.16).';

create table public.patient_medical_history (
  patient_id     bigint not null references public.patients (id),
  history_type   public.history_type not null,
  condition_code text not null references public.ref_medical_condition (condition_code),
  specify        text,
  recorded_by    uuid references public.user_profiles (user_id) on delete set null,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  primary key (patient_id, history_type, condition_code)
);
comment on table public.patient_medical_history is 'One row per ticked box. specify holds Allergy/Cancer/Others details (GUI "Allergies (please specify)").';

create table public.patient_medications (
  id          bigint generated always as identity primary key,
  patient_id  bigint not null references public.patients (id),
  medication  text not null,
  dosage      text,
  frequency   text,
  remarks     text,
  is_current  boolean not null default true,
  recorded_by uuid references public.user_profiles (user_id) on delete set null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
comment on table public.patient_medications is 'Current medication / maintenance meds table. Not a prescription (e-prescription is out of scope).';
