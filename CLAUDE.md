# CLAUDE.md

Flutter + Supabase app for RHU (Rural Health Unit) queue management and barangay health service mapping.

Planned features (see README.md): online appointments, digital patient intake, queue management, staff dashboard, barangay-level service mapping, and predictive analytics. Primary target is web.

## Stack

- **Frontend:** Flutter (Dart package name `intakequeue_app`)
- **Backend:** Supabase (Postgres, Auth, Realtime, Storage) via `supabase_flutter`, initialized in `lib/main.dart`. Use the global `supabase` client.

## Commands

```sh
flutter pub get            # install dependencies
flutter run -d chrome --dart-define-from-file=.env.json   # run web locally; .env.json holds SUPABASE_URL + SUPABASE_PUBLISHABLE_KEY
flutter analyze            # static analysis (lints from analysis_options.yaml)
flutter test               # run tests
flutter build web          # production web build
```

## Conventions

- App code lives in `lib/`, tests in `test/`.
- Never commit Supabase keys or other secrets; `.env` / `.env.*` are gitignored. Pass config via `--dart-define` or a gitignored env file.
- Schema changes go through Supabase migrations (`supabase/migrations/`), not ad-hoc SQL in the dashboard. Enable Row Level Security on every table holding patient data.
