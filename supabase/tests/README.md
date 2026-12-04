# Database tests

They check who may read and change what: someone not logged in, a patient, another patient, front desk, health staff,
admin, and pending, rejected or deactivated accounts. They also check that a day in the queue works.

```
cd supabase/tests
npm ci
npm test
```

Needs Node 22 or newer. No Docker and no Supabase login: `setup.mjs` builds a throwaway database in memory (PGlite)
from `supabase/migrations`, adds made-up people, and every check is undone afterwards. GitHub runs it on every pull request.

- `setup.mjs`: the database and the made-up people.
- `access.test.mjs`: the rules, one sentence each.
- `queue.test.mjs`: a day in the queue, through the functions the screens call.
- `records.test.mjs`: patient records, linked duplicates, privacy requests, accounts and report totals.

`npm run preflight` is different: it looks at the **hosted** project with only the public key (no login, no changes) and
says PASS or FAIL for what a logged-out visitor can and cannot do, whether the latest migration is applied, and whether the
`login` function is deployed. Give it the app's address to also check the host's security headers:
`node preflight.mjs https://where-the-app-is-hosted`. It is not part of `npm test` because it needs the internet.

Limits: the parts Supabase provides (logins, `auth.uid()`, roles) are small stand-ins, and the migrations that set up pgaudit
and pg_cron are skipped (the scheduled check itself is tested). The tests cover the migrations in git, so a change made by hand in the Supabase dashboard is not seen.
