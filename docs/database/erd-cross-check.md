# Cross-check against the group's ERD

Compared with `IntakeQueue-Database-ERD.html` (21 tables, 5 views).

## Table by table

| Group ERD | This database | Result |
|---|---|---|
| auth.users | Supabase Auth | Same |
| profiles | `user_profiles` + `staff_profiles` + `staff_station_assignments` | **Added:** `can_enter_diagnosis`, `must_change_password`, `created_by`. Station is a list with history instead of one default station |
| patients | `patients` + `patient_consents` | **Added:** `suffix`. Consent has its own table, so versions and withdrawals are kept. `is_account_holder` is `relationship_to_holder = 'self'`; `status` is `archived_at` and `anonymized_at` |
| barangays | `ref_barangay` | **Added:** `sort_order`. `map_key` is `psgc10` |
| services | `services` | **Added:** `description`, `sort_order`, `is_urgent`, `urgent_message` |
| stations | `stations` | **Added:** `servers`; `code` is `station_id` |
| service_routes | `service_stations` | **Added:** minutes per service, optional steps |
| time_slots | `service_schedules` + `schedule_slots` + `slot_overrides` | **Added:** `slot_overrides`, to close or resize one slot on one date. Weekly patterns replace one row per date. `booked_count` is counted live, so it cannot drift |
| priority_groups | `priority_groups` | Same; senior, PWD, pregnant only |
| diagnosis_categories | `ref_morbidity_fhsis42` | Same, with the 42 FHSIS rows |
| settings | `system_settings` | Same |
| appointments | `appointments` + `visit_purposes` | **Added:** purpose of visit, adjustable turn; `booked_by` is `recorded_by` |
| visits | `visits` | **Changed:** one visit per patient per day is now strict. A same-day return reopens the visit with the same number. **Added:** `reopened_at` |
| visit_services | `visit_services` | Same; `is_primary` is `sequence = 1`, `added_by` is `recorded_by` |
| visit_steps | `queue_entries` + `queue_events` | Same, plus a log of every action |
| clinical_entries | The 15 clinical tables | Wider, because full forms were chosen. **Added:** only staff with `can_enter_diagnosis` can write consultations, diagnoses and referrals |
| station_pauses | `station_pauses` | Same |
| audit_log | `audit_logs` + `audit_log_values` | **Added:** `patient_id`, so an erasure can find and blank values |
| duplicate_reviews | `patient_duplicate_flags` | Same |
| data_requests | `data_privacy_requests` | **Added:** correct-data and copy-of-data types, `requested_by`, and patients can file and follow their own |
| simulated_datasets | `simulated_datasets` + 3 tables | Same purpose, stricter: see below |
| view queue_board | `public_queue_board` + view `queue_board` | **Added:** priority-lane yes/no and station name |
| view my_queue_status | view `my_queue_status` | **Added** |
| view daily_visit_metrics | function `daily_visit_metrics(from, to)` | **Added** |
| view barangay_service_counts | function `barangay_service_counts(from, to)` | **Added**, with small counts hidden once a threshold is set |
| view weekly_case_counts | function `weekly_case_counts(from, to)` | **Added**, same hiding |
| Queue changes only through functions | Migration 14, 28 functions | **Added**; direct writes are now blocked |
| Consent before saving | Required before booking and before any visit | **Added** |
| Deletion anonymizes and blanks the audit log | `complete_privacy_request` | **Added** |

Reports are functions rather than views so they can return totals to staff who may not open the individual records.

## Kept different on purpose

1. **Queue number:** A-014 with a service letter, as chosen earlier. It is reserved at booking, with an estimated turn, so a booked patient is already in line. The ERD uses a plain daily number given at check-in.
2. **Simulated data:** separate tables. The ERD marks simulated rows inside `patients` and `visits`, where one forgotten filter would mix them into real reports.
3. **Clinical data:** many staff-only tables instead of one. The ERD's note "basic information only" should be updated to match.
4. **Staff accounts:** self sign-up with admin approval, as chosen earlier. The ERD allows admin-created accounts only; those also work here.
5. **Station order:** not unique within a visit, because a transfer adds a second step. Instead, a visit cannot have two unfinished steps at one station.
6. **Display:** the ERD's `queue_board` view skips row security. Here it reads a small public table, which also allows live updates.

## In this database but not in the ERD

Dataset tables (WHO growth, CVD risk, disease series, FHSIS), form checklists, medical history, medications, `rhu_hours`, `calendar_exceptions`, `system_outages`, `service_disruptions`, `prediction_runs` and its points, `report_exports`. Please add them to the ERD for Chapter III, or use [erd.md](erd.md).
