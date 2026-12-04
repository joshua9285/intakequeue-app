// Builds a throwaway database in memory from supabase/migrations, with made-up people in it.
// It never connects to the real Supabase project.
import { PGlite } from '@electric-sql/pglite';
import { readFileSync, readdirSync } from 'node:fs';

const root = new URL('../', import.meta.url);
const read = (path) => readFileSync(new URL(path, root), 'utf8');

const db = new PGlite();

// The parts Supabase normally provides.
await db.exec(`
  create role anon; create role authenticated; create role service_role bypassrls;
  grant usage on schema public to anon, authenticated, service_role;
  alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
  alter default privileges in schema public grant all on sequences to anon, authenticated, service_role;
  alter default privileges in schema public grant execute on functions to anon, authenticated, service_role;
  create schema auth;
  create table auth.users (id uuid primary key, email text, encrypted_password text, raw_user_meta_data jsonb);
  create function auth.uid() returns uuid language sql stable as
    $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
  grant usage on schema auth to anon, authenticated, service_role;
  create publication supabase_realtime;
`);

for (const file of readdirSync(new URL('migrations/', root)).sort()) {
  // These set up pgaudit and pg_cron, extensions this small database does not have. They change no access rule.
  if (/security_hardening|move_pgaudit|scheduled_job/.test(file)) continue;
  await db.exec(read(`migrations/${file}`));
}
await db.exec(read('seed.sql'));
await db.exec(read('samples/1_setup.sql'));

// People ---------------------------------------------------------------------------------
const id = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const names = ['ana', 'ben', 'offPatient', 'desk', 'nurse', 'doctor', 'otherNurse', 'movedNurse', 'admin', 'pending', 'rejected', 'offStaff'];
export const users = Object.fromEntries(names.map((name, i) => [name, id(i + 1)]));

for (const [name, uid] of Object.entries(users)) {
  const staff = !['ana', 'ben', 'offPatient'].includes(name);
  const meta = { account_type: staff ? 'staff' : 'patient', username: `${name}1`, full_name: `Sample ${name}`, requested_position: 'Sample' };
  await db.query('insert into auth.users values ($1, $2, $3, $4)', [uid, `${name}@example.com`, 'x', JSON.stringify(meta)]);
}
const approve = (name, role, diagnose = false) =>
  db.query(`update staff_profiles set approval_status = 'approved', role = $2, can_enter_diagnosis = $3 where user_id = $1`, [users[name], role, diagnose]);
await approve('desk', 'front_desk');
await approve('admin', 'admin');
await approve('doctor', 'health_staff', true);
for (const name of ['nurse', 'otherNurse', 'movedNurse', 'offStaff']) await approve(name, 'health_staff');
await db.query(`update staff_profiles set approval_status = 'rejected' where user_id = $1`, [users.rejected]);
await db.query(`update user_profiles set is_active = false, deactivated_at = now() where user_id in ($1, $2)`, [users.offPatient, users.offStaff]);

// ST9 is a station no visit passes through. The moved nurse used to work at ST1.
await db.exec(`
  insert into stations (station_id, name, station_kind, step_order) values ('ST9', 'Sample station', 'other', 9);
  insert into staff_station_assignments (staff_id, station_id) values
    ('${users.nurse}', 'ST1'), ('${users.doctor}', 'ST3'), ('${users.otherNurse}', 'ST9'), ('${users.offStaff}', 'ST1');
  insert into staff_station_assignments (staff_id, station_id, assigned_at, ended_at) values
    ('${users.movedNurse}', 'ST1', now() - interval '2 days', now() - interval '1 day');
  -- Open every day, so the tests also pass on a weekend.
  insert into service_schedules (service_id, weekday, starts_at, ends_at, walk_in_capacity)
    select 'S01', d, '08:00', '16:00', 40 from generate_series(6, 7) d;
  insert into schedule_slots (schedule_id, starts_at, ends_at, online_capacity)
    select id, '08:00', '10:00', 5 from service_schedules where weekday > 5;
  insert into ref_medical_condition (condition_code, label) values ('sample', 'Sample') on conflict do nothing;
  insert into ref_vaccine (vaccine_code, label, vaccine_group) values ('sample', 'Sample', 'adult');
  insert into ref_exam_finding (finding_code, body_system, label) values ('sample', 'heart', 'Sample'), ('other', 'heart', 'Other sample');
  insert into simulated_datasets (name, kind) values ('Sample', 'visits');
`);

// Patients: Ana and her child share one login. Walk has no login and no visit.
const zone1 = '0403412002';
export const patients = {};
for (const [key, owner, relation, first, birth] of [
  ['ana', 'ana', 'self', 'Ana', '1990-01-01'],
  ['child', 'ana', 'child', 'Cara', '2020-01-01'],
  ['ben', 'ben', 'self', 'Ben', '1985-01-01'],
  ['off', 'offPatient', 'self', 'Olive', '1980-01-01'],
  ['walk', null, null, 'Walt', '1970-01-01'],
]) {
  const { rows } = await db.query(
    `insert into patients (account_user_id, relationship_to_holder, first_name, last_name, birthdate, sex, barangay_psgc10, contact_number, guardian_name, guardian_contact_number)
     values ($1, $2, $3, 'Sample', $4, 'F', $5, '09170000000', 'Sample Guardian', '09170000000') returning id`,
    [users[owner] ?? null, relation, first, birth, zone1]);
  patients[key] = rows[0].id;
}
for (const p of Object.values(patients)) {
  await db.query(`insert into patient_consents (patient_id, consent_type, is_granted, channel) values ($1, 'data_privacy', true, 'front_desk')`, [p]);
}

export const slot = (await db.query(`select sl.id from schedule_slots sl join service_schedules sc on sc.id = sl.schedule_id
  where sc.service_id = 'S01' and sc.weekday = extract(isodow from private.rhu_today() + 1) and sl.starts_at = '08:00'`)).rows[0].id;
export const appointments = {};
for (const key of ['ana', 'ben']) {
  appointments[key] = (await db.query(`insert into appointments (patient_id, service_id, slot_id, appointment_date, starts_at, reference_no)
    values ($1, 'S01', $2, private.rhu_today() + 1, '08:00', '') returning id`, [patients[key], slot])).rows[0].id;
}

// Visits of today, made by the front desk with the real function.
export const visits = {};
await db.query(`select set_config('request.jwt.claim.sub', $1, false)`, [users.desk]);
for (const key of ['ana', 'ben', 'off']) visits[key] = (await db.query(`select id from register_walk_in($1, 'S01')`, [patients[key]])).rows[0].id;
await db.query(`select set_config('request.jwt.claim.sub', '', false)`);

// One row in every clinical table, for Ana.
const visit = visits.ana, patient = patients.ana;
for (const table of ['service_encounters', 'vital_signs', 'pedia_measurements', 'philhealth_assessments', 'ncd_assessments', 'physical_exams']) {
  await db.query(`insert into ${table} (visit_id, recorded_by) values ($1, $2)`, [visit, users.nurse]);
}
for (const table of ['patient_health_profiles', 'patient_menstrual_histories', 'patient_pregnancy_histories']) {
  await db.query(`insert into ${table} (patient_id, recorded_by) values ($1, $2)`, [patient, users.nurse]);
}
await db.exec(`
  insert into dispensings (visit_id, is_dispensed, recorded_by) values (${visit}, true, '${users.nurse}');
  insert into patient_immunizations (patient_id, vaccine_code, recorded_by) values (${patient}, 'sample', '${users.nurse}');
  insert into patient_medical_history (patient_id, history_type, condition_code, recorded_by) values (${patient}, 'past_medical', 'sample', '${users.nurse}');
  insert into patient_medications (patient_id, medication, recorded_by) values (${patient}, 'Sample', '${users.nurse}');
  insert into physical_exam_findings select id, 'sample' from physical_exams;
  insert into consultations (visit_id, recorded_by) values (${visit}, '${users.doctor}');
  insert into consultation_diagnoses (consultation_id, morbidity_id, recorded_by)
    select id, (select min(morbidity_id) from ref_morbidity_fhsis42), '${users.doctor}' from consultations;
  insert into referrals (visit_id, referred_to_facility, reason, recorded_by) values (${visit}, 'Sample', 'Sample', '${users.doctor}');
  insert into service_disruptions (kind, public_message, visit_id, ended_at) values ('emergency', 'Delayed', ${visit}, now() + interval '1 minute');
  insert into patient_duplicate_flags (patient_id, possible_match_id) values (${patients.ana}, ${patients.ben});
  insert into data_privacy_requests (patient_id, request_type, requested_by, requested_by_name) values (${patients.ben}, 'copy_of_data', '${users.ben}', 'Sample');
`);

/** Runs [sql] as this person (a name in [users], or 'anon' for someone not logged in), then undoes it. */
export async function as(who, sql, params = []) {
  if (who !== 'anon' && !users[who]) throw new Error(`Unknown person ${who}`);
  await db.exec('begin');
  try {
    await db.query(`select set_config('request.jwt.claim.sub', $1, true)`, [users[who] ?? '']);
    await db.exec(`set local role ${who === 'anon' ? 'anon' : 'authenticated'}`);
    const result = await db.query(sql, params);
    return Object.assign(result.rows, { changed: result.affectedRows ?? 0 });
  } finally {
    await db.exec('rollback');
  }
}

/** The whole database, without any access rule. Only to check the tests themselves. */
export const asOwner = async (sql, params) => (await db.query(sql, params)).rows;

/** Several steps by several people in one go, undone at the end. `run(who, sql, params)`; who is 'owner' for no access rule. */
export async function day(steps) {
  const run = async (who, sql, params = []) => {
    await db.exec('savepoint step');
    try {
      await db.query(`select set_config('request.jwt.claim.sub', $1, true)`, [users[who] ?? '']);
      if (who !== 'owner') await db.exec('set local role authenticated');
      const { rows } = await db.query(sql, params);
      await db.exec('reset role; release savepoint step');
      return rows;
    } catch (e) {
      await db.exec('rollback to savepoint step');
      throw e;
    }
  };
  await db.exec('begin');
  try {
    await steps(run);
  } finally {
    await db.exec('rollback');
  }
}
