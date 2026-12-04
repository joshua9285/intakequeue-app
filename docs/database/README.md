# IntakeQueue database

The migrations in `supabase/migrations` are applied to the hosted Supabase project; never edit an applied one, put further changes in a new file. The files dated 20261204 fix the gaps found in the full database check of 4 Dec 2026 (see [What the check of 4 December changed](#what-the-check-of-4-december-changed)). The tables hold placeholder settings and sample data from `supabase/samples/` (run `delete_samples.sql` there before pilot testing).

- [erd.md](erd.md): diagrams of how the tables connect
- [data-dictionary.md](data-dictionary.md): every table, column, type and rule
- [erd-cross-check.md](erd-cross-check.md): comparison with the group's ERD
- [../../supabase/migrations](../../supabase/migrations): the SQL, in the order it runs

## Where each screen and form is stored

| Screen or form | Tables |
|---|---|
| Patient sign-up and login (GUI) | Supabase Auth (email, password), `user_profiles` (mobile number, username), `patient_consents` |
| Staff sign-up and login (GUI) | Supabase Auth, `user_profiles`, `staff_profiles`, `staff_station_assignments` |
| Patient information sheet (GUI, RHU Patient Information) | `patients`; family members are more `patients` rows under one login |
| Medical and family history; medications | `patient_medical_history`, `patient_medications`, `ref_medical_condition` |
| Booking, purpose of visit, reference number (GUI) | `appointments`, `visit_purposes`, `services`, `service_schedules`, `schedule_slots` |
| Closing one slot on one date | `slot_overrides` |
| Earthquake, outage or emergency notice | `service_disruptions` |
| Check-in, queue number, live queue (GUI) | `visits`, `visit_services`, `queue_entries`, `queue_events`, `station_pauses` |
| Public display | `queue_board`, from `public_queue_board` (no names) |
| Live queue card on the phone | `my_queue_status` |
| Consent form (photo 6) | `consent_notices`, `patient_consents` |
| NCD High-Risk Assessment (photo 6) | `ncd_assessments` |
| Menstrual, pregnancy, immunization, family planning, blood type (photo 7) | `patient_menstrual_histories`, `patient_pregnancy_histories`, `patient_immunizations`, `patient_health_profiles` |
| Physical exam and findings A to H (photo 7) | `physical_exams`, `physical_exam_findings`, `ref_exam_finding` |
| Pedia measurements and z-scores (photo 7) | `pedia_measurements`, `ref_who_*` |
| Vital Signs slip (photo 8) | `vital_signs` |
| PhilHealth check, station 2 | `philhealth_assessments` |
| Consultation Record (photo 5) | `consultations`, `consultation_diagnoses`, `referrals` |
| Pharmacy, station 4 | `dispensings` |
| Barangay service map | `ref_barangay`, `visits`, function `barangay_service_counts` |
| Forecast | `prediction_runs`, `prediction_run_barangays`, `prediction_points` |
| Privacy and audit | `data_privacy_requests`, `audit_logs`, `audit_log_values` |

Passwords are never stored in these tables. Age is computed from the birthdate.

## Where each dataset sheet will go

Every sheet was test-imported into a disposable local database with all rows accepted. That database was then deleted.

| Sheet or file | Table | Rows expected |
|---|---|---|
| ref_barangay + luisiana_barangays.geojson | `ref_barangay` | 24 (23 + Outside Luisiana) |
| ref_facility | `ref_facility` | 1 |
| ref_service, kind Station | `stations` | 4 (ST1 to ST4) |
| ref_service, kind Service | not imported | replaced by the combined services below |
| ref_morbidity_fhsis42 | `ref_morbidity_fhsis42` | 42 |
| ref_who_wfa_lms / lhfa / wfl / wfh | same names | 3,654 / 3,654 / 1,302 / 1,102 |
| ref_cvd_risk_sea | `ref_cvd_risk_sea` | 2,100 |
| ts_disease_weekly_ph / ts_dengue_weekly_ph | same names | 7,072 / 300 |
| fhsis_2024_luisiana | `fhsis_2024_luisiana` | 8 |
| sources | `ref_data_source` | 10 |
| parameters (SIMULATED) | `simulation_parameters` | 16 |
| visits (SIMULATED) | `simulated_visits` | 520 |
| daily_summary, barangay_map_counts | views, computed | none stored |

Header changes when importing: `schedule` becomes `schedule_note`; a status such as "To confirm (Table 16...)" becomes `to_confirm` plus `status_note`; the long FHSIS headers become `luisiana_base`, `luisiana_rate`, `laguna_rate`; `sources` headers become `sheet_or_file`, `source_citation`, `reference_file`, `grade`. The simulated rows need a `simulated_datasets` row first.

## Services: RHU Lucban and RHU Luisiana combined (not inserted)

Sources: Lucban poster (References photo 1), Luisiana poster (photo 2) and `ref_service`. Duplicates are merged. All 24 can be booked online. I and O are skipped because they look like 1 and 0 on a screen.

Stations: 1 Vital Signs, 2 PhilHealth / assessment / consent, 3 Consultation, 4 Pharmacy. **Routes, minutes and the "diagnosis" column are proposals** for RHU staff to confirm; they are rows, not code. The minutes are placeholders: the general ones start from the simulation parameters (3, 5, 8, 2), the rest are guesses to replace with times measured at the RHU (R7).

| service_id | Letter | Service | Found at | Posted schedule | Proposed stations | Minutes at each | Diagnosis required |
|---|---|---|---|---|---|---|---|
| S01 | A | General Medicine / Consultation | Both | Mon-Fri 8:00 AM-4:00 PM | 1-2-3-4 | 3-5-8-2 | yes |
| S02 | B | NCD / Maintenance Meds | Both | Tue 8:00 AM-4:00 PM | 1-2-3-4 | 3-5-10-3 | yes |
| S03 | C | Immunization of Babies | Both | Wed 8:00 AM-12:00 NN | 1-2-3 | 3-5-5 | no |
| S04 | D | Pediatrics | Lucban | Wed 9:00 AM-12:00 NN | 1-2-3-4 | 3-5-10-2 | yes |
| S05 | E | Prenatal and Postnatal Check-up | Both | Thu 8:00 AM-12:00 NN | 1-2-3-4 | 3-5-12-2 | no |
| S06 | F | Dental | Both | Mon-Fri 8:00 AM-12:00 NN | 1-2-3-4 | 3-5-25-2 | no |
| S07 | G | Animal Bite Treatment Center | Both | Mon-Fri 8:00 AM-4:00 PM; Tue-Thu morning consultation, vaccination 1:00-4:00 PM | 1-2-3-4 | 3-5-10-5 | no |
| S08 | H | Tuberculosis (TB DOTS) | Both | Mon-Fri 8:00 AM-4:00 PM | 1-2-3-4 | 3-5-10-5 | yes |
| S09 | J | Teenage Center, with prevention of adolescent pregnancy | Both | Thu 1:00-4:00 PM (Luisiana: Mon, Wed, Fri 1:00-5:00 PM) | 1-2-3 | 3-5-20 | no |
| S10 | K | Laboratory | Both | Mon-Fri 8:00 AM-3:30 PM | 2-3 | 5-5 | no |
| S11 | L | PhilHealth YAKAP Registration | Lucban | Mon-Fri 8:00 AM-4:00 PM | 2 | 10 | no |
| S12 | M | PhilHealth YAKAP Gamot | Lucban | Mon-Fri 4:00-5:00 PM | 2-4 | 3-5 | no |
| S13 | N | Pre-Marriage Orientation and Counselling | Lucban | Tue 8:00 AM-12:00 NN | 3 | 30 | no |
| S14 | P | Family Planning | Both | Tue-Fri 1:00-4:00 PM | 1-2-3-4 | 3-5-15-3 | no |
| S15 | Q | Cervical Cancer Screening | Lucban | Fri 1:00-4:00 PM | 1-2-3 | 3-5-15 | no |
| S16 | R | Implant | Lucban | Fri 1:00-4:00 PM | 1-2-3 | 3-5-25 | no |
| S17 | S | Sanitary Department (medical certificate, exhumation, building permit) | Lucban | Mon-Fri 8:00 AM-4:00 PM | 3 | 10 | no |
| S18 | T | Pharmacy | Both | Mon-Fri 8:00 AM-4:00 PM | 4 | 2 | no |
| S19 | U | Birthing Facility | Lucban | Mon-Sun, 24 hours | 1-3 | 5-60 | no |
| S20 | V | General Health Assessment and Physical Examination | Luisiana | Mon, Wed, Fri 1:00-5:00 PM | 1-2-3 | 3-5-15 | no |
| S21 | W | Psychosocial Risk Assessment and Counseling | Luisiana | Mon, Wed, Fri 1:00-5:00 PM | 1-3 | 3-30 | no |
| S22 | X | Adolescent Immunization (TT, MMR, Hepatitis B) | Luisiana | Mon, Wed, Fri 1:00-5:00 PM | 1-2-3 | 3-5-5 | no |
| S23 | Y | Micronutrient Supplementation (iron, folic acid) | Luisiana | Mon, Wed, Fri 1:00-5:00 PM | 1-3-4 | 3-10-2 | no |
| S24 | Z | Reproductive Health Assessment and Counseling | Luisiana | Mon, Wed, Fri 1:00-5:00 PM | 1-2-3 | 3-5-15 | no |

The letter is not an ID. `service_id` (S01) identifies the service inside the system, `patient_no` (P-000123) identifies the patient, `reference_no` (IQ-000123) identifies the booking, and the letter only starts the queue number on the display (A-014).

Lucban hours include a Monday 8:30 AM start (flag ceremony). Where the two RHUs differ, the pilot uses Luisiana's schedule. SV01 to SV11 stay inside the simulated data only.

Another RHU can use the system by changing rows only: facility, barangays, services, schedules, stations and settings. Each RHU would have its own database.

## Purpose of visit

The patient picks a purpose, then the matching service is suggested. Patients never tick symptoms; nurses record warning signs in `ncd_assessments`. `appointments.reason_for_consultation` holds optional details.

Proposed rows of `visit_purposes` (not inserted):

| Purpose | Service | Urgent |
|---|---|---|
| Check-up / consultation | S01 | |
| Cough, cold or fever, and wants medicine | S01 | |
| Other illness or body pain | S01 (asks details) | |
| Refill of maintenance medicine | S02 | |
| Get prescribed medicine | S18 | |
| Vaccination of a baby | S03 | |
| Child check-up | S04 | |
| Pregnancy or after-birth check-up | S05 | |
| Tooth problem | S06 | |
| Follow-up animal bite vaccine | S07 | |
| Animal bite, new | S07 | yes |
| TB check-up or medicine | S08 | |
| Family planning | S14 | |
| Laboratory test | S10 | |
| PhilHealth YAKAP registration | S11 | |
| Medical certificate or permit | S17 | |
| In labor / giving birth | S19 | yes |
| Other | chosen by the patient (asks details) | |

**Urgent purposes** can be booked, but the screen must say to come at once, and staff see the booking marked urgent. `services.is_urgent` and `urgent_message` do the same for a whole service, such as the Birthing Facility. On arrival staff use `record_emergency`: the patient is served outside the queue and the booking is used, so it never becomes a no-show. Follow-up bite vaccines stay in the normal queue, so S07 itself is not marked urgent.

## Booking is already being in line

1. The patient picks a purpose, service, date and time slot. `get_slot_availability` shows the places left and the estimated turn.
2. Booking reserves a place and a **queue number** at once. Turns are spaced by the slowest station of that service: 8 minutes gives 8:00, 8:08, 8:16; a 25-minute service gives 8:00, 8:25.
3. A slot never takes more people than fit in it. If no minutes are known yet, the slot is divided evenly by its capacity.
4. Station minutes come from: the real average of the last 30 days (after 10 completed services), else `service_stations.expected_minutes`, else `stations.expected_service_minutes`. `stations.servers` is how many patients it serves at once.
5. On the day, `my_queue_estimates` adds up the minutes of each person ahead by **their own service**, the service in progress, and any disruption.
6. A cancelled place opens for the next person who books. Nobody else's number or time moves.
7. At check-in the visit uses the reserved number. A patient who is on time keeps the booked place; a late one (after `late_grace_minutes`) joins at the time of arrival.
8. Walk-ins join at the time they arrive. Staff-confirmed priority still goes first.
9. Only patients who have checked in can be called, so the queue never stops for someone who is absent.

## Emergencies and disruptions

| What happens | Effect |
|---|---|
| Staff record an emergency with expected minutes | Later turns at that station (or the whole RHU) move. Calling continues. Closing the emergency visit ends the delay |
| Staff start a disruption: earthquake, fire, typhoon or flood, power outage, system down, staff unavailable, other | Calling stops at that station or the whole RHU, and turns move |
| It lasts longer | Staff extend it; live estimates already use the present time as the earliest end |
| It ends early | Turns move back |
| End unknown | No estimated time is shown; the rest of that day's bookings are marked "please reschedule" |
| A turn moves past the service's closing time | That booking is marked "please reschedule", and is unmarked if the delay shrinks |

- Order is kept, and free gaps later in the day absorb the delay. `appointments.booked_turn_at` keeps the first time; `expected_at` is the adjusted one.
- A delayed patient is not counted as late or as a no-show.
- A station that serves two or more at once keeps moving during one emergency.
- The public sees only the notice, never whose emergency it is.
- A closure of several days uses `calendar_exceptions`. A disruption ends with its day.
- Starting, extending, ending, calling, checking in and booking refresh the saved times. The scheduled check does it every 5 minutes as well, so they stay right when a disruption overruns.

## The scheduled check

`private.scheduled_check()` runs in the database every 5 minutes (Supabase Cron, migration `20261204030000`), also when no staff screen is open:

1. What an earlier day left open is closed: visits that were not finished, their open steps, disruptions, and bookings nobody came for. A station pause stays until staff resume it.
2. Booked times follow the delays of today.
3. Who is past the no-show cutoff becomes a no-show (flowchart: the no-show check). A delay caused by the RHU does not count against the patient.

The log of the runs is kept for 7 days. To see it: `select * from cron.job_run_details order by start_time desc limit 20;`

## Login

Email, mobile number or username, with one password.

- Mobile numbers are saved as +639, so 0917... and +63917... are the same login.
- One login per mobile number. A family that shares a phone shares one login and adds members under it. `patients.contact_number` may still repeat.
- Staff must have a username; for patients it is optional.
- The lookup from number or username to account runs on the server only, so strangers cannot search for patients' emails. The small Edge Function that uses it comes with the login screens.

## Possible rows of the form checklists (not inserted)

- **ref_medical_condition (20):** Allergy*, Asthma, Cancer*, Cerebrovascular Disease, Coronary Artery Disease, Diabetes Mellitus, Emphysema, Epilepsy / Seizure Disorder, Hepatitis, Hyperlipidemia, Hypertension, Peptic Ulcer, Pneumonia, Thyroid Disease, Pulmonary TB, Extra PTB, UTI, Mental Illness, Others*, None. (* asks for details)
- **ref_vaccine:**
  - Children: BCG, OPV (3 doses), PENTA (3), HEPA (3), Measles / MR / MMR, Varicella
  - Adult: HPV, MMR, None
  - Pregnant: Tetanus Toxoid, None
  - Elderly and immunocompromised: PneumoVac, FluVac, None
- **ref_exam_finding** (spelling as intended; the printed form has typing errors):
  - A HEENT: Essentially Normal, Abnormal Pupillary Reaction, Cervical Lymphadenopathy, Dry Mucous Membrane, Icteric Sclerae, Pale Conjunctiva, Sunken Eyeballs, Sunken Fontanelle, Others
  - B Chest/Breast/Lungs: Essentially Normal, Asymmetrical Chest Expansion, Decreased Breath Sounds, Wheezes, Lump over Breast, Crackles / Rales, Retractions, Others
  - C Heart: Essentially Normal, Displaced Apex Beat, Heaves / Thrills, Irregular Rhythm, Muffled Heart Sound, Murmurs, Pericardial Bulge, Others
  - D Abdomen: Essentially Normal, Abdominal Rigidity, Abdominal Tenderness, Hyperactive Bowel Sounds, Palpable Mass(es), Tympanic / Dull Abdomen, Uterine Contraction, Others
  - E Genitourinary: Essentially Normal, Blood Stained in Exam Finger, Cervical Dilatation, Presence of Abnormal Discharge, Others
  - F Digital Rectal: Essentially Normal, Enlarged Prostate, Mass, Hemorrhoids, Pus, Not Applicable, Others
  - G Skin/Extremities: Essentially Normal, Clubbing, Cold Clammy, Cyanosis / Mottled Skin, Edema / Swelling, Decreased Mobility, Pale Nailbeds, Weak Pulses, Others
  - H Neurological: Essentially Normal, Abnormal Gait, Abnormal Position Sense, Abnormal Sensation, Abnormal Reflex(es), Poor / Altered Memory, Poor Muscle Tone / Strength, Poor Coordination, Others
- **priority_groups (3):** Senior citizen, PWD, Pregnant
- **rhu_hours:** 7 rows, Monday to Sunday. While it is empty no weekday counts as closed; the service schedules decide
- **system_settings:** `booking_window_days`, `no_show_cutoff_minutes`, `late_grace_minutes`, `recall_limit`, `small_count_threshold` (0 hides nothing). All are whole numbers; the database refuses anything else. The weeks needed for a forecast are a constant in the code (`ForecastRules.minWeeks`)

## Who can see what

| | Not signed in | Patient | Pending staff | Front desk | Health staff | Admin |
|---|---|---|---|---|---|---|
| Services, barangays, public display | read | read | read | read | read | read, manage (display is automatic) |
| Patient information | no | own and family | no | all | patients at their station | all |
| Medical history, medications | no | no | no | no | patients at their station | no |
| Privacy requests | no | file and follow own | no | no | no | all |
| Appointments | no | own; book, move, cancel | no | all | patients at their station, read | all |
| Disruption notices | read (not the visit) | read | read | start, extend, end | own station or whole RHU | start, extend, end |
| Visits and queue | no | own, read | no | all | visits at their station | all |
| Vital signs, warning signs and other clinical | no | no | no | no | visits at their station; author corrects with a reason | no |
| Consultation, diagnosis, referral | no | no | no | no | read at their station; write only with diagnosis permission | no |
| Report totals (the same numbers for everyone; no names, record numbers or barangay of one visit) | no | no | no | yes, except weekly cases | yes | yes |
| Accounts, settings, duplicates | no | no | own status | no | no | manage |
| Audit log | no | no | no | no | no | read; clinical values hidden |

Row level security enforces this on all tables, so a screen cannot bypass it.

Visits and queue records change only through the functions (check in, walk-in, call next, skip, complete, transfer, close day and others). Direct writes are blocked. A patient's direct write to a booking may only choose a slot and date or cancel it.

## What the check of 4 December changed

| Part | Fixed |
|---|---|
| Booking | Only for oneself or the family. A closed or linked record cannot book. A booking is flagged "please reschedule" when its day, slot or places change, and unflagged when they are put back |
| Walk-in and check-in | The same service twice in one day is refused with the number the patient already has. Closed days are refused. One booking gives one visit |
| Day's end | Open work of an earlier day is closed by itself; a step of an earlier day cannot be put back in line |
| Stations | A station that patients still have to pass today cannot be switched off |
| Linked duplicates | Both records answer to the same login, count as one person on the map, and follow one correction of the barangay. The record that is closed cannot get new bookings |
| Privacy requests | One open request of each kind. Erasing covers every linked record, the written notes, the login and the audit values |
| Accounts | The last active admin cannot be switched off. A rejected or pending staff account has no access, also with a patient page open |
| Corrections | A correction needs its own new reason. Who made an entry cannot be set by the screen |
| Audit log | Append-only (`20261203230000`). `20261204040000` lets an erasure empty the patient link and the typed reason, nothing else; without it erasing a patient and `delete_samples.sql` were refused |
| Reports | The same totals for every staff member; the simulated dashboard answers in about 1 second instead of 7 |

## In the database but not used yet

| Item | Why |
|---|---|
| `rhu_hours`, form checklists (`ref_medical_condition`, `ref_vaccine`, `ref_exam_finding`) | Empty until RHU Luisiana confirms them |
| `prediction_runs`, `prediction_run_barangays`, `prediction_points` | The trends panel computes the forecast when it is opened; nothing is saved |
| Backups | The free plan has no automatic backups. Export the database before and during the pilot |

## Decisions made

| Topic | Decision |
|---|---|
| Full ITR forms | Kept as the basis. Focus is registration and queueing. Clinical sections are optional and filled in by nurses and doctors only |
| Priority | Senior citizen, PWD, pregnant |
| Login | Email, mobile number or username |
| Services | Lucban and Luisiana combined; Luisiana is the pilot site |
| Booking | Every service can be booked; booking reserves a queue number and an estimated turn |
| Guardian | Required below 18 |
| Warning signs | Nurses only. Online, the patient picks the purpose of the visit |
| Urgent cases | Bookable, but told to come at once and served outside the queue |
| Estimates | By the minutes of each service; disruptions adjust them |

## Open questions

1. The GUI page with the symptom checklist must become the purpose list above.
2. Station routes, minutes, diagnosis column, purposes, and how many patients each station serves at once (RHU to confirm).
3. Flowchart Fig. 3, 8 and 10 give the queue number at check-in. They need to say it is reserved at booking, and only walk-ins get one at the desk.
4. Capacities, late grace, no-show cutoff, recall limit, and small-count threshold (RHU). Also: walk-ins after closing time, and how many open bookings one patient may have.
5. How long clinical notes are kept after an erasure request (RHU data protection officer). The function erases basic information, medical history and audit values, and keeps clinical notes.
6. The GUI asks for SMS consent, but SMS is out of scope. Only the consent is stored.

## Next steps after approval

1. Done: migrations applied to the hosted project and checked with the Supabase security and performance advisors.
2. Make the first admin by SQL. No screen can create it, because approval needs an existing admin.
3. Run `supabase/seed.sql` (barangays and the draft privacy notice; registration needs both), then enter the other reference rows and import the datasets.
4. Deploy `supabase/functions/login` with JWT verification off (`supabase functions deploy login --no-verify-jwt`). It checks the password itself.
5. Deploy the two functions for patients without an email, also with JWT verification off, and the same `ALLOWED_ORIGIN` secret as `login`:
   - `supabase functions deploy patient-signup --no-verify-jwt`: makes a patient account from a mobile number or username and a
     password. The account gets a hidden address on `no-email.intakequeue.invalid` (never mailed, never shown) and is
     confirmed at once, because there is no email to confirm. Until it is deployed, the sign-up page asks for an email.
   - `supabase functions deploy patient-password --no-verify-jwt`: a temporary password for such a patient who forgot theirs,
     given at the desk after an ID check (Admin > Patient records > Give a temporary password). Only approved front desk
     staff and admins may call it; it checks the caller's login itself and writes `audit_logs`.
