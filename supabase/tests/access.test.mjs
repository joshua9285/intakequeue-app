// Who may read and change what. Run with: npm ci, then npm test (in supabase/tests).
import assert from 'node:assert/strict';
import { readdirSync } from 'node:fs';
import { test } from 'node:test';
import { appointments, as, asOwner, patients, slot, users, visits } from './setup.mjs';

const count = async (who, table, where = 'true') => Number((await as(who, `select count(*) n from ${table} where ${where}`))[0].n);

/** Passes when the database refuses, or when no row was read or changed. Any other error fails the test. */
async function refused(who, sql, params) {
  let result;
  try {
    result = await as(who, sql, params);
  } catch (e) {
    assert.equal(e.code, '42501', `${who}: expected "no permission" but got: ${e.message}`);
    return;
  }
  assert.equal(result.length + result.changed, 0, `${who} was allowed: ${sql}`);
}
async function allowed(who, sql, params) {
  const result = await as(who, sql, params);
  assert.ok(result.length + result.changed > 0, `${who} was not allowed: ${sql}`);
}

const clinical = ['service_encounters', 'vital_signs', 'pedia_measurements', 'philhealth_assessments', 'ncd_assessments', 'physical_exams',
  'physical_exam_findings', 'consultations', 'consultation_diagnoses', 'referrals', 'dispensings', 'patient_health_profiles',
  'patient_menstrual_histories', 'patient_pregnancy_histories', 'patient_immunizations', 'patient_medical_history', 'patient_medications'];
const noAccess = ['pending', 'rejected', 'offStaff'];
const everyone = ['anon', ...Object.keys(users)];
const tables = (await asOwner(`select relname from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' order by 1`)).map((r) => r.relname);

// Migrations -------------------------------------------------------------------------------------------
test('every migration has its own version number, or `supabase db push` fails', () => {
  const versions = readdirSync(new URL('../migrations/', import.meta.url)).filter((f) => f.endsWith('.sql')).map((f) => f.split('_')[0]);
  const twice = versions.filter((v, i) => versions.indexOf(v) !== i);
  assert.deepEqual(twice, [], 'two migration files start with the same number');
});

// Every table ------------------------------------------------------------------------------
test('row level security is on for every table', async () => {
  const off = await asOwner(`select relname from pg_class where relnamespace = 'public'::regnamespace and relkind in ('r', 'p') and not relrowsecurity`);
  assert.deepEqual(off, []);
});

test('every view follows the rules of the person reading it', async () => {
  const unsafe = await asOwner(`select relname from pg_class where relnamespace = 'public'::regnamespace
    and (relkind = 'm' or (relkind = 'v' and not coalesce(reloptions::text like '%security_invoker=true%', false)))`);
  assert.deepEqual(unsafe, []);
});

test('only these can be read without logging in', async () => {
  const open = await asOwner(`select relname from pg_class where relnamespace = 'public'::regnamespace and relkind in ('r', 'v', 'm')
    and has_any_column_privilege('anon', oid, 'select') order by 1`);
  assert.deepEqual(open.map((r) => r.relname), ['consent_notices', 'public_queue_board', 'queue_board', 'ref_barangay', 'ref_facility',
    'rhu_hours', 'service_disruptions', 'services', 'stations']);
});

test('nothing can be written without logging in', async () => {
  const open = await asOwner(`select relname from pg_class where relnamespace = 'public'::regnamespace and relkind in ('r', 'v', 'm')
    and (has_any_column_privilege('anon', oid, 'insert, update') or has_table_privilege('anon', oid, 'delete, truncate'))`);
  assert.deepEqual(open, []);
});

test('no function can be called without logging in', async () => {
  const open = await asOwner(`select proname from pg_proc where pronamespace in ('public'::regnamespace, 'private'::regnamespace)
    and prorettype <> 'trigger'::regtype and has_function_privilege('anon', oid, 'execute') and has_schema_privilege('anon', pronamespace, 'usage')
    and proname <> 'rhu_working_on_paper'`); // the one yes/no answer for the waiting-room screen and patients, tested below
  assert.deepEqual(open, []);
});

test('nobody who is logged in can empty a table', async () => {
  const open = await asOwner(`select relname from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' and has_table_privilege('authenticated', oid, 'truncate')`);
  assert.deepEqual(open, []);
});

test('private tables are closed to the app', async () => {
  const open = await asOwner(`select relname from pg_class where relnamespace = 'private'::regnamespace and relkind = 'r'
    and (has_any_column_privilege('authenticated', oid, 'select, insert, update') or has_any_column_privilege('anon', oid, 'select, insert, update'))`);
  assert.deepEqual(open, []);
});

// Public display ----------------------------------------------------------------------------
test('the public display has queue numbers and nothing about the patient', async () => {
  const rows = await as('anon', 'select * from queue_board');
  assert.ok(rows.length >= 3);
  assert.deepEqual(Object.keys(rows[0]).sort(), ['called_at', 'is_paused', 'is_priority', 'queue_label', 'sort_key', 'station_name', 'status']);
  const columns = Object.keys((await as('anon', 'select * from public_queue_board'))[0]).sort();
  assert.deepEqual(columns, ['called_at', 'is_priority', 'queue_date', 'queue_entry_id', 'queue_label', 'service_id', 'sort_key', 'station_id', 'status', 'updated_at']);
});

test('a delay is public, but not the visit that caused it', async () => {
  await allowed('anon', 'select public_message from service_disruptions');
  for (const who of everyone) await refused(who, 'select visit_id from service_disruptions');
});

test('nobody writes the display or the queue directly', async () => {
  for (const who of everyone) {
    for (const table of ['public_queue_board', 'queue_entries', 'queue_events', 'visits', 'visit_services']) {
      await refused(who, `delete from ${table}`);
    }
    await refused(who, `update visits set status = 'completed'`);
    await refused(who, `update queue_entries set status = 'called'`);
    await refused(who, `update public_queue_board set status = 'called'`);
  }
});

// Patients -----------------------------------------------------------------------------------
test('a patient sees only their own record and family members', async () => {
  const ids = async (who) => (await as(who, 'select id from patients order by id')).map((r) => r.id);
  assert.deepEqual(await ids('ana'), [patients.ana, patients.child]);
  assert.deepEqual(await ids('ben'), [patients.ben]);
});

test('a patient sees only their own bookings, visits, queue and consents', async () => {
  const mine = `${patients.ana}, ${patients.child}`;
  for (const table of ['appointments', 'visits', 'patient_consents', 'my_queue_status']) {
    assert.ok(await count('ana', table) > 0, table);
    assert.equal(await count('ana', table, `patient_id not in (${mine})`), 0, table);
  }
  for (const table of ['queue_entries', 'visit_services']) {
    assert.ok(await count('ana', table) > 0, table);
    assert.equal(await count('ana', table, `visit_id <> ${visits.ana}`), 0, table);
  }
});

test('a patient cannot change another patient', async () => {
  await allowed('ben', `update patients set occupation = 'x' where id = ${patients.ben}`);
  await refused('ben', `update patients set occupation = 'x' where id <> ${patients.ben}`);
  await refused('ben', `update appointments set status = 'cancelled' where id = ${appointments.ana}`);
  await allowed('ben', `update appointments set status = 'cancelled' where id = ${appointments.ben}`);
  // Without a filter the read rule does not help, so the edit rule is tested alone.
  assert.equal((await as('ben', `update appointments set status = 'cancelled'`)).changed, 1);
  assert.equal((await as('ben', `update patients set occupation = 'x'`)).changed, 1);
  await refused('ben', 'delete from patients');
  await refused('ben', 'delete from appointments');
});

test('a patient books only for their own family', async () => {
  const [{ purpose }] = await asOwner('select min(purpose_code) purpose from visit_purposes');
  const book = `insert into appointments (patient_id, service_id, slot_id, appointment_date, starts_at, reference_no, purpose_code)
    values ($1, 'S01', $2, private.rhu_today() + 1, '08:00', '', '${purpose}')`;
  await allowed('ana', book, [patients.child, slot]);
  await refused('ben', book, [patients.child, slot]);
  await refused('offPatient', book, [patients.off, slot]);
});

test('a patient cannot register someone under another login', async () => {
  const add = `insert into patients (patient_no, account_user_id, relationship_to_holder, first_name, last_name, birthdate, sex, barangay_psgc10, contact_number)
    values ('', $1, 'sibling', 'New', 'Sample', '1990-01-01', 'M', '0403412002', '09170000000')`;
  await allowed('ben', add, [users.ben]);
  await refused('ben', add, [users.ana]);
  await refused('ben', add, [null]);
});

test('a patient cannot change the name, owner or record status of their own record', async () => {
  for (const change of [`first_name = 'X'`, `birthdate = '1999-01-01'`, `account_user_id = '${users.ana}'`, 'archived_at = now()',
    `merged_into_patient_id = ${patients.ana}`, `patient_no = 'P-999999'`]) {
    await refused('ben', `update patients set ${change} where id = ${patients.ben}`);
  }
});

test('a patient cannot check in or mark their own booking as urgent', async () => {
  await refused('ben', `update appointments set status = 'checked_in' where id = ${appointments.ben}`);
  await refused('ben', `update appointments set is_urgent = true where id = ${appointments.ben}`);
});

test('a patient gives consent only for their family, and cannot sign as staff or withdraw online', async () => {
  const give = `insert into patient_consents (patient_id, consent_type, is_granted, channel, interviewer_staff_id) values ($1, 'contact_messages', true, 'online', $2)`;
  await allowed('ben', give, [patients.ben, null]);
  await refused('ben', give, [patients.ana, null]);
  await refused('ben', give, [patients.ben, users.desk]);
  await refused('ben', `update patient_consents set withdrawn_at = now(), withdrawal_recorded_by = '${users.desk}'`);
});

test('the time of a consent given online cannot be backdated', async () => {
  const [row] = await as('ben', `insert into patient_consents (patient_id, consent_type, is_granted, channel, consented_at)
    values (${patients.ben}, 'contact_messages', true, 'online', '2020-01-01') returning consented_at = now() as is_now`);
  assert.equal(row.is_now, true);
});

test('staff name only themselves as the interviewer of a consent', async () => {
  const take = `insert into patient_consents (patient_id, consent_type, is_granted, channel, interviewer_staff_id, consented_at)
    values (${patients.ben}, 'contact_messages', true, 'front_desk', $1, now() - interval '1 day')`;
  await allowed('desk', take, [users.desk]);
  await allowed('desk', take, [null]);
  await refused('desk', take, [users.admin]);
  await refused('admin', take, [users.desk]);
});

test('a patient asks for their own data only, and cannot mark it as done', async () => {
  const ask = `insert into data_privacy_requests (patient_id, request_type, requested_by, requested_by_name, status, identity_verified_by) values ($1, 'copy_of_data', $2, 'Sample', $3, $4)`;
  await allowed('ana', ask, [patients.ana, users.ana, 'received', null]);
  await refused('ana', ask, [patients.ben, users.ana, 'received', null]);
  await refused('ana', ask, [patients.ana, users.ben, 'received', null]);
  await refused('ana', ask, [patients.ana, users.ana, 'identity_verified', users.admin]);
  assert.equal(await count('ana', 'data_privacy_requests'), 0);
  assert.equal(await count('ben', 'data_privacy_requests'), 1);
  await refused('ben', `update data_privacy_requests set notes = 'x'`);
});

test('a deactivated patient sees nothing of their record', async () => {
  for (const table of ['patients', 'visits', 'queue_entries', 'patient_consents', 'services join service_schedules using (service_id)']) {
    assert.equal(await count('offPatient', table), 0, table);
  }
});

test('a patient reads no staff list, report, log or setting', async () => {
  for (const table of ['staff_profiles', 'staff_station_assignments', 'station_pauses', 'system_settings', 'simulated_datasets', 'audit_logs',
    'audit_log_values', 'patient_duplicate_flags', 'queue_events', 'prediction_runs', 'report_exports', 'ref_morbidity_fhsis42']) {
    for (const who of ['ana', 'ben']) assert.equal(await count(who, table), 0, `${who} ${table}`);
  }
  for (const call of [`daily_visit_metrics('2020-01-01', '2100-01-01')`, `barangay_service_counts('2020-01-01', '2100-01-01')`, `weekly_case_counts('2020-01-01', '2100-01-01')`]) {
    assert.equal(await count('ana', call), 0, call);
  }
});

// Accounts -----------------------------------------------------------------------------------
test('people see only their own account, and nobody but an admin changes one', async () => {
  for (const who of Object.keys(users).filter((u) => u !== 'admin')) {
    assert.equal(await count(who, 'user_profiles', `user_id <> '${users[who]}'`), 0, who);
    await refused(who, `update user_profiles set account_type = 'staff'`);
    await refused(who, `update staff_profiles set role = 'admin', approval_status = 'approved', can_enter_diagnosis = true`);
    await refused(who, `insert into staff_station_assignments (staff_id, station_id) values ('${users.nurse}', 'ST3')`);
  }
  await allowed('admin', `update staff_profiles set approval_status = 'approved', role = 'front_desk' where user_id = '${users.pending}'`);
});

test('signing up never gives a role, whatever the form sends', async () => {
  const rows = await asOwner(`with u as (insert into auth.users values ('00000000-0000-4000-8000-000000000099', 'new@example.com', 'x',
    '{"account_type":"staff","username":"newone","full_name":"New","requested_position":"Doctor","role":"admin","approval_status":"approved","can_enter_diagnosis":true}') returning id) select id from u`);
  assert.equal(rows.length, 1);
  const [made] = await asOwner(`select role, approval_status, can_enter_diagnosis from staff_profiles where user_id = $1`, [rows[0].id]);
  assert.deepEqual(made, { role: null, approval_status: 'pending', can_enter_diagnosis: false });
});

test('nobody can look up an email from a username or number', async () => {
  for (const who of everyone) {
    await refused(who, `select resolve_login_email('ana1')`);
    await refused(who, `select private.resolve_login_email('ana1')`);
  }
});

test('pending, rejected and deactivated staff have no staff access', async () => {
  for (const who of noAccess) {
    for (const table of ['patients', 'appointments', 'visits', 'queue_entries', 'queue_events', 'patient_consents', 'staff_station_assignments',
      'system_settings', 'simulated_datasets', 'audit_logs', 'data_privacy_requests', ...clinical]) {
      assert.equal(await count(who, table), 0, `${who} ${table}`);
    }
    assert.equal(await count(who, 'staff_profiles', `user_id <> '${users[who]}'`), 0, who);
  }
});

// Staff -----------------------------------------------------------------------------------------
test('the front desk and admin see every patient and booking', async () => {
  for (const who of ['desk', 'admin']) {
    assert.equal(await count(who, 'patients'), 5, who);
    assert.equal(await count(who, 'appointments'), 2, who);
    assert.equal(await count(who, 'visits'), 3, who);
  }
});

test('health staff see only patients who pass through their station', async () => {
  for (const who of ['nurse', 'doctor']) {
    assert.equal(await count(who, 'patients'), 3, who);
    assert.equal(await count(who, 'patients', `id = ${patients.walk}`), 0, who);
    assert.equal(await count(who, 'visits'), 3, who);
  }
  for (const who of ['otherNurse', 'movedNurse']) {
    for (const table of ['patients', 'visits', 'queue_entries', 'appointments', 'patient_consents']) assert.equal(await count(who, table), 0, `${who} ${table}`);
  }
  await refused('nurse', `update patients set occupation = 'x'`);
});

test('only an admin links, archives or anonymizes a record', async () => {
  for (const who of ['desk', 'nurse', 'doctor']) await refused(who, `update patients set archived_at = now() where id = ${patients.walk}`);
  await allowed('admin', `update patients set archived_at = now() where id = ${patients.walk}`);
});

test('only an admin sees duplicates, privacy requests and the audit log', async () => {
  for (const table of ['patient_duplicate_flags', 'audit_logs', 'data_privacy_requests']) {
    assert.ok(await count('admin', table) > 0, table);
    for (const who of ['anon', 'desk', 'nurse', 'doctor']) await refused(who, `select * from ${table}`);
  }
});

test('nobody edits the audit log', async () => {
  for (const who of everyone) {
    for (const table of ['audit_logs', 'audit_log_values']) await refused(who, `delete from ${table}`);
    await refused(who, `update audit_logs set reason = 'x'`);
    await refused(who, `insert into audit_logs (action, table_name) values ('insert', 'x')`);
  }
});

test('only an admin changes services, stations, schedules and settings', async () => {
  for (const who of everyone.filter((w) => w !== 'admin')) {
    await refused(who, `update services set name = name || 'x'`);
    await refused(who, `update stations set name = name || 'x'`);
    await refused(who, `update service_schedules set walk_in_capacity = 1`);
    await refused(who, `update system_settings set description = 'x'`);
    await refused(who, `update simulated_datasets set name = 'x'`);
    await refused(who, `insert into simulated_datasets (name, kind) values ('x', 'visits')`);
  }
  await allowed('admin', `update services set name = name || 'x'`);
});

test('all approved staff read the simulated data', async () => {
  for (const who of ['desk', 'nurse', 'doctor', 'admin']) await allowed(who, 'select * from simulated_datasets');
});

test('a nurse pauses only their own station', async () => {
  const pause = `insert into station_pauses (station_id, reason) values ($1, 'x')`;
  await allowed('nurse', pause, ['ST1']);
  await refused('nurse', pause, ['ST3']);
  for (const who of ['anon', 'ana', ...noAccess]) await refused(who, pause, ['ST1']);
});

// Queue functions -------------------------------------------------------------------------------
test('only the front desk and admin use the front desk functions', async () => {
  const calls = [`register_walk_in(${patients.walk}, 'S01')`, `check_in_appointment(${appointments.ana})`, `close_day()`,
    `set_visit_priority(${visits.ana}, 'senior')`, `close_visit(${visits.ana}, 'left', 'x')`];
  for (const call of calls) {
    for (const who of ['anon', 'ana', 'ben', 'otherNurse', ...noAccess]) await refused(who, `select * from ${call}`);
  }
  await allowed('desk', `select * from ${calls[0]}`);
});

test('a station is run only by the staff assigned to it', async () => {
  await allowed('nurse', `select * from call_next_patient('ST1')`);
  for (const who of ['anon', 'ana', 'doctor', 'otherNurse', 'movedNurse', ...noAccess]) await refused(who, `select * from call_next_patient('ST1')`);
});

test('only an admin completes a privacy request', async () => {
  for (const who of everyone.filter((w) => w !== 'admin')) await refused(who, 'select complete_privacy_request(1)');
});

test('the inner steps of the queue cannot be called from the app', async () => {
  for (const call of [`private.next_queue_number(private.rhu_today(), 'A')`, `private.open_visit(${patients.walk}, 'S01', null, null, null, null, null)`,
    `private.set_priority(${visits.ana}, 'senior')`, `private.activate_next_step(${visits.ana})`]) {
    for (const who of ['ana', 'desk', 'nurse', 'admin']) await refused(who, `select ${call}`);
  }
});

// Clinical records ------------------------------------------------------------------------------
test('clinical records are read only by health staff of the visit', async () => {
  for (const table of clinical) {
    assert.equal((await asOwner(`select 1 from ${table}`)).length, 1, `${table} needs a row to test`);
    for (const who of ['nurse', 'doctor']) assert.equal(await count(who, table), 1, `${who} ${table}`);
    for (const who of everyone.filter((w) => !['nurse', 'doctor'].includes(w))) await refused(who, `select * from ${table}`);
  }
});

test('clinical records are written only by health staff of the visit', async () => {
  const outside = everyone.filter((w) => !['nurse', 'doctor'].includes(w));
  for (const who of outside) {
    await refused(who, `insert into vital_signs (visit_id, heart_rate) values (${visits.ben}, 80)`);
    await refused(who, `insert into consultations (visit_id) values (${visits.ben})`);
    await refused(who, `insert into patient_health_profiles (patient_id) values (${patients.ben})`);
    for (const p of [patients.ana, patients.ben]) {
      await refused(who, `insert into patient_medications (patient_id, medication) values (${p}, 'x')`);
      await refused(who, `insert into patient_medical_history (patient_id, history_type, condition_code) values (${p}, 'family', 'sample')`);
    }
    await refused(who, `update patient_medications set medication = 'x'`);
    await refused(who, `update patient_medical_history set specify = 'x'`);
    for (const table of clinical) await refused(who, `delete from ${table}`);
  }
  await allowed('nurse', `insert into vital_signs (visit_id, heart_rate) values (${visits.ben}, 80)`);
  await allowed('nurse', `insert into patient_medications (patient_id, medication) values (${patients.ben}, 'x')`);
  await allowed('nurse', `delete from patient_medical_history`);
});

test('a diagnosis is entered only by a professional allowed to diagnose', async () => {
  const consult = `insert into consultations (visit_id, assessment) values (${visits.ben}, 'x')`;
  await allowed('doctor', consult);
  await refused('nurse', consult);
  const diagnose = `insert into consultation_diagnoses (consultation_id, morbidity_id, is_primary) select id, (select max(morbidity_id) from ref_morbidity_fhsis42), false from consultations`;
  await allowed('doctor', diagnose);
  await refused('nurse', diagnose);
  await refused('nurse', `insert into referrals (visit_id, referred_to_facility, reason) values (${visits.ben}, 'x', 'x')`);
});

test('only the author corrects a clinical record', async () => {
  const fix = (table) => `update ${table} set correction_reason = 'typing error'`;
  await allowed('nurse', fix('vital_signs'));
  await refused('doctor', fix('vital_signs'));
  await allowed('doctor', fix('consultation_diagnoses'));
  await refused('nurse', fix('consultation_diagnoses'));
  for (const table of ['patient_menstrual_histories', 'patient_pregnancy_histories']) {
    await allowed('nurse', fix(table));
    await refused('doctor', fix(table));
  }
  await allowed('nurse', `update physical_exam_findings set specify = 'x'`);
  await refused('doctor', `update physical_exam_findings set specify = 'x'`);
  await refused('doctor', `insert into physical_exam_findings select id, 'other' from physical_exams`);
  await allowed('nurse', `insert into physical_exam_findings select id, 'other' from physical_exams`);
  // One shared row per patient: any health staff of the patient, always with a reason.
  await allowed('doctor', fix('patient_health_profiles'));
});

test('an admin sees that a clinical record changed, but not its values', async () => {
  assert.ok(await count('admin', 'audit_logs', 'is_clinical') > 0);
  assert.equal(await count('admin', 'audit_log_values v join audit_logs l on l.id = v.audit_log_id', 'l.is_clinical'), 0);
  assert.ok(await count('admin', 'audit_log_values') > 0);
});

test('the recorded author cannot be forged', async () => {
  const [row] = await as('nurse', `insert into vital_signs (visit_id, recorded_by) values (${visits.ben}, '${users.doctor}') returning recorded_by`);
  assert.equal(row.recorded_by, users.nurse);
});

// Patient site: two yes/no answers --------------------------------------------------------------------
test('"possible existing record" answers only yes or no, and only to an active account', async () => {
  const ask = (who, first, last, birth) => as(who, 'select public.possible_existing_record($1, $2, $3) as found', [first, last, birth]);
  await refused('anon', `select public.possible_existing_record('Ben', 'Sample', '1985-01-01')`);
  assert.equal((await ask('ana', 'Ben', 'Sample', '1985-01-01'))[0].found, true);
  assert.equal((await ask('ana', '  BEN ', 'sample', '1985-01-01'))[0].found, true, 'case and spaces do not matter');
  assert.equal((await ask('ana', 'Ben', 'Sample', '1985-01-02'))[0].found, false, 'another birthdate is another person');
  assert.equal((await ask('ana', 'Nobody', 'Sample', '1985-01-01'))[0].found, false);
  assert.equal((await ask('offPatient', 'Ben', 'Sample', '1985-01-01'))[0].found, false, 'a deactivated account learns nothing');
});

test('anyone may ask whether the RHU is working on paper, but the outage log stays staff only', async () => {
  const paper = async (who) => (await as(who, 'select public.rhu_working_on_paper() as p'))[0].p;
  assert.equal(await paper('anon'), false);
  const [{ id }] = await asOwner(`insert into system_outages (started_at, reason) values (now() - interval '5 minutes', 'secret reason') returning id`);
  try {
    assert.equal(await paper('anon'), true);
    assert.equal(await paper('ana'), true);
    assert.equal(await count('anon', 'system_outages').catch(() => 0), 0, 'the log itself is not readable without login');
    assert.equal(await count('ana', 'system_outages'), 0, 'a patient cannot read the reason');
    await asOwner(`update system_outages set ended_at = now() where id = $1`, [id]);
    assert.equal(await paper('anon'), false, 'false again once the outage is closed');
  } finally {
    await asOwner(`delete from system_outages where id = $1`, [id]);
  }
});

// A new table must be looked at on purpose ---------------------------------------------------------
test('every table is closed to someone with no access, except the public lists', async () => {
  const lists = ['consent_notices', 'public_queue_board', 'ref_barangay', 'ref_facility', 'rhu_hours', 'service_disruptions', 'services', 'stations'];
  for (const table of tables.filter((t) => !lists.includes(t))) {
    for (const who of ['rejected', 'offStaff', 'offPatient']) {
      const own = ['user_profiles', 'staff_profiles'].includes(table) ? `user_id <> '${users[who]}'` : 'true';
      assert.equal(await count(who, table, own), 0, `${who} ${table}`);
    }
  }
});

// The audit log only grows -------------------------------------------------------------------------
test('the audit log cannot be changed or deleted, not even by the database owner', async () => {
  await asOwner(`select 1`);
  const rows = Number((await asOwner(`select count(*) n from public.audit_logs`))[0].n);
  assert.ok(rows > 0, 'the made-up data should have produced audit rows');
  for (const sql of [`update public.audit_logs set action = action`, `delete from public.audit_logs`, `truncate public.audit_logs cascade`]) {
    await assert.rejects(() => asOwner(sql), (e) => e.code === '42501', sql);
  }
  assert.equal(Number((await asOwner(`select count(*) n from public.audit_logs`))[0].n), rows);
});

test('the app roles have no write privilege on the audit log at all', async () => {
  const open = await asOwner(`select r.role, t.tbl from (values ('anon'), ('authenticated')) r(role),
    (values ('public.audit_logs'), ('public.audit_log_values')) t(tbl)
    where has_table_privilege(r.role, t.tbl, 'insert, update, delete, truncate')`);
  assert.deepEqual(open, []);
});

test('an admin can still read the audit log but cannot write to it', async () => {
  assert.ok((await count('admin', 'public.audit_logs')) > 0);
  await refused('admin', `update public.audit_logs set action = action`);
  await refused('admin', `delete from public.audit_logs`);
});
