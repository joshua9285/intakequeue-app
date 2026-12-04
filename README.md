# intakequeue-app

Web-based Integrated Queue Management and Barangay Health Service Mapping System for Rural Health
Units (RHUs). Features online appointments, digital patient intake, queue management, staff
dashboard, barangay-level service mapping, and predictive analytics.

Undergraduate thesis prototype, Southern Luzon State University, College of Engineering.
Pilot site: RHU Luisiana, Laguna. Flutter (web only) + Supabase.

| Researcher | Builds |
|---|---|
| Jane Arianne A. Gaela | patient site, public display, admin screens, shared `app/` and `core/` |
| Mark Joshua B. Cajayon | staff site: front desk and station queue |
| Daniel Alexander M. Virtusio | database (`supabase/`), `config/`, `data/`, reports, barangay map, prediction |

## Start here

Use Flutter **3.50.1** (stable, Dart 3.14 or newer) so everyone builds the same app. The same version runs the
automatic checks on every pull request (`.github/workflows/checks.yml`).

```
flutter pub get
flutter run -d chrome --web-port 8080
```

Always serve the app at `http://localhost:8080`. Supabase only sends password reset and sign-up links back to
that address (see `docs/database/auth-email-setup.md`); another port opens a page that cannot finish the reset.
In VS Code, the "IntakeQueue (Chrome, localhost:8080)" launch setting already uses this port.

To publish the app online (Netlify), follow `docs/deploy/netlify.md`.

The app connects to the team's Supabase project using the URL and publishable key in
`lib/config/supabase_config.dart`. Never put the secret key anywhere in the app or in git.
Before a pull request: `flutter analyze` and `flutter test` must pass.

## Database

The schema is in `supabase/migrations/` and already applied to the hosted project. It holds
test data from `supabase/samples/`. Change it only with a new migration file (`supabase migration new <name>`), then
`supabase db push`. Documentation: `docs/database/` (ERD, data dictionary).

## Where things are

- `AGENTS.md`: project rules (scope, privacy, security). Read it first; AI agents follow it too.
- `lib/README.md`: every folder, its owner, and how a placeholder screen becomes a real one.
- `docs/database/`: ERD and data dictionary.
- `docs/flowchart/`: system flowchart, 22 figures.
- `docs/architecture/`: architecture and team split.
- `docs/roadmap/`: 12-day sprint to the adviser check on Dec 14, 2026.

## Rules that matter most

- Row Level Security on every table; screens never call Supabase directly, only `lib/data/`.
- The app holds only the Supabase URL and publishable key.
- Made-up patient data only (Data Privacy Act of 2012). No real names or photos from the RHU.
- The public display shows queue numbers only, never names.
