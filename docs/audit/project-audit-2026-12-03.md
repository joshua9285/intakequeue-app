# IntakeQueue project audit, 3 December 2026 (updated after pull requests #17 and #18)

Written for the three team members (Jane, Mark Joshua, Daniel) so we agree on what is left before pilot testing.
It covers `main` at commit `de71fc8`. It comes from running the checks and reading the code. Nothing here was
tried against the live Supabase project, and the sections say where that matters.

What changed since the first version of this audit: Mark's front desk screens (#17) and Daniel's simulated years
and comparison pages (#18) were merged. The biggest gap in the first version is now closed.

## 1. Where we are

| Check | Result |
|---|---|
| `flutter analyze` | No issues |
| `flutter test` | 314 passed (27 test files) |
| Size | 151 Dart files, about 31,100 lines |
| Open pull requests | None at the time of writing |
| Secrets in git | None. Only the Supabase URL and publishable key are in code, as intended. `env.json` is gitignored. |

What exists in the code (tests use sample data):

- **Patient site (Jane):** landing, register, log in, basic information, Home, Book, My appointments, Family, Account, My queue, Privacy requests, Past visits.
- **Public display:** queue numbers by station, no patient names.
- **Staff (Mark):** station queue, plus the front desk tabs: Front desk, Check in, Walk-in, Exceptions, Corrections, Close the day, Outage log. Check in, walk-in and emergencies now call the real database functions (`check_in_appointment`, `register_walk_in`, `record_emergency`).
- **Reports (Daniel):** dashboard, barangay map, possible trends from simulated data, with simulated visits for 2020 to 2026 and year comparisons.
- **Admin (Jane):** home, staff accounts, services and routes, stations, schedules, lists, settings, duplicates, data privacy requests, audit log, patient records, simulated datasets.

## 2. Screens still placeholders

Four screens are still placeholders. None is on an open branch.

| Screen | File | Needed for |
|---|---|---|
| Patient forgot password | `patient/auth/forgot_password_screen.dart` | Patients who forget their password (Jane) |
| Staff change password | `staff/auth/change_password_screen.dart` | First login after an admin approves or resets an account (Mark) |
| Staff home ("Choose your station") | `staff/home/staff_home_screen.dart` | Health workers choosing today's station after login (Mark) |
| Serving a patient | `staff/service/service_screen.dart` | Service station detail, Fig. 14 (Mark). The station queue may already cover part of this; Mark to confirm whether it is still needed. |

The queue can now be fed from the app: a front desk user can check in a booked patient or register a walk-in and
get a queue number. That was the main blocker in the first version of this audit.

## 3. Things not yet verified against the real database

All 314 tests use sample data. These parts are written but untested live, and a first real run will probably need
small fixes:

- Row-level-security rules as seen by a patient, a staff member and an admin.
- Embedded selects (for example Past visits reading patient and service names).
- Insert rules on `data_privacy_requests` (needs `requested_by = auth.uid()`, status `received`, and a granted privacy consent).
- `update_my_login`, `complete_privacy_request`, and linking duplicates (`merged_into_patient_id`).
- The new front desk calls: check in, walk-in, emergency, disruption, close the day.
- Live updates (Realtime) on My queue and the station queue under row-level security.
- Everything depends on `supabase/samples/1_setup.sql` being run first. Without it the services, stations and schedules tables are empty and Book has nothing to offer.

**Action:** one person runs the full flow once per role (patient, front desk, health staff, admin) against Supabase and logs what fails.

## 4. Weaknesses and risks

1. **No automated checks on pull requests.** There is still no `.github/workflows`, so `flutter analyze` and `flutter test` only run when someone remembers.
2. **No tests for the database policies.** The admin pages edit tables straight from the browser, so security depends entirely on the row-level-security rules. A mistake in one rule would be a real exposure, and nothing tests the rules.
3. **The role guard in the app only hides pages.** The database rules are the real protection, which is why point 2 matters.
4. **Free-plan limits could affect the pilot.** Supabase's built-in email is rate-limited, which affects sign-up confirmation and password reset. Free projects can pause after a period of no activity. The site URL used in confirmation emails is not set anywhere in the repo.
5. **Slow first load on a weak connection.** The release build has a 3.7 MB main script plus about 26 MB of CanvasKit files. The RHU is rural, so this should be tested on the connection the RHU actually has.
6. **Two interfaces in one repo.** The old preview (`lib/preview` and `lib/main_preview.dart`, about 4,300 lines) sits next to the real app and can confuse anyone reading the code.
7. **Placeholder configuration.** Services, schedules, priority rules and diagnosis categories are unconfirmed with RHU Luisiana. They live in the database, so changing them needs no new code.
8. **Not audited:** screen-reader use, dark-mode contrast on every page, and how the admin tables and the new front desk tabs look on a phone (the admin tables scroll sideways).
9. **Privacy items still open:** deletion rules need confirmation from the RHU data protection officer; no data-retention rule is written down; no session timeout is stated for the patient site.

## 5. Missing or limited functions by area

**Admin (Jane)**
- Creating a staff account and resetting a password are not in the app. Both need the Supabase service key, which must never be in the app. Staff sign up themselves and the admin approves them.
- No reason field when correcting a patient record (there is no column for it). The audit trigger still logs the change.
- No visits CSV upload; only weekly counts are supported, which is what the trends panel uses.
- No copy-of-data export when completing a "copy of my data" request.

**Patient site (Jane)**
- Forgot password is a placeholder.
- Two flowchart items could not be confirmed in the code: the "Possible existing record" message when registering a duplicate (GUI Fig. 25), and any outage handling on the patient side.

**Reports and prediction (Daniel)**
- Uses simulated data only, labelled "Simulated data · possible trend for staff review · not a diagnosis". This is correct for the thesis scope.
- Tests pass; the prediction method itself was not reviewed in depth here.

**Staff (Mark)**
- See section 2. The front desk tabs were not reviewed in depth here beyond tests passing and the code calling the real database functions.

## 6. Dependencies

| Package | Use | Status |
|---|---|---|
| `supabase_flutter` 2.18 | database, login, live updates | current |
| `go_router` 18 | navigation | current |
| `material_ui` 1.1 | UI components | current |
| `shared_preferences` | saves the light or dark choice | current |
| `cupertino_icons` | icons | **unused**; version 2.0.0 is available. Safe to remove. |
| `flutter_lints` | code checks (dev only) | current |

- The code needs Dart 3.14 or newer, so everyone must build with the same Flutter. The version is not written in the README. Add it.
- No chart, map or CSV packages: the map and exports are drawn by hand, which keeps the code explainable at defense.

## 7. Proposed next steps

| # | Task | Suggested owner |
|---|---|---|
| 1 | Run the sample SQL, then test every role end to end on Supabase and list failures | Whole team, one person drives |
| 2 | Finish the remaining placeholders: staff home, staff change password, serving a patient (or confirm it is covered) | Mark |
| 3 | Patient forgot password screen | Jane |
| 4 | Add a GitHub workflow running `flutter analyze` and `flutter test` on pull requests | Daniel |
| 5 | Write database policy tests (patient, staff, admin) | Daniel |
| 6 | Remove `lib/preview` and `cupertino_icons`; write the Flutter version in the README | Jane |
| 7 | Set the site URL for confirmation emails and check Supabase email limits | Daniel |
| 8 | Try the release build on a slow connection and on a phone | Jane |
| 9 | Confirm services, schedules and deletion rules with RHU Luisiana and its data protection officer | Whole team |

Owners are suggestions based on who owns each folder (see `lib/README.md`); change them as needed.
