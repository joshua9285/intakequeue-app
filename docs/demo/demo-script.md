# IntakeQueue demo script (adviser verification, Mon 14 Dec 2026)

Written for the three of us to rehearse and present, and for the adviser to follow. About 20 minutes. Every patient
in the demo is made up. Nothing here has been run against the live Supabase project yet: **rehearse the whole
script once on Fri 11 Dec and write down what fails** (use `docs/testing/live-test-checklist.md`) (items marked *check* are the ones most likely to need a fix).

## 1. Before the demo (the day before)

| Step | Who | Done when |
|---|---|---|
| Every migration is applied to the hosted project (`supabase db push`), including the two dated 3 Dec | Daniel | `supabase db push` says nothing is left |
| First admin made by SQL; `supabase/seed.sql`, `samples/1_setup.sql` and the datasets run (`docs/database/README.md`) | Daniel | Admin can log in at `/staff/login` |
| `login` function deployed: `supabase functions deploy login --no-verify-jwt` | Daniel | Logging in by username works |
| Supabase Auth settings: site URL and redirect URLs for the demo address (`docs/database/auth-email-setup.md`) | Daniel | A reset email link opens the app |
| `samples/2_sample_patients.sql`, then `4_assign_health_staff.sql` after the staff accounts exist | Daniel | Patients and station assignments exist |
| `samples/3_queue_today.sql` **on the morning of the demo** (the queue resets every day) | Daniel | The display shows numbers |
| The web build is hosted at one address and opened once on the demo computer and on a phone | Jane | The landing page loads |
| Accounts ready (all made up): one **admin**, one **front desk**, one **health staff** (approved, all four stations), one **patient** | Whole team | Each can log in |
| Backup of the database taken | Daniel | A copy exists |
| Two browser windows (or devices) ready: staff and patient, plus a third on `/display` for the TV | Jane | |

Open `/display` on the big screen first. It must say **Live**, not "Sample numbers".

## 2. Walkthrough

Each step says what to click, what to say, and which objective it shows.

**1. Landing and the two doors (1 min)** `/`
Say: web application for RHU Luisiana with a patient door and a staff door, one database. *Objective 3.*

**2. Patient registers and books (4 min)** `/register`, then `/patient/book`
- Registration shows the privacy notice and needs consent (Data Privacy Act); guardian is asked for minors; basic information only, no medical history.
- Log in, open **Book**, choose a service, date and time, confirm. A reference number appears; **My appointments** lists it, and it can be cancelled or rescheduled.
- Under **Account**, show **Privacy requests** and **Past visits** briefly: patients can ask to withdraw, delete, correct or copy their data.
*Objectives 1 and 3.*

**3. Front desk checks the patient in (3 min)** `/staff/login`, then `/staff/desk` and `/staff/desk/check-in`
- Log in as front desk. Find the booking by its reference, confirm identity and card, check in. The patient joins the queue and keeps one queue number for the whole visit.
- Then **Walk-in** (a button on Front desk): register someone without a booking, with the priority check (senior, PWD, pregnant). *Objective 1.*

**4. The patient follows the queue (2 min)** `/patient/queue`
Say: the patient's own page updates live with their number and station. *Check: Realtime under the patient's login.*

**5. Stations move the queue (4 min)** `/staff` (station queue)
- As health staff: call next, recall, skip, start service, complete. Show the patient moving **Step 1 Vital Signs, Step 2 PhilHealth check, Step 3 Consultation, Step 4 Pharmacy** with one queue number.
- Two staff cannot call the same patient (the database prevents it).
- Show one disruption or emergency from **Exceptions** if time allows. *Objective 1.*

**6. The waiting-room display (1 min)** `/display`
Say: queue numbers only, never names, readable without login. Call a number at a station and watch it change on the screen without a reload. *Check: Realtime for the logged-out display, and the notice when a disruption is open.*

**7. Reports and the map (3 min)** `/reports`, `/reports/map`
- Dashboard: patient volume and waiting time. Barangay map: patients by barangay and the service they used, descriptive only. *Objective 2.*

**8. Possible trends (2 min)** `/reports/prediction`
Say clearly: simulated data, a moving average compared with a simple model on held-out recent weeks, the better one is used, counts not rates, "possible trend for staff review, not a diagnosis". Staff review it; nothing is declared or prioritised automatically.

**9. Admin and protection (3 min)** `/admin`
- Services, stations, schedules and lists live in the database, so the RHU can change them without code. Staff may request an account, but it stays pending with no access until an admin approves it and sets the role. Duplicates, data privacy requests and the audit log.
- Protection in one sentence each: row-level security on every table (68 automatic checks), idle logout after 60 minutes for staff and 30 for patients, password reset that never reveals whether an account exists, no secret keys in the app.

## 3. If something fails during the demo

| Problem | What to do |
|---|---|
| Display says "Reconnecting" or "Sample numbers" | Reload `/display`; if it stays, say it reads again every 30 seconds and show the station queue instead. |
| A live update does not arrive | Reload the page; the data is saved either way. |
| Login fails | Use the second prepared account; for patients, show the password reset page. |
| Anything else | Say what it is, move to the next step, and write it on the bug list. |

## 4. Questions the adviser may ask

- **Is the data real?** No. Patients and the prediction data are made up or simulated, labelled on screen.
- **Why no SMS, e-prescription or DOH integration?** They are out of scope in Chapter I; the system runs independently.
- **Who can see what?** Patients see only their own and family records; staff see what their role needs; the database enforces it, and 68 automatic checks test it.
- **What is not done yet?** Every planned screen is built; what is left is the live run against the real project (`docs/testing/live-test-checklist.md`); a real-patient pilot needs the RHU's approvals, a data protection officer and the retention periods (`docs/privacy/rhu-privacy-package.md`); CAPTCHA is planned.
- **How will it be evaluated?** Likert-scale surveys at the pilot (functionality, usability, efficiency, reliability); the system only supports the pilot, it does not compute the survey.
