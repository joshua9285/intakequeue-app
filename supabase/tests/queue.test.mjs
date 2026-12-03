// A day at the RHU, through the same functions the screens call. Run with: npm test (in supabase/tests).
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { appointments, day, patients, slot, visits } from './setup.mjs';

const call = async (run, who, station) => (await run(who, 'select * from call_next_patient($1)', [station]))[0];
const serve = async (run, who, station) => {
  const e = await call(run, who, station);
  await run(who, 'select * from start_service($1)', [e.id]);
  return (await run(who, 'select * from complete_step($1)', [e.id]))[0];
};
const walkIn = async (run, patient, service = 'S01', priority = null) =>
  (await run('desk', 'select * from register_walk_in($1, $2, $3)', [patient, service, priority]))[0];
const step = async (run, visit, station) =>
  (await run('owner', 'select * from queue_entries where visit_id = $1 and station_id = $2 order by id desc limit 1', [visit, station]))[0];
const says = (message) => (e) => e.message.includes(message) || assert.fail(`expected "${message}" but got "${e.message}"`);

/** Only [keep] are in line today. */
const alone = (run) => run('owner', `update visits set status = 'cancelled' where id = any($1)`, [Object.values(visits)]);

test('a walk-in goes through the four stations with one number, and the visit is completed', async () => {
  await day(async (run) => {
    await alone(run);
    const visit = await walkIn(run, patients.walk);
    assert.match(visit.queue_label, /^A-\d{3}$/);
    await serve(run, 'nurse', 'ST1');
    await serve(run, 'desk', 'ST2');
    const e = await call(run, 'doctor', 'ST3');
    await run('doctor', 'select * from start_service($1)', [e.id]);
    // General consultation needs the diagnosis category before the patient can move on.
    await assert.rejects(run('doctor', 'select * from complete_step($1)', [e.id]), says('Record the diagnosis category first'));
    const [c] = await run('doctor', 'insert into consultations (visit_id) values ($1) returning id', [visit.id]);
    await run('doctor', `insert into consultation_diagnoses (consultation_id, morbidity_id, is_primary)
      select $1, (select min(morbidity_id) from ref_morbidity_fhsis42), true`, [c.id]);
    await run('doctor', 'select * from complete_step($1)', [e.id]);
    const done = await serve(run, 'desk', 'ST4');
    assert.equal(done.status, 'completed');
    assert.equal(done.queue_label, visit.queue_label);
    const times = await run('owner', `select 1 from queue_entries where visit_id = $1 and (queued_at is null or called_at is null
      or service_started_at is null or completed_at is null)`, [visit.id]);
    assert.equal(times.length, 0, 'every step has its own times');
  });
});

test('the pharmacy is left out when no medicine is prescribed', async () => {
  await day(async (run) => {
    await alone(run);
    const visit = await walkIn(run, patients.walk);
    await serve(run, 'nurse', 'ST1');
    await serve(run, 'desk', 'ST2');
    const [c] = await run('doctor', 'insert into consultations (visit_id, medicine_prescribed) values ($1, false) returning id', [visit.id]);
    await run('doctor', `insert into consultation_diagnoses (consultation_id, morbidity_id, is_primary)
      select $1, (select min(morbidity_id) from ref_morbidity_fhsis42), true`, [c.id]);
    assert.equal((await serve(run, 'doctor', 'ST3')).status, 'completed');
    assert.equal((await step(run, visit.id, 'ST4')).status, 'not_needed');
  });
});

test('a booking is checked in with the number given when it was booked', async () => {
  await day(async (run) => {
    const [a] = await run('ana', `insert into appointments (patient_id, service_id, slot_id, appointment_date, purpose_code)
      values ($1, 'S01', $2, private.rhu_today() + 1, 'checkup') returning *`, [patients.child, slot]);
    await assert.rejects(run('desk', 'select * from check_in_appointment($1)', [a.id]), says('not for today'));
    // Its day comes.
    await run('owner', `set local session_replication_role = replica`);
    await run('owner', `update appointments set appointment_date = private.rhu_today(), booked_turn_at = now(), expected_at = now(),
      queue_number = 900, queue_label = 'A-900' where id = $1`, [a.id]);
    await run('owner', `set local session_replication_role = origin`);
    await assert.rejects(run('ana', 'select * from check_in_appointment($1)', [a.id]), says('Front desk or admin only'));
    const [visit] = await run('desk', 'select * from check_in_appointment($1)', [a.id]);
    assert.equal(visit.queue_label, 'A-900');
    assert.equal(visit.visit_source, 'online_appointment');
    await assert.rejects(run('desk', 'select * from check_in_appointment($1)', [a.id]), says('no longer booked'));
    assert.ok((await run('ana', 'select * from my_queue_status')).some((r) => r.queue_label === 'A-900'));
    assert.ok((await run('ana', 'select * from my_queue_estimates()')).some((r) => r.queue_label === 'A-900'));
  });
});

test('priority is called first, then the order of arrival', async () => {
  await day(async (run) => {
    const visit = await walkIn(run, patients.walk, 'S01', 'senior');
    assert.equal(visit.is_priority, true);
    assert.equal(Number((await call(run, 'nurse', 'ST1')).visit_id), Number(visit.id));
    assert.equal(Number((await call(run, 'nurse', 'ST1')).visit_id), Number(visits.ana));
  });
});

test('recall has a limit; a skipped patient can come back to the same place', async () => {
  await day(async (run) => {
    const e = await call(run, 'nurse', 'ST1');
    for (let i = 0; i < 3; i++) await run('nurse', 'select * from recall_patient($1)', [e.id]);
    await assert.rejects(run('nurse', 'select * from recall_patient($1)', [e.id]), says('Recall limit reached'));
    await run('nurse', 'select * from skip_patient($1)', [e.id]);
    await assert.rejects(run('nurse', 'select * from requeue_patient($1, true, $2)', [e.id, ' ']), says('reason is required'));
    await run('nurse', 'select * from requeue_patient($1, true, $2)', [e.id, 'Came back']);
    assert.equal(Number((await call(run, 'nurse', 'ST1')).id), Number(e.id));
  });
});

test('a transfer keeps the number, and a wrong one can be undone with a reason', async () => {
  await day(async (run) => {
    const e = await call(run, 'nurse', 'ST1');
    const [moved] = await run('nurse', 'select * from transfer_patient($1, $2, $3)', [e.id, 'ST3', 'Wrong station']);
    assert.equal(Number(moved.visit_id), Number(e.visit_id));
    assert.equal((await step(run, e.visit_id, 'ST3')).status, 'waiting');
    await run('nurse', 'select * from reopen_step($1, $2)', [e.id, 'Not the wrong station']);
    assert.equal((await step(run, e.visit_id, 'ST1')).status, 'waiting');
    const open = await run('owner', `select 1 from queue_entries where visit_id = $1 and status in ('waiting', 'called', 'in_service')`, [e.visit_id]);
    assert.equal(open.length, 1, 'one place in line at a time');
  });
});

test('after a wrong transfer is undone, the patient still goes to every station of the route', async () => {
  await day(async (run) => {
    await alone(run);
    const visit = await walkIn(run, patients.walk);
    const e = await call(run, 'nurse', 'ST1');
    await run('nurse', 'select * from transfer_patient($1, $2, $3)', [e.id, 'ST3', 'Wrong station']);
    await run('nurse', 'select * from reopen_step($1, $2)', [e.id, 'Not the wrong station']);
    assert.equal((await step(run, visit.id, 'ST3')).status, 'pending');
    await serve(run, 'nurse', 'ST1');
    await serve(run, 'desk', 'ST2');
    assert.equal((await step(run, visit.id, 'ST3')).status, 'waiting');
  });
});

test('a transfer to a station outside the route leaves nothing behind when undone', async () => {
  await day(async (run) => {
    const e = await call(run, 'nurse', 'ST1');
    await run('nurse', 'select * from transfer_patient($1, $2, $3)', [e.id, 'ST9', 'Wrong station']);
    await run('nurse', 'select * from reopen_step($1, $2)', [e.id, 'Not the wrong station']);
    assert.equal((await step(run, e.visit_id, 'ST9')).status, 'cancelled');
  });
});

test('a completed step can be undone until the next station calls', async () => {
  await day(async (run) => {
    await alone(run);
    const visit = await walkIn(run, patients.walk);
    const e = await call(run, 'nurse', 'ST1');
    await run('nurse', 'select * from start_service($1)', [e.id]);
    await run('nurse', 'select * from complete_step($1)', [e.id]);
    await run('nurse', 'select * from reopen_step($1, $2)', [e.id, 'Not finished']);
    assert.equal((await step(run, visit.id, 'ST2')).status, 'pending');
    await serve(run, 'nurse', 'ST1');
    await call(run, 'desk', 'ST2');
    await assert.rejects(run('nurse', 'select * from reopen_step($1, $2)', [e.id, 'Not finished']), says('already called'));
  });
});

test('a paused station and a stopped queue call nobody; waiting patients can be moved', async () => {
  await day(async (run) => {
    await run('nurse', `insert into station_pauses (station_id, reason) values ('ST1', 'Lunch')`);
    await assert.rejects(call(run, 'nurse', 'ST1'), says('paused'));
    await run('nurse', `update station_pauses set resumed_at = 'now' where station_id = 'ST1'`);
    const [d] = await run('nurse', `select * from start_disruption('power_outage', 'No power', 'ST1', null, true)`);
    await assert.rejects(call(run, 'nurse', 'ST1'), says('Calling is stopped'));
    await run('nurse', 'select * from update_disruption($1)', [d.id]);
    assert.equal((await run('desk', `select move_waiting_patients('ST1', 'ST2', 'ST1 is closed') n`))[0].n, 3);
    assert.equal(await call(run, 'nurse', 'ST1'), undefined);
    assert.equal(Number((await call(run, 'desk', 'ST2')).visit_id), Number(visits.ana));
  });
});

test('an emergency needs no number and delays the line until it is closed', async () => {
  await day(async (run) => {
    const [v] = await run('desk', 'select * from record_emergency($1, $2, $3, 20)', [patients.walk, 'S01', 'ST3']);
    assert.equal(v.queue_label, null);
    assert.equal((await run('owner', 'select 1 from service_disruptions where visit_id = $1 and ended_at is null', [v.id])).length, 1);
    await run('desk', `select * from close_visit($1, 'completed', 'Brought to the hospital')`, [v.id]);
    assert.equal((await run('owner', 'select 1 from service_disruptions where visit_id = $1 and ended_at is null', [v.id])).length, 0);
  });
});

test('a paper visit from an outage is added without a queue number', async () => {
  await day(async (run) => {
    const [o] = await run('desk', `insert into system_outages (started_at, ended_at) values (now() - interval '2 hours', now() - interval '1 hour') returning id`);
    const [v] = await run('desk', `select * from encode_outage_visit($1, 'S01', $2, private.rhu_today(), '12', now() - interval '90 minutes', now() - interval '70 minutes')`, [patients.walk, o.id]);
    assert.equal(v.status, 'completed');
    assert.equal(v.paper_queue_no, '12');
    assert.equal(v.queue_label, null);
  });
});

test('closing the day waits for the patient being served, then leaves nobody in line', async () => {
  await day(async (run) => {
    const e = await call(run, 'nurse', 'ST1');
    await run('nurse', 'select * from start_service($1)', [e.id]);
    await assert.rejects(run('desk', 'select close_day()'), says('still being served'));
    await run('nurse', 'select * from complete_step($1)', [e.id]);
    assert.equal((await run('desk', 'select close_day() n'))[0].n, 3);
    assert.equal((await run('owner', `select 1 from public_queue_board`)).length, 0);
    assert.equal((await run('owner', `select 1 from visits where status = 'active'`)).length, 0);
  });
});

test('a registered twin is flagged, and the admin can link it', async () => {
  await day(async (run) => {
    const [twin] = await run('desk', `insert into patients (first_name, last_name, birthdate, sex, barangay_psgc10, contact_number)
      select first_name, last_name, birthdate, sex, barangay_psgc10, contact_number from patients where id = $1 returning id`, [patients.walk]);
    const flags = await run('admin', `select id from patient_duplicate_flags where $1 in (patient_id, possible_match_id)`, [twin.id]);
    assert.equal(flags.length, 1);
    await run('admin', 'update patients set merged_into_patient_id = $1 where id = $2', [patients.walk, twin.id]);
    await run('admin', `update patient_duplicate_flags set status = 'linked', reviewed_at = now() where id = $1`, [flags[0].id]);
    await assert.rejects(walkIn(run, twin.id), says('not found or archived'));
  });
});

test('three records of one person end under one record, and no pair is left in the list', async () => {
  await day(async (run) => {
    const copy = async () => (await run('desk', `insert into patients (first_name, last_name, birthdate, sex, barangay_psgc10, contact_number)
      select first_name, last_name, birthdate, sex, barangay_psgc10, contact_number from patients where id = $1 returning id`, [patients.walk]))[0].id;
    const second = await copy(), third = await copy();
    const link = (id, into) => run('admin', 'update patients set merged_into_patient_id = $2 where id = $1', [id, into]);
    const keptFor = async (id) => Number((await run('owner', 'select merged_into_patient_id m from patients where id = $1', [id]))[0].m);
    const open = () => run('admin', `select 1 from patient_duplicate_flags where status = 'open' and (patient_id = any($1) or possible_match_id = any($1))`, [[second, third]]);
    assert.equal((await open()).length, 3);
    await link(second, patients.walk);
    assert.equal((await open()).length, 2);
    await assert.rejects(link(patients.walk, second), says('already linked'), 'no circle');
    await assert.rejects(link(second, third), says('already linked to another record'));
    await link(third, second);
    assert.equal(await keptFor(third), Number(patients.walk), 'goes to the record that is kept');
    assert.equal((await open()).length, 0);
    await link(third, second);
    assert.equal(await keptFor(third), Number(patients.walk), 'linking again changes nothing');
    const [note] = await run('admin', `select count(*)::int n from patient_duplicate_flags where status = 'linked' and reviewed_by is not null and reviewed_at is not null and (patient_id = any($1) or possible_match_id = any($1))`, [[second, third]]);
    assert.equal(note.n, 3);
  });
});

test('when the kept record is linked to another, the records under it follow', async () => {
  await day(async (run) => {
    const copy = async () => (await run('desk', `insert into patients (first_name, last_name, birthdate, sex, barangay_psgc10, contact_number)
      select first_name, last_name, birthdate, sex, barangay_psgc10, contact_number from patients where id = $1 returning id`, [patients.walk]))[0].id;
    const second = await copy(), third = await copy();
    await run('admin', 'update patients set merged_into_patient_id = $2 where id = $1', [third, second]);
    await run('admin', 'update patients set merged_into_patient_id = $2 where id = $1', [second, patients.walk]);
    const [r] = await run('owner', 'select merged_into_patient_id m from patients where id = $1', [third]);
    assert.equal(Number(r.m), Number(patients.walk));
    assert.equal((await run('admin', `select 1 from patient_duplicate_flags where status = 'open' and (patient_id = $1 or possible_match_id = $1)`, [third])).length, 0);
  });
});

test('the queue history keeps a reason only with the event it was given for', async () => {
  await day(async (run) => {
    const e = await call(run, 'nurse', 'ST1');
    for (let i = 0; i < 2; i++) {
      await run('nurse', 'select * from skip_patient($1)', [e.id]);
      await run('nurse', 'select * from requeue_patient($1, true, $2)', [e.id, 'Came back']);
      await call(run, 'nurse', 'ST1');
    }
    const events = await run('owner', 'select event_type, reason from queue_events where queue_entry_id = $1 order by id', [e.id]);
    assert.deepEqual(events.filter((x) => x.reason).map((x) => [x.event_type, x.reason]), [['requeue', 'Came back'], ['requeue', 'Came back']]);
    assert.equal(events.filter((x) => x.event_type === 'call').length, 3);
  });
});

test('erasing a record: the identity comes first, then the name is gone and the counts stay', async () => {
  await day(async (run) => {
    await run('desk', `select * from close_visit($1, 'left', 'Went home')`, [visits.ben]);
    const [r] = await run('ben', `insert into data_privacy_requests (patient_id, request_type, requested_by, requested_by_name)
      values ($1, 'erase_data', auth.uid(), 'Sample') returning id`, [patients.ben]);
    await assert.rejects(run('admin', 'select complete_privacy_request($1)', [r.id]), says('Verify the identity first'));
    await run('admin', `update data_privacy_requests set status = 'identity_verified', identity_verified_by = auth.uid(), identity_verified_at = now() where id = $1`, [r.id]);
    await run('admin', 'select complete_privacy_request($1, $2)', [r.id, 'Done']);
    const [p] = await run('owner', 'select first_name, last_name, birthdate, anonymized_at from patients where id = $1', [patients.ben]);
    assert.deepEqual([p.first_name, p.last_name, p.birthdate], [null, null, null]);
    assert.ok(p.anonymized_at);
    const [v] = await run('owner', 'select barangay_psgc10, initial_service_id from visits where id = $1', [visits.ben]);
    assert.ok(v.barangay_psgc10 && v.initial_service_id);
    assert.equal((await run('owner', `select status from appointments where id = $1`, [appointments.ben]))[0].status, 'cancelled');
    assert.equal((await run('ben', 'select 1 from patients')).length, 0, 'the login is closed');
  });
});

test('people change their own username and mobile number; a taken one is refused', async () => {
  await day(async (run) => {
    await run('ana', `select update_my_login('ana.sample', '09171234567')`);
    const [u] = await run('ana', 'select username, mobile_number from user_profiles');
    assert.equal(u.username, 'ana.sample');
    await assert.rejects(run('ben', `select update_my_login('ANA.sample', null)`), (e) => e.code === '23505');
    await assert.rejects(run('desk', `select update_my_login('', null)`), says('Staff need a username'));
  });
});
