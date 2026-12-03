# IntakeQueue project audit, 3 December 2026 (updated after pull requests #20 to #27 and the live display)

Written for the three team members (Jane, Mark Joshua, Daniel) so we agree on what is left before pilot testing.
It covers `main` at commit `fc4a79c`, which includes the live public display (#29) and Mark's removal of the staff home placeholder (#28). It comes from running the checks and reading the code. Nothing here was
tried against the live Supabase project, and the sections say where that matters.

What changed since the earlier versions: forgot password and the reset page (#20), the hardening pull request
(#23: idle logout, security policy, accessibility test, privacy package), one checks workflow on every pull request
(#22 and #24), and Daniel's database access tests plus a fix keeping medical history to health staff (#25).
The biggest gaps in the first version (no way to create a queue number, no tests for the database rules, no checks
on pull requests) are now closed.

## 1. Where we are

| Check | Result |
|---|---|
| `flutter analyze` | No issues |
| `flutter test` | 555 passed (42 test files) |
| Database access tests (`supabase/tests`) | 65 passed (49 access rules, 16 for a day in the queue), run on a throwaway database built from the migrations |
| Size | 151 Dart files, about 28,000 lines |
| Open pull requests | None at the time of writing |
| Checks on every pull request | Yes: analyze, tests, web build, secret scan and the database access tests (`.github/workflows/checks.yml`) |
| Secrets in git | None. Only the Supabase URL and publishable key are in code, as intended. `env.json` is gitignored. |

What exists in the code (tests use sample data):

- **Patient site (Jane):** landing, register, log in, forgot password and reset password, basic information, Home, Book, My appointments, Family, Account, My queue, Privacy requests, Past visits.
- **Public display:** queue numbers by station, no patient names. **Correction:** until the live display pull request, the real app only had the made-up `SampleDisplaySource` and the TV board showed "Sample numbers". It now reads `stations`, `queue_board` and open disruptions and follows changes with Realtime (`display_repository.dart`). This is untested against the real project (see section 3).
- **Staff (Mark):** station queue, plus the front desk tabs: Front desk, Check in, Walk-in, Exceptions, Corrections, Close the day, Outage log. Check in, walk-in and emergencies call the real database functions.
- **Reports (Daniel):** dashboard, barangay map, possible trends from simulated data, simulated visits for 2020 to 2026 and year comparisons.
- **Admin (Jane):** home, staff accounts, services and routes, stations, schedules, lists, settings, duplicates, data privacy requests, audit log, patient records, simulated datasets.
- **Protection in the app:** idle auto-logout (15 minutes staff, 30 minutes patients, with a warning), a Content Security Policy, a password reset that sends the same answer for every email, limits requests and ends all logins after a change.

## 1a. Update by Daniel (data layer), 3 December, after #33

Checked:

- **Live database against git:** every function, access rule and table column of the hosted project was compared with the migrations
  in git up to `20261203160000`. They are the same.
- **Queries:** the 83 reads the app sends from `lib/data` (embedded ones too) were asked of the live API. Every table, column and link exists.
- **Queue functions:** `supabase/tests/queue.test.mjs` runs a day through them: walk-in, booking, priority, recall, skip, transfer,
  pause, emergency, paper visits, closing the day, linking duplicates, erasing a record, changing a login.
- **Email:** custom SMTP, confirm email, sign-up, password reset, and log in by username or mobile number were tried live.

Found and changed:

- **Undoing a wrong transfer made the patient miss a station.** Fixed in `20261203180000_undo_transfer_keeps_route.sql`. It must be run on
  the hosted project.
- **"Possible increase" was marked on any rise, however small.** It now needs a rise above the usual error of the method.
  On the simulated test rounds, a marked barangay really rose 66% of the time instead of 38% (`docs/prediction/evaluation.md`).
  Fewer rises are marked.

Found, and closed by Mark in #33: patients of S01, S02, S04 and S08 could not finish Consultation, because these services require a
diagnosis category and no screen recorded one. "Serving a patient" now does.

Not checked: Realtime between two browsers, and the screens used by a person in each role.

## 2. Screens still placeholders

None. The last one, Staff change password (Fig. 7), is built: a staff account the admin created or reset must choose its own
password (same rules as everywhere) before any staff page opens, then goes on to the staff home. Serving a patient was built in #33.
Before this, a staff account with `must_change_password` set would have been stuck on the placeholder page.

Staff home ("Choose your station") is covered by the station queue and its placeholder was removed: a health worker
lands on it after login, picks a station from the cards at the top (RHU order, waiting count, Paused tag), and
stations they are not assigned to are view only.

The patient forgot password screen is finished. Staff can also use it to reset their own password.

## 3. Things not yet verified against the real database

All Flutter tests use sample data. The database access tests check the rules in the migrations, not the hosted
project. These parts are written but untested live, and a first real run will probably need small fixes:

- Embedded selects (for example Past visits reading patient and service names).
- `update_my_login`, `complete_privacy_request`, and linking duplicates (`merged_into_patient_id`) as called from the app.
- The front desk calls: check in, walk-in, emergency, disruption, close the day.
- Live updates (Realtime) on My queue and the station queue under row-level security, and on the public display for a person who is not logged in (it listens to `public_queue_board` and `stations`; disruptions are read again every 30 seconds because Realtime cannot follow a table with limited columns).
- Everything depends on `supabase/samples/1_setup.sql` being run first. Without it the services, stations and schedules tables are empty and Book has nothing to offer.
- The hosted project must have every migration applied, including `20261203140000_medical_history_staff_only.sql` (run `supabase db push`). The access tests cannot see changes made by hand in the dashboard.

The row-level-security rules as seen by a patient, a staff member and an admin are now covered by the 46 access
tests (on stand-ins for Supabase's login). The insert rule on `data_privacy_requests` that the Privacy requests page
relies on is among them.

**Action:** one person runs the full flow once per role (patient, front desk, health staff, admin) against Supabase and logs what fails.

## 4. Weaknesses and risks

1. **Free-plan limits could affect the pilot.** Free projects can pause after a period of no activity. Custom SMTP is set (30 emails an hour). When the app is hosted, its address must replace localhost in the dashboard (`docs/database/auth-email-setup.md`), or the emailed links will not land correctly.
2. **No CAPTCHA.** Login, sign-up and reset can be tried by bots; Supabase's rate limits and the app's send limit are the only brakes. Needs a Turnstile or hCaptcha site key (decided to add later).
3. **The role guard in the app only hides pages.** The database rules are the real protection, and they are now tested. They are tested against the migrations, so changes made by hand in the dashboard are not seen.
4. **Host headers.** The page sets a Content Security Policy, but HTTPS-only and anti-framing headers must be sent by the host (`docs/security/hosting-headers.md`).
5. **Slow first load on a weak connection.** An earlier build measured a 3.7 MB main script plus about 26 MB of CanvasKit files. The RHU is rural, so this should be tested on the connection the RHU actually has.
6. **Placeholder configuration.** Services, schedules, priority rules and diagnosis categories are unconfirmed with RHU Luisiana. They live in the database, so changing them needs no new code.
7. **Not audited by a person:** screen-reader use and real phones. Automated checks cover contrast, tap targets, names for screen readers and phone-width layout (`test/accessibility_test.dart`).
8. **Privacy items still open (RHU decisions):** a named data protection officer, retention periods, an approved breach procedure, whether NPC registration applies, and whether storing data in Tokyo (Supabase region) is acceptable. Drafts are in `docs/privacy/rhu-privacy-package.md`.
9. **Database tests do not cover everything:** they use stand-ins for Supabase's login, skip the two pgaudit migrations, and do not check Realtime or the app's embedded selects.

11. **Strict review (3 Dec, after #30), all fixed in the strict-audit pull request:** sign-up accepted any 8 characters while the reset page needed a letter and a number (now one rule everywhere); the landing page, My queue, station queue, Past visits, Settings, Reports and the public display overflowed with text at 200% (new `test/text_size_test.dart` checks every page at 320 wide and 200% text); `dependabot.yml` added; `supabase/config.jsonc` now asks for letters and digits; the `login` function takes an `ALLOWED_ORIGIN`; AGENTS.md now says staff sign-up exists but stays pending until an admin approves. **Still needs a person:** set the letters-and-digits option in the hosted dashboard (secure password change stays off, see `docs/database/auth-email-setup.md`), and set `ALLOWED_ORIGIN` once the app is hosted.

10. **Sort order bug, found on the live display and fixed.** `supabase_flutter` sorts **descending** when `ascending` is left out, so `.order('step_order')` showed the stations in reverse, and about 23 other queries (queue arrival order, appointment times, lists) were written as if they sorted ascending. The sample data hid it. Every `.order()` in `lib/data` now says which way it sorts, and `test/data/order_direction_test.dart` fails if one does not. This is the kind of fault only a run against the real project finds, which is why the live test in section 3 matters.

## 5. Missing or limited functions by area

**Admin (Jane)**
- Creating a staff account and resetting another person's password are not in the app. Both need the Supabase service key, which must never be in the app. Staff sign up themselves and the admin approves them. Staff who forget their own password can use the Forgot password page.
- No reason field when correcting a patient record (there is no column for it). The audit trigger still logs the change.
- No visits CSV upload; only weekly counts are supported, which is what the trends panel uses.
- Copy of data: for a verified "copy of my data" request the admin gets **View copy**, a plain-text record (basic information, appointments, visits, consents; clinical records are not readable by the admin and the text says to ask the health staff) that can be copied and handed over in person. There is no file download, to avoid adding a package.

**Patient site (Jane)**
- Both flowchart items are now built: registration shows "Possible existing record" (GUI Fig. 25) when the name and birthdate are already registered, and every patient page shows a notice when the RHU is working on paper (an open outage) or when the phone cannot reach the server for a while. Both need migration `20261203200000_patient_site_gaps.sql` on the hosted project (`supabase db push`). The check answers only yes or no and the person may still continue as a different person, because the system never merges people: an admin decides. Someone with an account could still try name and birthdate pairs one by one to learn who is registered; Supabase's rate limits and a CAPTCHA are the brakes.

**Reports and prediction (Daniel)**
- Uses simulated data only, labelled "Simulated data · possible trend for staff review · not a diagnosis". This is correct for the thesis scope.
- Tests pass; the method was reviewed by Daniel on 3 December (section 1a).

**Staff (Mark)**
- See section 2. The front desk tabs were not reviewed in depth here beyond tests passing and the code calling the real database functions.

## 6. Dependencies

| Package | Use | Status |
|---|---|---|
| `supabase_flutter` 2.18 | database, login, live updates | current |
| `go_router` 18 | navigation | current |
| `material_ui` 1.1 | UI components | current |
| `shared_preferences` | saves the light or dark choice, the reset-request limit and the last activity time | current |
| `flutter_lints` | code checks (dev only) | current |

- Everyone builds with Flutter 3.50.1 (Dart 3.14 or newer). The version is in the README and in `checks.yml`.
- `cupertino_icons` and the old `lib/preview` app were removed.
- No chart, map or CSV packages: the map and exports are drawn by hand, which keeps the code explainable at defense.

## 7. Proposed next steps

| # | Task | Suggested owner |
|---|---|---|
| 1 | Run `supabase db push` (it applies `20261203180000_undo_transfer_keeps_route.sql` and `20261203200000_patient_site_gaps.sql`), then test every role end to end on Supabase and list failures | Whole team, one person drives |
| 2 | Done for localhost: Supabase redirect URLs, email and password settings. Change the address when the app is hosted | Daniel |
| 3 | Try the staff change-password screen with a real account whose `must_change_password` is set | Mark |
| 4 | Add CAPTCHA once a Turnstile site key exists | Jane, with Daniel for the login function |
| 5 | Have the RHU data protection officer review and complete `docs/privacy/rhu-privacy-package.md` | Whole team with the RHU |
| 6 | Test the main flows with a screen reader and on a real phone | Jane |
| 7 | Try the release build on a slow connection | Jane |
| 8 | Add Dependabot alerts in GitHub, and send the host headers in `docs/security/hosting-headers.md` when the app is hosted | Daniel |
| 9 | Confirm services, schedules and deletion rules with RHU Luisiana and its data protection officer | Whole team |
| 10 | Rehearse the adviser demo end to end (patient books, desk, stations, display) following `docs/demo/demo-script.md`, and keep a bug list | Whole team |

Owners are suggestions based on who owns each folder (see `lib/README.md`); change them as needed.
