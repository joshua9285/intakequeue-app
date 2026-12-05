# Live test checklist: every role against the real Supabase project

Written for the three of us (Jane, Mark Joshua, Daniel) to run once, together, before the demo. Target: **Fri 11 Dec 2026**
(full run-through), with fixes frozen **Sat 12 Dec** and the adviser verification on **Mon 14 Dec**.

Why this exists: every Flutter test uses made-up sample data, and the 111 database tests run on a throwaway copy built from the
migrations. Nobody has yet used the app logged in against the hosted project. This list finds what only a real run finds
(an example already found that way: stations came back in reverse order because of a default sort).

## Rules

- **Made-up people only.** No real names, numbers or photos (Data Privacy Act, RA 10173).
- **One person drives** and shares the screen; one person writes in the bug log (section 12). Do not fix during the run.
- Tick a box only when you saw the **expected** result. If it differs, leave it empty and write a bug.
- Use two browser windows (or a browser and a phone): staff on one, patient on the other, a third on `/display`.
- Mark **R** next to anything that depends on Realtime (live updates without reload).

## 1. Before the run (Daniel, then everyone)

- [x] **Pre-flight:** in `supabase/tests` run `npm run preflight`. Every line must say PASS. (On 3 Dec it passed: logged-out visitors **4 Dec:** all PASS after the `login` function was redeployed (it had never been given the ALLOWED_ORIGIN code); the only WARN left is the secret itself. Run again with `https://intakequeue-luisiana.netlify.app` on 4 Dec: HTTPS and every header PASS.
  see only the stations and the numbers, the `login` function is deployed, and `20261203220000_link_duplicates_once` is applied.
  It warns that `login` still allows every origin until `ALLOWED_ORIGIN` is set.) Run it again with the app's address once hosted:
  `node preflight.mjs https://...` also checks the security headers.
- [x] `supabase db push` says nothing is left. (On 3 Dec the first 22 migrations were live, identical to git, and in the migration history. After them come `20261203230000` and the five dated 20261204.) **4 Dec:** all 28 migrations are on the hosted project, the same as git.
- [x] The scheduled check runs: in the SQL Editor `select status, start_time from cron.job_run_details order by start_time desc limit 5;` shows `succeeded`, 5 minutes apart. **4 Dec:** last run `succeeded`.
- [x] `supabase/seed.sql` and `samples/1_setup.sql` were run (services, stations, schedules, barangays exist). **4 Dec:** checked by counting rows (24 barangays, 4 stations, 24 services, 68 routes, 42 diagnosis categories, 18 purposes).
- [x] The first admin was made by SQL and can log in at `/staff/login`. **4 Dec:** an approved admin exists.
- [x] `login` function deployed: `supabase functions deploy login --no-verify-jwt`. Secret `ALLOWED_ORIGIN` set to the app's address. **4 Dec:** redeployed (version 2); `ALLOWED_ORIGIN` = the Netlify address and `http://localhost:8080`. Another site gets the Netlify address back, so the browser refuses it.
- [ ] `patient-signup` and `patient-password` deployed with `--no-verify-jwt` (same `ALLOWED_ORIGIN`). Sign up with only a mobile number: it logs in at once and asks for basic information. As admin, Patient records > that patient > Give a temporary password: the patient logs in with it, and `audit_logs` has an `override` row for `auth.users`.
- [x] Authentication > URL Configuration: site URL and redirect URLs are the address the app runs at (`docs/database/auth-email-setup.md`). **4 Dec:** set to `https://intakequeue-luisiana.netlify.app` (localhost kept while the team works).
- [x] Authentication > Providers > Email: minimum length 8, **Letters and digits**, OTP expiry 3600 or less, Confirm email on, custom SMTP on, "Secure password change" **off**. "Require current password when updating" **off** (the app does not send it with the change). **4 Dec:** checked in the dashboard.
- [ ] The app is served from one address and opens on the demo computer and on a phone.
- [ ] `samples/2_sample_patients.sql` run. `samples/3_queue_today.sql` run **this morning** (the queue is for today only).
- [ ] Accounts exist, all made up: 1 admin, 1 front desk, 2 health staff (approved, assigned to stations with `4_assign_health_staff.sql`), 2 patients (one adult, one minor with a guardian).

## 2. Not logged in

- [ ] `/` loads. Two doors (patient, staff). No console errors (press F12, Console).
- [ ] `/display` says **Live** (not "Sample numbers"). Stations are in RHU order: Vital Signs, PhilHealth check, Consultation, Pharmacy.
- [ ] The display shows queue numbers only. Open F12 > Network and read the `queue_board` response: **no names, no ids of people**.
- [ ] Light and dark both readable on `/display`. On a computer or TV screen, "One station" opens one station, and "Show all stations" in its footer goes back (a phone shows the board without the screen setup buttons; the top bar is the way back).
- [ ] `/patient`, `/staff`, `/admin`, `/reports` while logged out go to a login page.
- [ ] The staff login page does not show a way to see whether an account exists.
- [ ] **Help** (`/help`, also the Help button in the top bar): opens logged out and logged in. Opening hours and services match what the admin entered (only confirmed services are listed). Switch off the internet: the questions still show.
- [ ] **Language:** "Display settings" in the top bar (the icon beside Menu on a phone, the footer on a TV) has language, text size and light or dark. Choosing Filipino changes the words at once on the first page, log in, register, Help, `/display` and every patient page. The choice stays after a reload. Read the Filipino aloud with a Filipino speaker (Jane) and write wrong or awkward words in the bug log. The staff pages and the staff log in page stay English and show no language choice.

## 3. Patient

**Sign up and log in**
- [ ] `/register` shows the privacy notice. "I do not agree" stops. "I agree" continues.
- [ ] Passwords `12345678`, `password123` and `abcdefgh` are refused with a clear message. `Luisiana-2026x` is accepted.
- [ ] A confirmation email arrives (check spam). The link, opened in the same browser, continues to basic information.
- [ ] Basic information: name, birthdate, sex, barangay, contact. A birthdate under 18 asks for a guardian name and number. No medical questions anywhere.
- [ ] **Possible existing record (Fig. 25):** register a second account with the same name and birthdate. The dialog appears. "Correct details" stays on the page and creates nothing. "I am a different person" saves, and the admin later sees a possible duplicate (section 6).
- [ ] Log in by email, by username and by mobile number all work.
- [ ] A wrong password and an unknown username both show the same "Wrong login or password" message.

**Using the site**
- [ ] Home shows the next appointment or an empty state.
- [ ] Book: pick a service, date and time. A reference number appears. Booking the same service for the same person on the same day is refused with a message.
- [ ] A full slot shows "That time slot is full" (Fig. 24) and stays on the page.
- [ ] My appointments lists it. Reschedule and cancel both work.
- [ ] Family: add a dependent, book for them, switch back.
- [ ] Account: change username and mobile number. Change password: wrong current password is refused; weak new password is refused; correct values work. Log in again with the new password.
- [ ] Privacy requests: submit each type (withdraw, delete, correct, copy). Each appears in the list.
- [ ] Past visits lists completed visits and shows no clinical details.
- [ ] My queue shows the number and station once checked in (section 4). **R**: it changes when staff call the number.
- [ ] Log out returns to the landing page.

**Forgot password**
- [ ] Ask for a link with a real account and with an email that has no account: the same answer both times.
- [ ] The link opens the reset page. Other pages redirect to it until a password is set. After setting it, the old password no longer works and a second logged-in browser is logged out. (4 Dec: the email link opened the reset page and the new password worked, with a made-up test account. The old password and the second browser still to check.)
- [ ] A second request within 60 seconds is held back with a message.

## 4. Front desk

- [ ] Log in at `/staff/login`. The desk home shows today's bookings and queue.
- [ ] Check in by reference: the patient gets a queue number (letter + number). Wrong date, wrong service or late arrival shows "Not eligible for check-in" (Fig. 21).
- [ ] Walk-in: register a made-up person with no booking. The priority check (senior, PWD, pregnant) gives a priority number.
- [ ] Emergency: a record can be started; it is placed ahead.
- [ ] Exceptions: skip, requeue and a disruption can be opened and closed. **R**: an open disruption with a public message shows on `/display`.
- [ ] Corrections: a wrong entry can be corrected and the change is in the audit log.
- [ ] **Outage log (paper):** start an outage. The patient site shows "The RHU is working on paper for now" within about a minute. End it: the notice disappears. Type in a paper visit afterwards.
- [ ] Close the day: unfinished visits are marked, and the next day starts clean.
- [ ] The desk cannot open `/admin` or `/reports/prediction` (sent to "Not available for your account").

## 5. Health staff (stations)

- [ ] A newly registered staff account is **pending** and sees nothing until the admin approves it (section 6).
- [ ] After approval the station queue opens at the right station. Stations the person is not assigned to are view only.
- [ ] Call next, recall, skip, start service, complete step. One queue number follows the patient: Vital Signs, PhilHealth check, Consultation, Pharmacy. **R**: the patient's My queue and `/display` update.
- [ ] Two staff cannot call the same patient: the second gets a clear message.
- [ ] Transfer to the next station; undo a wrong transfer keeps the patient on the right route.
- [ ] Serving a patient (Fig. 12): the record form saves vital signs. A diagnosis can be entered only by staff allowed to diagnose.
- [ ] A health worker cannot open `/staff/desk` or `/admin`.

## 6. Admin

- [ ] Staff accounts: approve a pending account with a role, reject another, deactivate one. A deactivated person can no longer log in.
- [ ] Services and routes, stations, schedules, lists and settings: change one value in each and confirm the patient site (Book) and the station order follow it.
- [ ] Duplicates: the pair from section 3 is listed. "Same person: link" and "Different people" both work; nothing is deleted.
- [ ] Data privacy requests: verify identity first (Complete is not offered before). Then:
  - [ ] copy of my data: **View copy** shows the record in words and **Copy to clipboard** works.
  - [ ] correct data: correct the details in Patient records, then complete.
  - [ ] withdraw consent and erase data on a throwaway patient: the account closes and personal details are blanked.
- [ ] Audit log lists changes and **does not show clinical values**.
- [ ] Patient records: search by name, see visits, correct basic information.
- [ ] Simulated datasets can be loaded; Reports shows the dashboard (volume, waiting time) and the barangay map (descriptive only).
- [ ] Possible trends (`/reports/prediction`) is a separate panel, labelled "Simulated data · possible trend for staff review · not a diagnosis", with counts not rates.

## 7. Who can see what (try to break it)

- [ ] Logged in as patient A, change the address to `/staff`, `/admin`, `/staff/desk`: always redirected.
- [ ] Patient A cannot see patient B's appointments or visits (log in as B and compare; nothing of A shows).
- [ ] Front desk and health staff cannot open admin pages. Health staff cannot open desk pages.
- [ ] A rejected or deactivated staff account cannot read anything.
- [ ] In F12 > Network, no response ever contains another person's name for a patient login.

## 8. Live updates (Realtime)

- [ ] Logged-out `/display` changes without reload when staff call a number (the display also re-reads every 30 seconds as a safety net).
- [ ] Patient My queue changes when the station moves the patient.
- [ ] Station queue changes when the front desk checks someone in.
- [ ] Turn the network off for 6 minutes on a patient phone: "Can't reach the server" appears; it disappears when back.

## 9. Protection spot checks

- [ ] Idle logout: staff after 60 minutes, patients after 30, with a warning first. (Leave a window alone, or ask for the time to be shortened for the test.)
- [ ] F12 > Console shows no Content Security Policy errors on any page visited. Two "Executing inline script" errors from Netlify's own badge script are expected on the hosted site (see `docs/deploy/netlify.md`); any other is a bug.
- [ ] `curl -I <app address>` shows the security headers listed in `docs/security/hosting-headers.md` (HTTPS only, no framing). Skip until hosted.
- [ ] `grep -r service_role build/web` finds nothing. Only the URL and the publishable key are in the app.
- [ ] Rapid wrong passwords on the staff login end in a "too many attempts" message and not an endless retry.

## 10. Phone, screen reader, keyboard, slow connection

- [ ] On a real phone (about 360 px wide): landing, register, log in, Book, My queue, `/display` have no cut-off text or overlapping buttons.
- [ ] Browser text size at 200% and a 320 px window: nothing is cut off.
- [ ] Screen reader (NVDA is free): landing, log in, Book and My queue can be done by listening only; every button has a name.
- [ ] Keyboard only (Tab, Enter): log in and book an appointment without a mouse; the focus is always visible.
- [ ] Slow connection (F12 > Network > Slow 4G): write down the time to first screen. The first load is about 30 MB; the RHU connection decides whether that is acceptable.
- [ ] `/display` on the real TV or a large monitor from the waiting area: readable from the far seats.

## 11. Results

| Area | Tried by | Date | All boxes ticked? | Bugs found |
|---|---|---|---|---|
| Not logged in | | | | |
| Patient | | | | |
| Front desk | | | | |
| Health staff | | | | |
| Admin | | | | |
| Who can see what | | | | |
| Live updates | | | | |
| Protection | | | | |
| Phone, reader, keyboard, slow link | | | | |

## 12. Bug log

Severity: **Blocker** (cannot continue the demo), **Major** (wrong result or someone sees what they should not), **Minor** (looks or wording).
Write what you did, what you expected and what happened. Add a screenshot name if you took one.

| # | Section | Role | What I did | Expected | What happened | Severity | Owner | Fixed? |
|---|---|---|---|---|---|---|---|---|
| 1 | 4 | Front desk | Walk-in, ticked PWD, typed only a letter in PWD ID no. | Refused: a PWD ID needs digits | Accepted, and the PWD priority can be given (`card_check.dart` only checks that it is not empty; PhilHealth no. likely the same) | Major | Mark | Fixed 4 Dec: at least 6 digits, PWD priority only then. PhilHealth already had a 12-digit rule. |
| 2 | 4 | Front desk | Walk-in, opened the Service dropdown | Services in an easy-to-find order (alphabetical) | Not alphabetical (looks sorted by queue letter) | Minor | Mark | Fixed 4 Dec: desk service lists sorted by name. |
| 3 | 2 | Not logged in | Opened `/display` (all stations) while B-001 was in service at PhilHealth/Assessment (4 Dec) | The number being served is visible, as on the first page's live box ("In service B-001") | The station shows "Now serving —": the board only shows numbers being called, not in service. Decide: show in-service numbers there, or call the line "Now calling" | Minor | Jane | Fixed 4 Dec (Daniel, for Jane to review): with no number called, the card shows the number in service, labelled "In service". |
| 4 | | | | | | | | |

Send the filled log to Jane; fixes are made in small pull requests, then the failing lines are run again until every box is ticked.
