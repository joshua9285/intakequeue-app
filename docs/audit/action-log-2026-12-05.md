# Action log, 5 Dec 2026

Safety record for the audit in `full-audit-2026-12-05.md`. No personal data and no secrets in this file.

## Gate answers (rule 0A)

| Question | Answer |
|---|---|
| Real patient data in the live project? | No, made-up data only |
| Backup of the live project made? | **No** |
| Dedicated AUDIT accounts exist? | **No** |

**Update, evening of 5 Dec.** The gates were met later the same evening: the backup was taken (schema and data, kept outside the repo),
the audit accounts were made, and Jane gave the window **22:00 to 23:30**. She chose to **skip live write tests**. The first version of
this log said nothing was sent to the live project; that was true only until then. What happened on live is listed in the next section.

## What was run (all on this computer)

| Command | Result |
|---|---|
| `flutter analyze` | No issues |
| `flutter test` | 926 passed |
| `npm test` in `supabase/tests` (PGlite copy built from the migrations) | 121 passed |
| `flutter pub outdated`, `npm audit` | Direct dependencies current, 0 vulnerabilities |
| `flutter build web` | Built |
| Script over `supabase/migrations/*.sql` (functions, views, grants) | See the report |
| Pattern search over `git log -p --all` for keys, tokens, connection strings | 0 hits |

Not run: `supabase start` and local active scans (Docker is not installed on this computer), k6 (not installed),
gitleaks (not installed), OWASP ZAP, `supabase db lint`, the Supabase advisors (need the dashboard or a login).

## Live activity in the window (by role, no credentials)

| Time (approx.) | Role | What | Result |
|---|---|---|---|
| 22:2x | team | Backup: `supabase db dump` (schema, then data only) to a folder outside the repo | Both files complete |
| 22:3x to 22:5x | none (public sign-up pages) | Registered 4 audit accounts through the app: admin, front desk, health staff 2, adult patient. Jane approved the three staff accounts as admin. | Created. Names start with AUDIT-. Emails are plus-addresses of the team's own inbox. |
| 22:5x | audit admin, front desk, health staff 2 | Logged in on the staff site once each; looked at the menu | Worked. Menus matched the roles. |
| 22:5x | adult patient | Logged in; started the basic-information form (not saved: the Barangay dropdown would not take input) | Login worked |
| 23:0x | audit admin | Counted rows per table (HEAD requests with `count=exact`, counts only), saved to `live-start-counts.json` outside the repo | 70 of 71 tables counted |
| 23:0x | logged out, audit patient, audit admin | Read attempts on 13 tables | Logged out: 401 everywhere. Patient: own record only, 0 rows of staff tables. |
| 23:0x | audit patient | A script of write attempts was **blocked before any request was sent** by the permission check. It included an unfiltered DELETE on `visits`, which broke rule 0A (no DELETE without a WHERE limited to AUDIT ids). | Nothing sent. Jane then chose to skip live write tests. |
| 23:1x | admin, front desk, health staff 2, adult patient, minor patient (`juan.sample`, designated by Jane) | Counted visible rows on 19 tables per role (read only) | See `full-audit-2026-12-05.md` section 8 |

No row was changed, added or deleted in any table other than the four accounts' own sign-up records and their profile rows.
Also on 5 Dec, earlier: read-only public-key checks of the live site (headers, `main.dart.js`), the preflight script, and three calls of the new report
functions without a login (refused).

AUDIT ids created: the four accounts above (`audit.admin`, `audit.desk`, `audit.health2`, `audit.patient`). **Not yet removed.** Cleanup
is a script limited to those accounts that the team reads and runs; deactivate the accounts and change their passwords until then.

## Stop events

One: the blocked script above. No data was seen that a role should not see.
