# Full audit, 5 Dec 2026 (repository and local checks only)

**Scope of this run.** The first part was repository and local checks only, because the backup and AUDIT accounts did not exist yet.
Later the same evening the backup was taken, the audit accounts were made and a window (22:00 to 23:30) was given, so section 8
adds the live read-only checks and the role checks. **Live write tests were skipped** at the team's decision, and the load test,
the full checklist and the interface checks are still to do (`action-log-2026-12-05.md`). It builds on `full-audit-2026-12-03.md` and does not repeat what that one fixed.

## 1. Summary

| | Start | End |
|---|---|---|
| `flutter analyze` | no issues | no issues |
| Flutter tests | 926 pass | 927 pass (one added) |
| Database tests (PGlite) | 121 pass | 121 pass |
| Dependencies | direct all current, 0 npm vulnerabilities | same |
| Findings | | 1 fixed, 7 proposed or to verify |

## 2. Findings

| ID | Severity | Area | Where | What was wrong | Status | Owner |
|---|---|---|---|---|---|---|
| A-01 | Low | Hosting | `web/` | No `robots.txt` and no noindex: search engines could list the site, including the staff and admin login pages. | **Fixed** on `audit/hosting-noindex`: `robots.txt` (Disallow all), `X-Robots-Tag: noindex, nofollow`, a meta tag, and a test in `test/web_headers_test.dart` | Jane |
| A-02 | Medium | Edge functions | `supabase/functions/{login,patient-signup,patient-password}/index.ts`, the `allowed` line | If the secret `ALLOWED_ORIGIN` is not set, the functions answer `Access-Control-Allow-Origin: *` (fail open). The secret is set for `login` (checklist, 4 Dec). The checklist does not say it is set for the other two, and they are not ticked as deployed. | **Proposed**: with no secret, send no CORS header. Needs a redeploy, so Daniel runs it. | Daniel |
| A-03 | Info | Database | `public_queue_board` | Readable without login and includes `queue_entry_id` and `service_id`. Neither names a person, and the access test pins the exact column list. Kept: the display needs it. | No action | Daniel |
| A-04 | Medium | Auth | Supabase | CAPTCHA is not on for patient sign-up and password reset (`docs/security/standards-checklist.md` lists it as open). Needs a site key. | **Needs team decision** (enable only with the team's OK) | Jane, Daniel |
| A-05 | Medium | Process | repository | No secret scanner and no Dependabot. A pattern search of the whole git history found no key, token or connection string, but that is not gitleaks. | **Proposed**: add Dependabot, and run gitleaks once on a computer that has it | Daniel |

| A-06 | Low | Usability | `lib/app/` (Jane) | An expired email link (`error_code=otp_expired` in the address) ends on a bare "Page not found". | **Proposed**: show "This link has expired. Request a new one." | Jane |
| A-07 | Medium | Auth | patient sign-up | A patient who gave an email logged in at once, before confirming it. Staff accounts were refused until confirmed. May be the intended mobile-only path. | **To verify** with Daniel (`patient-signup`) | Daniel |
| A-08 | Info | Least privilege | `staff_profiles` | Front desk and health staff can list all 6 staff profiles. Patients and the minor see none. Decide whether desk needs the full list. | **Needs team decision** | Daniel |

Checked and fine (from the catalog tests that already run in `npm test`, plus a read of the migrations):
- Row Level Security is on for every table, and every view uses `security_invoker`.
- Without a login only these can be read: consent notices, the two queue boards, barangays, facility, RHU hours, service delays, services and stations. Nothing can be written, no function can be called except the one yes/no `rhu_working_on_paper`, and no private table is open to the app.
- Nobody logged in can empty a table. All 93 `SECURITY DEFINER` functions set a `search_path`.
- The report functions added on 5 Dec (diagnosis counts, data quality) refuse anyone not logged in (live: 401) and refuse desk staff for diagnoses (database test).
- The Edge functions log only error codes, not names or values.
- Headers: HSTS, CSP with `frame-ancestors 'none'`, nosniff, referrer and permissions policies, and `no-cache` on the page. The live check on 5 Dec passed.

## 3. Objectives and scope

Taken from the earlier audit, the tests and the current code. **Not re-walked on the live site in this run.**

| Objective | Where | Verdict |
|---|---|---|
| 1 Queue management | booking, check-in, walk-in, call next, recall, skip, transfer, close the day, display, my queue | Complete in code and tests; live walk-through open |
| 2 Barangay mapping | map with barangay, service, sex and age filters, counts only, small counts hidden | Complete |
| 3 Integration | one Supabase database for patient and staff site; services, stations and lists come from the database | Complete in code; live check open |
| 4 Evaluation support | demo script and sample data exist; the app does not compute Likert means; reports, report pack and privacy summary added 5 Dec | Complete; test accounts for the pilot do not exist yet |
| Predictive analytics (locked scope) | separate panel, simulated data, label on every output, moving average against a simple model, no outbreak declaration | Complete |

Outside scope: none found. Added on 5 Dec and inside scope: report pack, leading diagnoses, privacy summary, all counts only.

## 4. Laws and standards

Only the headings you listed. **No citation was checked against an official source in this run, so no article or circular
number is given**, and the unchecked rows say "to verify".

| Item | What the app does | Gap | Status |
|---|---|---|---|
| RA 10173 (Data Privacy Act), IRR, NPC circulars | consent notice at registration, basic information only for patients, clinical data staff only, privacy requests page, audit log, RLS, Privacy summary page | The RHU privacy policy, DPO contact, retention period and breach procedure are the RHU's to write (`docs/privacy/rhu-privacy-package.md`) | Partly met; RHU items open |
| DOH-DOST-PhilHealth health information privacy guidelines | staff-only clinical data, counts-only reports | to verify | to verify |
| RA 9994, RA 7277, RA 10754, pregnant and other priority groups | a priority lane exists and its rules are database data | The RHU must confirm the rules | to verify |
| RA 11032, RA 8792, RA 10175, RA 11223, DICT standards | plain steps and waiting times are shown; access is logged | to verify | to verify |
| WCAG 2.2 AA, ISO/IEC 25010, OWASP | text-size (200 percent) and accessibility tests run in `flutter test`; access-control items are covered by the database tests | A screen reader and phone check is still open (`project-audit-2026-12-03.md`, step 6) | Partly met |

## 5. Remaining risks a prototype accepts

- The Supabase free plan has no point-in-time restore and no uptime promise.
- Live behaviour per role has not been tested with real sessions: checklist sections 3 and 4 are open.
- The `reschedule_called_by` exposure noted earlier is still with Daniel.
- No load test has been run.

## 6. Recommendations (inside the locked scope)

| When | What |
|---|---|
| Before the pilot | Take the backup, make the AUDIT accounts, and run the live checklist and the live part of this audit, read-only first. Set `ALLOWED_ORIGIN` for all three functions and apply A-02. Decide on CAPTCHA. |
| Before the pilot | The RHU's data protection officer reviews the privacy package. Confirm priority rules, retention and the DPO contact. |
| During the pilot | Test on a budget Android phone on a slow connection, and with a screen reader. Keep the checklist's bug log. |
| After the thesis | Fuller accessibility audit, a load test, Dependabot and a secret scanner in the repository's automatic checks. |
| Beyond this study's scope (Chapter V) | SMS reminders, DOH system integration, native apps. |

## 7. Still to do when the gates are met

1. Backup, the made-up AUDIT accounts (1 admin, 1 front desk, 2 health staff, 2 patients including a minor) in a gitignored file, and an agreed time window.
2. Starting state of the live project (migration list and row counts), then the read-only attempts as logged-out and as a patient against another AUDIT account's rows.
3. The whole live checklist, and a k6 run of at most 20 users and 2 minutes on read-only endpoints.
4. Remove the AUDIT data with a script the team reviews, then compare the counts.
5. `supabase db lint`, the two Supabase advisors, and a local stack (needs Docker) for active tests.

## 8. Live checks on the evening of 5 Dec (read only)

Rows visible per role, counts only, 19 tables. "Own" means the person's own record and family.

| Table | Admin | Front desk | Health staff 2 | Adult patient | Minor patient |
|---|---|---|---|---|---|
| patients | 13 | 13 | 5 | 1 | 1 |
| visits | 6 | 6 | 5 | 0 | 1 (own) |
| queue_entries | 20 | 20 | 20 | 0 | 4 (own) |
| consultations, diagnoses, vital signs | 0 | 0 | 3, 3, 2 | 0 | 0 |
| audit_logs | 1888 | 0 | 0 | 0 | 0 |
| report_exports, privacy requests, duplicate flags | all | 0 | 0 | 0 | own requests only |
| staff_profiles | 6 | 6 | 6 | 0 | 0 |
| simulated_visits | 173781 | 173781 | 173781 | 0 | 0 |

Read: patients see only themselves; the audit log, exports, privacy requests and duplicate flags are admin only; clinical rows are visible to health
staff and not to front desk. Health staff see 5 of 13 patients (those at their stations), which is least privilege working. Admin sees 0 clinical rows;
the report functions let admin see diagnosis *counts*, which matches "clinical information entered by health staff only". Logged out: 401 on every
protected table. All five audit logins worked.

Not done: live write tests (skipped by the team), the 20-user read load test, the walk of the whole checklist, interface checks at three widths,
WCAG checks, and removing the audit accounts.
