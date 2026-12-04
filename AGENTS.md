# IntakeQueue — Project Rules for AI Agents

Shared rules for every AI coding agent on this project (Claude Code, Antigravity, others).
`CLAUDE.md` and `.agent/rules/` only point here. Edit this file, not those.

## What this project is

Undergraduate thesis prototype, Southern Luzon State University, College of Engineering:
**"Development of Integrated Queue Management and Barangay Health Service Mapping System
for Rural Health Units"** (short name: **IntakeQueue**). Pilot site: RHU Luisiana, Laguna.

It is a **web application** (not mobile, not desktop).

## Objectives — every feature must trace to one of these

1. **Queue management module**: organizes and monitors patients by their designated health service or office.
2. **Barangay health service mapping module**: visualizes patient distribution by barangay and the health service availed.
3. **Integration**: both modules in one centralized system (patient site + admin/staff site, one database).
4. **Evaluation**: functionality, usability, efficiency, reliability. Measured by Likert-scale surveys
   (Weighted Average Mean). The system only needs to support pilot testing, not compute the evaluation.

If a requested feature does not serve one of these, say so before building it.

**The Objectives and the Scope and Limitations (Chapter I) are locked.** The team may not change
them. Never suggest dropping or narrowing something they name. Fit the build to them; only other
thesis text (Chapter II, Chapter III, possibly Definitions) can be revised.

## In scope

- Patient site: online appointment scheduling, digital patient intake/registration, viewing own queue status.
  Patients enter **basic information only** (name, birthdate, sex, barangay, contact, guardian for minors).
  No medical history or NCD screening on the patient site; that is clinical information.
- Staff/admin site: appointments, check-in, walk-in registration, queue control (call next, recall, skip,
  transfer to next station), patient intake records, dashboard (patient volume, waiting time),
  barangay heatmap of service utilization.
- Clinical information entered by **authorized health staff only**: a diagnosis category chosen by the
  health professional at consultation, optional vitals. Not a full ITR, not an EMR.
- Predictive analytics for possible disease trends (see below).
- Public queue display: shows current and next **queue numbers only, never patient names**.
- Centralized Supabase database.

## How RHU Luisiana works (from site visit)

- Patients move through **stations in order**: Step 1 Vital Signs → Step 2 PhilHealth check / health
  assessment / photo consent → Step 3 Consultation → Step 4 Pharmacy.
- Model **services** (the program: consultation, prenatal, immunization, family planning, adolescent
  clinic, etc.) separately from **stations/offices** (where the patient waits). One queue number per
  visit; the patient keeps it while moving station to station; each station step has its own timestamps
  (queued, called, service started, completed, skipped).
- Barangays (23): Zone 1–8, San Jose, San Roque, San Juan, San Rafael, San Pablo, San Buenaventura,
  San Salvador, San Luis, Dela Paz, San Pedro, Sto. Tomas, San Antonio, Sto. Domingo, San Diego,
  San Isidro, plus an "Outside Luisiana" category.
- Service list, schedules, priority rules and the diagnosis-category list are placeholders until the
  RHU confirms them. Keep them in database/config, not hard-coded.

## Out of scope — do not build

- SMS notifications, e-prescription, computerized diagnosis.
- Replacing or integrating with DOH systems (iClinicSys, FHSIS). This system runs independently.
- Native Android/iOS/desktop builds.
- Full-scale deployment; this is a prototype for pilot testing.

## Predictive analytics — in scope, build last

Prediction is required by the locked scope. Rules:

- Build it **after** the queue, staff screens, patient site and service map work.
- Keep it a **separate panel** from the barangay map. The map (Objective 2) stays descriptive:
  patients by barangay and service availed.
- Input: weekly case counts per barangay per diagnosis category, from staff-entered categories.
- Uses **simulated datasets** (Chapter I Definitions). Label every output
  "Simulated data · possible trend for staff review · not a diagnosis".
- Method must be simple and explainable at defense: compare a moving-average baseline against a
  simple model (e.g. linear regression or exponential smoothing), keep the one with lower error on
  held-out recent weeks. Name the method honestly in code and screens; never call it AI diagnosis.
- No outbreak declarations, no automatic patient prioritization. Staff review the output
  (flowchart: "Staff reviews analytical output").
- Show counts, not rates (rates need population data that belongs to FHSIS/PSA).

## Tech stack

- **Flutter (web only)**, Dart. SDK at `C:\Users\janea\dev\flutter` (stable channel).
- **Supabase**: Postgres, Auth, Realtime (for live queue updates), Storage if needed.
  Project: "IntakeQueue" (org "daniel-alexander-manalo's Org", free plan), ref `iziadwqrzpoolkzxjuzs`,
  region ap-northeast-1. Code repo: https://github.com/joshua9285/intakequeue-app
- Supabase CLI for migrations; schema changes live in `supabase/migrations/` and are committed to git.
  The 14 migrations by Daniel are already applied to the hosted project (tables start empty).
  Never edit an applied migration; add a new file. Data dictionary and ERD: `docs/database/`.
- Screens call the `public` wrapper functions (e.g. `call_next_patient`, `check_in_appointment`)
  or read/write tables under RLS; the logic lives in the `private` schema.

## Security and privacy rules (non-negotiable)

- **Row Level Security on every table.** Patients see only their own rows; staff see what their role needs.
- The app may only contain the Supabase **URL and publishable/anon key**. Never put the
  `service_role` key, the database password, or any secret in Flutter code or in git.
- The URL and publishable key are defaults in `lib/config/supabase_config.dart` (safe to commit).
  To point at another project, put both in `env.json` (gitignored) and add
  `--dart-define-from-file=env.json`; `env.example.json` shows the shape.
- Use **made-up patient data only** during development. Real patient data is covered by the
  Data Privacy Act of 2012 (RA 10173); patient registration must show a consent notice.
- Staff may request an account on the staff sign-up page (GUI Fig. 10), but a new staff account is **pending** and has no
  access until an admin approves it and sets the role. The role is never taken from the sign-up form. A patient account
  can never open the staff site.
- The public display reads only a view exposing queue number, station and status, so names
  cannot leak even by mistake.
- Do not use real names from site photos or RHU documents (staff or patients) in seed data or screens.

## Design context (patient site)

Full version in `.impeccable.md`. In short:

- **Users**: RHU Luisiana patients. Mixed ages, many older or with low vision, low tech confidence, budget Android
  phones on patchy mobile data, reading Filipino or English. Many have no email.
- **Tone**: calm, reassuring, plain, like a trusted public health center. Steady, kind, plain-spoken. Never alarming.
- **Principles**: readable first (large type, high contrast, one task per screen); say what happens next and confirm
  what was saved; forgive mistakes with plain-word errors in both languages; respect slow phones (light screens,
  visible loading, nothing that needs hover); state privacy plainly.
- **Avoid**: generic SaaS dashboards, AI-template looks (hero metrics, identical card grids, glass effects, gradient
  text, coloured side-stripes on cards), anything that feels like a bank app or an alarm.

## Commands

```
flutter pub get
flutter run -d chrome --web-port 8080   # Supabase auth redirects are set for http://localhost:8080
flutter analyze
flutter test
flutter build web
supabase migration new <name>
supabase db push
```

## Code layout and ownership

`lib/README.md` maps every folder to its owner (Jane: patient site, display, admin, `app/`, `core/`;
Mark Joshua: `features/staff/`; Daniel: `config/`, `data/`, `supabase/`, reports, map, prediction).
Before editing, check that the files belong to the person you are working for. Screens call
repositories in `lib/data/`, never Supabase directly. Add routes in `lib/app/routes.dart` and
`lib/app/router.dart`, and access rules in `lib/app/role_guard.dart` (with a test).

## Working rules for agents

- Only one AI agent edits a given area at a time; commit to git between tasks so work can be rolled back.
- Keep code simple and readable; this is a student thesis that the team must be able to explain at defense.
- Run `flutter analyze` before calling work done.
