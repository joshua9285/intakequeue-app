# Privacy package for RHU Luisiana (draft for the RHU to confirm)

Written for the RHU's data protection officer and the municipal health officer, and for the thesis panel.
Everything marked **[RHU to confirm]** is a decision only the RHU (or the LGU) can make; the team has filled in
only what the system itself does. Nothing here is legal advice. Check each point against the Data Privacy Act of
2012 (RA 10173), its Implementing Rules and the National Privacy Commission (NPC) circulars in force.

## 1. Who is responsible

| Role | Name | Contact |
|---|---|---|
| Personal information controller (the RHU, through the municipal health officer) | [RHU to confirm] | [RHU to confirm] |
| Data protection officer (DPO) | [RHU to name one] | [RHU to confirm] |
| System administrator for the pilot (the RHU admin account holder) | [RHU to confirm] | [RHU to confirm] |
| Technical contacts (thesis team) | Jane Arianne A. Gaela, Mark Joshua B. Cajayon, Daniel Alexander M. Virtusio | [team to confirm] |

The DPO receives privacy requests and complaints, is the contact for the NPC, and approves the retention
schedule below.

## 2. What the system holds (from the data dictionary)

- **Patients (basic information only):** name, birthdate, sex, barangay, contact number, guardian for minors.
- **Visits:** queue number, services and stations used, timestamps (queued, called, started, completed, skipped).
- **Clinical information, entered by authorised health staff only:** a diagnosis category and optional vitals.
  Not a full health record.
- **Accounts and audit trail:** login email or username, staff roles, and a log of who changed which record.
- Health information is **sensitive personal information** under the Act. The prototype is meant for pilot
  testing; until the RHU approves a pilot with real patients, the team uses made-up data only.

Public display: queue numbers only, never names.

## 3. Breach procedure (draft)

A personal data breach is any event that exposes, loses, alters or destroys personal data without authority.

1. **Anyone** who notices one (lost device, wrong person saw records, strange account activity, a suspicious
   email asking for a password) tells the DPO and the admin **immediately** and writes down the time.
2. **Contain (admin, within the hour):** deactivate the affected staff accounts (Staff accounts page), ask the
   thesis team to rotate the Supabase keys and passwords if a key may be exposed, and keep the audit log as is.
3. **Assess (DPO, same day):** what data, how many people, was it sensitive, could it cause serious harm.
   The audit log and database logs show who read or changed what.
4. **Notify:** where the NPC rules require it, the DPO notifies the NPC and the affected patients **within 72
   hours** of knowing about the breach. [RHU to confirm the current circular and the form to use.]
5. **Fix and record:** the team fixes the cause, the DPO keeps a written record of every incident (also those not
   reported) and reviews what changes the system or the process needs.

## 4. Retention schedule (proposal)

The system does not delete anything automatically. Admin can complete erase or withdraw requests.

| Data | Proposed keeping time | Reason |
|---|---|---|
| Patient basic information and visits | [RHU to confirm: follow the RHU's and DOH's records rules] | Needed for service records. |
| Clinical categories and vitals | [RHU to confirm] | Same. |
| Queue data of a single day | [RHU to confirm] | Used for waiting-time reports. |
| Audit log | [RHU to confirm; keep at least as long as the records it covers] | Shows who changed what. |
| Privacy requests | [RHU to confirm] | Proof the request was handled. |
| Simulated datasets | Until the thesis ends | Made up, no personal data. |
| Accounts of staff who left | Deactivate at once; delete when the DPO agrees | Access control. |

When a keeping time ends, the DPO tells the admin which records to erase, and the admin handles it through the
Data requests page so the action is logged.

## 5. Privacy impact assessment (starting point)

| Question | Answer from the system | Open |
|---|---|---|
| Why is the data collected? | To run the queue and map service use by barangay at the RHU. | Purpose wording approved by the RHU. |
| Is only the needed data collected? | Patients give basic information only; clinical data only by health staff. | RHU confirms the fields. |
| Who can see it? | Patients see their own rows; staff see what their role needs (row-level security); admin sees more. | RHU confirms which staff get which role. |
| Where is it stored? | Supabase (Postgres), project region ap-northeast-1 (Tokyo). | Data stored outside the Philippines: DPO to confirm this is acceptable and whether a data sharing or outsourcing agreement with Supabase applies. |
| How is it protected? | HTTPS, login, row-level security, audit log, password reset safeguards, idle auto-logout, no secrets in the app. | Hosting headers (docs/security/hosting-headers.md), CAPTCHA, database policy tests. |
| Can people use their rights? | Privacy requests page for patients; admin completes requests. | No "copy of my data" export file yet. |
| Main risks | Wrong staff access, lost or shared passwords, a left-open screen, a mistake in a security rule, an unavailable free-plan service. | Test each role against the real database before real patients. |

## 6. Approvals and registration checklist [RHU / school to confirm]

- [ ] DPO named and known to patients (notice on the registration page).
- [ ] Whether the RHU must register its data processing system or DPO with the NPC (check the current NPC
      circular on registration).
- [ ] Written permission from the RHU and the municipal health officer for the pilot.
- [ ] School or ethics approval for the pilot, as the college requires.
- [ ] Decision on storing data outside the Philippines (Supabase region), and any agreement needed.
- [ ] Retention periods and breach procedure approved by the DPO.
- [ ] Staff briefed: strong passwords, never share, log out, report anything odd.
- [ ] Real-patient pilot only after the above and after the full role test in `docs/audit/`.
