# Security, privacy and accessibility checklist

Written for the three of us and for the thesis panel. It lists what the app does against the standards a health
system in the Philippines is normally measured by, what is still open, and who must act.

**What this is not.** No code review can certify a system. Registration, approval and audits (National Privacy
Commission, DOH, the LGU) are steps the RHU and the school take, not something the software can pass by itself.
This file says where the software helps and where a person at the RHU must act. Status: **Done** means it is in
the code and tested; **Partial** means some of it; **Open** means nobody has done it yet.

## 1. Data Privacy Act of 2012 (RA 10173) and its Implementing Rules

| Requirement | Status | Where / what is left |
|---|---|---|
| Consent and notice before collecting personal data | Done | Privacy notice and consent on registration; consent stored with the patient record. |
| Collect only what is needed (proportionality) | Done | Patients enter basic information only; clinical data is entered by authorised health staff only. |
| Rights to access, correct, erase or block data | Partial | Patient "Privacy requests" page and admin "Data privacy requests" page. No export file for "copy of my data" yet. |
| Access limited by role | Done | Row-level security on every table; staff roles checked again in the database functions. |
| Audit trail of who changed what | Done | Audit log with redacted values for erased records; admin can read it. It only grows: no row can be changed or deleted, except that an erasure empties the patient link and the typed reason. |
| Sensitive data (health) kept confidential | Partial | Public display shows queue numbers only. Medical history and medications are readable by health staff only (migration `20261203140000`, tested, and live on the hosted project). Real patient data has not been used yet; secrets are not in the app or git. |
| Breach notification (NPC and patients within 72 hours) | Partial | Draft procedure in `docs/privacy/rhu-privacy-package.md`; the RHU must approve it and name a contact. |
| Data protection officer and registration with the NPC | Open | The RHU must name its DPO and confirm whether registration applies (checklist in the privacy package). |
| Privacy impact assessment | Partial | Starting point in the privacy package; the RHU completes the open rows. Data is stored in Tokyo: the DPO must confirm that is acceptable. |
| Retention and deletion periods | Partial | Proposal table in the privacy package with every period marked for the RHU to confirm. |

## 2. OWASP ASVS (application security) and OWASP Top 10

| Area | Status | Notes |
|---|---|---|
| Access control enforced on the server | Done | Row-level security and function checks. The app's role guard only hides pages. |
| Authentication and sessions | Done | Supabase Auth. Password reset has a recovery state, a send limit, generic answers and ends all logins after the change. Idle auto-logout: 60 minutes staff, 30 minutes patients, with a warning; also applies after the browser was closed. |
| Password rules | Done | At least 8 characters, a letter and a number, no common passwords on the reset page. Set the same minimum in the Supabase dashboard. |
| Secrets | Done | Only the URL and publishable key are in the app; a build check fails if a secret-looking value appears. |
| Content Security Policy and headers | Partial | CSP and referrer policy are set; the host must send the rest (`hosting-headers.md`). |
| Brute force and bot protection | Open | Needs CAPTCHA and Supabase's rate limits (`docs/database/auth-email-setup.md`). |
| Dependency management | Partial | Few packages; actions are pinned to commits and the build check runs on every pull request. No automated vulnerability alerts; turn on Dependabot in GitHub. |
| Database policy tests | Done | `supabase/tests` (111 checks of access, the queue, records and reports, run on every pull request): not-logged-in access, patient and family limits, each staff role, pending and deactivated accounts, audit log, clinical records, public display. They run on stand-ins for Supabase's login against the migrations in git, so a change made by hand in the dashboard is not seen, and Realtime is not covered. |
| Logging and monitoring | Partial | Database audit log and pgaudit; nobody watches them yet. |

## 3. Accessibility (WCAG 2.1 AA)

| Area | Status | Notes |
|---|---|---|
| Labels, errors read by screen readers, keyboard use | Partial | Form labels and live error notices are in place. Automated check (`test/accessibility_test.dart`): every tappable item has a name and a 48 px target on the patient pages and staff pages. |
| Colour contrast, dark mode | Done (automated) | Theme colours checked for 4.5:1 in light and dark; every patient page passes the text contrast check. |
| Phone layouts | Done (automated) | Patient pages and all admin, staff and report pages open at 360 px wide without overflow. Fixed three overflows found this way. |
| Test with a real screen reader and a real phone | Open | The automated checks cannot replace a person using NVDA or TalkBack on the main flows. |

## 4. Government and health-sector items outside the software

- The system runs independently of DOH systems (iClinicSys, FHSIS). It does not replace them, so DOH
  certification of those systems is not involved. Ask the RHU and the municipal health officer whether the pilot
  needs any written approval.
- Prediction output is labelled "Simulated data, possible trend for staff review, not a diagnosis".
- Ethics or school approval for the pilot, and written permission from the RHU, belong to the thesis process.

## 5. Decisions

Decided on 3 Dec 2026: idle logout of 15 minutes (staff, changed to 60 minutes on 5 Dec 2026) and 30 minutes (patients); the old `lib/preview` app was
removed (it stays in git history). Still needed: a CAPTCHA site key, and the RHU-side items in
`docs/privacy/rhu-privacy-package.md`.
