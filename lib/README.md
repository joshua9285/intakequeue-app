# IntakeQueue code layout and ownership

One Flutter web build. Each folder has **one owner**. Edit only folders you own; for anything
else, ask the owner (or open an issue) and they make the change. `main.dart`, `pubspec.yaml`
and `AGENTS.md` change only when all three agree.

| Owner | Builds |
|---|---|
| **Jane Arianne A. Gaela** | patient site, public display, admin screens, shared `app/` and `core/` |
| **Mark Joshua B. Cajayon** | staff site: front desk and station queue (Objective 1) |
| **Daniel Alexander M. Virtusio** | `data/`, the database (`supabase/`), reports, barangay map, prediction (Objective 2) |

```
lib/
  main.dart                        all three: start-up (Supabase -> session -> app)
  config/                          Daniel
    supabase_config.dart             URL and publishable key (defaults; env.json can override)
  app/                             Jane
    app.dart                         MaterialApp.router, theme, SessionScope
    router.dart                      every route -> screen (add your screen here, keep the section)
    routes.dart                      every URL as a constant; never type paths in screens
    role_guard.dart                  who may open which URL (tested in test/app/role_guard_test.dart)
    session.dart                     who is logged in: guest, patient, staff (role), inactive staff
    theme.dart                       Material 3 theme, display theme, queue status colours
    shells/                          patient frame (bottom bar) and staff frame (side menu by role)
  core/                            Jane
    constants.dart                   app names, consent notice, simulated-data label
    utils/validators.dart            form checks (mobile number, birthdate, guardian for minors)
    utils/formatting.dart            queue number 007, dates, times, status words
    widgets/                         placeholder page, login form, message page, simulated label
  data/                            Daniel
    supabase_client.dart             the only place that touches Supabase.instance
    models/                          Dart classes for database rows (StaffProfile, StaffRole, ...)
    repositories/                    one per area; screens call these, never Supabase directly
  features/
    patient/                       Jane   Fig. 2-6, 17: landing, login, register, dashboard, booking,
                                          appointments, queue status, family, profile, privacy
    display/                       Jane   Fig. 15: public queue display (no login, numbers only)
    admin/                         Jane   Fig. 16-17: staff accounts, services, stations, schedules,
                                          lists, settings, patient records, duplicates, data
                                          requests, simulated data, audit log
    staff/                         Mark   Fig. 7-14, 21: staff login, station choice, front desk,
                                          check-in, walk-in, close day, station queue, service,
                                          exceptions, corrections, outage
    reports/                       Daniel Fig. 18: dashboard, barangay map
    prediction/                    Daniel Fig. 19: possible disease trends (built last)
```

## How a screen gets built

1. Every screen already exists as a **placeholder** with its flowchart figure, owner, build
   checklist and the database functions it will use. Open it in the app to see the plan.
2. Replace `PlaceholderPage(...)` with the real widget. Keep the file name, class name and route.
3. Need data? Ask Daniel for a repository method in `lib/data/repositories/` (or add one in your
   PR for him to review). The database is in `supabase/migrations/` (documented in
   `docs/database/`). Screens use the `public` wrapper functions and tables under RLS; each
   placeholder lists the ones it needs. Tables start empty until reference data is loaded.
4. `flutter analyze` and `flutter test` must pass before the pull request.

## Rules that every screen follows

- Only the Supabase URL and publishable key in the app. No service_role key, no passwords, ever.
- Patients enter basic information only. Clinical information (vitals, diagnosis category) is
  entered by health staff on the service screen.
- The public display reads only `queue_board` and never shows names.
- Every prediction output shows `SimulatedDataLabel` (exact wording in `core/constants.dart`).
- No SMS, e-prescription, computerized diagnosis or iClinicSys/FHSIS links.
- Made-up names only in code, tests and screenshots.
- Role checks in the app are for convenience; the database (RLS and functions) enforces them again.

## Run

```
flutter pub get
flutter run -d chrome
flutter analyze
flutter test
```
