# Front-end pages

Screen designs in `lib/preview/`, separate from the real app (`lib/main.dart`). Run with `flutter run -d chrome -t lib/main_preview.dart`. When building a real screen in `lib/features/`, reuse its layout from here.

User interface only. Addresses below are the preview's own. Sample data comes from `lib/preview/sample_data.dart`; nothing is saved, login is not checked, and any address can be opened. Do not deploy the preview or enter real patient data. Figures refer to the system flowchart; tables are described in `docs/database/`.

| Address | Purpose | Flowchart | Main tables |
|---|---|---|---|
| `/`, `/login`, `/services`, `/privacy` | Entry, services, privacy notice | | services, consent notices |
| `/display` | Public queue, numbers only | Fig. 15 | queue board, disruptions |
| `/patient/login`, `register`, `forgot`, `/new-password` | Patient accounts | Fig. 2 | patients, consents |
| `/patient/book`, `appointments` | Book, reschedule, cancel | Fig. 3, 4 | appointments, slots, purposes |
| `/patient/queue`, `/patient` | Live queue and dashboard | Fig. 5 | queue entries |
| `/patient/visits`, `profile`, `family`, `account`, `privacy` | Own records and consents | Fig. 2, 17 | patients, visits, consents, privacy requests |
| `/staff/login`, `register`, `pending`, `denied`, `change-password` | Staff accounts, approved by admin | | staff |
| `/staff/checkin` | Check in a booking | Fig. 8 | appointments, visits |
| `/staff/walkin`, `book` | Walk-in, desk booking | Fig. 9, 10, 13 | patients, visits, queue entries |
| `/staff/visits`, `appointments`, `patients` | Today's visits and records | Fig. 10, 13, 14 | visits, appointments, patients |
| `/staff/emergency`, `disruptions`, `outage`, `close-day` | Exceptions | Fig. 13, 21 | disruptions, outages |
| `/staff/station` | Call, serve, record | Fig. 11, 12 | queue steps, clinical tables |
| `/staff/corrections` | Same-day corrections | Fig. 14 | audit log |
| `/staff/reports`, `map`, `prediction` | Reports, barangay map, trend | Fig. 18, 19 | report views, simulated data |
| `/admin/...` (13 pages) | Staff, services, stations, schedules, calendar, purposes, rules, lists, notices, duplicates, privacy, simulated data, audit | Fig. 16, 17 | matching setup tables |
