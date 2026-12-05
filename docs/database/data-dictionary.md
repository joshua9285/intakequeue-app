# Data dictionary

Generated from the tested migrations: **70 tables**, 791 columns, 34 value lists, 6 report views. All tables are empty.

PK = primary key, FK = foreign key, UQ = unique. "Required" means the column cannot be empty. Identity means the database numbers it.

## Reference data

### ref_barangay

Map key. 23 barangays of Luisiana plus Outside Luisiana (psgc10 0000000000). Sheet ref_barangay + luisiana_barangays.geojson.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| psgc10 | text | yes | PK |  |
| barangay_name | text | yes | UQ |  |
| rhu_label | text |  |  | Name as printed on the RHU list (photo 4), e.g. Zone 1. |
| is_poblacion | boolean | yes | default `false` |  |
| urban_rural | text |  |  |  |
| pop_2020 | integer |  |  |  |
| pop_2024 | integer |  |  |  |
| area_sqkm | numeric(10,4) |  |  |  |
| center_lat | numeric(9,6) |  |  |  |
| center_lon | numeric(9,6) |  |  |  |
| boundary_geojson | jsonb |  |  | GeoJSON geometry of the barangay; null for Outside Luisiana. |
| is_outside_luisiana | boolean | yes | default `false` |  |
| sort_order | smallint | yes | default `0` |  |
| is_active | boolean | yes | default `true` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `((area_sqkm > (0)))`; `(((center_lat >= ('-90')) AND (center_lat <= (90))))`; `(((center_lon >= ('-180')) AND (center_lon <= (180))))`; `((pop_2020 >= 0))`; `((pop_2024 >= 0))`; `((psgc10 ~ '^[0-9]{10}$'))`; `((urban_rural = ANY (ARRAY['U', 'R'])))`

### ref_facility

DOH National Health Facility Registry record of the RHU. Sheet ref_facility.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| facility_code | text | yes | PK |  |
| facility_name | text | yes |  |  |
| facility_type | text | yes |  |  |
| ownership | text |  |  |  |
| street | text |  |  |  |
| building | text |  |  |  |
| barangay_psgc10 | text |  | FK → ref_barangay |  |
| barangay | text |  |  |  |
| municipality_psgc10 | text |  |  |  |
| zip_code | text |  |  |  |
| landline | text |  |  |  |
| email | text |  |  |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `((municipality_psgc10 ~ '^[0-9]{10}$'))`

### ref_morbidity_fhsis42

Diagnosis categories (42 FHSIS diseases) chosen by health staff at Consultation. Sheet ref_morbidity_fhsis42.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| morbidity_id | text | yes | PK |  |
| fhsis_no | smallint | yes | UQ |  |
| disease_condition | text | yes | UQ |  |
| icd10_code | text |  |  | Optional grouping code (catalog D27). Not in the sheet. |
| is_active | boolean | yes | default `true` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `((fhsis_no > 0))`; `((morbidity_id ~ '^M[0-9]{2}$'))`

### ref_who_wfa_lms

WHO weight-for-age LMS by age in days. key = sex|age_days (1 male, 2 female).

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| key | text | yes | PK |  |
| sex | smallint | yes | UQ (combined) |  |
| sex_label | text | yes |  |  |
| age_days | smallint | yes | UQ (combined) |  |
| l | numeric(8,4) | yes |  |  |
| m | numeric(8,4) | yes |  |  |
| s | numeric(8,5) | yes |  |  |

Rules: `((age_days >= 0))`; `((sex = ANY (ARRAY[1, 2])))`; `((sex_label = ANY (ARRAY['Male', 'Female'])))`

### ref_who_lhfa_lms

WHO length/height-for-age LMS by age in days. key = sex|age_days.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| key | text | yes | PK |  |
| sex | smallint | yes | UQ (combined) |  |
| sex_label | text | yes |  |  |
| age_days | smallint | yes | UQ (combined) |  |
| l | numeric(8,4) | yes |  |  |
| m | numeric(8,4) | yes |  |  |
| s | numeric(8,5) | yes |  |  |
| length_or_height | text | yes |  |  |

Rules: `((age_days >= 0))`; `((length_or_height = ANY (ARRAY['L', 'H'])))`; `((sex = ANY (ARRAY[1, 2])))`; `((sex_label = ANY (ARRAY['Male', 'Female'])))`

### ref_who_wfl_lms

WHO weight-for-length LMS, under 2 years. key = sex|length_cm.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| key | text | yes | PK |  |
| sex | smallint | yes | UQ (combined) |  |
| sex_label | text | yes |  |  |
| length_cm | numeric(4,1) | yes | UQ (combined) |  |
| l | numeric(8,4) | yes |  |  |
| m | numeric(8,4) | yes |  |  |
| s | numeric(8,5) | yes |  |  |

Rules: `((sex = ANY (ARRAY[1, 2])))`; `((sex_label = ANY (ARRAY['Male', 'Female'])))`

### ref_who_wfh_lms

WHO weight-for-height LMS, 2-5 years. key = sex|height_cm.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| key | text | yes | PK |  |
| sex | smallint | yes | UQ (combined) |  |
| sex_label | text | yes |  |  |
| height_cm | numeric(4,1) | yes | UQ (combined) |  |
| l | numeric(8,4) | yes |  |  |
| m | numeric(8,4) | yes |  |  |
| s | numeric(8,5) | yes |  |  |

Rules: `((sex = ANY (ARRAY[1, 2])))`; `((sex_label = ANY (ARRAY['Male', 'Female'])))`

### ref_cvd_risk_sea

WHO 2019 Southeast Asia CVD risk charts. Shows a band only; staff decide the Risk Level.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| key | text | yes | PK |  |
| chart | text | yes | UQ (combined) |  |
| diabetes | text | yes | UQ (combined) |  |
| sex | text | yes | UQ (combined) |  |
| smoking | text | yes | UQ (combined) |  |
| age_band | text | yes | UQ (combined) |  |
| sbp_band_mmhg | text | yes | UQ (combined) |  |
| third_factor | text | yes |  |  |
| band | text | yes | UQ (combined) |  |
| risk_10yr_pct | smallint | yes |  |  |
| who_risk_level_2019 | text | yes |  |  |
| rhu_form_band | text | yes |  |  |

Rules: `((age_band = ANY (ARRAY['40-44', '45-49', '50-54', '55-59', '60-64', '65-69', '70-74'])))`; `((chart = ANY (ARRAY['Laboratory-based', 'Non-laboratory-based'])))`; `((diabetes = ANY (ARRAY['Yes', 'No', 'Not used'])))`; `((rhu_form_band = ANY (ARRAY['<10%', '10% to <20%', '20% to <30%', '30% to <40%', '>=40%'])))`; `(((risk_10yr_pct >= 0) AND (risk_10yr_pct <= 100)))`; `((sbp_band_mmhg = ANY (ARRAY['<120', '120-139', '140-159', '160-179', '≥180'])))`; `((sex = ANY (ARRAY['Men', 'Women'])))`; `((smoking = ANY (ARRAY['Smoker', 'Non-smoker'])))`; `((third_factor = ANY (ARRAY['Total cholesterol (mmol/L)', 'BMI (kg/m2)'])))`; `((who_risk_level_2019 = ANY (ARRAY['<5%', '5% to <10%', '10% to <20%', '20% to <30%', '>=30%'])))`

### ts_disease_weekly_ph

National weekly notifiable disease cases 2017-2023. Not Luisiana data.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| year | smallint | yes | PK |  |
| week | smallint | yes | PK |  |
| disease | text | yes | PK |  |
| cases | integer |  |  | Raw value. The source has blanks and negative corrections, so it is nullable and has no minimum; clean before forecasting. |
| source | text | yes |  |  |

Rules: `(((week >= 1) AND (week <= 53)))`; `(((year >= 1900) AND (year <= 2100)))`

### ts_dengue_weekly_ph

National weekly dengue cases 2017-2022. State which column was used when reporting a forecast.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| year | smallint | yes | PK |  |
| week | smallint | yes | PK |  |
| cumulative_reported | integer |  |  |  |
| weekly_computed | integer |  |  |  |
| weekly_imputed | integer | yes |  |  |

Rules: `(((week >= 1) AND (week <= 53)))`; `(((year >= 1900) AND (year <= 2100)))`

### fhsis_2024_luisiana

FHSIS 2024 indicators, Luisiana vs Laguna (background figures). Sheet fhsis_2024_luisiana.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| fhsis_2024_table | text | yes | PK |  |
| indicator | text | yes | PK |  |
| luisiana_count | integer |  |  |  |
| luisiana_base | integer |  |  |  |
| luisiana_rate | numeric(10,2) |  |  |  |
| laguna_count | integer |  |  |  |
| laguna_base | integer |  |  |  |
| laguna_rate | numeric(10,2) |  |  |  |

### ref_data_source

Citation and credibility grade of every dataset. Sheet sources.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| sheet_or_file | text | yes | PK |  |
| source_citation | text | yes |  |  |
| reference_file | text |  |  |  |
| grade | text | yes |  |  |

### ref_medical_condition

Past medical / family history checklist (GUI Fig. 7, Patient Information sheet). 20 options incl. Others and None.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| condition_code | text | yes | PK |  |
| label | text | yes | UQ |  |
| requires_specify | boolean | yes | default `false` |  |
| is_none_option | boolean | yes | default `false` |  |
| sort_order | smallint | yes | default `0` |  |
| is_active | boolean | yes | default `true` |  |
| updated_at | timestamptz | yes | default `now()` |  |

### ref_vaccine

Immunization checklist of the Patient Information sheet.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| vaccine_code | text | yes | PK |  |
| label | text | yes | UQ (combined) |  |
| vaccine_group | vaccine_group | yes | UQ (combined) | one of: children, adult, pregnant, elderly_immunocompromised |
| max_doses | smallint | yes | default `1` |  |
| sort_order | smallint | yes | default `0` |  |
| is_active | boolean | yes | default `true` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `(((max_doses >= 1) AND (max_doses <= 10)))`

### ref_exam_finding

Pertinent Findings per System checklist, sections A to H.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| finding_code | text | yes | PK |  |
| body_system | body_system | yes | UQ (combined) | see Value lists |
| label | text | yes | UQ (combined) |  |
| is_normal_option | boolean | yes | default `false` |  |
| requires_specify | boolean | yes | default `false` |  |
| sort_order | smallint | yes | default `0` |  |
| is_active | boolean | yes | default `true` |  |
| updated_at | timestamptz | yes | default `now()` |  |

## Configuration

### stations

Sheet ref_service rows with kind = Station (ST1-ST4).

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| station_id | text | yes | PK |  |
| name | text | yes | UQ |  |
| station_kind | station_kind | yes |  | one of: vital_signs, assessment, consultation, pharmacy, other |
| step_order | smallint | yes |  |  |
| who | text |  |  |  |
| schedule_note | text |  |  |  |
| fhsis_program | text |  |  |  |
| evidence | text |  |  |  |
| status | confirmation_status | yes | default `'to_confirm'` | one of: to_confirm, confirmed |
| status_note | text |  |  |  |
| expected_service_minutes | numeric(5,1) |  |  | Usual minutes per patient, when service_stations has no value for the service. |
| servers | smallint | yes | default `1` | How many patients the station serves at the same time. |
| is_paused | boolean | yes | default `false` | Kept in step with station_pauses by a trigger; shown on the public display. |
| is_active | boolean | yes | default `true` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `((expected_service_minutes > (0)))`; `((servers > 0))`; `((step_order > 0))`

### services

Services patients can avail. Planned rows: 24 services combined from RHU Lucban (photo 1) and RHU Luisiana (photo 2). See docs/database/README.md.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| service_id | text | yes | PK |  |
| name | text | yes | UQ |  |
| description | text |  |  |  |
| queue_prefix | text | yes | UQ | Letter(s) of the queue number, e.g. A in A-014 (GUI Fig. 12-15). |
| who | text |  |  |  |
| schedule_note | text |  |  |  |
| fhsis_program | text |  |  |  |
| evidence | text |  |  |  |
| status | confirmation_status | yes | default `'to_confirm'` | one of: to_confirm, confirmed |
| status_note | text |  |  |  |
| min_age_years | smallint |  |  |  |
| max_age_years | smallint |  |  |  |
| is_online_bookable | boolean | yes | default `true` |  |
| requires_diagnosis | boolean | yes | default `false` | True when Consultation cannot be completed without a diagnosis category. False for e.g. immunization of a healthy baby. |
| is_urgent | boolean | yes | default `false` | Births, fresh animal bites: still bookable, but the booking screen shows urgent_message (come at once) and staff see the booking marked urgent. |
| urgent_message | text |  |  |  |
| sort_order | smallint | yes | default `0` |  |
| is_active | boolean | yes | default `true` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `((max_age_years >= min_age_years))`; `((min_age_years >= 0))`; `((queue_prefix ~ '^[A-Z]{1,2}$'))`

### service_stations

Station route of each service (flowchart 10.7). Optional steps, e.g. Pharmacy, may be closed as Not needed.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| service_id | text | yes | PK, FK → services, UQ (combined) |  |
| station_id | text | yes | PK, FK → stations |  |
| step_order | smallint | yes | UQ (combined) |  |
| is_optional | boolean | yes | default `false` |  |
| expected_minutes | numeric(5,1) |  |  | Usual minutes this service takes at this station, e.g. 2 for getting medicine, much longer for a birth. Real averages replace it after 10 completed services. |

Rules: `((expected_minutes > (0)))`; `((step_order > 0))`

### visit_purposes

What the patient picks online as the purpose of the visit: check-up, cough and wants medicine, vaccination. Not a symptom checklist; nurses and doctors do the assessment.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| purpose_code | text | yes | PK |  |
| label | text | yes | UQ |  |
| service_id | text |  | FK → services | Service suggested for this purpose. |
| asks_details | boolean | yes | default `false` |  |
| is_urgent | boolean | yes | default `false` | Shows "come at once" on the booking screen and marks the booking urgent for staff. |
| sort_order | smallint | yes | default `0` |  |
| is_active | boolean | yes | default `true` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `((purpose_code ~ '^[a-z0-9_]+$'))`

### rhu_hours

RHU opening hours. weekday: ISO, 1 = Monday to 7 = Sunday.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| weekday | smallint | yes | PK |  |
| opens_at | time |  |  |  |
| closes_at | time |  |  |  |
| lunch_start | time |  |  |  |
| lunch_end | time |  |  |  |
| is_open | boolean | yes | default `true` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `(((NOT is_open) OR ((opens_at IS NOT NULL) AND (closes_at IS NOT NULL) AND (closes_at > opens_at))))`; `((((lunch_start IS NULL) = (lunch_end IS NULL)) AND ((lunch_end IS NULL) OR (lunch_end > lunch_start))))`; `(((weekday >= 1) AND (weekday <= 7)))`

### service_schedules

Days and hours of each service, with the daily walk-in capacity (flowchart 9.14, 16.8).

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| service_id | text | yes | FK → services |  |
| weekday | smallint | yes |  |  |
| starts_at | time | yes |  |  |
| ends_at | time | yes |  |  |
| walk_in_capacity | smallint | yes |  |  |
| effective_from | date | yes | default `private.rhu_today()` |  |
| effective_to | date |  |  |  |
| is_active | boolean | yes | default `true` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `((ends_at > starts_at))`; `(((effective_to IS NULL) OR (effective_to >= effective_from)))`; `((walk_in_capacity > 0))`; `(((weekday >= 1) AND (weekday <= 7)))`

### schedule_slots

Bookable time slots (GUI Fig. 8). Capacity is per slot per date.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| schedule_id | bigint | yes | FK → service_schedules, UQ (combined) |  |
| starts_at | time | yes | UQ (combined) |  |
| ends_at | time | yes |  |  |
| online_capacity | smallint | yes |  |  |
| is_active | boolean | yes | default `true` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `((ends_at > starts_at))`; `((online_capacity > 0))`

### slot_overrides

Closes one slot, or changes its capacity, on one date only, e.g. no doctor that morning. Whole-day closures are in calendar_exceptions.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| slot_id | bigint | yes | PK, FK → schedule_slots |  |
| slot_date | date | yes | PK |  |
| is_open | boolean | yes | default `true` |  |
| online_capacity | smallint |  |  | Capacity for that date; empty keeps the usual capacity. |
| reason | text | yes |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `((online_capacity > 0))`

### calendar_exceptions

Holidays, closures, suspensions, special hours. service_id null = whole RHU.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| exception_date | date | yes | UQ (combined) |  |
| service_id | text |  | UQ (combined), FK → services |  |
| exception_type | calendar_exception_type | yes |  | one of: holiday, closed, service_suspended, special_hours |
| opens_at | time |  |  |  |
| closes_at | time |  |  |  |
| reason | text | yes |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| created_at | timestamptz | yes | default `now()` |  |

Rules: `(((exception_type <> 'service_suspended') OR (service_id IS NOT NULL)))`; `(((exception_type <> 'special_hours') OR ((opens_at IS NOT NULL) AND (closes_at IS NOT NULL) AND (closes_at > opens_at))))`

### priority_groups

Senior citizen, PWD and pregnant only. Children are not a priority group. Staff confirm priority; ages are hints only.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| priority_group_code | text | yes | PK |  |
| label | text | yes | UQ |  |
| min_age_years | smallint |  |  |  |
| max_age_years | smallint |  |  |  |
| status | confirmation_status | yes | default `'to_confirm'` | one of: to_confirm, confirmed |
| is_active | boolean | yes | default `true` |  |
| updated_at | timestamptz | yes | default `now()` |  |

### system_settings

RHU rules as key/value: booking window, no-show cutoff, recall limit, small-count threshold. Numbers are whole numbers from 0 to 99999.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| setting_key | text | yes | PK |  |
| setting_value | jsonb | yes |  |  |
| description | text | yes |  |  |
| status | confirmation_status | yes | default `'to_confirm'` | one of: to_confirm, confirmed |
| updated_by | uuid |  | FK → user_profiles |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `((setting_key ~ '^[a-z0-9_]+$'))`

## Accounts

### user_profiles

One row per login (patient or staff). Log in by email, mobile number or username.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| user_id | uuid | yes | PK, FK → auth.users |  |
| account_type | account_type | yes | default `'patient'` | one of: patient, staff |
| username | text |  |  | Login name, unique in any letter case. Starts with a letter, so it can never look like a mobile number. Required for staff. |
| mobile_number | text |  |  | Login number, saved as +639. One login per number: a family that shares a phone shares one login and adds members under it. patients.contact_number may repeat. |
| is_active | boolean | yes | default `true` |  |
| deactivated_at | timestamptz |  |  |  |
| deactivation_reason | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `((is_active OR (deactivated_at IS NOT NULL)))`; `((mobile_number ~ '^\+639[0-9]{9}$'))`; `((username ~ '^[A-Za-z][A-Za-z0-9._-]{2,29}$'))`

### staff_profiles

GUI Fig. 10. Pending staff have no access until an admin approves and sets the role.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| user_id | uuid | yes | PK, FK → user_profiles |  |
| full_name | text | yes |  |  |
| requested_position | text | yes |  | What the applicant typed. Never used for permissions; role is. |
| role | staff_role |  |  | one of: front_desk, health_staff, admin |
| approval_status | staff_approval_status | yes | default `'pending'` | one of: pending, approved, rejected |
| can_enter_diagnosis | boolean | yes | default `false` | Set by an admin for doctors and other professionals allowed to record consultations and diagnosis categories. |
| must_change_password | boolean | yes | default `false` | True after an admin creates or resets the account; cleared when the password changes. |
| created_by | uuid |  | FK → staff_profiles | Admin who created the account; empty for self sign-up. |
| reviewed_by | uuid |  | FK → staff_profiles |  |
| reviewed_at | timestamptz |  |  |  |
| review_note | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `(((approval_status <> 'approved') OR (role IS NOT NULL)))`; `((btrim(full_name) <> ''))`

### staff_station_assignments

Which station queue each health staff member may see (flowchart 7.8). History is kept.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| staff_id | uuid | yes | FK → staff_profiles |  |
| station_id | text | yes | FK → stations |  |
| assigned_at | timestamptz | yes | default `now()` |  |
| ended_at | timestamptz |  |  |  |
| assigned_by | uuid |  | FK → staff_profiles |  |

Rules: `(((ended_at IS NULL) OR (ended_at >= assigned_at)))`

## Patients

### patients

One row per person, including family members under one login. Age is computed from birthdate, never stored.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| patient_no | text | yes | UQ | Permanent patient ID, assigned by the database. Never derived from the name. |
| account_user_id | uuid |  | FK → user_profiles | Login that manages this record; null for walk-ins without an account. |
| relationship_to_holder | relationship_to_holder |  |  | see Value lists |
| first_name | text |  |  |  |
| middle_name | text |  |  |  |
| last_name | text |  |  |  |
| suffix | text |  |  |  |
| birthdate | date |  |  |  |
| sex | sex |  |  | one of: M, F |
| civil_status | civil_status |  |  | one of: single, married, widowed, separated, annulled, live_in, unknown |
| occupation | text |  |  |  |
| education | text |  |  |  |
| religion | text |  |  |  |
| spouse_name | text |  |  |  |
| mothers_maiden_name | text |  |  |  |
| contact_number | text |  |  |  |
| email | text |  |  |  |
| barangay_psgc10 | text |  | FK → ref_barangay |  |
| street_purok | text |  |  |  |
| outside_address | text |  |  | Town or city when the barangay is Outside Luisiana. |
| guardian_name | text |  |  |  |
| guardian_contact_number | text |  |  |  |
| guardian_relationship | text |  |  |  |
| alternate_contact_name | text |  |  |  |
| alternate_contact_number | text |  |  |  |
| alternate_contact_relationship | text |  |  |  |
| philhealth_membership | philhealth_membership | yes | default `'unknown'` | one of: member, dependent, none, unknown |
| philhealth_no | text |  |  |  |
| konsulta_facility | text |  |  |  |
| konsulta_address | text |  |  |  |
| atc_code | text |  |  |  |
| is_pwd | boolean |  |  |  |
| pwd_id_no | text |  |  |  |
| disability_type | text |  |  |  |
| missing_fields | jsonb | yes | default `'{}'` | Explains empty fields: {"birthdate":"unknown","contact_number":"not_provided"}. Keeps unknown distinct from blank. |
| date_of_registration | date | yes | default `private.rhu_today()` |  |
| registration_channel | registration_channel | yes | default `'front_desk'` | one of: online, front_desk, outage_encoding |
| merged_into_patient_id | bigint |  | FK → patients | Set by an admin after duplicate review; never set automatically. |
| anonymized_at | timestamptz |  |  |  |
| archived_at | timestamptz |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `(((anonymized_at IS NULL) OR (num_nonnulls(first_name, middle_name, last_name, suffix, birthdate, contact_number, email, street_purok, spouse_name, mothers_maiden_name, guardian_name, guardian_contact_number, alternate_contact_name, alternate_contact_number, philhealth_no, pwd_id_no, outside_address, account_user_id) = 0)))`; `((contact_number ~ '^(09[0-9]{9}|\+639[0-9]{9}|0[2-8][0-9]{7,9})$'))`; `((email ~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$'))`; `((jsonb_typeof(missing_fields) = 'object'))`; `((merged_into_patient_id <> id))`; `((philhealth_no ~ '^[0-9]{2}-?[0-9]{9}-?[0-9]$'))`; `(((is_pwd IS TRUE) OR ((pwd_id_no IS NULL) AND (disability_type IS NULL))))`; `(((anonymized_at IS NOT NULL) OR ((btrim(COALESCE(first_name, '')) <> '') AND (btrim(COALESCE(last_name, '')) <> '') AND (sex IS NOT NULL) AND ((birthdate IS NOT NULL) OR (missing_fields ? 'birthdate')) AND ((barangay_psgc10 IS NOT NULL) OR (missing_fields ? 'barangay_psgc10')) AND ((contact_number IS NOT NULL) OR (missing_fields ? 'contact_number')))))`

### consent_notices

Text shown before consent (RA 10173; RHU consent form photo 6).

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| consent_type | consent_type | yes | UQ (combined) | one of: data_privacy, contact_messages, konsulta_photo |
| version | text | yes | UQ (combined) |  |
| language | text | yes | UQ (combined), default `'en'` |  |
| title | text | yes |  |  |
| body | text | yes |  |  |
| effective_from | date | yes |  |  |
| effective_to | date |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |

Rules: `((language = ANY (ARRAY['en', 'fil'])))`

### patient_consents

GUI Fig. 2 and 8. Withdrawal is done in person and recorded by staff.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| patient_id | bigint | yes | FK → patients |  |
| notice_id | bigint |  | FK → consent_notices |  |
| consent_type | consent_type | yes |  | one of: data_privacy, contact_messages, konsulta_photo |
| is_granted | boolean | yes |  |  |
| granted_by_name | text |  |  |  |
| granted_by_relationship | text |  |  |  |
| interviewer_staff_id | uuid |  | FK → staff_profiles |  |
| channel | registration_channel | yes |  | one of: online, front_desk, outage_encoding |
| consented_at | timestamptz | yes | default `now()` |  |
| withdrawn_at | timestamptz |  |  |  |
| withdrawal_reason | text |  |  |  |
| withdrawal_recorded_by | uuid |  | FK → staff_profiles |  |
| recorded_by | uuid |  | FK → user_profiles |  |

Rules: `(((withdrawn_at IS NULL) OR ((withdrawn_at >= consented_at) AND (withdrawal_recorded_by IS NOT NULL))))`

### patient_duplicate_flags

Same name and birthdate. An admin decides; the system never merges (flowchart 16.12-16.16).

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| patient_id | bigint | yes | FK → patients |  |
| possible_match_id | bigint | yes | FK → patients |  |
| status | duplicate_status | yes | default `'open'` | one of: open, different_people, linked |
| detected_at | timestamptz | yes | default `now()` |  |
| reviewed_by | uuid |  | FK → staff_profiles |  |
| reviewed_at | timestamptz |  |  |  |
| review_note | text |  |  |  |

Rules: `((patient_id <> possible_match_id))`; `(((status = 'open') OR (reviewed_at IS NOT NULL)))`

### patient_medical_history

One row per ticked box. specify holds Allergy/Cancer/Others details (GUI "Allergies (please specify)").

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| patient_id | bigint | yes | FK → patients, PK |  |
| history_type | history_type | yes | PK | one of: past_medical, family |
| condition_code | text | yes | FK → ref_medical_condition, PK |  |
| specify | text |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

### patient_medications

Current medication / maintenance meds table. Not a prescription (e-prescription is out of scope).

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| patient_id | bigint | yes | FK → patients |  |
| medication | text | yes |  |  |
| dosage | text |  |  |  |
| frequency | text |  |  |  |
| remarks | text |  |  |  |
| is_current | boolean | yes | default `true` |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

## Appointments

### appointments

Capacity is enforced inside the transaction, so the last slot cannot be taken twice.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| reference_no | text | yes | UQ | IQ-000123, assigned by the database. Unchanged when rescheduled. |
| patient_id | bigint | yes | FK → patients |  |
| service_id | text | yes | FK → services |  |
| slot_id | bigint | yes | FK → schedule_slots |  |
| appointment_date | date | yes |  |  |
| starts_at | time | yes |  | Copied from the slot when booked or moved. |
| slot_position | smallint | yes | default `1` | Place within the time slot, 1 to the slot capacity. |
| booked_turn_at | timestamptz | yes | default `now()` | The turn given at booking, before any delay. |
| expected_at | timestamptz | yes | default `now()` | Estimated turn, shown when booking: slot start + (place - 1) x minutes the service takes. Moves by itself when a disruption delays the queue. |
| delay_message | text |  |  |  |
| queue_prefix | text |  |  |  |
| queue_number | integer |  |  |  |
| queue_label | text |  |  | Queue number reserved at booking. The visit uses it at check-in. Changes only when moved to another date or service. |
| status | appointment_status | yes | default `'booked'` | one of: booked, checked_in, completed, cancelled, no_show |
| booking_channel | booking_channel | yes | default `'online'` | one of: online, front_desk |
| visit_type | visit_type |  |  | one of: new, returning |
| stated_patient_no | text |  |  | What a returning patient typed (GUI Fig. 7). Not used to look up records. |
| purpose_code | text |  | FK → visit_purposes | Purpose of the visit chosen by the patient. reason_for_consultation holds optional details. |
| reason_for_consultation | text |  |  |  |
| is_urgent | boolean | yes | default `false` | From the purpose or service. Tells staff to expect an urgent case; it does not change the queue. |
| needs_reschedule | boolean | yes | default `false` |  |
| needs_reschedule_reason | text |  |  |  |
| reschedule_count | smallint | yes | default `0` |  |
| reschedule_called_at | timestamptz |  |  | When staff phoned the patient about Please reschedule (`record_reschedule_call`). Cleared when the booking is marked again or moved. |
| reschedule_called_by | uuid |  | FK → staff_profiles | Who phoned the patient. |
| checked_in_at | timestamptz |  |  |  |
| checked_in_by | uuid |  | FK → staff_profiles |  |
| cancelled_at | timestamptz |  |  |  |
| cancellation_reason | text |  |  |  |
| no_show_at | timestamptz |  |  |  |
| completed_at | timestamptz |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `(((status <> ALL (ARRAY['checked_in', 'completed'])) OR (checked_in_at IS NOT NULL)))`; `(((status <> 'cancelled') OR (cancelled_at IS NOT NULL)))`; `(((status <> 'no_show') OR (no_show_at IS NOT NULL)))`; `((slot_position > 0))`

## Visits and queue

### system_outages

Periods worked on paper; left out of waiting-time averages.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| started_at | timestamptz | yes |  |  |
| ended_at | timestamptz |  |  |  |
| reason | text |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| created_at | timestamptz | yes | default `now()` |  |

Rules: `(((ended_at IS NULL) OR (ended_at > started_at)))`

### visits

One visit per patient per day and one queue number for the whole visit. A patient who returns the same day reopens it. Emergencies are separate.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| patient_id | bigint | yes | FK → patients |  |
| appointment_id | bigint |  | FK → appointments, UQ |  |
| initial_service_id | text | yes | FK → services |  |
| visit_date | date | yes | UQ (combined), default `private.rhu_today()` |  |
| queue_prefix | text |  | UQ (combined) |  |
| queue_number | integer |  | UQ (combined) |  |
| queue_label | text |  |  | A-014 = prefix of the first service + daily number, reserved at booking or given at walk-in. Kept when services are added. Resets daily. |
| visit_source | visit_source | yes |  | one of: online_appointment, front_desk_appointment, walk_in |
| visit_type | visit_type |  |  | one of: new, returning |
| purpose_code | text |  | FK → visit_purposes |  |
| reason_for_consultation | text |  |  |  |
| status | visit_status | yes | default `'active'` | one of: active, completed, referred, left, incomplete, cancelled |
| barangay_psgc10 | text |  | FK → ref_barangay |  |
| age_years | smallint |  |  |  |
| sex | sex |  |  | one of: M, F |
| is_priority | boolean | yes | default `false` |  |
| priority_group_code | text |  | FK → priority_groups |  |
| priority_confirmed_by | uuid |  | FK → staff_profiles |  |
| priority_confirmed_at | timestamptz |  |  |  |
| is_emergency | boolean | yes | default `false` |  |
| arrived_at | timestamptz | yes | default `now()` | Check-in time (checked_in_at). Total time = completed_at - arrived_at. |
| completed_at | timestamptz |  |  |  |
| closed_at | timestamptz |  |  |  |
| closing_reason | text |  |  |  |
| reopened_at | timestamptz |  |  | Set when the patient came back the same day; such visits are left out of total-time averages. |
| outage_id | bigint |  | FK → system_outages |  |
| paper_queue_no | text |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `(((age_years >= 0) AND (age_years <= 130)))`; `((((queue_number IS NULL) = (queue_label IS NULL)) AND ((queue_number IS NULL) = (queue_prefix IS NULL))))`; `(((queue_number IS NOT NULL) OR is_emergency OR (outage_id IS NOT NULL)))`; `(((NOT is_priority) OR ((priority_group_code IS NOT NULL) AND (priority_confirmed_by IS NOT NULL))))`; `(((status <> 'completed') OR (completed_at IS NOT NULL)))`; `(((completed_at IS NULL) OR (completed_at >= arrived_at)))`; `(((visit_source = 'walk_in') = (appointment_id IS NULL)))`; `((queue_number > 0))`

### visit_services

Services availed in a visit; the count behind the barangay service map.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| visit_id | bigint | yes | FK → visits, UQ (combined) |  |
| service_id | text | yes | FK → services, UQ (combined) |  |
| sequence | smallint | yes | default `1` |  |
| status | visit_service_status | yes | default `'requested'` | one of: requested, completed, cancelled |
| completed_at | timestamptz |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| created_at | timestamptz | yes | default `now()` |  |

Rules: `((sequence > 0))`

### queue_entries

One row per station step of a visit. Queue wait = called_at - original_queued_at; service time = completed_at - service_started_at.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| visit_id | bigint | yes | FK → visits |  |
| visit_service_id | bigint |  | FK → visit_services |  |
| station_id | text | yes | FK → stations |  |
| step_order | smallint | yes |  |  |
| status | queue_status | yes | default `'pending'` | see Value lists |
| queued_at | timestamptz |  |  |  |
| original_queued_at | timestamptz |  |  | First time queued at this station; used to restore a wrongly skipped patient (flowchart 14.4). |
| line_at | timestamptz |  |  | Place in line. Booked patients who arrive on time: their estimated turn. Everyone else: when they joined. queued_at stays the real time, for waiting-time figures. |
| called_at | timestamptz |  |  |  |
| last_called_at | timestamptz |  |  |  |
| recall_count | smallint | yes | default `0` |  |
| service_started_at | timestamptz |  |  |  |
| completed_at | timestamptz |  |  |  |
| skipped_at | timestamptz |  |  |  |
| closed_at | timestamptz |  |  |  |
| status_reason | text |  |  |  |
| served_by | uuid |  | FK → staff_profiles |  |
| transferred_to_entry_id | bigint |  | FK → queue_entries |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `((called_at >= original_queued_at))`; `((service_started_at >= called_at))`; `((completed_at >= service_started_at))`; `((recall_count >= 0))`; `((step_order > 0))`

### queue_events

Log of join, call, start, complete and so on. Evidence for the Chapter III system logs. No one can edit it through the API.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| queue_entry_id | bigint | yes | FK → queue_entries |  |
| event_type | queue_event_type | yes |  | see Value lists |
| from_status | queue_status |  |  | see Value lists |
| to_status | queue_status | yes |  | see Value lists |
| reason | text |  |  |  |
| actor_user_id | uuid |  | FK → user_profiles |  |
| occurred_at | timestamptz | yes | default `now()` |  |

### station_pauses

Station closed or without staff (flowchart 13.11-13.15).

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| station_id | text | yes | FK → stations |  |
| reason | text | yes |  |  |
| paused_at | timestamptz | yes | default `now()` |  |
| resumed_at | timestamptz |  |  |  |
| takeover_station_id | text |  | FK → stations |  |
| recorded_by | uuid |  | FK → user_profiles |  |

Rules: `(((resumed_at IS NULL) OR (resumed_at >= paused_at)))`; `((takeover_station_id <> station_id))`

### service_disruptions

Emergencies, earthquakes, power outages and so on. Booked times after it move automatically, and move back if it ends early.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| kind | disruption_kind | yes |  | see Value lists |
| station_id | text |  | FK → stations | Empty = the whole RHU. |
| blocks_calls | boolean | yes | default `true` | True stops Call next (earthquake). False only delays it (an emergency being attended). |
| starts_at | timestamptz | yes | default `now()` |  |
| expected_end_at | timestamptz |  |  | Empty = unknown; later bookings that day are marked Please reschedule. |
| ended_at | timestamptz |  |  |  |
| public_message | text | yes |  | Shown on the display and phones. Never names a patient or a condition. |
| visit_id | bigint |  | FK → visits |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| created_at | timestamptz | yes | default `now()` |  |

Rules: `((expected_end_at > starts_at))`; `((ended_at >= starts_at))`

### public_queue_board

The ONLY queue data readable without login: number, station, service, status, priority-lane yes/no. Written by trigger. A table (not a view) because Realtime cannot stream views.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| queue_entry_id | bigint | yes | PK, FK → queue_entries |  |
| queue_date | date | yes |  |  |
| queue_label | text | yes |  |  |
| station_id | text | yes | FK → stations |  |
| service_id | text | yes | FK → services |  |
| status | queue_status | yes |  | see Value lists |
| is_priority | boolean | yes | default `false` |  |
| sort_key | numeric | yes |  | Queue order. Patients ahead = waiting rows at the same station with a smaller sort_key. |
| called_at | timestamptz |  |  |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `((status = ANY (ARRAY['waiting', 'called', 'in_service'])))`

## Clinical records

### service_encounters

What happened at one station (GUI Fig. 14 "Record service").

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| queue_entry_id | bigint |  | FK → queue_entries, UQ |  |
| visit_id | bigint | yes | FK → visits |  |
| service_notes | text |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| correction_reason | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

### vital_signs

Vital Signs slip (photo 8), station 1. Ranges only catch typing errors.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| visit_id | bigint | yes | FK → visits, UQ |  |
| temperature_c | numeric(4,1) |  |  |  |
| respiratory_rate | smallint |  |  |  |
| heart_rate | smallint |  |  |  |
| o2_saturation | numeric(4,1) |  |  |  |
| bp1_systolic | smallint |  |  |  |
| bp1_diastolic | smallint |  |  |  |
| bp2_systolic | smallint |  |  |  |
| bp2_diastolic | smallint |  |  |  |
| height_cm | numeric(5,1) |  |  |  |
| weight_kg | numeric(5,2) |  |  |  |
| waist_cm | numeric(5,1) |  |  |  |
| muac_cm | numeric(4,1) |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| correction_reason | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `(((bp1_diastolic >= 20) AND (bp1_diastolic <= 200)))`; `(((bp1_systolic >= 40) AND (bp1_systolic <= 300)))`; `(((bp2_diastolic >= 20) AND (bp2_diastolic <= 200)))`; `(((bp2_systolic >= 40) AND (bp2_systolic <= 300)))`; `(((bp1_systolic IS NULL) = (bp1_diastolic IS NULL)))`; `((bp1_systolic > bp1_diastolic))`; `(((bp2_systolic IS NULL) = (bp2_diastolic IS NULL)))`; `((bp2_systolic > bp2_diastolic))`; `(((heart_rate >= 20) AND (heart_rate <= 300)))`; `(((height_cm >= (20)) AND (height_cm <= (250))))`; `(((muac_cm >= (4)) AND (muac_cm <= (80))))`; `(((o2_saturation >= (40)) AND (o2_saturation <= (100))))`; `(((respiratory_rate >= 5) AND (respiratory_rate <= 120)))`; `(((temperature_c >= (30)) AND (temperature_c <= (45))))`; `(((waist_cm >= (15)) AND (waist_cm <= (250))))`; `(((weight_kg >= 0.3) AND (weight_kg <= (400))))`

### pedia_measurements

Body measurements 0-24 months and Pedia Z-score 0-60 months. The system may compute z-scores; staff confirm.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| visit_id | bigint | yes | FK → visits, UQ |  |
| measured_position | text |  |  |  |
| body_length_cm | numeric(5,1) |  |  |  |
| head_circumference_cm | numeric(4,1) |  |  |  |
| hip_cm | numeric(5,1) |  |  |  |
| limb_cm | numeric(5,1) |  |  |  |
| waist_cm | numeric(5,1) |  |  |  |
| muac_cm | numeric(4,1) |  |  |  |
| weight_for_age_z | numeric(5,2) |  |  |  |
| height_for_age_z | numeric(5,2) |  |  |  |
| weight_for_length_z | numeric(5,2) |  |  |  |
| weight_for_height_z | numeric(5,2) |  |  |  |
| z_scores_confirmed_by | uuid |  | FK → staff_profiles |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| correction_reason | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `(((body_length_cm >= (20)) AND (body_length_cm <= (150))))`; `(((head_circumference_cm >= (15)) AND (head_circumference_cm <= (70))))`; `((hip_cm > (0)))`; `((limb_cm > (0)))`; `((measured_position = ANY (ARRAY['L', 'H'])))`; `((muac_cm > (0)))`; `((waist_cm > (0)))`

### patient_health_profiles

Blood type and "With access to family planning counselling".

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| patient_id | bigint | yes | FK → patients, PK |  |
| blood_type | text |  |  |  |
| has_family_planning_access | boolean |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| correction_reason | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `((blood_type = ANY (ARRAY['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', 'unknown'])))`

### patient_menstrual_histories

Menstrual History section; a new row each time it is taken.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| patient_id | bigint | yes | FK → patients |  |
| visit_id | bigint |  | FK → visits |  |
| menarche_age_years | smallint |  |  |  |
| pads_per_day | smallint |  |  |  |
| interval_cycle_days | smallint |  |  |  |
| period_duration_days | smallint |  |  |  |
| onset_sexual_intercourse_age_years | smallint |  |  |  |
| last_menstrual_period_age_years | smallint |  |  |  |
| lmp_date | date |  |  |  |
| birth_control_method | text |  |  |  |
| is_menopause | boolean |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| correction_reason | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `(((interval_cycle_days >= 1) AND (interval_cycle_days <= 365)))`; `(((last_menstrual_period_age_years >= 5) AND (last_menstrual_period_age_years <= 80)))`; `(((menarche_age_years >= 5) AND (menarche_age_years <= 25)))`; `(((onset_sexual_intercourse_age_years >= 0) AND (onset_sexual_intercourse_age_years <= 120)))`; `(((pads_per_day >= 0) AND (pads_per_day <= 50)))`; `(((period_duration_days >= 1) AND (period_duration_days <= 60)))`

### patient_pregnancy_histories

Pregnancy History section; a new row each time it is taken.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| patient_id | bigint | yes | FK → patients |  |
| visit_id | bigint |  | FK → visits |  |
| gravida | smallint |  |  |  |
| parity | smallint |  |  |  |
| type_of_delivery | text |  |  |  |
| full_term_count | smallint |  |  |  |
| premature_count | smallint |  |  |  |
| abortion_count | smallint |  |  |  |
| living_children_count | smallint |  |  |  |
| has_pregnancy_induced_hypertension | boolean |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| correction_reason | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `(((abortion_count >= 0) AND (abortion_count <= 30)))`; `(((full_term_count >= 0) AND (full_term_count <= 30)))`; `(((gravida >= 0) AND (gravida <= 30)))`; `(((living_children_count >= 0) AND (living_children_count <= 30)))`; `(((parity >= 0) AND (parity <= 30)))`; `(((premature_count >= 0) AND (premature_count <= 30)))`

### patient_immunizations

Immunization section: one row per ticked dose.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| patient_id | bigint | yes | FK → patients, UQ (combined) |  |
| visit_id | bigint |  | FK → visits |  |
| vaccine_code | text | yes | UQ (combined), FK → ref_vaccine |  |
| dose_number | smallint | yes | UQ (combined), default `1` |  |
| date_given | date |  |  |  |
| remarks | text |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| correction_reason | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `(((dose_number >= 1) AND (dose_number <= 10)))`

### philhealth_assessments

Station 2: PhilHealth Check Utility, health assessment, photo consent. Status only; no photo is stored.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| visit_id | bigint | yes | FK → visits, UQ |  |
| membership_found | philhealth_membership | yes | default `'unknown'` | one of: member, dependent, none, unknown |
| is_verified | boolean | yes | default `false` |  |
| health_assessment_done | boolean | yes | default `false` |  |
| photo_consent_given | boolean |  |  |  |
| remarks | text |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| correction_reason | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

### ncd_assessments

NCD High-Risk Assessment (photo 6), 20 years and above.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| visit_id | bigint | yes | FK → visits, UQ |  |
| smoking | yes_no_quit |  |  | one of: yes, no, quit |
| packs_per_year | numeric(6,1) |  |  |  |
| stopped_smoking | text |  |  |  |
| alcohol | yes_no_quit |  |  | one of: yes, no, quit |
| bottles_per_day | numeric(5,1) |  |  |  |
| excessive_alcohol | boolean |  |  |  |
| sexually_active | boolean |  |  |  |
| illicit_drugs | boolean |  |  |  |
| eats_processed_food_weekly | boolean |  |  |  |
| vegetables_3_servings_daily | boolean |  |  |  |
| fruits_2_to_3_servings_daily | boolean |  |  |  |
| physical_activity_2_5_hours | boolean |  |  |  |
| diagnosed_hypertension | yes_no_unknown |  |  | one of: yes, no, dont_know |
| hypertension_with_meds | boolean |  |  |  |
| diagnosed_diabetes | yes_no_unknown |  |  | one of: yes, no, dont_know |
| diabetes_with_meds | boolean |  |  |  |
| has_polyphagia | boolean |  |  |  |
| has_polydipsia | boolean |  |  |  |
| has_polyuria | boolean |  |  |  |
| fbs_rbs | numeric(6,2) |  |  |  |
| fbs_rbs_type | text |  |  |  |
| fbs_rbs_unit | text |  |  |  |
| fbs_rbs_date | date |  |  |  |
| total_cholesterol | numeric(6,2) |  |  |  |
| total_cholesterol_unit | text |  |  |  |
| total_cholesterol_date | date |  |  |  |
| urine_ketone | text |  |  |  |
| urine_ketone_date | date |  |  |  |
| urine_protein | text |  |  |  |
| urine_protein_date | date |  |  |  |
| has_angina_or_heart_attack | boolean |  |  |  |
| q1_chest_pain | boolean |  |  |  |
| q2_center_or_left_chest_arm | boolean |  |  |  |
| q3_when_hurrying_or_uphill | boolean |  |  |  |
| q4_stops_walking | boolean |  |  |  |
| q5_relieved_by_rest_or_tablet | boolean |  |  |  |
| q6_gone_within_10_min | boolean |  |  |  |
| q7_lasted_30_min_or_more | boolean |  |  |  |
| has_stroke_or_tia | boolean |  |  |  |
| q8_stroke_symptoms | boolean |  |  |  |
| suggested_risk_level | ncd_risk_level |  |  | From ref_cvd_risk_sea. risk_level is what the health worker decided. · one of: lt_10, 10_to_lt_20, 20_to_lt_30, 30_to_lt_40, gte_40 |
| risk_level | ncd_risk_level |  |  | one of: lt_10, 10_to_lt_20, 20_to_lt_30, 30_to_lt_40, gte_40 |
| manage_lifestyle | boolean |  |  |  |
| manage_medication | boolean |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| correction_reason | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

Rules: `((bottles_per_day >= (0)))`; `(((hypertension_with_meds IS NULL) OR COALESCE((diagnosed_hypertension = 'yes'), false)))`; `(((diabetes_with_meds IS NULL) OR COALESCE((diagnosed_diabetes = 'yes'), false)))`; `((fbs_rbs_type = ANY (ARRAY['FBS', 'RBS'])))`; `((fbs_rbs_unit = ANY (ARRAY['mg/dL', 'mmol/L'])))`; `((packs_per_year >= (0)))`; `((stopped_smoking = ANY (ARRAY['more_than_a_year', 'less_than_a_year'])))`; `((total_cholesterol_unit = ANY (ARRAY['mg/dL', 'mmol/L'])))`

### physical_exams

Pertinent Physical Exam Findings: visual acuity, general survey, remarks. Measurements are in vital_signs.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| visit_id | bigint | yes | FK → visits, UQ |  |
| visual_acuity_right | text |  |  |  |
| visual_acuity_left | text |  |  |  |
| general_survey | general_survey |  |  | one of: awake_and_alert, altered_sensorium |
| remarks | text |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| correction_reason | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

### physical_exam_findings

One row per ticked box of Pertinent Findings per System (A-H).

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| physical_exam_id | bigint | yes | FK → physical_exams, PK |  |
| finding_code | text | yes | FK → ref_exam_finding, PK |  |
| specify | text |  |  |  |

### consultations

Consultation Record S/O/A and Plan (photo 5), station 3.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| visit_id | bigint | yes | FK → visits, UQ |  |
| subjective | text |  |  |  |
| objective | text |  |  |  |
| assessment | text |  |  |  |
| plan_actions_taken | text |  |  |  |
| medicine_prescribed | boolean |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| correction_reason | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

### consultation_diagnoses

Diagnosis category selected by the health professional (flowchart 12.10).

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| consultation_id | bigint | yes | FK → consultations, UQ (combined) |  |
| morbidity_id | text | yes | UQ (combined), FK → ref_morbidity_fhsis42 |  |
| icd10_code | text |  |  |  |
| is_primary | boolean | yes | default `true` |  |
| remarks | text |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| correction_reason | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

### referrals

Referral to another facility; ends the visit (flowchart 12.16-12.17).

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| visit_id | bigint | yes | FK → visits |  |
| referred_to_facility | text | yes |  |  |
| reason | text | yes |  |  |
| referred_at | timestamptz | yes | default `now()` |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| correction_reason | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

### dispensings

Station 4: records only that dispensing took place. No inventory or e-prescription.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| visit_id | bigint | yes | FK → visits, UQ |  |
| is_dispensed | boolean | yes |  |  |
| dispensed_at | timestamptz | yes | default `now()` |  |
| remarks | text |  |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| correction_reason | text |  |  |  |
| created_at | timestamptz | yes | default `now()` |  |
| updated_at | timestamptz | yes | default `now()` |  |

## Analytics

### simulated_datasets

One row per uploaded simulated file. Everything that points here is SIMULATED.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| name | text | yes |  |  |
| kind | simulated_dataset_kind | yes |  | one of: visits, weekly_counts |
| file_name | text |  |  |  |
| description | text |  |  |  |
| row_count | integer |  |  |  |
| is_active | boolean | yes | default `true` |  |
| uploaded_by | uuid |  | FK → staff_profiles |  |
| uploaded_at | timestamptz | yes | default `now()` |  |

Rules: `((row_count >= 0))`

### simulation_parameters

Sheet parameters of the SIMULATED workbook.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| dataset_id | bigint | yes | FK → simulated_datasets, PK |  |
| parameter | text | yes | PK |  |
| value | text | yes |  |  |
| basis | text |  |  |  |

### simulated_visits

Same 29 columns as the visits sheet / CSV plus dataset_id. NOT REAL PATIENTS.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| dataset_id | bigint | yes | FK → simulated_datasets, PK |  |
| ticket_no | text | yes | PK |  |
| visit_date | date | yes |  |  |
| weekday | text | yes |  |  |
| booking_type | text | yes |  |  |
| priority_group | text | yes |  |  |
| sex | sex | yes |  | one of: M, F |
| age_years | smallint | yes |  |  |
| age_group | text | yes |  |  |
| barangay_psgc10 | text | yes | FK → ref_barangay |  |
| barangay_name | text | yes |  |  |
| service_id | text | yes |  | SV01-SV11 of the simulated file. Not linked to services, which hold the RHU Lucban list. |
| service_name | text | yes |  |  |
| needs_pharmacy | boolean | yes |  |  |
| arrival | time | yes |  |  |
| st1_start | time |  |  |  |
| st1_end | time |  |  |  |
| st1_wait_min | numeric(6,1) |  |  |  |
| st2_start | time |  |  |  |
| st2_end | time |  |  |  |
| st2_wait_min | numeric(6,1) |  |  |  |
| st3_start | time |  |  |  |
| st3_end | time |  |  |  |
| st3_wait_min | numeric(6,1) |  |  |  |
| st4_start | time |  |  |  |
| st4_end | time |  |  |  |
| st4_wait_min | numeric(6,1) |  |  |  |
| wait_before_consult_min | numeric(6,1) |  |  |  |
| total_wait_min | numeric(6,1) |  |  |  |
| time_in_rhu_min | numeric(6,1) |  |  |  |

Rules: `((age_group = ANY (ARRAY['0-4', '5-9', '10-19', '20-59', '60+'])))`; `(((age_years >= 0) AND (age_years <= 130)))`; `((booking_type = ANY (ARRAY['Online appointment', 'Walk-in'])))`; `((st1_wait_min >= (0)))`; `((st2_wait_min >= (0)))`; `((st3_wait_min >= (0)))`; `((st4_wait_min >= (0)))`; `((time_in_rhu_min >= (0)))`; `((total_wait_min >= (0)))`; `((wait_before_consult_min >= (0)))`

### simulated_weekly_counts

Weekly simulated cases per barangay and diagnosis category; input of the forecast.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| dataset_id | bigint | yes | FK → simulated_datasets, PK |  |
| barangay_psgc10 | text | yes | FK → ref_barangay, PK |  |
| morbidity_id | text | yes | FK → ref_morbidity_fhsis42, PK |  |
| year | smallint | yes | PK |  |
| week | smallint | yes | PK |  |
| cases | integer | yes |  |  |

Rules: `((cases >= 0))`; `(((week >= 1) AND (week <= 53)))`; `(((year >= 1900) AND (year <= 2100)))`

### prediction_runs

One forecast: both methods, their MAE, and the method chosen.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| dataset_id | bigint | yes | FK → simulated_datasets |  |
| morbidity_id | text | yes | FK → ref_morbidity_fhsis42 |  |
| training_weeks | smallint | yes |  |  |
| test_weeks | smallint | yes |  |  |
| horizon_weeks | smallint | yes |  |  |
| model_method | forecast_method | yes |  | one of: moving_average, linear_regression, exponential_smoothing |
| mae_moving_average | numeric(12,4) |  |  |  |
| mae_model | numeric(12,4) |  |  |  |
| selected_method | forecast_method |  |  | one of: moving_average, linear_regression, exponential_smoothing |
| parameters | jsonb | yes | default `'{}'` |  |
| has_enough_data | boolean | yes |  |  |
| is_possible_increase | boolean |  |  |  |
| output_label | text | yes | default `'Simulated data - possible trend for staff review - not a diagnosis'` |  |
| run_by | uuid |  | FK → staff_profiles |  |
| run_at | timestamptz | yes | default `now()` |  |

Rules: `((has_enough_data OR (selected_method IS NULL)))`; `(((selected_method IS NULL) OR ((selected_method = 'moving_average') OR (selected_method = model_method))))`; `((horizon_weeks > 0))`; `((mae_model >= (0)))`; `((mae_moving_average >= (0)))`; `((model_method <> 'moving_average'))`; `((test_weeks >= 0))`; `((training_weeks >= 0))`

### prediction_run_barangays

Barangay(s) included in the run (flowchart 19.1).

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| prediction_run_id | bigint | yes | PK, FK → prediction_runs |  |
| barangay_psgc10 | text | yes | FK → ref_barangay, PK |  |

### prediction_points

Actual vs forecast series for the chart.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| prediction_run_id | bigint | yes | PK, FK → prediction_runs |  |
| method | forecast_method | yes | PK | one of: moving_average, linear_regression, exponential_smoothing |
| year | smallint | yes | PK |  |
| week | smallint | yes | PK |  |
| segment | text | yes |  |  |
| actual | numeric(12,2) |  |  |  |
| forecast | numeric(12,2) |  |  |  |

Rules: `((segment = ANY (ARRAY['train', 'test', 'forecast'])))`; `(((week >= 1) AND (week <= 53)))`; `(((year >= 1900) AND (year <= 2100)))`

### report_exports

Who exported or printed which report.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| report_type | text | yes |  |  |
| file_format | text | yes |  |  |
| date_from | date |  |  |  |
| date_to | date |  |  |  |
| filters | jsonb | yes | default `'{}'` |  |
| is_simulated | boolean | yes |  |  |
| recorded_by | uuid |  | FK → user_profiles |  |
| exported_at | timestamptz | yes | default `now()` |  |

Rules: `((date_to >= date_from))`; `((file_format = ANY (ARRAY['pdf', 'xlsx', 'csv', 'print'])))`; `((report_type = ANY (ARRAY['operational', 'barangay_map', 'prediction'])))`

### prediction_reviews

A staff note on one possible trend of a simulated dataset ("Mark as reviewed"). Append only: no edit, no delete. Audited. Never holds patient names.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| dataset_id | bigint | yes | FK → simulated_datasets |  |
| barangay | text |  |  | Empty means all barangays |
| category | text | yes |  |  |
| method | text | yes |  | The method used for the forecast at the time |
| possible_increase | boolean | yes |  |  |
| note | text | yes |  | 3 to 500 characters |
| recorded_by | uuid |  | FK → user_profiles | Stamped from the login |
| reviewed_at | timestamptz | yes | default `now()` |  |

Read and add: health staff and admin only.

## Governance and audit

### data_privacy_requests

RA 10173 requests. Nothing is acted on before identity is verified.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| patient_id | bigint | yes | FK → patients |  |
| request_type | privacy_request_type | yes |  | one of: withdraw_consent, erase_data, correct_data, copy_of_data |
| status | privacy_request_status | yes | default `'received'` | one of: received, identity_verified, completed, rejected |
| requested_by | uuid |  | FK → user_profiles |  |
| requested_by_name | text | yes |  |  |
| requested_by_relationship | text |  |  |  |
| requested_at | timestamptz | yes | default `now()` |  |
| identity_verified_by | uuid |  | FK → staff_profiles |  |
| identity_verified_at | timestamptz |  |  |  |
| completed_by | uuid |  | FK → staff_profiles |  |
| completed_at | timestamptz |  |  |  |
| notes | text |  |  |  |

Rules: `(((status <> ALL (ARRAY['identity_verified', 'completed'])) OR (identity_verified_by IS NOT NULL)))`; `(((status <> 'completed') OR (completed_at IS NOT NULL)))`

### audit_logs

Who changed what, when, why. Read-only for everyone. patient_id lets an erasure find and blank the values. No FK on actor, so the log survives account removal.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| id | bigint | yes | PK, identity |  |
| occurred_at | timestamptz | yes | default `now()` |  |
| actor_user_id | uuid |  |  |  |
| actor_role | text |  |  |  |
| action | audit_action | yes |  | see Value lists |
| table_name | text | yes |  |  |
| record_id | text |  |  |  |
| patient_id | bigint |  | FK → patients |  |
| changed_fields | text[] |  |  |  |
| reason | text |  |  |  |
| is_clinical | boolean | yes | default `false` |  |

### audit_log_values

Old and new values. Kept apart so an admin can see THAT a clinical entry changed without reading it.

| Column | Type | Required | Key / default | Notes |
|---|---|---|---|---|
| audit_log_id | bigint | yes | FK → audit_logs, PK |  |
| old_values | jsonb |  |  |  |
| new_values | jsonb |  |  |  |

## Value lists (enums)

| List | Values |
|---|---|
| account_type | patient, staff |
| appointment_status | booked, checked_in, completed, cancelled, no_show |
| audit_action | insert, update, delete, login, login_failed, access_denied, export, override |
| body_system | heent, chest_breast_lungs, heart, abdomen, genitourinary, digital_rectal, skin_extremities, neurological |
| booking_channel | online, front_desk |
| calendar_exception_type | holiday, closed, service_suspended, special_hours |
| civil_status | single, married, widowed, separated, annulled, live_in, unknown |
| confirmation_status | to_confirm, confirmed |
| consent_type | data_privacy, contact_messages, konsulta_photo |
| disruption_kind | emergency, earthquake, fire, typhoon_or_flood, power_outage, system_down, staff_unavailable, other |
| duplicate_status | open, different_people, linked |
| forecast_method | moving_average, linear_regression, exponential_smoothing |
| general_survey | awake_and_alert, altered_sensorium |
| history_type | past_medical, family |
| ncd_risk_level | lt_10, 10_to_lt_20, 20_to_lt_30, 30_to_lt_40, gte_40 |
| philhealth_membership | member, dependent, none, unknown |
| privacy_request_status | received, identity_verified, completed, rejected |
| privacy_request_type | withdraw_consent, erase_data, correct_data, copy_of_data |
| queue_event_type | join, call, recall, start_service, complete, skip, requeue, transfer, cancel, not_needed, not_served, correction |
| queue_status | pending, waiting, called, in_service, completed, skipped, transferred, cancelled, not_needed, not_served |
| registration_channel | online, front_desk, outage_encoding |
| relationship_to_holder | self, child, spouse, parent, sibling, grandchild, grandparent, ward, other |
| sex | M, F |
| simulated_dataset_kind | visits, weekly_counts |
| staff_approval_status | pending, approved, rejected |
| staff_role | front_desk, health_staff, admin |
| station_kind | vital_signs, assessment, consultation, pharmacy, other |
| vaccine_group | children, adult, pregnant, elderly_immunocompromised |
| visit_service_status | requested, completed, cancelled |
| visit_source | online_appointment, front_desk_appointment, walk_in |
| visit_status | active, completed, referred, left, incomplete, cancelled |
| visit_type | new, returning |
| yes_no_quit | yes, no, quit |
| yes_no_unknown | yes, no, dont_know |

## Report views

| View | Purpose |
|---|---|
| v_queue_waiting_times | Queue wait (queued to called) and service time. Excludes emergencies and outage records. |
| v_visit_total_times | Total time: check-in to visit completed. |
| v_simulated_daily_summary | SIMULATED. Same columns as sheet daily_summary. |
| v_simulated_barangay_counts | SIMULATED. Same columns as sheet barangay_map_counts. |
| queue_board | Waiting-area display, today only, readable without login. No names, no patient IDs, no priority group. |
| my_queue_status | Live queue card on the patient phone (GUI): own and family visits today, with patients ahead. |
