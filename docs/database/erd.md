# Entity relationship diagrams

One diagram per module. Boxes show key columns only; every column is in [data-dictionary.md](data-dictionary.md). Links to the staff member or login that recorded a row (`recorded_by`, `reviewed_by` and similar) are left out to keep the diagrams readable.

## Reference data

```mermaid
erDiagram
  ref_barangay {
    text psgc10 PK
    text barangay_name UK
  }
  ref_facility {
    text facility_code PK
    text barangay_psgc10 FK
  }
  ref_morbidity_fhsis42 {
    text morbidity_id PK
    smallint fhsis_no UK
    text disease_condition UK
  }
  ref_who_wfa_lms {
    text key PK
  }
  ref_who_lhfa_lms {
    text key PK
  }
  ref_who_wfl_lms {
    text key PK
  }
  ref_who_wfh_lms {
    text key PK
  }
  ref_cvd_risk_sea {
    text key PK
  }
  ts_disease_weekly_ph {
    smallint year PK
    smallint week PK
    text disease PK
  }
  ts_dengue_weekly_ph {
    smallint year PK
    smallint week PK
  }
  fhsis_2024_luisiana {
    text fhsis_2024_table PK
    text indicator PK
  }
  ref_data_source {
    text sheet_or_file PK
  }
  ref_medical_condition {
    text condition_code PK
    text label UK
  }
  ref_vaccine {
    text vaccine_code PK
  }
  ref_exam_finding {
    text finding_code PK
  }
  ref_barangay ||--o{ ref_facility : "barangay_psgc10"
```

## Configuration

```mermaid
erDiagram
  stations {
    text station_id PK
    text name UK
  }
  services {
    text service_id PK
    text name UK
    text queue_prefix UK
  }
  service_stations {
    text service_id PK, FK
    text station_id PK, FK
  }
  visit_purposes {
    text purpose_code PK
    text label UK
    text service_id FK
  }
  rhu_hours {
    smallint weekday PK
  }
  service_schedules {
    bigint id PK
    text service_id FK
  }
  schedule_slots {
    bigint id PK
    bigint schedule_id FK
  }
  slot_overrides {
    bigint slot_id PK, FK
    date slot_date PK
    uuid recorded_by FK
  }
  calendar_exceptions {
    bigint id PK
    text service_id FK
    uuid recorded_by FK
  }
  priority_groups {
    text priority_group_code PK
    text label UK
  }
  system_settings {
    text setting_key PK
    uuid updated_by FK
  }
  services ||--o{ calendar_exceptions : "service_id"
  service_schedules ||--o{ schedule_slots : "schedule_id"
  services ||--o{ service_schedules : "service_id"
  services ||--o{ service_stations : "service_id"
  stations ||--o{ service_stations : "station_id"
  schedule_slots ||--o{ slot_overrides : "slot_id"
  services ||--o{ visit_purposes : "service_id"
```

## Accounts

```mermaid
erDiagram
  user_profiles {
    uuid user_id PK, FK
  }
  staff_profiles {
    uuid user_id PK, FK
    uuid created_by FK
    uuid reviewed_by FK
  }
  staff_station_assignments {
    bigint id PK
    uuid staff_id FK
    text station_id FK
    uuid assigned_by FK
  }
  user_profiles ||--o| staff_profiles : "user_id"
  staff_profiles ||--o{ staff_station_assignments : "staff_id"
  stations ||--o{ staff_station_assignments : "station_id"
  auth_users ||--o| user_profiles : "user_id"
```

## Patients

```mermaid
erDiagram
  patients {
    bigint id PK
    text patient_no UK
    uuid account_user_id FK
    text barangay_psgc10 FK
    bigint merged_into_patient_id FK
    uuid recorded_by FK
  }
  consent_notices {
    bigint id PK
  }
  patient_consents {
    bigint id PK
    bigint patient_id FK
    bigint notice_id FK
    uuid interviewer_staff_id FK
    uuid withdrawal_recorded_by FK
    uuid recorded_by FK
  }
  patient_duplicate_flags {
    bigint id PK
    bigint patient_id FK
    bigint possible_match_id FK
    uuid reviewed_by FK
  }
  patient_medical_history {
    bigint patient_id PK, FK
    history_type history_type PK
    text condition_code PK, FK
    uuid recorded_by FK
  }
  patient_medications {
    bigint id PK
    bigint patient_id FK
    uuid recorded_by FK
  }
  consent_notices ||--o{ patient_consents : "notice_id"
  patients ||--o{ patient_consents : "patient_id"
  patients ||--o{ patient_duplicate_flags : "patient_id"
  patients ||--o{ patient_duplicate_flags : "possible_match_id"
  ref_medical_condition ||--o{ patient_medical_history : "condition_code"
  patients ||--o{ patient_medical_history : "patient_id"
  patients ||--o{ patient_medications : "patient_id"
  user_profiles ||--o{ patients : "account_user_id"
  ref_barangay ||--o{ patients : "barangay_psgc10"
  patients ||--o{ patients : "merged_into_patient_id"
```

## Appointments

```mermaid
erDiagram
  appointments {
    bigint id PK
    text reference_no UK
    bigint patient_id FK
    text service_id FK
    bigint slot_id FK
    text purpose_code FK
    uuid checked_in_by FK
    uuid recorded_by FK
  }
  patients ||--o{ appointments : "patient_id"
  visit_purposes ||--o{ appointments : "purpose_code"
  services ||--o{ appointments : "service_id"
  schedule_slots ||--o{ appointments : "slot_id"
```

## Visits and queue

```mermaid
erDiagram
  system_outages {
    bigint id PK
    uuid recorded_by FK
  }
  visits {
    bigint id PK
    bigint patient_id FK
    bigint appointment_id FK, UK
    text initial_service_id FK
    text purpose_code FK
    text barangay_psgc10 FK
    text priority_group_code FK
    uuid priority_confirmed_by FK
    bigint outage_id FK
    uuid recorded_by FK
  }
  visit_services {
    bigint id PK
    bigint visit_id FK
    text service_id FK
    uuid recorded_by FK
  }
  queue_entries {
    bigint id PK
    bigint visit_id FK
    bigint visit_service_id FK
    text station_id FK
    uuid served_by FK
    bigint transferred_to_entry_id FK
  }
  queue_events {
    bigint id PK
    bigint queue_entry_id FK
    uuid actor_user_id FK
  }
  station_pauses {
    bigint id PK
    text station_id FK
    text takeover_station_id FK
    uuid recorded_by FK
  }
  service_disruptions {
    bigint id PK
    text station_id FK
    bigint visit_id FK
    uuid recorded_by FK
  }
  public_queue_board {
    bigint queue_entry_id PK, FK
    text station_id FK
    text service_id FK
  }
  queue_entries ||--o| public_queue_board : "queue_entry_id"
  services ||--o{ public_queue_board : "service_id"
  stations ||--o{ public_queue_board : "station_id"
  stations ||--o{ queue_entries : "station_id"
  queue_entries ||--o{ queue_entries : "transferred_to_entry_id"
  visits ||--o{ queue_entries : "visit_id"
  visit_services ||--o{ queue_entries : "visit_service_id"
  user_profiles ||--o{ queue_events : "actor_user_id"
  queue_entries ||--o{ queue_events : "queue_entry_id"
  stations ||--o{ service_disruptions : "station_id"
  visits ||--o{ service_disruptions : "visit_id"
  stations ||--o{ station_pauses : "station_id"
  stations ||--o{ station_pauses : "takeover_station_id"
  services ||--o{ visit_services : "service_id"
  visits ||--o{ visit_services : "visit_id"
  appointments ||--o| visits : "appointment_id"
  ref_barangay ||--o{ visits : "barangay_psgc10"
  services ||--o{ visits : "initial_service_id"
  system_outages ||--o{ visits : "outage_id"
  patients ||--o{ visits : "patient_id"
  priority_groups ||--o{ visits : "priority_group_code"
  visit_purposes ||--o{ visits : "purpose_code"
```

## Clinical records

```mermaid
erDiagram
  service_encounters {
    bigint id PK
    bigint queue_entry_id FK, UK
    bigint visit_id FK
    uuid recorded_by FK
  }
  vital_signs {
    bigint id PK
    bigint visit_id FK, UK
    uuid recorded_by FK
  }
  pedia_measurements {
    bigint id PK
    bigint visit_id FK, UK
    uuid z_scores_confirmed_by FK
    uuid recorded_by FK
  }
  patient_health_profiles {
    bigint patient_id PK, FK
    uuid recorded_by FK
  }
  patient_menstrual_histories {
    bigint id PK
    bigint patient_id FK
    bigint visit_id FK
    uuid recorded_by FK
  }
  patient_pregnancy_histories {
    bigint id PK
    bigint patient_id FK
    bigint visit_id FK
    uuid recorded_by FK
  }
  patient_immunizations {
    bigint id PK
    bigint patient_id FK
    bigint visit_id FK
    text vaccine_code FK
    uuid recorded_by FK
  }
  philhealth_assessments {
    bigint id PK
    bigint visit_id FK, UK
    uuid recorded_by FK
  }
  ncd_assessments {
    bigint id PK
    bigint visit_id FK, UK
    uuid recorded_by FK
  }
  physical_exams {
    bigint id PK
    bigint visit_id FK, UK
    uuid recorded_by FK
  }
  physical_exam_findings {
    bigint physical_exam_id PK, FK
    text finding_code PK, FK
  }
  consultations {
    bigint id PK
    bigint visit_id FK, UK
    uuid recorded_by FK
  }
  consultation_diagnoses {
    bigint id PK
    bigint consultation_id FK
    text morbidity_id FK
    uuid recorded_by FK
  }
  referrals {
    bigint id PK
    bigint visit_id FK
    uuid recorded_by FK
  }
  dispensings {
    bigint id PK
    bigint visit_id FK, UK
    uuid recorded_by FK
  }
  consultations ||--o{ consultation_diagnoses : "consultation_id"
  ref_morbidity_fhsis42 ||--o{ consultation_diagnoses : "morbidity_id"
  visits ||--o| consultations : "visit_id"
  visits ||--o| dispensings : "visit_id"
  visits ||--o| ncd_assessments : "visit_id"
  patients ||--o| patient_health_profiles : "patient_id"
  patients ||--o{ patient_immunizations : "patient_id"
  ref_vaccine ||--o{ patient_immunizations : "vaccine_code"
  visits ||--o{ patient_immunizations : "visit_id"
  patients ||--o{ patient_menstrual_histories : "patient_id"
  visits ||--o{ patient_menstrual_histories : "visit_id"
  patients ||--o{ patient_pregnancy_histories : "patient_id"
  visits ||--o{ patient_pregnancy_histories : "visit_id"
  visits ||--o| pedia_measurements : "visit_id"
  visits ||--o| philhealth_assessments : "visit_id"
  ref_exam_finding ||--o{ physical_exam_findings : "finding_code"
  physical_exams ||--o{ physical_exam_findings : "physical_exam_id"
  visits ||--o| physical_exams : "visit_id"
  visits ||--o{ referrals : "visit_id"
  queue_entries ||--o| service_encounters : "queue_entry_id"
  visits ||--o{ service_encounters : "visit_id"
  visits ||--o| vital_signs : "visit_id"
```

## Analytics

```mermaid
erDiagram
  simulated_datasets {
    bigint id PK
    uuid uploaded_by FK
  }
  simulation_parameters {
    bigint dataset_id PK, FK
    text parameter PK
  }
  simulated_visits {
    bigint dataset_id PK, FK
    text ticket_no PK
    text barangay_psgc10 FK
  }
  simulated_weekly_counts {
    bigint dataset_id PK, FK
    text barangay_psgc10 PK, FK
    text morbidity_id PK, FK
    smallint year PK
    smallint week PK
  }
  prediction_runs {
    bigint id PK
    bigint dataset_id FK
    text morbidity_id FK
    uuid run_by FK
  }
  prediction_run_barangays {
    bigint prediction_run_id PK, FK
    text barangay_psgc10 PK, FK
  }
  prediction_points {
    bigint prediction_run_id PK, FK
    forecast_method method PK
    smallint year PK
    smallint week PK
  }
  report_exports {
    bigint id PK
    uuid recorded_by FK
  }
  prediction_runs ||--o{ prediction_points : "prediction_run_id"
  ref_barangay ||--o{ prediction_run_barangays : "barangay_psgc10"
  prediction_runs ||--o{ prediction_run_barangays : "prediction_run_id"
  simulated_datasets ||--o{ prediction_runs : "dataset_id"
  ref_morbidity_fhsis42 ||--o{ prediction_runs : "morbidity_id"
  ref_barangay ||--o{ simulated_visits : "barangay_psgc10"
  simulated_datasets ||--o{ simulated_visits : "dataset_id"
  ref_barangay ||--o{ simulated_weekly_counts : "barangay_psgc10"
  simulated_datasets ||--o{ simulated_weekly_counts : "dataset_id"
  ref_morbidity_fhsis42 ||--o{ simulated_weekly_counts : "morbidity_id"
  simulated_datasets ||--o{ simulation_parameters : "dataset_id"
```

## Governance and audit

```mermaid
erDiagram
  data_privacy_requests {
    bigint id PK
    bigint patient_id FK
    uuid requested_by FK
    uuid identity_verified_by FK
    uuid completed_by FK
  }
  audit_logs {
    bigint id PK
    bigint patient_id FK
  }
  audit_log_values {
    bigint audit_log_id PK, FK
  }
  audit_logs ||--o| audit_log_values : "audit_log_id"
  patients ||--o{ audit_logs : "patient_id"
  patients ||--o{ data_privacy_requests : "patient_id"
```

