# CLAUDE.md

Flutter + Supabase app for RHU (Rural Health Unit) queue management and barangay health service mapping.

Planned features (from `README.md`): online appointments, digital patient intake, queue management, staff dashboard, barangay-level service mapping, predictive analytics.

## Status

Fresh `flutter create` scaffold: `lib/main.dart` is still the counter template. `supabase_flutter` is initialized in `main()` with settings from `lib/config/supabase_config.dart`; the schema is in `supabase/migrations/` (documented in `docs/database/`) and applied to the hosted project (all tables are empty). Make schema changes in new migration files; never edit applied ones.

## Commands

```
flutter pub get
flutter run -d chrome
flutter analyze
flutter test
flutter test test/widget_test.dart   # single file
```

## Notes

- Primary target is web (`README.md`: "web-based"). Other platform folders are generated defaults.
- The Dart package is `intakequeue_app` (the repo folder's hyphen isn't valid in a package name), so imports are `package:intakequeue_app/...`.
- `.env` files are gitignored. Never commit secrets, and never put the Supabase service-role/secret key in the Flutter client; it ships to users. Enforce access to patient data with row-level security.
