-- Rows that account registration needs. Safe to run again.
-- Barangays: luisiana_barangays.geojson (boundaries are imported later with the map).
insert into public.ref_barangay
  (psgc10, barangay_name, rhu_label, is_poblacion, pop_2020, pop_2024, area_sqkm, center_lat, center_lon, is_outside_luisiana, sort_order) values
  ('0403412001', 'De La Paz', 'Dela Paz', false, 580, 590, 3.656, 14.188164, 121.539054, false, 1),
  ('0403412002', 'Barangay Zone I', 'Zone 1', true, 561, 597, 0.0343, 14.184634, 121.508651, false, 2),
  ('0403412003', 'Barangay Zone II', 'Zone 2', true, 294, 320, 0.0155, 14.183961, 121.510353, false, 3),
  ('0403412004', 'Barangay Zone III', 'Zone 3', true, 494, 321, 0.0142, 14.184032, 121.511288, false, 4),
  ('0403412005', 'Barangay Zone IV', 'Zone 4', true, 512, 521, 0.0763, 14.184173, 121.513928, false, 5),
  ('0403412006', 'Barangay Zone V', 'Zone 5', true, 827, 818, 0.039, 14.185722, 121.513488, false, 6),
  ('0403412007', 'Barangay Zone VI', 'Zone 6', true, 531, 525, 0.0164, 14.185506, 121.512107, false, 7),
  ('0403412008', 'Barangay Zone VII', 'Zone 7', true, 423, 417, 0.0152, 14.185435, 121.511182, false, 8),
  ('0403412009', 'Barangay Zone VIII', 'Zone 8', true, 299, 279, 0.0222, 14.185348, 121.509993, false, 9),
  ('0403412010', 'San Antonio', 'San Antonio', false, 3289, 3736, 4.1789, 14.19706, 121.498951, false, 10),
  ('0403412011', 'San Buenaventura', 'San Buenaventura', false, 1954, 2140, 22.9962, 14.182533, 121.57742, false, 11),
  ('0403412012', 'San Diego', 'San Diego', false, 2705, 2737, 7.9489, 14.186118, 121.487749, false, 12),
  ('0403412013', 'San Isidro', 'San Isidro', false, 2783, 2884, 2.0455, 14.178163, 121.513421, false, 13),
  ('0403412014', 'San Jose', 'San Jose', false, 934, 1015, 3.7891, 14.203711, 121.510292, false, 14),
  ('0403412015', 'San Juan', 'San Juan', false, 349, 469, 3.7371, 14.20083, 121.520937, false, 15),
  ('0403412016', 'San Luis', 'San Luis', false, 292, 319, 2.8269, 14.170135, 121.50244, false, 16),
  ('0403412017', 'San Pablo', 'San Pablo', false, 239, 242, 2.8219, 14.199289, 121.528391, false, 17),
  ('0403412018', 'San Pedro', 'San Pedro', false, 277, 323, 3.041, 14.171334, 121.524375, false, 18),
  ('0403412019', 'San Rafael', 'San Rafael', false, 200, 183, 3.7505, 14.158392, 121.521926, false, 19),
  ('0403412020', 'San Roque', 'San Roque', false, 383, 374, 1.9233, 14.159591, 121.506924, false, 20),
  ('0403412021', 'San Salvador', 'San Salvador', false, 626, 635, 8.5724, 14.209657, 121.480231, false, 21),
  ('0403412022', 'Santo Domingo', 'Sto. Domingo', false, 552, 576, 3.1149, 14.201304, 121.542414, false, 22),
  ('0403412023', 'Santo Tomas', 'Sto. Tomas', false, 1755, 1803, 0.3384, 14.187722, 121.516797, false, 23),
  ('0000000000', 'Outside Luisiana', 'Outside Luisiana', false, null, null, null, null, null, true, 99)
on conflict (psgc10) do nothing;

-- Draft wording (same as AppText.consentNotice). The RHU Data Protection Officer approves the final text as a new version.
insert into public.consent_notices (consent_type, version, language, title, body, effective_from) values
  ('data_privacy', 'draft-1', 'en', 'Data Privacy Notice',
   'IntakeQueue collects your name, birthdate, sex, barangay, contact number and guardian (for minors) only to schedule your visit and manage the queue at the Rural Health Unit of Luisiana. Your information is kept private under the Data Privacy Act of 2012 (RA 10173). Only authorized RHU staff can see it. You may ask to correct, get a copy of, or delete your data from your account at any time.',
   current_date)
on conflict (consent_type, version, language) do nothing;
