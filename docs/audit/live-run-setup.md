# Before the live audit run: what the team does first

Rule 0A of the audit: no backup, no live testing. Do these four steps, then tell Claude "ready". Claude never sees the
database password or the `service_role` key.

## 1. Backup (Daniel or Jane)

Supabase dashboard > Database > Backups, or on your own computer:

```
supabase db dump --remote=iziadwqrzpoolkzxjuzs -f backups/before-audit.sql
supabase db dump --remote=iziadwqrzpoolkzxjuzs --data-only -f backups/before-audit-data.sql
```

`backups/` is gitignored. It can hold personal data, so keep it off GitHub and shared drives.

## 2. Made-up accounts

Seven people, every name starts with `AUDIT-`, fake mobile numbers (`0900000000x`). Use `you+audit-admin@gmail.com` style
addresses, which reach your own inbox, so the confirmation emails arrive.

| Role | How it is made |
|---|---|
| Admin | Already exists (the first admin). Use a made-up admin login, or make one by SQL as for the first admin. |
| Front desk, 2 health staff | `/staff/register`, confirm the email, then as admin approve and set the role (health staff: tick "May enter diagnosis categories"). Then run `supabase/samples/4_assign_health_staff.sql`. |
| Adult patient, minor patient | `/register`. The minor has a birthdate under 18 and a guardian name and number. |

## 3. Accounts file

Copy `audit-accounts.example.json` to `audit-accounts.local.json` (gitignored) and fill it in. Give Claude only the path.
Claude does not print or copy the passwords.

## 4. Time window

Outside RHU clinic hours. Write the date, start and end in the file. Claude stops at the end of the window.

After the run: change or delete the AUDIT accounts, and run a cleanup script limited to the AUDIT ids that the team has read.
