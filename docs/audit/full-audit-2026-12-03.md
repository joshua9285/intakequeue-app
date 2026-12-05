# IntakeQueue full audit (security, privacy, UI/UX, government readiness), 3 December 2026

Written for: Jane, Mark Joshua and Daniel, before the live test (Fri 11 Dec), the freeze (Sat 12 Dec) and the adviser verification (Mon 14 Dec).
Scope: `main` at `6b414cf`. This extends `project-audit-2026-12-03.md`; it does not replace it. No source code was changed.

## 0. How far this audit goes (read first)

| Evidence | What I actually did |
|---|---|
| Executed | `flutter analyze` (no issues), `flutter test` (640 passed), `flutter pub outdated` (only 3 transitive packages behind, no direct ones). |
| Read in code | Migrations (22), RLS, grants, `login` edge function, `web/index.html` CSP, router/role guard, session, storage use, display and map code, privacy and hosting docs. |
| Not done | No test against the live Supabase project, no penetration test, no screen-reader or real-device run, no load test, no dependency CVE scan, no secret-history scan. These are listed as "not verified", never as passed. |
| Not verifiable here | The current text and effective dates of RA 12254 and its 2026 IRR, DICT policies, NPC 2023-06, ISO editions. I could not check authoritative sources, so those rows are "not verified". |

Regulatory and standards rows below are technical alignment only. They are not a legal opinion or certification. The DPO, RHU and an authorised official must review them.

## 1. Executive summary

- **Condition:** an advanced prototype (internal estimate about 70%, see section 6). Functionally complete for the thesis scope; the database layer is the strongest part.
- **Strengths:** RLS on every table (loop in `20261202094841_row_level_security.sql`, plus a test "row level security is on for every table"); only 7 lists readable by anon; every `security definer` function sets `search_path` (0 missing, checked by script); no secrets in code or lib; CSP present; display shows numbers only; small map counts hidden; idle logout; audit log is admin-read only with no write policy; password reset gives one answer for all emails; CI runs analyze, tests, build, secret scan and DB access tests.
- **Weaknesses:** nothing is hosted, so HTTPS, headers and CORS are unproven; no CAPTCHA; no MFA for admin; live test not started (0 of 85 checklist items ticked); RHU decisions (DPO, retention) open.
- **Critical vulnerabilities found:** none confirmed in code.
- **Deployment readiness:** CONDITIONAL GO for the controlled pilot with made-up data only. NO-GO for real patient data until the blockers in section 7 are closed.

## 2. Findings register

Severity key as in your brief. "Confirmed" means seen in code or output; "Unverified" means I could not prove it either way.

| ID | Category | Where | Finding | Evidence | Sev. | Recommended fix | Acceptance |
|---|---|---|---|---|---|---|---|
| F-01 | Security config | `supabase/functions/login/index.ts:12` | CORS falls back to `*` when `ALLOWED_ORIGIN` is unset. Confirmed in code; whether the secret is set on the hosted project is unverified. | `Deno.env.get("ALLOWED_ORIGIN") ?? "*"` | MEDIUM | Set the secret once the host address is known. | Preflight from another origin is refused. |
| F-02 | Hosting | `docs/security/hosting-headers.md` | HSTS, `frame-ancestors`, `nosniff`, Permissions-Policy cannot be set from a meta tag. No host exists, so none are in force. `frame-ancestors` is ignored in a meta CSP. | Doc, `web/index.html:26` | HIGH (blocks real use) | Choose a host that sends these headers; run `npm run preflight` against it. | `curl -I` shows every header in the doc. |
| F-03 | Authentication | `supabase/config.jsonc` | No CAPTCHA, no MFA. Brute force depends on Supabase rate limits only. `enable_confirmations: false` in this local file (hosted value unverified). | config lines 261, 308, 352 | MEDIUM (HIGH for admin) | Turnstile key; TOTP for admin and staff if the plan allows. Confirm hosted email confirmation is on. | Admin cannot sign in without a second factor. |
| F-04 | Authentication | `lib/core/utils/reset_throttle.dart` | The reset-link limit is browser-side only. The file says so itself; the real limit is Supabase's email rate limit. | File header comment | LOW | Keep, but record that the server limit is the control. | Documented. |
| F-05 | Authorization | RLS / functions | Tests cover 49 access rules and 19 queue rules (68 `test(` in `supabase/tests`). Whether every staff role pair is covered was not checked line by line. | `access.test.mjs` | LOW | Add the access matrix in section 4 as tests where missing. | Each cell with an "N" has a negative test. |
| F-06 | Audit trail (FIXED AND VERIFIED in repo, not yet applied to the hosted database) | `20261202094834_governance_and_audit.sql` | Audit log has an admin-read policy only, so authenticated users cannot write or alter it. There is no explicit `revoke` and no tamper-evidence, so the table owner/service role could still alter it. Confirmed absence of an immutability trigger. | grep: only `admin_read` | MEDIUM | Add a trigger that rejects UPDATE and DELETE on `audit_logs`; revoke table privileges explicitly. | An UPDATE as any role fails. |
| F-07 | Audit trail (OPEN, reclassified) | `report_exports` | Exports are logged by a client insert (`reports_repository.dart:226`). A client can skip the insert, but cannot forge who did it: a trigger (`private.stamp_recorded_by`) sets `recorded_by` to the signed-in user. The CSV is built in the browser from data the staff member may already read, so a server-side log cannot be forced without moving exports to the server. Documented limit. | code | LOW | Accept for the pilot; revisit only if exports move to the server. | Recorded as accepted limit. |
| F-08 | Privacy | `docs/privacy/rhu-privacy-package.md` | DPO name, retention periods and the NPC registration are RHU decisions and are still open. Not code. | AGENTS.md, privacy package | HIGH for real data | RHU names a DPO and approves periods. | Signed decisions filed. |
| F-09 | Privacy | `lib/app/router.dart:193-196` | Check-in and walk-in take a reference and a patient id in the URL query. These are staff-only routes behind the guard; ids are internal numbers, not names. Browser history on a shared desk PC would hold them. | router lines | LOW | Acceptable for the pilot; note in the privacy package. | Noted. |
| F-10 | Accessibility (PARTLY DONE: keyboard order and focus checked by hand; screen reader not done) | whole app | `Semantics(` used 68 times; WCAG 2.2 AA checks are automated and widget tests only. No screen reader or keyboard-only pass recorded. | grep, tests | MEDIUM | Do one NVDA pass and one keyboard-only pass on patient pages. | Results written in the live-test log. |
| F-11 | Language | `lib/core/i18n/filipino.dart` | About 570 Filipino strings are not reviewed by a Filipino speaker or the RHU. The date picker stays English. Station and service names stay English. | file header, summary | LOW | Jane reviews the file; RHU confirms medical terms. | Review sign-off. |
| F-12 | Continuity | RHU | A paper-fallback exists in the system (`rhu_working_on_paper`, outage log). Offline use of the app itself is not supported. | code | LOW | Include the paper procedure in the live test. | Drill done once. |
| F-13 | Process | `docs/testing/live-test-checklist.md` | 0 of 85 items are ticked. Reliability and usability evidence for the thesis does not exist yet. | checklist | HIGH (thesis) | Run it on Fri 11 Dec. | Log with pass/fail and bugs. |
| F-14 | Supply chain | `pubspec.lock` | Direct packages are current. Dependabot is configured. No CVE scan or SBOM exists. Unverified. | `pub outdated` | LOW | Run `osv-scanner` once; keep Dependabot. | Scan report filed. |
| F-15 | Data integrity | migration `20261203220000` | Daniel's migration is in git. I could not confirm it is applied to the hosted database. | git log | MEDIUM | Daniel runs `supabase migration list`. | Local and remote lists match. |
| F-16 | Residual | Supabase Auth | "Require current password" on password change is off on the hosted plan (noted earlier). | earlier audit | LOW | Accept or upgrade. | Recorded as accepted risk. |

## 3. What I checked and found sound

- **Database access:** RLS on every table; `anon` reads only `ref_barangay`, `ref_facility`, `services`, `stations`, `consent_notices`, `rhu_hours`, `public_queue_board`, the `queue_board` view, and a column-limited `service_disruptions`. `execute` for anon only on `rhu_working_on_paper`.
- **Definer functions:** none lacks a pinned `search_path`.
- **Browser storage:** only theme, language, reset-throttle times and two small session flags. No tokens or patient data are written by app code (the Supabase library keeps its own session).
- **Logging:** zero `print` / `debugPrint` calls in `lib`.
- **Public display:** reads a view with queue number, station and status.
- **Map:** hides small counts ("12+", "few"). Counts only, no rates, as AGENTS.md requires.
- **Role guard:** every route has a rule and a test; staff pages are separate from patient pages.
- **Idle logout:** 60 minutes staff, 30 minutes patients, with warning.

## 4. Access control matrix (intended, from code and tests; confirm on the hosted project)

Y = allowed, N = not allowed, own = own rows only. Roles beyond patient, staff and admin follow `staff_profiles.role`; exact sub-role cells need the DB test in F-05.

| Role | Queue | Patient basic info | Clinical data | Reports / map | Accounts and settings | Audit log | Export |
|---|---|---|---|---|---|---|---|
| Patient (and household members) | own | own | N | N | own account | N | own data request |
| Pending staff | N | N | N | N | N | N | N |
| Front desk staff | Y (check-in, walk-in) | Y | N | N | N | N | N |
| Health staff | Y (call, skip, transfer) | Y | Y (diagnosis, vitals) | read | N | N | N |
| Admin | Y | Y | N by design | Y | Y | read | Y (logged, see F-07) |

Discrepancies to confirm: whether admin should read clinical data (AGENTS.md says clinical entry is by health staff only); F-07.

## 5. Standards matrix (technical alignment only)

| Standard | Requirement | Status | Note |
|---|---|---|---|
| RA 10173 | Consent notice at registration, data subject requests | Partially implemented | Consent notice and privacy requests exist. DPO, retention, PIA, NPC registration are not done (F-08). |
| NPC 2023-06 | Technical security measures | Partially implemented | Encryption in transit is by Supabase; headers and hosting not proven (F-02). |
| OWASP ASVS L2 | Authentication, access control, logging | Partially implemented | Strong access control; MFA, CAPTCHA, tamper-proof logs missing. Not verified line by line. |
| OWASP Top 10 | Injection, XSS, access | Not verified by dynamic test | No SQL built from strings seen in `lib`; Flutter escapes text; CSP present. |
| WCAG 2.2 AA | Contrast, keyboard, reflow, targets | Partially implemented | Text-scale and reflow tests pass; screen reader and keyboard passes not done (F-10). |
| DICT Web Accessibility, RA 7277 | Accessible government web | Not verified | Same as above. |
| RA 12254 and 2026 IRR | E-governance | Not verified | Could not check the current official text. Needs the RHU/LGU to say whether it applies. |
| RA 11032 | Citizen service efficiency | Not verified | Wait-time dashboard supports measurement; no Citizen's Charter mapping done. |
| RA 9470 | Records retention | Not implemented | Needs RHU retention schedule. |
| DOH / FHIR / PSGC | Interoperability | Not applicable by scope | AGENTS.md says the system runs independently of DOH systems. Barangay list is a fixed local list. |
| ISO/IEC 25010 | Quality characteristics | Partially evidenced | Tests cover functional suitability; reliability and usability evidence waits for the live test. |
| ISO 27001, 27701, 22301 | Management systems | Not applicable as certification | Organisational, not a code matter. |

## 6. Readiness scorecard (internal estimate, not a certification)

Scores are my judgment from observed code only. Coverage is partial because nothing ran against a hosted system.

| Category | Weight | Score | Note |
|---|---:|---:|---|
| Functional suitability | 10 | 8.5 | Scope covered; unproven live |
| UI/UX consistency | 10 | 8 | Shared widgets, reflow tests |
| Accessibility | 5 | 3 | No manual AT pass |
| Authentication | 10 | 6.5 | No MFA, no CAPTCHA |
| Authorization | 10 | 8.5 | Strong RLS and tests |
| Cybersecurity | 15 | 10 | Headers/hosting unproven |
| Data privacy | 10 | 6 | RHU decisions open |
| Safety guards and integrity | 10 | 8 | Audit log not tamper-proof; export logged client-side |
| Government requirements | 5 | 2 | Mostly unverified |
| Performance and reliability | 5 | 3 | No load or outage test |
| Architecture | 5 | 4.5 | Clean layers, documented |
| Testing and deployment | 5 | 3 | 640 + 68 tests; live test, host not done |
| **Total** | 100 | **about 71.5** | "Advanced development stage" |

Verification coverage: about 60% of controls were inspected directly; the rest are unverified.

## 7. Deployment recommendation

**CONDITIONAL GO** for a controlled pilot with made-up data only. **NO-GO** for real patient data until:

1. A host with HTTPS and the headers in `hosting-headers.md` exists, `ALLOWED_ORIGIN` and Supabase redirect URLs are set, and `npm run preflight` passes (F-01, F-02).
2. The RHU names a DPO and approves retention (F-08).
3. Admin MFA and CAPTCHA are in place or the risk is signed off (F-03).
4. The live test is run and logged (F-13).

## 8. Remediation roadmap

| Phase | Task | Owner area | Effort | Risk |
|---|---|---|---|---|
| 1 | Host, headers, CORS secret, redirect URLs (F-01, F-02) | Daniel | Small | Low |
| 1 | RHU decisions: DPO, retention (F-08) | Team with RHU | Not code | None |
| 2 | Audit log immutability trigger; server-side export log (F-06, F-07) | Daniel (new migration) | Small | Low |
| 2 | Turnstile CAPTCHA; admin MFA; confirm hosted email confirmation (F-03) | Daniel | Medium | Medium |
| 3 | Confirm migration `20261203220000` applied (F-15) | Daniel | Small | Low |
| 4 | NVDA and keyboard-only pass; Filipino wording review (F-10, F-11) | Jane | Small | None |
| 5 | Add matrix cells as DB tests (F-05) | Daniel | Small | Low |
| 6 | Map to RA 11032 / RA 12254 once the LGU says what applies | Team | Not code | None |
| 7 | Live test Fri 11 Dec, log bugs (F-13); osv-scan (F-14) | All | Medium | None |
| 8 | Handover: institutional accounts instead of personal ones, maintenance owner | Team and RHU | Not code | None |

Nothing in phases 1 to 8 has been started by this audit. Say which to begin.

## 9. Remediation log (what was actually changed)

Nothing is committed. All changes are in the working tree for review.

| Change | Files | Verification |
|---|---|---|
| F-06: the audit log refuses UPDATE, DELETE and TRUNCATE (trigger), and the app roles lose write privileges | `supabase/migrations/20261203230000_audit_log_append_only.sql` (new). **Not applied to the hosted project.** Daniel runs `supabase db push` after review. | 3 new tests in `supabase/tests/access.test.mjs`. Database suite 71 of 71 pass (was 68). Without the migration the owner-level test fails, so the test checks the fix. Limit: a database superuser can still drop the trigger. `audit_log_values` stays editable by the erasure function on purpose (RA 10173 erasure). |
| New defect found in the rendered app: in Filipino the map label "Town center" and the notices "Coming from {barangay}? ..." and "{barangay} is in the town center." stayed English (strings built by hand, so the translation was never applied). | `lib/features/patient/landing/landing_map.dart` | New test `the barangay notice on the first page follows the choice` in `test/core/language_test.dart`. Flutter suite 641 of 641 pass. `flutter analyze` clean. The notice was seen in English in the browser before the fix; the rebuilt page was not re-screenshotted after the fix, only covered by the widget test. |
| Scan for similar misses | patient, display, core, app | 41 interpolated strings checked against their display widgets and the catalogue; all have templates and go through a translating widget. No other miss found. Does not cover text built outside these folders. |
| F-10 keyboard pass (manual, Chromium, first page, 1280 wide) | none | Tab order follows the visual order (Home, Help, Queue Display, language, theme) and the focused item is visibly highlighted. Not done: screen reader, other pages, mobile. |

Checks run at the end: `flutter analyze` (No issues), `flutter test` (641 passed), `npm test` in `supabase/tests` (71 passed). Not run: hosted-project preflight (no host), dependency CVE scan, screen reader, load test.

Still open and needing a decision or someone else: F-01, F-02 (host), F-03 (CAPTCHA key, MFA), F-08 (RHU decisions), F-11 (Filipino wording review), F-13 (live test), F-15 (Daniel confirms the earlier migration is applied).
