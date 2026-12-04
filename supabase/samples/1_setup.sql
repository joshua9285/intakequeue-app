-- Settings the queue screens need. Safe to run again (existing rows are kept).
-- PLACEHOLDERS until the RHU confirms them. Sources: IntakeQueue_Final_Datasets.xlsx (stations, diagnosis
-- categories) and docs/database/README.md (services, routes, minutes, purposes).
begin;

insert into public.stations (station_id, name, station_kind, step_order, who, schedule_note, fhsis_program, evidence, status, expected_service_minutes, servers, is_active) values
  ('ST1', 'Vital Signs', 'vital_signs', 1, 'All patients', 'Daily (confirm hours)', 'ITR vital signs (FHSIS MOP)', 'Patient Process Flow Chart (photo 9)', 'confirmed', 3, 1, true),
  ('ST2', 'PhilHealth/Assessment', 'assessment', 2, 'All patients', 'Daily (confirm hours)', 'PhilHealth YAKAP; PhilPEN (20 y+)', 'Photo 9; Step 2 desk with YAKAP sign (photos 3, 10)', 'confirmed', 5, 1, true),
  ('ST3', 'Consultation', 'consultation', 3, 'All patients', 'Daily (confirm hours)', 'FHSIS morbidity', 'Photo 9', 'confirmed', 8, 1, true),
  ('ST4', 'Pharmacy', 'pharmacy', 4, 'As prescribed', 'Daily (confirm hours)', 'PhilHealth GAMOT', 'Photo 9', 'confirmed', 2, 1, true)
on conflict do nothing;

insert into public.services (service_id, name, queue_prefix, schedule_note, evidence, requires_diagnosis, sort_order) values
  ('S01', 'General Medicine / Consultation', 'A', 'Mon-Fri 8:00 AM-4:00 PM', 'Found at: Both', true, 1),
  ('S02', 'NCD / Maintenance Meds', 'B', 'Tue 8:00 AM-4:00 PM', 'Found at: Both', true, 2),
  ('S03', 'Immunization of Babies', 'C', 'Wed 8:00 AM-12:00 NN', 'Found at: Both', false, 3),
  ('S04', 'Pediatrics', 'D', 'Wed 9:00 AM-12:00 NN', 'Found at: Lucban', true, 4),
  ('S05', 'Prenatal and Postnatal Check-up', 'E', 'Thu 8:00 AM-12:00 NN', 'Found at: Both', false, 5),
  ('S06', 'Dental', 'F', 'Mon-Fri 8:00 AM-12:00 NN', 'Found at: Both', false, 6),
  ('S07', 'Animal Bite Treatment Center', 'G', 'Mon-Fri 8:00 AM-4:00 PM; Tue-Thu morning consultation, vaccination 1:00-4:00 PM', 'Found at: Both', false, 7),
  ('S08', 'Tuberculosis (TB DOTS)', 'H', 'Mon-Fri 8:00 AM-4:00 PM', 'Found at: Both', true, 8),
  ('S09', 'Teenage Center, with prevention of adolescent pregnancy', 'J', 'Thu 1:00-4:00 PM (Luisiana: Mon, Wed, Fri 1:00-5:00 PM)', 'Found at: Both', false, 9),
  ('S10', 'Laboratory', 'K', 'Mon-Fri 8:00 AM-3:30 PM', 'Found at: Both', false, 10),
  ('S11', 'PhilHealth YAKAP Registration', 'L', 'Mon-Fri 8:00 AM-4:00 PM', 'Found at: Lucban', false, 11),
  ('S12', 'PhilHealth YAKAP Gamot', 'M', 'Mon-Fri 4:00-5:00 PM', 'Found at: Lucban', false, 12),
  ('S13', 'Pre-Marriage Orientation and Counselling', 'N', 'Tue 8:00 AM-12:00 NN', 'Found at: Lucban', false, 13),
  ('S14', 'Family Planning', 'P', 'Tue-Fri 1:00-4:00 PM', 'Found at: Both', false, 14),
  ('S15', 'Cervical Cancer Screening', 'Q', 'Fri 1:00-4:00 PM', 'Found at: Lucban', false, 15),
  ('S16', 'Implant', 'R', 'Fri 1:00-4:00 PM', 'Found at: Lucban', false, 16),
  ('S17', 'Sanitary Department (medical certificate, exhumation, building permit)', 'S', 'Mon-Fri 8:00 AM-4:00 PM', 'Found at: Lucban', false, 17),
  ('S18', 'Pharmacy', 'T', 'Mon-Fri 8:00 AM-4:00 PM', 'Found at: Both', false, 18),
  ('S19', 'Birthing Facility', 'U', 'Mon-Sun, 24 hours', 'Found at: Lucban', false, 19),
  ('S20', 'General Health Assessment and Physical Examination', 'V', 'Mon, Wed, Fri 1:00-5:00 PM', 'Found at: Luisiana', false, 20),
  ('S21', 'Psychosocial Risk Assessment and Counseling', 'W', 'Mon, Wed, Fri 1:00-5:00 PM', 'Found at: Luisiana', false, 21),
  ('S22', 'Adolescent Immunization (TT, MMR, Hepatitis B)', 'X', 'Mon, Wed, Fri 1:00-5:00 PM', 'Found at: Luisiana', false, 22),
  ('S23', 'Micronutrient Supplementation (iron, folic acid)', 'Y', 'Mon, Wed, Fri 1:00-5:00 PM', 'Found at: Luisiana', false, 23),
  ('S24', 'Reproductive Health Assessment and Counseling', 'Z', 'Mon, Wed, Fri 1:00-5:00 PM', 'Found at: Luisiana', false, 24)
on conflict do nothing;
update public.services set is_urgent = true, urgent_message = 'Please come to the RHU at once.' where service_id = 'S19' and not is_urgent;

-- The route of each service.
insert into public.service_stations (service_id, station_id, step_order, is_optional, expected_minutes) values
  ('S01', 'ST1', 1, false, 3),
  ('S01', 'ST2', 2, false, 5),
  ('S01', 'ST3', 3, false, 8),
  ('S01', 'ST4', 4, true, 2),
  ('S02', 'ST1', 1, false, 3),
  ('S02', 'ST2', 2, false, 5),
  ('S02', 'ST3', 3, false, 10),
  ('S02', 'ST4', 4, true, 3),
  ('S03', 'ST1', 1, false, 3),
  ('S03', 'ST2', 2, false, 5),
  ('S03', 'ST3', 3, false, 5),
  ('S04', 'ST1', 1, false, 3),
  ('S04', 'ST2', 2, false, 5),
  ('S04', 'ST3', 3, false, 10),
  ('S04', 'ST4', 4, true, 2),
  ('S05', 'ST1', 1, false, 3),
  ('S05', 'ST2', 2, false, 5),
  ('S05', 'ST3', 3, false, 12),
  ('S05', 'ST4', 4, true, 2),
  ('S06', 'ST1', 1, false, 3),
  ('S06', 'ST2', 2, false, 5),
  ('S06', 'ST3', 3, false, 25),
  ('S06', 'ST4', 4, true, 2),
  ('S07', 'ST1', 1, false, 3),
  ('S07', 'ST2', 2, false, 5),
  ('S07', 'ST3', 3, false, 10),
  ('S07', 'ST4', 4, true, 5),
  ('S08', 'ST1', 1, false, 3),
  ('S08', 'ST2', 2, false, 5),
  ('S08', 'ST3', 3, false, 10),
  ('S08', 'ST4', 4, true, 5),
  ('S09', 'ST1', 1, false, 3),
  ('S09', 'ST2', 2, false, 5),
  ('S09', 'ST3', 3, false, 20),
  ('S10', 'ST2', 1, false, 5),
  ('S10', 'ST3', 2, false, 5),
  ('S11', 'ST2', 1, false, 10),
  ('S12', 'ST2', 1, false, 3),
  ('S12', 'ST4', 2, false, 5),
  ('S13', 'ST3', 1, false, 30),
  ('S14', 'ST1', 1, false, 3),
  ('S14', 'ST2', 2, false, 5),
  ('S14', 'ST3', 3, false, 15),
  ('S14', 'ST4', 4, true, 3),
  ('S15', 'ST1', 1, false, 3),
  ('S15', 'ST2', 2, false, 5),
  ('S15', 'ST3', 3, false, 15),
  ('S16', 'ST1', 1, false, 3),
  ('S16', 'ST2', 2, false, 5),
  ('S16', 'ST3', 3, false, 25),
  ('S17', 'ST3', 1, false, 10),
  ('S18', 'ST4', 1, false, 2),
  ('S19', 'ST1', 1, false, 5),
  ('S19', 'ST3', 2, false, 60),
  ('S20', 'ST1', 1, false, 3),
  ('S20', 'ST2', 2, false, 5),
  ('S20', 'ST3', 3, false, 15),
  ('S21', 'ST1', 1, false, 3),
  ('S21', 'ST3', 2, false, 30),
  ('S22', 'ST1', 1, false, 3),
  ('S22', 'ST2', 2, false, 5),
  ('S22', 'ST3', 3, false, 5),
  ('S23', 'ST1', 1, false, 3),
  ('S23', 'ST3', 2, false, 10),
  ('S23', 'ST4', 3, true, 2),
  ('S24', 'ST1', 1, false, 3),
  ('S24', 'ST2', 2, false, 5),
  ('S24', 'ST3', 3, false, 15)
on conflict do nothing;

-- Every service Monday to Friday, so walk-in works on any weekday. The posted days are in services.schedule_note.
insert into public.service_schedules (service_id, weekday, starts_at, ends_at, walk_in_capacity)
select s.service_id, d, '08:00', '16:00', 40
  from public.services s cross join generate_series(1, 5) d
 where not exists (select 1 from public.service_schedules x where x.service_id = s.service_id and x.weekday = d);

-- Bookable times, with a lunch break.
insert into public.schedule_slots (schedule_id, starts_at, ends_at, online_capacity)
select sc.id, t.s, t.e, 5
  from public.service_schedules sc
  cross join (values (time '08:00', time '10:00'), ('10:00', '12:00'), ('13:00', '15:00'), ('15:00', '16:00')) t(s, e)
on conflict do nothing;

insert into public.priority_groups (priority_group_code, label, min_age_years) values
  ('senior', 'Senior citizen', 60), ('pwd', 'PWD', null), ('pregnant', 'Pregnant', null)
on conflict do nothing;

insert into public.system_settings (setting_key, setting_value, description) values
  ('recall_limit', '3', 'Times a called patient may be recalled before being skipped'),
  ('no_show_cutoff_minutes', '30', 'Minutes after the booked time when an absent patient becomes a no-show'),
  ('late_grace_minutes', '15', 'Minutes a late patient still keeps the booked place'),
  ('booking_window_days', '30', 'How many days ahead a patient may book'),
  ('small_count_threshold', '0', 'Report counts below this number are hidden; 0 hides nothing')
on conflict do nothing;

-- Diagnosis categories: all 42 of the FHSIS list.
insert into public.ref_morbidity_fhsis42 (morbidity_id, fhsis_no, disease_condition) values
  ('M01', 1, 'Acute Bloody Diarrhea'),
  ('M02', 2, 'Acute Febrile Illness'),
  ('M03', 3, 'Acute Flaccid Paralysis'),
  ('M04', 4, 'Acute Hemorrhagic Fever'),
  ('M05', 5, 'Acute Lower Respiratory Tract Infection'),
  ('M06', 6, 'Animal Bites'),
  ('M07', 7, 'Acute Respiratory Infection (<5 years old)'),
  ('M08', 8, 'Acute Respiratory Infection (>5 years old)'),
  ('M09', 9, 'Acute Watery Diarrhea'),
  ('M10', 10, 'Bronchitis'),
  ('M11', 11, 'Cholera'),
  ('M12', 12, 'Chronic Obstructive Pulmonary Disease'),
  ('M13', 13, 'Diphtheria'),
  ('M14', 14, 'Diseases of the Heart'),
  ('M15', 15, 'Filariasis'),
  ('M16', 16, 'Fever of Unknown Origin'),
  ('M17', 17, 'Genital Ulcer'),
  ('M18', 18, 'Gonorrhea'),
  ('M19', 19, 'Hypertension'),
  ('M20', 20, 'Influenza-Like Illness'),
  ('M21', 21, 'Influenza'),
  ('M22', 22, 'Leprosy'),
  ('M23', 23, 'Leptospirosis'),
  ('M24', 24, 'Malaria'),
  ('M25', 25, 'Measles'),
  ('M26', 26, 'Meningococcemia'),
  ('M27', 27, 'Neonatal tetanus'),
  ('M28', 28, 'Non-neonatal tetanus'),
  ('M29', 29, 'Pneumonia'),
  ('M30', 30, 'Rabies'),
  ('M31', 31, 'Paralytic Shellfish Poisoning'),
  ('M32', 32, 'Schistosomiasis'),
  ('M33', 33, 'Skin Diseases'),
  ('M34', 34, 'Syphilis'),
  ('M35', 35, 'Tuberculosis (all forms)'),
  ('M36', 36, 'Typhoid and Paratyphoid Fever'),
  ('M37', 37, 'Urethral Discharge'),
  ('M38', 38, 'Urinary Tract Infection'),
  ('M39', 39, 'Viral encephalitis'),
  ('M40', 40, 'Viral hepatitis'),
  ('M41', 41, 'Viral Meningitis'),
  ('M42', 42, 'Whooping Cough')
on conflict do nothing;

-- The booking page must send a purpose.
insert into public.visit_purposes (purpose_code, label, service_id, asks_details, is_urgent, sort_order) values
  ('checkup', 'Check-up / consultation', 'S01', false, false, 1),
  ('cough_cold_fever', 'Cough, cold or fever, and wants medicine', 'S01', false, false, 2),
  ('other_illness', 'Other illness or body pain', 'S01', true, false, 3),
  ('maintenance_refill', 'Refill of maintenance medicine', 'S02', false, false, 4),
  ('get_medicine', 'Get prescribed medicine', 'S18', false, false, 5),
  ('baby_vaccine', 'Vaccination of a baby', 'S03', false, false, 6),
  ('child_checkup', 'Child check-up', 'S04', false, false, 7),
  ('pregnancy_checkup', 'Pregnancy or after-birth check-up', 'S05', false, false, 8),
  ('tooth', 'Tooth problem', 'S06', false, false, 9),
  ('bite_followup', 'Follow-up animal bite vaccine', 'S07', false, false, 10),
  ('bite_new', 'Animal bite, new', 'S07', false, true, 11),
  ('tb', 'TB check-up or medicine', 'S08', false, false, 12),
  ('family_planning', 'Family planning', 'S14', false, false, 13),
  ('laboratory', 'Laboratory test', 'S10', false, false, 14),
  ('yakap', 'PhilHealth YAKAP registration', 'S11', false, false, 15),
  ('certificate', 'Medical certificate or permit', 'S17', false, false, 16),
  ('labor', 'In labor / giving birth', 'S19', false, true, 17),
  ('other', 'Other', null, true, false, 18)
on conflict do nothing;

commit;
