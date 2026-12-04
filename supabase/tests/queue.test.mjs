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
    const [v] = await run('desk', `select * from encode_outage_visit($1, 'S01', $2, ((now() - interval '90 minutes') at time zone 'Asia/Manila')::date, '12',
      now() - interval '90 minutes', now() - interval '70 minutes')`, [patients.walk, o.id]);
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

// Gaps found in the full check before the pilot (migrations 20261204…) ---------------------------------

/** The day of booking [id] comes: it is for now, with number A-900. */
const itsDayComes = async (run, id, number = 900) => {
  await run('owner', `set local session_replication_role = replica`);
  await run('owner', `update appointments set appointment_date = private.rhu_today(), booked_turn_at = now(), expected_at = now(),
    queue_number = $2::int, queue_label = 'A-' || $2::int where id = $1`, [id, number]);
  await run('owner', `set local session_replication_role = origin`);
};
/** Ana's child has a booking for now. */
const bookingForToday = async (run) => {
  const [a] = await run('ana', `insert into appointments (patient_id, service_id, slot_id, appointment_date, purpose_code)
    values ($1, 'S01', $2, private.rhu_today() + 1, 'checkup') returning id`, [patients.child, slot]);
  await itsDayComes(run, a.id);
  return a.id;
};
const booking = async (run, id) => (await run('owner', 'select * from appointments where id = $1', [id]))[0];
const twinOf = async (run, patient) => (await run('desk', `insert into patients (first_name, last_name, birthdate, sex, barangay_psgc10, contact_number)
  select first_name, last_name, birthdate, sex, barangay_psgc10, contact_number from patients where id = $1 returning id`, [patient]))[0].id;
const link = (run, id, into) => run('admin', 'update patients set merged_into_patient_id = $2 where id = $1', [id, into]);
const services = (run, visit) => run('owner', 'select service_id, status::text from visit_services where visit_id = $1 order by sequence', [visit]);
const diagnose = async (run, visit) => {
  const [c] = await run('doctor', 'insert into consultations (visit_id) values ($1) returning id', [visit]);
  await run('doctor', `insert into consultation_diagnoses (consultation_id, morbidity_id, is_primary)
    select $1, (select min(morbidity_id) from ref_morbidity_fhsis42), true`, [c.id]);
};
/** Moves everything of today to yesterday. */
const overnight = async (run) => {
  await run('owner', `set local session_replication_role = replica`);
  await run('owner', `update visits set visit_date = visit_date - 1, arrived_at = arrived_at - interval '1 day' where visit_date = private.rhu_today()`);
  await run('owner', `update appointments set appointment_date = appointment_date - 1 where appointment_date = private.rhu_today()`);
  await run('owner', `update service_disruptions set starts_at = starts_at - interval '1 day', expected_end_at = expected_end_at - interval '1 day' where ended_at is null`);
  await run('owner', `set local session_replication_role = origin`);
};

test('a patient who comes back the same day for the same service keeps the number', async () => {
  await day(async (run) => {
    await alone(run);
    const visit = await walkIn(run, patients.walk);
    await assert.rejects(walkIn(run, patients.walk), says(`already registered for this service today. Their queue number is ${visit.queue_label}`));
    await serve(run, 'nurse', 'ST1');
    await serve(run, 'desk', 'ST2');
    await diagnose(run, visit.id);
    await serve(run, 'doctor', 'ST3');
    assert.equal((await serve(run, 'desk', 'ST4')).status, 'completed');
    const again = await walkIn(run, patients.walk);
    assert.equal(again.queue_label, visit.queue_label);
    assert.equal(again.status, 'active');
    assert.ok(again.reopened_at);
    // Vital signs and the PhilHealth check are not repeated; the consultation is.
    assert.equal((await step(run, visit.id, 'ST1')).status, 'completed');
    assert.equal((await step(run, visit.id, 'ST3')).status, 'waiting');
    assert.deepEqual(await services(run, visit.id), [{ service_id: 'S01', status: 'requested' }]);
  });
});

test('who was consulted and left before the Pharmacy still availed the service; who left earlier did not', async () => {
  await day(async (run) => {
    await alone(run);
    const visit = await walkIn(run, patients.walk);
    await serve(run, 'nurse', 'ST1');
    await serve(run, 'desk', 'ST2');
    await run('desk', `select * from close_visit($1, 'left', 'Went home')`, [visit.id]);
    assert.deepEqual(await services(run, visit.id), [{ service_id: 'S01', status: 'cancelled' }]);
    await walkIn(run, patients.walk);
    await diagnose(run, visit.id);
    await serve(run, 'doctor', 'ST3');
    await run('desk', `select * from close_visit($1, 'left', 'Went home')`, [visit.id]);
    assert.deepEqual(await services(run, visit.id), [{ service_id: 'S01', status: 'completed' }]);
    const rows = await run('desk', `select sum(patients)::int n from barangay_service_counts(private.rhu_today(), private.rhu_today())`);
    assert.equal(rows[0].n, 1, 'counted on the barangay map');
  });
});

test('a step of a closed visit or of an earlier day is not put back in line', async () => {
  await day(async (run) => {
    await alone(run);
    const visit = await walkIn(run, patients.walk);
    const e = await call(run, 'nurse', 'ST1');
    await run('nurse', 'select * from start_service($1)', [e.id]);
    await run('nurse', 'select * from complete_step($1)', [e.id]);
    await run('desk', `select * from close_visit($1, 'left', 'Went home')`, [visit.id]);
    await assert.rejects(run('nurse', 'select * from reopen_step($1, $2)', [e.id, 'Not finished']), says('This visit is closed'));
    await walkIn(run, patients.walk);
    await overnight(run);
    await assert.rejects(run('admin', 'select * from reopen_step($1, $2)', [e.id, 'Not finished']), says('A visit of an earlier day'));
    const shown = await run('owner', 'select 1 from public_queue_board b join queue_entries q on q.id = b.queue_entry_id where q.visit_id = $1', [visit.id]);
    assert.equal(shown.length, 1, 'only the step still open');
  });
});

test('booking: only for the own family, and never under a linked or closed record', async () => {
  await day(async (run) => {
    const book = (who, patient) => run(who, `insert into appointments (patient_id, service_id, slot_id, appointment_date, purpose_code)
      values ($1, 'S01', $2, private.rhu_today() + 1, 'checkup') returning id`, [patient, slot]);
    await assert.rejects(book('ben', patients.ana), (e) => e.code === '42501' && e.message.includes('Book only for yourself'));
    await run('owner', `delete from patient_consents where patient_id = $1`, [patients.ana]);
    await assert.rejects(book('ben', patients.ana), (e) => e.code === '42501', 'the answer does not tell whether Ana gave consent');
    await link(run, patients.ben, patients.walk);
    await assert.rejects(book('desk', patients.ben), says('linked to another patient record'));
    await run('admin', 'update patients set archived_at = now() where id = $1', [patients.child]);
    await assert.rejects(book('desk', patients.child), says('This patient record is closed'));
  });
});

test('the app cannot change a booking by itself, except to move, cancel or open it again', async () => {
  await day(async (run) => {
    const a = appointments.ana;
    for (const change of [`status = 'checked_in'`, `status = 'no_show'`, `status = 'completed'`, `needs_reschedule = true`, `is_urgent = true`, `expected_at = now()`]) {
      await assert.rejects(run('desk', `update appointments set ${change} where id = $1`, [a]), (e) => e.code === '42501', change);
    }
    await run('desk', `update appointments set status = 'cancelled', cancellation_reason = 'Called the RHU' where id = $1`, [a]);
    await run('desk', `update appointments set status = 'booked' where id = $1`, [a]);
    assert.equal((await booking(run, a)).status, 'booked');
  });
});

test('a booking made under a linked record opens the visit of the kept record, and is completed with it', async () => {
  await day(async (run) => {
    await alone(run);
    const a = appointments.ben;
    await itsDayComes(run, a);
    await link(run, patients.ben, patients.walk);
    const [visit] = await run('desk', 'select * from check_in_appointment($1)', [a]);
    assert.equal(Number(visit.patient_id), Number(patients.walk));
    assert.equal(visit.queue_label, 'A-900');
    await serve(run, 'nurse', 'ST1');
    await serve(run, 'desk', 'ST2');
    await diagnose(run, visit.id);
    await serve(run, 'doctor', 'ST3');
    await serve(run, 'desk', 'ST4');
    assert.equal((await booking(run, a)).status, 'completed');
  });
});

test('a linked person has one visit a day, whichever record was used first', async () => {
  await day(async (run) => {
    await alone(run);
    const twin = await twinOf(run, patients.walk);
    await run('desk', `insert into patient_consents (patient_id, consent_type, is_granted, channel) values ($1, 'data_privacy', true, 'front_desk')`, [twin]);
    const first = await walkIn(run, twin);
    await link(run, twin, patients.walk);
    await assert.rejects(walkIn(run, patients.walk), says('already registered for this service today'));
    const visitsToday = await run('owner', `select id from visits where patient_id = any($1) and status <> 'cancelled' and visit_date = private.rhu_today()`, [[twin, patients.walk]]);
    assert.deepEqual(visitsToday.map((v) => Number(v.id)), [Number(first.id)]);
  });
});

test('the consent given under a linked record counts for the kept record', async () => {
  await day(async (run) => {
    await alone(run);
    const twin = await twinOf(run, patients.walk);
    await run('owner', 'delete from patient_consents where patient_id = $1', [patients.walk]);
    await assert.rejects(walkIn(run, patients.walk), says('Record the data privacy consent first'));
    await run('desk', `insert into patient_consents (patient_id, consent_type, is_granted, channel) values ($1, 'data_privacy', true, 'front_desk')`, [twin]);
    await link(run, twin, patients.walk);
    assert.match((await walkIn(run, patients.walk)).queue_label, /^A-/);
  });
});

test('a cancelled visit cancels its booking, which cannot be used twice', async () => {
  await day(async (run) => {
    const a = await bookingForToday(run);
    const [visit] = await run('desk', 'select * from check_in_appointment($1)', [a]);
    await run('desk', `select * from close_visit($1, 'cancelled', 'Wrong person')`, [visit.id]);
    assert.equal((await booking(run, a)).status, 'cancelled');
    await assert.rejects(run('desk', `update appointments set status = 'booked' where id = $1`, [a]), says('already used for a visit'));
  });
});

test('"Please reschedule" follows the schedule both ways', async () => {
  await day(async (run) => {
    const a = appointments.ana;
    const flag = async () => {
      const b = await booking(run, a);
      return b.needs_reschedule ? b.needs_reschedule_reason : null;
    };
    await run('admin', `insert into calendar_exceptions (exception_date, exception_type, reason) values (private.rhu_today() + 1, 'holiday', 'Town fiesta')`);
    assert.equal(await flag(), 'Town fiesta');
    await run('admin', `delete from calendar_exceptions where reason = 'Town fiesta'`);
    assert.equal(await flag(), null);
    await run('admin', `insert into slot_overrides (slot_id, slot_date, is_open, reason) values ($1, private.rhu_today() + 1, false, 'Doctor is away')`, [slot]);
    assert.equal(await flag(), 'Doctor is away');
    await run('admin', `update slot_overrides set is_open = true where slot_id = $1`, [slot]);
    assert.equal(await flag(), null);
    await run('admin', `update schedule_slots set is_active = false where id = $1`, [slot]);
    assert.equal(await flag(), 'Schedule changed by the RHU');
    await run('admin', `update schedule_slots set is_active = true where id = $1`, [slot]);
    assert.equal(await flag(), null);
    await run('admin', `update schedule_slots set starts_at = '08:30' where id = $1`, [slot]);
    assert.equal(await flag(), 'Schedule changed by the RHU');
    await run('admin', `update schedule_slots set starts_at = '08:00' where id = $1`, [slot]);
    await run('admin', `insert into rhu_hours (weekday, is_open) select extract(isodow from private.rhu_today() + 1), false`);
    assert.equal(await flag(), 'The RHU is closed on that day');
    await run('admin', `delete from rhu_hours`);
    assert.equal(await flag(), null);
    // Ana has the first place and Ben the second.
    await run('admin', `update schedule_slots set online_capacity = 1 where id = $1`, [slot]);
    assert.equal(await flag(), null);
    assert.equal((await booking(run, appointments.ben)).needs_reschedule_reason, 'Fewer places in that time slot');
    await run('admin', `update schedule_slots set online_capacity = 5 where id = $1`, [slot]);
    assert.equal((await booking(run, appointments.ben)).needs_reschedule, false);
  });
});

test('no walk-ins on a weekday the RHU is closed', async () => {
  await day(async (run) => {
    await run('admin', `insert into rhu_hours (weekday, is_open) select extract(isodow from private.rhu_today()), false`);
    await assert.rejects(walkIn(run, patients.walk), says('The RHU is closed today'));
  });
});

test('a number setting takes whole numbers only, and a wrong one never stops the desk', async () => {
  await day(async (run) => {
    const set = (value) => run('admin', `update system_settings set setting_value = $1::jsonb where setting_key = 'booking_window_days'`, [value]);
    await assert.rejects(set('30.5'), (e) => e.code === '23514');
    await assert.rejects(set('-1'), (e) => e.code === '23514');
    await set('45');
    await set('"soon"');
    await run('ana', `insert into appointments (patient_id, service_id, slot_id, appointment_date, purpose_code)
      values ($1, 'S01', $2, private.rhu_today() + 1, 'checkup')`, [patients.child, slot]);
  });
});

test('an emergency: an open record, a real arrival time, and the health staff of its stations can record it', async () => {
  await day(async (run) => {
    const emergency = (patient, arrived = 'now()') => run('desk', `select * from record_emergency($1, 'S01', 'ST3', 20, ${arrived})`, [patient]);
    await assert.rejects(emergency(patients.walk, `now() + interval '5 minutes'`), says('The arrival time must be earlier today'));
    await assert.rejects(emergency(patients.walk, `now() - interval '1 day'`), says('The arrival time must be earlier today'));
    await run('admin', 'update patients set archived_at = now() where id = $1', [patients.child]);
    await assert.rejects(emergency(patients.child), says('not found or archived'));
    const [v] = await emergency(patients.walk);
    const steps = await run('owner', `select station_id from queue_entries where visit_id = $1 and status = 'not_needed' order by station_id`, [v.id]);
    assert.deepEqual(steps.map((s) => s.station_id), ['ST1', 'ST2', 'ST3', 'ST4']);
    assert.equal((await run('owner', 'select 1 from public_queue_board b join queue_entries q on q.id = b.queue_entry_id where q.visit_id = $1', [v.id])).length, 0);
    await run('nurse', 'insert into vital_signs (visit_id) values ($1)', [v.id]);
    await diagnose(run, v.id);
    await assert.rejects(run('otherNurse', 'insert into vital_signs (visit_id) values ($1)', [v.id]), (e) => e.code === '42501');
    await assert.rejects(run('desk', `select * from add_visit_service($1, 'S02')`, [v.id]), says('This visit has no queue number'));
    // A referral closes the visit, so the delay behind it ends too.
    await run('doctor', `select * from refer_patient($1, 'Sample Hospital', 'Needs surgery')`, [v.id]);
    assert.equal((await run('owner', 'select 1 from service_disruptions where visit_id = $1 and ended_at is null', [v.id])).length, 0);
  });
});

test('a paper visit: its times must make sense, and no line is added twice', async () => {
  await day(async (run) => {
    await alone(run);
    const [o] = await run('desk', `insert into system_outages (started_at, ended_at) values (now() - interval '3 days', now() - interval '2 days') returning id,
      (started_at at time zone 'Asia/Manila')::date::text as d`);
    const encode = (date, arrived, done) => run('desk', `select * from encode_outage_visit($1, 'S01', $2, ${date}, '12', ${arrived}, ${done})`, [patients.walk, o.id]);
    const d = `'${o.d}'::date`;
    const at = (time) => `('${o.d} ${time}'::timestamp at time zone 'Asia/Manila')`;
    await assert.rejects(encode('private.rhu_today()', 'now()', 'null'), says('not a day of that outage'));
    await assert.rejects(encode(d, 'now()', 'null'), says('The time in must be on the visit date'));
    await assert.rejects(encode(d, at('09:00'), at('08:00')), says('The time done must be after the time in'));
    await assert.rejects(encode(d, at('09:00'), `now() + interval '1 hour'`), says('The time done must be after the time in'));
    const [v] = await encode(d, at('09:00'), at('09:30'));
    assert.equal(v.status, 'completed');
    await assert.rejects(encode(d, at('09:00'), at('09:30')), says('already has a visit on that day (paper number 12)'));
  });
});

test('a booked patient served on paper is not a no-show', async () => {
  await day(async (run) => {
    await alone(run);
    const a = await bookingForToday(run);
    await run('owner', `update appointments set status = 'no_show' where id = $1`, [a]);
    const [o] = await run('desk', `insert into system_outages (started_at, ended_at) values (now() - interval '1 second', now()) returning id`);
    const [v] = await run('desk', `select * from encode_outage_visit($1, 'S01', $2, private.rhu_today(), '7', now() - interval '1 millisecond')`, [patients.child, o.id]);
    assert.equal(Number(v.appointment_id), Number(a));
    assert.equal(v.visit_source, 'online_appointment');
    assert.equal(v.status, 'incomplete');
    const b = await booking(run, a);
    assert.equal(b.status, 'checked_in');
    assert.equal(b.no_show_at, null);
    // The same patient comes back the same day: one visit, now with a number.
    const again = await walkIn(run, patients.child);
    assert.equal(Number(again.id), Number(v.id));
    assert.match(again.queue_label, /^A-\d{3}$/);
    assert.equal((await step(run, v.id, 'ST1')).status, 'waiting');
    assert.equal((await call(run, 'nurse', 'ST1')).visit_id, v.id);
  });
});

test('health staff end a delay of their own station only', async () => {
  await day(async (run) => {
    const [d] = await run('doctor', `select * from start_disruption('power_outage', 'No power', 'ST3', null, true)`);
    await assert.rejects(run('nurse', 'select * from update_disruption($1)', [d.id]), (e) => e.code === '42501');
    await run('doctor', 'select * from update_disruption($1, 15)', [d.id]);
    await run('doctor', 'select * from update_disruption($1)', [d.id]);
    await assert.rejects(run('doctor', 'select * from update_disruption($1)', [d.id]), says('already over'));
    const [whole] = await run('doctor', `select * from start_disruption('power_outage', 'No power')`);
    await run('nurse', 'select * from update_disruption($1)', [whole.id]);
  });
});

test('a station with patients still to come is not switched off', async () => {
  await day(async (run) => {
    const off = () => run('admin', `update stations set is_active = false where station_id = 'ST4'`);
    await assert.rejects(off(), says('Patients still have to pass this station today'));
    await run('desk', 'select close_day()');
    await off();
  });
});

test('the scheduled check: late bookings become no-shows, but not while the RHU works on paper', async () => {
  await day(async (run) => {
    const a = await bookingForToday(run);
    await run('owner', 'select private.scheduled_check()');
    assert.equal((await booking(run, a)).status, 'booked', 'not late yet');
    await run('owner', `set local session_replication_role = replica`);
    await run('owner', `update appointments set booked_turn_at = now() - interval '2 hours', expected_at = now() - interval '2 hours' where id = $1`, [a]);
    await run('owner', `set local session_replication_role = origin`);
    const [o] = await run('desk', `insert into system_outages (started_at) values (now() - interval '1 hour') returning id`);
    await assert.rejects(run('desk', `insert into system_outages (started_at) values (now())`), (e) => e.code === '23505');
    await run('owner', 'select private.scheduled_check()');
    assert.equal((await booking(run, a)).status, 'booked', 'nobody can be checked in during an outage');
    await run('desk', `update system_outages set ended_at = now() where id = $1`, [o.id]);
    await run('owner', 'select private.scheduled_check()');
    assert.equal((await booking(run, a)).status, 'no_show');
    for (const who of ['anon', 'ana', 'desk', 'admin']) {
      await assert.rejects(run(who, 'select private.scheduled_check()'), (e) => e.code === '42501', who);
    }
  });
});

test('the scheduled check: nothing of an earlier day stays open', async () => {
  await day(async (run) => {
    const [a, moved] = [appointments.ana, appointments.ben];
    await itsDayComes(run, a);
    await itsDayComes(run, moved, 901);
    const [v] = await run('desk', `select * from record_emergency($1, 'S01', 'ST3', 20)`, [patients.walk]);
    await overnight(run);
    await run('owner', `update appointments set needs_reschedule = id = $2, needs_reschedule_reason = case when id = $2 then 'Doctor is away' end
      where id in ($1, $2)`, [a, moved]);
    await run('owner', 'select private.scheduled_check()');
    assert.equal((await run('owner', `select 1 from visits where status = 'active'`)).length, 0);
    assert.equal((await run('owner', 'select 1 from public_queue_board')).length, 0);
    assert.equal((await run('owner', 'select 1 from service_disruptions where ended_at is null')).length, 0);
    assert.equal((await run('owner', 'select status from visits where id = $1', [visits.ana]))[0].status, 'incomplete');
    assert.equal((await run('owner', 'select status from visits where id = $1', [v.id]))[0].status, 'completed', 'an emergency was attended');
    assert.equal((await booking(run, a)).status, 'no_show');
    assert.equal((await booking(run, moved)).status, 'booked', 'the RHU asked to move it');
  });
});
