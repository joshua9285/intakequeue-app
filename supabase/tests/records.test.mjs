// Patient records, privacy requests, staff accounts and reports. Run with: npm test (in supabase/tests).
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { appointments, as, day, patients, slot, users, visits } from './setup.mjs';

const says = (message) => (e) => e.message.includes(message) || assert.fail(`expected "${message}" but got "${e.message}"`);
const denied = (e) => e.code === '42501' || assert.fail(`expected "no permission" but got: ${e.message}`);
const one = async (run, sql, params) => (await run('owner', sql, params))[0];
const copyOf = async (run, patient) => (await run('desk', `insert into patients (first_name, last_name, birthdate, sex, barangay_psgc10, contact_number)
  select first_name, last_name, birthdate, sex, barangay_psgc10, contact_number from patients where id = $1 returning id`, [patient]))[0].id;
const link = (run, id, into) => run('admin', 'update patients set merged_into_patient_id = $2 where id = $1', [id, into]);
const request = async (run, who, patient, type) => (await run(who, `insert into data_privacy_requests (patient_id, request_type, requested_by, requested_by_name, notes)
  values ($1, $2, auth.uid(), 'Sample', 'My own words') returning id`, [patient, type]))[0].id;
const verify = (run, id) => run('admin', `update data_privacy_requests set status = 'identity_verified' where id = $1`, [id]);

// Patient records -----------------------------------------------------------------------------------
test('only staff explain an empty field, so a patient cannot register a minor without a guardian', async () => {
  await day(async (run) => {
    const minor = (missing) => run('ben', `insert into patients (patient_no, account_user_id, relationship_to_holder, first_name, last_name, birthdate, sex, barangay_psgc10, contact_number, missing_fields)
      values ('', auth.uid(), 'child', 'Kid', 'Sample', '2020-01-01', 'M', '0403412002', '09170000000', $1)`, [missing]);
    await assert.rejects(minor('{"guardian_name": "x", "guardian_contact_number": "x"}'), denied);
    await assert.rejects(minor('{}'), says('A parent or guardian name'));
    await assert.rejects(run('ben', `update patients set missing_fields = '{"contact_number": "x"}', contact_number = null`), denied);
  });
});

test('after duplicates are linked, the login also opens the record that is kept', async () => {
  await day(async (run) => {
    // Walt was registered at the desk; later Ben's login turns out to be his.
    await link(run, patients.ben, patients.walk);
    const seen = await run('ben', 'select id from patients order by id');
    assert.deepEqual(seen.map((r) => Number(r.id)), [Number(patients.ben), Number(patients.walk)]);
    const [v] = await run('desk', `select * from register_walk_in($1, 'S01')`, [patients.walk]).catch(() => []);
    assert.equal(v, undefined, 'Ben was registered today under the record that is now linked: one visit a day');
    assert.equal((await run('ben', 'select 1 from my_queue_status')).length, 1);
    assert.equal((await run('ana', 'select 1 from patients where id = $1', [patients.walk])).length, 0);
  });
});

test('two different logins never share a record', async () => {
  await day(async (run) => {
    await link(run, patients.ben, patients.ana);
    assert.equal((await run('ben', 'select 1 from patients where id = $1', [patients.ana])).length, 0);
    assert.equal((await run('ana', 'select 1 from patients where id = $1', [patients.ben])).length, 0);
  });
});

test('a closed record is not the one to keep, and it holds no place in a slot', async () => {
  await day(async (run) => {
    await run('admin', 'update patients set archived_at = now() where id = $1', [patients.ben]);
    const a = await one(run, 'select status, cancellation_reason from appointments where id = $1', [appointments.ben]);
    assert.deepEqual(a, { status: 'cancelled', cancellation_reason: 'The patient record was closed' });
    await assert.rejects(link(run, patients.walk, patients.ben), says('The record to keep is closed'));
  });
});

test('a barangay correction moves the visit of today, also when it is under a linked record', async () => {
  await day(async (run) => {
    await link(run, patients.ben, patients.walk);
    await run('desk', `update patients set barangay_psgc10 = (select max(psgc10) from ref_barangay) where id = $1`, [patients.walk]);
    const [v] = await run('owner', 'select barangay_psgc10 = (select max(psgc10) from ref_barangay) as moved from visits where id = $1', [visits.ben]);
    assert.equal(v.moved, true);
  });
});

test('a withdrawn consent stays withdrawn, with the time it was saved', async () => {
  await day(async (run) => {
    const withdraw = (at) => run('desk', `update patient_consents set withdrawn_at = ${at}, withdrawal_recorded_by = auth.uid() where patient_id = $1 and consent_type = 'data_privacy'
      returning withdrawn_at = now() as is_now`, [patients.walk]);
    assert.deepEqual(await withdraw(`now() + interval '1 year'`), [{ is_now: true }]);
    await assert.rejects(withdraw('now()'), says('already withdrawn'));
    await assert.rejects(withdraw('null'), says('already withdrawn'));
    await assert.rejects(run('desk', `select * from register_walk_in($1, 'S01')`, [patients.walk]), says('Record the data privacy consent first'));
  });
});

test('a second correction needs its own reason', async () => {
  await day(async (run) => {
    const fix = (reason) => run('nurse', 'update vital_signs set heart_rate = 80, correction_reason = $1', [reason]);
    await assert.rejects(fix(' '), says('A correction reason is required'));
    await fix('Typing error');
    await assert.rejects(fix('Typing error'), says('Write a new reason for this correction'));
    await fix('Typing error again');
  });
});

// Privacy requests ------------------------------------------------------------------------------------
test('a privacy request is sent once, and goes one way', async () => {
  await day(async (run) => {
    const id = await request(run, 'ben', patients.ben, 'correct_data');
    await assert.rejects(request(run, 'ben', patients.ben, 'correct_data'), says('This request was already sent'));
    const set = (change) => run('admin', `update data_privacy_requests set ${change} where id = $1`, [id]);
    await assert.rejects(set(`status = 'completed'`), says('Verify the identity first'));
    await assert.rejects(set('completed_at = now()'), denied);
    await assert.rejects(set(`requested_by_name = 'x'`), denied);
    await set(`status = 'identity_verified', identity_verified_by = '${users.desk}', identity_verified_at = '2020-01-01'`);
    const r = await one(run, 'select identity_verified_by as by, identity_verified_at = now() as now from data_privacy_requests where id = $1', [id]);
    assert.deepEqual(r, { by: users.admin, now: true });
    await assert.rejects(set(`status = 'received'`), says('Verify the identity first'));
    await run('admin', 'select complete_privacy_request($1)', [id]);
    await assert.rejects(set(`status = 'rejected'`), says('already closed'));
    await request(run, 'ben', patients.ben, 'correct_data');   // after it was answered, a new one is welcome
    await assert.rejects(run('admin', `insert into data_privacy_requests (patient_id, request_type, requested_by_name, status, completed_at, identity_verified_by)
      values ($1, 'erase_data', 'Sample', 'completed', now(), auth.uid())`, [patients.ana]), denied);
  });
});

test('erasing covers every linked record, the free text, the audit log and the login', async () => {
  await day(async (run) => {
    await run('desk', `select * from close_visit($1, 'left', 'Ben Sample went home')`, [visits.ben]);
    await link(run, patients.ben, patients.walk);
    await run('desk', `update patients set philhealth_membership = 'member' where id = $1`, [patients.walk]);
    const id = await request(run, 'ben', patients.ben, 'erase_data');
    await verify(run, id);
    await run('admin', 'select complete_privacy_request($1, $2)', [id, 'Done in person']);
    const both = [[patients.ben, patients.walk]];
    for (const p of await run('owner', 'select first_name, last_name, birthdate, contact_number, account_user_id, philhealth_membership, anonymized_at is not null as gone from patients where id = any($1)', both)) {
      assert.deepEqual(p, { first_name: null, last_name: null, birthdate: null, contact_number: null, account_user_id: null, philhealth_membership: 'unknown', gone: true });
    }
    assert.equal((await run('owner', 'select 1 from auth.users where id = $1', [users.ben])).length, 0, 'the email is gone');
    assert.equal((await run('owner', 'select 1 from user_profiles where user_id = $1', [users.ben])).length, 0);
    const left = await run('owner', `select 'visit' from visits where patient_id = any($1) and num_nonnulls(closing_reason, reason_for_consultation, paper_queue_no) > 0
      union all select 'step' from queue_entries q join visits v on v.id = q.visit_id where v.patient_id = any($1) and q.status_reason is not null
      union all select 'event' from queue_events x join queue_entries q on q.id = x.queue_entry_id join visits v on v.id = q.visit_id where v.patient_id = any($1) and x.reason is not null
      union all select 'request' from data_privacy_requests where patient_id = any($1) and (requested_by_name <> 'Erased' or notes = 'My own words')
      union all select 'log' from audit_logs l join audit_log_values x on x.audit_log_id = l.id where l.patient_id = any($1) and (coalesce(x.old_values, x.new_values) ->> 'redacted') is null
      union all select 'reason' from audit_logs where patient_id = any($1) and not is_clinical and reason is not null
      union all select 'account' from audit_logs l join audit_log_values x on x.audit_log_id = l.id where l.record_id = $2 and (coalesce(x.old_values, x.new_values) ->> 'redacted') is null`, [both[0], users.ben]);
    assert.deepEqual(left, []);
    // The anonymous counts stay.
    const v = await one(run, 'select barangay_psgc10, initial_service_id, sex from visits where id = $1', [visits.ben]);
    assert.ok(v.barangay_psgc10 && v.initial_service_id && v.sex);
  });
});

test('erasing a child keeps the login of the parent; a withdrawn consent only closes it', async () => {
  await day(async (run) => {
    const child = await request(run, 'ana', patients.child, 'erase_data');
    await verify(run, child);
    await run('admin', 'select complete_privacy_request($1)', [child]);
    assert.deepEqual((await run('ana', 'select id from patients')).map((r) => Number(r.id)), [Number(patients.ana)]);
    await run('desk', `select * from close_visit($1, 'left', 'Went home')`, [visits.ana]);
    const own = await request(run, 'ana', patients.ana, 'withdraw_consent');
    await verify(run, own);
    await run('admin', 'select complete_privacy_request($1)', [own]);
    assert.equal((await run('ana', 'select 1 from patients')).length, 0);
    const u = await one(run, 'select is_active from user_profiles where user_id = $1', [users.ana]);
    assert.equal(u.is_active, false);
    assert.equal((await run('owner', 'select 1 from auth.users where id = $1', [users.ana])).length, 1, 'closed, not erased');
    // Erasing afterwards, asked in person, removes the closed login too.
    const [later] = await run('admin', `insert into data_privacy_requests (patient_id, request_type, requested_by_name) values ($1, 'erase_data', 'Ana') returning id`, [patients.ana]);
    await verify(run, later.id);
    await run('admin', 'select complete_privacy_request($1)', [later.id]);
    assert.equal((await run('owner', 'select 1 from auth.users where id = $1', [users.ana])).length, 0);
  });
});

test('the audit log gives up only the link to a removed patient and the typed reason; nothing can be rewritten', async () => {
  await day(async (run) => {
    const [p] = await run('owner', `insert into patients (patient_no, first_name, last_name, birthdate, sex, barangay_psgc10, contact_number)
      values ('', 'Gone', 'Sample', '1990-01-01', 'F', '0403412002', '09170000000') returning id`);
    const rows = await run('owner', 'select id from audit_logs where patient_id = $1', [p.id]);
    assert.ok(rows.length > 0);
    const ids = [rows.map((r) => r.id)];
    for (const change of [`reason = 'rewritten'`, `actor_user_id = null`, `occurred_at = now()`, `patient_id = ${patients.ana}`, `reason = null, action = 'delete'`, `action = action`]) {
      await assert.rejects(run('owner', `update audit_logs set ${change} where id = any($1)`, ids), denied);
    }
    await assert.rejects(run('owner', 'delete from audit_logs where id = any($1)', ids), denied);
    await run('owner', 'delete from patients where id = $1', [p.id]);   // what delete_samples.sql does
    const left = await run('owner', 'select patient_id from audit_logs where id = any($1)', ids);
    assert.deepEqual(left, rows.map(() => ({ patient_id: null })));
  });
});

// Staff accounts ----------------------------------------------------------------------------------------
test('at least one active admin remains', async () => {
  await day(async (run) => {
    const demote = (who, user) => run(who, `update staff_profiles set role = 'front_desk' where user_id = $1`, [users[user]]);
    const off = (who, user) => run(who, `update user_profiles set is_active = false, deactivated_at = now() where user_id = $1`, [users[user]]);
    await assert.rejects(demote('admin', 'admin'), says('At least one active admin must remain'));
    await assert.rejects(off('admin', 'admin'), says('At least one active admin must remain'));
    await assert.rejects(run('admin', `update staff_profiles set approval_status = 'rejected' where user_id = $1`, [users.admin]), says('At least one active admin must remain'));
    await off('admin', 'nurse');
    await run('admin', `update staff_profiles set role = 'admin' where user_id = $1`, [users.desk]);
    await demote('admin', 'admin');
    await assert.rejects(off('desk', 'desk'), says('At least one active admin must remain'));
  });
});

test('who approved, assigned or changed something comes from the login', async () => {
  await day(async (run) => {
    const [s] = await run('admin', `update staff_profiles set approval_status = 'approved', role = 'front_desk', reviewed_by = $2, reviewed_at = '2020-01-01' where user_id = $1
      returning reviewed_by, reviewed_at = now() as now`, [users.pending, users.desk]);
    assert.deepEqual(s, { reviewed_by: users.admin, now: true });
    const [c] = await run('admin', `update system_settings set description = 'x', updated_by = $1 where setting_key = 'recall_limit' returning updated_by`, [users.desk]);
    assert.equal(c.updated_by, users.admin);
    const [a] = await run('admin', `insert into staff_station_assignments (staff_id, station_id, assigned_by, assigned_at) values ($1, 'ST2', $2, '2020-01-01')
      returning id, assigned_by, assigned_at = now() as now`, [users.nurse, users.desk]);
    assert.deepEqual([a.assigned_by, a.now], [users.admin, true]);
    // The clock of the computer may be behind; the database uses its own.
    const [e] = await run('admin', `update staff_station_assignments set ended_at = now() - interval '5 minutes' where id = $1 returning ended_at = now() as now`, [a.id]);
    assert.equal(e.now, true);
    await assert.rejects(run('admin', 'update staff_station_assignments set ended_at = null where id = $1', [a.id]), says('already ended'));
  });
});

test('an admin switches a login on or off, but does not rename it', async () => {
  await day(async (run) => {
    await assert.rejects(run('admin', `update user_profiles set username = 'other' where user_id = $1`, [users.ben]), denied);
    await assert.rejects(run('admin', `update user_profiles set account_type = 'staff' where user_id = $1`, [users.ben]), denied);
    const [u] = await run('admin', `update user_profiles set is_active = false, deactivated_at = '2020-01-01', deactivation_reason = 'Left' where user_id = $1 returning deactivated_at = now() as now`, [users.nurse]);
    assert.equal(u.now, true);
    const [back] = await run('admin', `update user_profiles set is_active = true, deactivated_at = null, deactivation_reason = null where user_id = $1 returning deactivated_at`, [users.nurse]);
    assert.equal(back.deactivated_at, null);
  });
});

test('staff waiting for approval read no schedule and register nobody', async () => {
  for (const table of ['service_schedules', 'schedule_slots', 'visit_purposes', 'priority_groups']) {
    assert.equal((await as('pending', `select 1 from ${table}`)).length, 0, table);
    assert.ok((await as('ana', `select 1 from ${table}`)).length > 0, table);
  }
  await assert.rejects(as('pending', `insert into patients (patient_no, account_user_id, first_name, last_name, birthdate, sex, barangay_psgc10, contact_number)
    values ('', auth.uid(), 'New', 'Sample', '1990-01-01', 'M', '0403412002', '09170000000')`), denied);
});

test('a pause starts and ends when it is saved', async () => {
  await day(async (run) => {
    const [p] = await run('nurse', `insert into station_pauses (station_id, reason, paused_at) values ('ST1', 'Lunch', '2020-01-01') returning id, paused_at = now() as now`);
    assert.equal(p.now, true);
    const resume = () => run('nurse', `update station_pauses set resumed_at = 'now' where id = $1`, [p.id]);
    await assert.rejects(run('nurse', `update station_pauses set reason = 'x' where id = $1`, [p.id]), denied);
    await resume();
    await assert.rejects(resume(), says('already over'));
  });
});

// Reports -----------------------------------------------------------------------------------------------
test('every staff member gets the same totals, without names; others get nothing', async () => {
  const ask = async (who) => (await as(who, 'select report_visits(private.rhu_today(), private.rhu_today()) as r'))[0].r;
  const all = await ask('admin');
  assert.equal(all.length, 3);
  for (const who of ['desk', 'nurse', 'doctor', 'otherNurse', 'movedNurse']) assert.deepEqual(await ask(who), all, who);
  for (const who of ['ana', 'pending', 'rejected', 'offStaff']) assert.deepEqual(await ask(who), [], who);
  await assert.rejects(as('anon', 'select report_visits(current_date, current_date)'), denied);
  await assert.rejects(as('anon', 'select report_no_shows(current_date, current_date)'), denied);
  assert.deepEqual(Object.keys(all[0]).sort(), ['arrived_at', 'booked', 'date', 'emergency', 'outage', 'service', 'service_id', 'status', 'steps', 'total']);
  assert.deepEqual(Object.keys(all[0].steps[0]).sort(), ['service', 'station', 'status', 'wait']);
  assert.deepEqual(all[0].steps.map((s) => s.station), ['ST1'], 'stations not reached yet are left out');
  await day(async (run) => {
    await run('owner', `update appointments set status = 'no_show' where id = $1`, [appointments.ben]);
    for (const who of ['desk', 'nurse', 'otherNurse']) assert.equal((await run(who, 'select report_no_shows(private.rhu_today(), private.rhu_today() + 1)::int n'))[0].n, 1, who);
    assert.equal((await run('ana', 'select report_no_shows(private.rhu_today(), private.rhu_today() + 1)::int n'))[0].n, 0);
  });
});

test('the minutes of a report are the real ones', async () => {
  await day(async (run) => {
    await run('owner', 'set local session_replication_role = replica');
    await run('owner', `update visits set status = 'completed', arrived_at = now() - interval '60 minutes', completed_at = now() where id = $1`, [visits.ana]);
    await run('owner', `update queue_entries set status = 'completed', original_queued_at = now() - interval '60 minutes', called_at = now() - interval '45 minutes',
      service_started_at = now() - interval '40 minutes', completed_at = now() - interval '30 minutes' where visit_id = $1 and station_id = 'ST1'`, [visits.ana]);
    await run('owner', 'set local session_replication_role = origin');
    const [{ r }] = await run('desk', 'select report_visits(private.rhu_today(), private.rhu_today()) as r');
    const v = r.find((x) => x.status === 'completed');
    assert.equal(v.total, 60);
    assert.deepEqual(v.steps, [{ station: 'ST1', status: 'completed', wait: 15, service: 10 }]);
  });
});

test('the barangay map counts a linked person once', async () => {
  await day(async (run) => {
    const total = async () => (await run('desk', `select sum(patients)::int n from barangay_service_counts(private.rhu_today(), private.rhu_today()) where service_id = 'S01'`))[0].n;
    assert.equal(await total(), 3);
    await link(run, patients.ben, patients.ana);
    assert.equal(await total(), 2);
  });
});

test('the dashboard of the simulated visits adds up', async () => {
  await day(async (run) => {
    const [d] = await run('owner', `insert into simulated_datasets (name, kind) values ('Small', 'visits') returning id`);
    const add = (no, date, type, service, arrival, st1, st3, total) => run('owner', `insert into simulated_visits (dataset_id, ticket_no, visit_date, weekday, booking_type, priority_group, sex,
      age_years, age_group, barangay_psgc10, barangay_name, service_id, service_name, needs_pharmacy, arrival, st1_wait_min, st1_start, st1_end, st3_wait_min, st3_start, st3_end, time_in_rhu_min)
      values ($1, $2, $3, 'Mon', $4, 'none', 'F', 30, '20-59', '0403412002', 'Zone 1', $5, $5, false, $6, $7, $8, $9, $10, $11, $12, $13)`,
      [d.id, no, date, type, service, arrival, ...(st1 ?? [null, null, null]), ...(st3 ?? [null, null, null]), total]);
    await add('1', '2026-01-05', 'Walk-in', 'S01', '08:10', [10, '08:20', '08:25'], [20, '08:45', '08:55'], 45);
    await add('2', '2026-01-05', 'Online appointment', 'S02', '08:40', [5, '08:45', '08:48'], null, 8);
    await add('3', '2026-01-06', 'Walk-in', 'S01', '13:05', null, [0, '13:05', '13:20'], 15);
    const ask = async (service = null, station = null, from = '2026-01-01', to = '2026-12-31') =>
      (await run('nurse', 'select simulated_dashboard($1, $2, $3, $4, $5) as r', [d.id, from, to, service, station]))[0].r;
    assert.deepEqual(await ask(), {
      patients: 3, booked: 1, total: 22.67, wait: 8.75,
      stations: [['ST1', 2, 7.5, 4], ['ST3', 2, 10, 12.5]],
      days: [['2026-01-05', 2], ['2026-01-06', 1]], hours: [[8, 2], [13, 1]],
      by_service: [['S01', 2], ['S02', 1]], services: [['S01', 'S01'], ['S02', 'S02']],
    });
    const one = await ask('S01', 'ST1');
    assert.deepEqual([one.patients, one.wait, one.services.length], [1, 15, 2]);
    const none = await ask(null, null, '2025-01-01', '2025-12-31');
    assert.deepEqual([none.patients, none.total, none.wait, none.stations, none.days], [0, null, null, [], []]);
    assert.equal((await run('ana', 'select simulated_dashboard($1, $2, $3) as r', [d.id, '2026-01-01', '2026-12-31']))[0].r.patients, 0, 'staff only');
  });
});

test('a booking still works for a patient whose family has a linked record', async () => {
  await day(async (run) => {
    await link(run, patients.ben, patients.walk);
    await run('ben', `update appointments set status = 'cancelled' where id = $1`, [appointments.ben]);
    const [a] = await run('ben', `insert into appointments (patient_id, service_id, slot_id, appointment_date, purpose_code)
      values ($1, 'S01', $2, private.rhu_today() + 1, 'checkup') returning status`, [patients.walk, slot]);
    assert.equal(a.status, 'booked');
  });
});

// Trend reviews --------------------------------------------------------------------------------------
test('health staff and admin review a possible trend; it is stamped, audited and cannot be edited', async () => {
  await day(async (run) => {
    const dataset = (await run('owner', `select id from simulated_datasets limit 1`))[0].id;
    const add = (who, note = 'Looks like the usual rainy-season rise.') => run(who, `insert into prediction_reviews
      (dataset_id, barangay, category, method, possible_increase, note, recorded_by)
      values ($1, null, 'Dengue', 'Moving average', true, $2, $3) returning id, recorded_by`, [dataset, note, users.ana]);

    const [row] = await add('nurse');
    assert.equal(row.recorded_by, users.nurse, 'the signed-in user is stamped, not the one in the form');
    await add('admin');
    for (const who of ['desk', 'ana', 'anon']) await assert.rejects(add(who), denied);

    await assert.rejects(add('nurse', ' a '), (e) => e.code === '23514');
    await assert.rejects(add('nurse', 'x'.repeat(501)), (e) => e.code === '23514');

    // Append only: nobody can edit or delete a review, not even an admin.
    await assert.rejects(run('admin', `update prediction_reviews set note = 'Changed'`), denied);
    await assert.rejects(run('admin', 'delete from prediction_reviews'), denied);

    // Health staff and admin read them; the front desk and patients do not.
    assert.equal((await run('doctor', 'select id from prediction_reviews')).length, 2);
    assert.equal((await run('admin', 'select id from prediction_reviews')).length, 2);
    for (const who of ['desk', 'ana']) assert.equal((await run(who, 'select id from prediction_reviews')).length, 0, who);
  });
});

test('a trend review is written to the audit log', async () => {
  await day(async (run) => {
    const dataset = (await run('owner', `select id from simulated_datasets limit 1`))[0].id;
    await run('nurse', `insert into prediction_reviews (dataset_id, category, method, possible_increase, note)
      values ($1, 'Dengue', 'Moving average', false, 'No action needed.')`, [dataset]);
    const log = await run('admin', `select action, actor_role, is_clinical from audit_logs where table_name = 'prediction_reviews'`);
    assert.deepEqual(log, [{ action: 'insert', actor_role: 'health_staff', is_clinical: false }]);
  });
});

// Sex and age filter -------------------------------------------------------------------------------------
test('the reports filter by sex and age group in the database, and a small count stays hidden after filtering', async () => {
  await day(async (run) => {
    const visitsOf = async (sex, age) => (await run('nurse', 'select report_visits(private.rhu_today(), private.rhu_today(), $1, $2) as r', [sex, age]))[0].r.length;
    const cells = (sex, age) => run('desk', `select patients::int n, is_suppressed from barangay_service_counts(private.rhu_today(), private.rhu_today(), $1, $2) where service_id = 'S01'`, [sex, age]);

    // Ana, Ben and Olive are all women born 1990, 1985 and 1980.
    assert.equal(await visitsOf(null, null), 3);
    assert.equal(await visitsOf('F', null), 3);
    assert.equal(await visitsOf('M', null), 0);
    assert.equal(await visitsOf(null, '20-59'), 3);
    assert.equal(await visitsOf(null, '60+'), 0);

    await run('owner', `update patients set sex = 'M', birthdate = '1950-01-01' where id = $1`, [patients.ben]);
    assert.equal(await visitsOf('M', null), 1);
    assert.equal(await visitsOf('F', null), 2);
    assert.equal(await visitsOf(null, '60+'), 1);
    assert.equal(await visitsOf('M', '60+'), 1);
    assert.equal(await visitsOf('F', '60+'), 0);
    assert.equal(await visitsOf(null, '20-59'), 2);

    // The map counts after filtering; below the threshold the number is hidden, not shown as 1.
    await run('owner', `update system_settings set setting_value = '2'::jsonb where setting_key = 'small_count_threshold'`);
    assert.deepEqual(await cells(null, null), [{ n: 3, is_suppressed: false }]);
    assert.deepEqual(await cells('M', null), [{ n: null, is_suppressed: true }]);
    assert.deepEqual(await cells('F', null), [{ n: 2, is_suppressed: false }]);
    assert.deepEqual(await cells('M', '5-9'), []);

    // The dashboard follows the same limit: a filtered group below it is not sent; everyone always is.
    assert.equal(await visitsOf(null, null), 3);
    assert.equal(await visitsOf('F', null), 2);
    assert.equal(await visitsOf('M', null), 0, 'one man is below the limit of 2');
    assert.equal(await visitsOf(null, '60+'), 0);

    // The age is the age on the day of the visit, in the five bands of the simulated datasets.
    const band = async (birth) => (await run('owner', `select private.age_group_of($1::date, '2026-06-15') b`, [birth]))[0].b;
    assert.deepEqual([await band('2026-06-15'), await band('2022-06-16'), await band('2021-06-15'), await band('2016-06-16'), await band('2016-06-15'),
      await band('2006-06-16'), await band('2006-06-15'), await band('1966-06-16'), await band('1966-06-15'), await band('1900-01-01')],
      ['0-4', '0-4', '5-9', '5-9', '10-19', '10-19', '20-59', '20-59', '60+', '60+']);

    // Nothing else changes in what is sent, and a wrong value is refused instead of showing everyone.
    await assert.rejects(visitsOf('X', null), says('Unknown sex filter'));
    await assert.rejects(visitsOf(null, 'old'), says('Unknown age group'));
    assert.deepEqual(Object.keys((await run('nurse', `select report_visits(private.rhu_today(), private.rhu_today(), 'F', null) as r`))[0].r[0]).sort(),
      ['arrived_at', 'booked', 'date', 'emergency', 'outage', 'service', 'service_id', 'status', 'steps', 'total']);
  });
});

test('patients and people not logged in cannot use the filtered reports', async () => {
  for (const who of ['ana', 'pending', 'rejected']) {
    assert.deepEqual((await as(who, `select report_visits(private.rhu_today(), private.rhu_today(), 'F', '20-59') as r`))[0].r, [], who);
    assert.equal((await as(who, `select count(*)::int n from barangay_service_counts(private.rhu_today(), private.rhu_today(), 'F', '20-59')`))[0].n, 0, who);
  }
  await assert.rejects(as('anon', `select report_visits(current_date, current_date, 'F', null)`), denied);
  await assert.rejects(as('anon', `select * from barangay_service_counts(current_date, current_date, null, '60+')`), denied);
});

test('the simulated dashboard and map filter by sex and age group too', async () => {
  await day(async (run) => {
    const [d] = await run('owner', `insert into simulated_datasets (name, kind) values ('Filter', 'visits') returning id`);
    const add = (no, sex, age, group) => run('owner', `insert into simulated_visits (dataset_id, ticket_no, visit_date, weekday, booking_type, priority_group, sex,
      age_years, age_group, barangay_psgc10, barangay_name, service_id, service_name, needs_pharmacy, arrival)
      values ($1, $2, '2026-01-05', 'Mon', 'Walk-in', 'none', $3, $4, $5, '0403412002', 'Zone 1', 'S01', 'S01', false, '08:00')`, [d.id, no, sex, age, group]);
    await add('A1', 'F', 30, '20-59');
    await add('A2', 'M', 70, '60+');
    await add('A3', 'M', 3, '0-4');
    const dash = async (sex, age) => (await run('nurse', `select simulated_dashboard($1, '2026-01-01', '2026-12-31', null, null, $2, $3) as r`, [d.id, sex, age]))[0].r.patients;
    const map = async (sex, age) => (await run('nurse', `select simulated_barangay_counts($1, '2026-01-01', '2026-12-31', $2, $3) as r`, [d.id, sex, age]))[0].r;
    assert.deepEqual([await dash(null, null), await dash('M', null), await dash(null, '60+'), await dash('M', '0-4'), await dash('F', '60+')], [3, 2, 1, 1, 0]);
    assert.deepEqual(await map(null, null), [['0403412002', 'S01', 3]]);
    assert.deepEqual(await map('M', null), [['0403412002', 'S01', 2]]);
    assert.deepEqual(await map('F', '0-4'), []);
  });
});

test('a trend review of the pilot records has no dataset, and is still stamped and audited', async () => {
  await day(async (run) => {
    const [row] = await run('doctor', `insert into prediction_reviews (dataset_id, category, method, possible_increase, note)
      values (null, 'Hypertension', 'Linear regression', true, 'Checked with the health officer.') returning id, dataset_id, recorded_by`);
    assert.equal(row.dataset_id, null);
    assert.equal(row.recorded_by, users.doctor);
    const mine = await run('doctor', 'select id from prediction_reviews where dataset_id is null');
    assert.equal(mine.length, 1);
    const log = await run('admin', `select action from audit_logs where table_name = 'prediction_reviews'`);
    assert.deepEqual(log, [{ action: 'insert' }]);
    await assert.rejects(run('desk', `insert into prediction_reviews (dataset_id, category, method, possible_increase, note)
      values (null, 'Hypertension', 'Linear regression', true, 'Not allowed')`), denied);
  });
});

// Leading diagnoses and data quality ---------------------------------------------------------------------
test('diagnosis counts: health staff and admin only, filtered before counting, small cells hidden', async () => {
  await day(async (run) => {
    const cells = (who, sex = null, age = null) => run(who, `select sex, age_group, cases::int n, is_suppressed from diagnosis_counts(private.rhu_today(), private.rhu_today(), $1, $2)`, [sex, age]);
    await run('owner', `update system_settings set setting_value = '0'::jsonb where setting_key = 'small_count_threshold'`);

    // Ana (a woman born 1990) has the one diagnosis of the made-up day.
    for (const who of ['nurse', 'doctor', 'admin']) assert.deepEqual(await cells(who), [{ sex: 'F', age_group: '20-59', n: 1, is_suppressed: false }], who);
    for (const who of ['desk', 'ana', 'pending']) assert.deepEqual(await cells(who), [], `${who} sees no diagnosis`);

    assert.deepEqual(await cells('nurse', 'M'), []);
    assert.deepEqual(await cells('nurse', 'F', '60+'), []);
    assert.equal((await cells('nurse', 'F', '20-59')).length, 1);
    await assert.rejects(cells('nurse', 'X'), says('Unknown sex filter'));

    await run('owner', `update system_settings set setting_value = '2'::jsonb where setting_key = 'small_count_threshold'`);
    assert.deepEqual(await cells('nurse'), [{ sex: 'F', age_group: '20-59', n: null, is_suppressed: true }], 'one case is below the limit of 2');

    // A cancelled visit and a diagnosis that is not the primary one are not counted.
    await run('owner', `update system_settings set setting_value = '0'::jsonb where setting_key = 'small_count_threshold'`);
    await run('owner', `update consultation_diagnoses set is_primary = false, correction_reason = 'test'`);
    assert.deepEqual(await cells('nurse'), []);
  });
});

test('simulated diagnosis counts follow the same filters, for staff only', async () => {
  await day(async (run) => {
    const [d] = await run('owner', `insert into simulated_datasets (name, kind) values ('Dx', 'visits') returning id`);
    const [m] = await run('owner', `select min(morbidity_id) id from ref_morbidity_fhsis42`);
    const add = (no, sex, age, group, morbidity) => run('owner', `insert into simulated_visits (dataset_id, ticket_no, visit_date, weekday, booking_type, priority_group, sex,
      age_years, age_group, barangay_psgc10, barangay_name, service_id, service_name, needs_pharmacy, arrival, morbidity_id)
      values ($1, $2, '2026-01-05', 'Mon', 'Walk-in', 'none', $3, $4, $5, '0403412002', 'Zone 1', 'S01', 'S01', false, '08:00', $6)`, [d.id, no, sex, age, group, morbidity]);
    await add('D1', 'F', 30, '20-59', m.id);
    await add('D2', 'M', 70, '60+', m.id);
    await add('D3', 'M', 71, '60+', m.id);
    await add('D4', 'M', 5, '5-9', null);
    const ask = async (who, sex = null, age = null) => (await run(who, `select simulated_diagnosis_counts($1, '2026-01-01', '2026-12-31', $2, $3) as r`, [d.id, sex, age]))[0].r;
    assert.deepEqual(await ask('nurse'), [[m.id, 'F', '20-59', 1], [m.id, 'M', '60+', 2]], 'a visit without a category is not counted');
    assert.deepEqual(await ask('nurse', 'M'), [[m.id, 'M', '60+', 2]]);
    assert.deepEqual(await ask('nurse', null, '20-59'), [[m.id, 'F', '20-59', 1]]);
    assert.deepEqual(await ask('ana'), [], 'a patient sees nothing');
  });
});

test('data quality: totals for staff, diagnosis items only for health staff and admin', async () => {
  await day(async (run) => {
    const ask = async (who) => (await run(who, 'select report_data_quality(private.rhu_today(), private.rhu_today()) as r'))[0].r;
    const nurse = await ask('nurse');
    assert.deepEqual(Object.keys(nurse).sort(), ['consultations', 'consultations_without_diagnosis', 'no_barangay', 'steps_missing_times', 'visits']);
    assert.equal(nurse.visits, 3);
    assert.equal(nurse.consultations, 1);
    assert.equal(nurse.consultations_without_diagnosis, 0);
    assert.deepEqual(await ask('admin'), nurse);

    const desk = await ask('desk');
    assert.equal(desk.visits, 3);
    assert.equal(desk.consultations, null, 'the front desk does not see diagnosis items');
    assert.equal(desk.consultations_without_diagnosis, null);

    assert.equal(await ask('ana'), null, 'a patient gets nothing');

    // A visit without a barangay, a consultation without a diagnosis, a finished step without times.
    await run('owner', `update visits set barangay_psgc10 = null where id = $1`, [visits.ben]);
    await run('owner', `delete from consultation_diagnoses`);
    await run('owner', 'set local session_replication_role = replica');
    await run('owner', `update queue_entries set status = 'completed', original_queued_at = now(), called_at = null where visit_id = $1 and station_id = 'ST1'`, [visits.ben]);
    await run('owner', 'set local session_replication_role = origin');
    const after = await ask('nurse');
    assert.equal(after.no_barangay, 1);
    assert.equal(after.consultations_without_diagnosis, 1);
    assert.equal(after.steps_missing_times, 1);
  });
});

test('someone not logged in cannot call the new reports', async () => {
  await assert.rejects(as('anon', `select * from diagnosis_counts(current_date, current_date)`), denied);
  await assert.rejects(as('anon', `select report_data_quality(current_date, current_date)`), denied);
  await assert.rejects(as('anon', `select simulated_diagnosis_counts(1, current_date, current_date)`), denied);
});
