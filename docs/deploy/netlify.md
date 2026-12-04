# Putting the app online with Netlify

Written for the team member who publishes the app (Daniel). It takes about 10 minutes the first time and
2 minutes after that. The app is a static website: Netlify only serves the files in `build/web`. The data
stays in Supabase.

Live address: **https://intakequeue-luisiana.netlify.app** (change it here if the site is renamed).

## What is in the repo

| File | What it does |
|---|---|
| `web/_headers` | The security headers of `docs/security/hosting-headers.md` (HTTPS only, no framing, nosniff, and so on). Flutter copies it into `build/web`, so every way of deploying sends them. A test (`test/web_headers_test.dart`) checks that its Content-Security-Policy is the one in `web/index.html` plus `frame-ancestors 'none'`. If you change one, change the other. |
| `netlify.toml` | Tells Netlify to serve `build/web`. Its build command is used only if Netlify builds from GitHub (see the end). |
| `web/_redirects` | A plain path such as `/register` or `/display` (typed, or on a printed poster) serves the app instead of "Page not found". `web/flutter_bootstrap.js` then moves it to the app's own address (`/#/register`). |
| `web/flutter_bootstrap.js` | Starts the app and removes the "Loading…" screen of `web/index.html` once the first page is drawn. It is a file, not inline script, so the Content-Security-Policy stays `script-src 'self'`. |

## Publish from your computer (the normal way)

You need Node.js (for `npx`) and the team's Flutter version (3.50.1).

1. Start from an up-to-date `main` with no changes:

   ```
   git checkout main
   git pull
   flutter pub get
   flutter test
   ```

2. Build the website:

   ```
   flutter build web --release
   ```

3. The first time only, log in and link the folder to the site:

   ```
   npx netlify-cli login
   npx netlify-cli link --name intakequeue-luisiana
   ```

   `login` opens Netlify in the browser: click **Authorize**. Nobody needs to share a password or a token.

4. Publish:

   ```
   npx netlify-cli deploy --prod --no-build --dir build/web
   ```

   `--no-build` matters: without it the tool runs the build command of `netlify.toml`, which is meant for
   Netlify's own servers and fails on Windows. It prints the live address when it is done. Open it and check
   that the page loads.

**First deploy only: make the site public.** Netlify may protect a new site so that only people logged in to
the Netlify team can open it (the page answers 401 and asks for a Netlify login). Patients and the waiting
room TV must reach it without a Netlify account, so in the Netlify dashboard open the site, go to
**Project configuration > Access & security > Visitor access**, and turn the protection off. Then
`curl -I https://intakequeue-luisiana.netlify.app` answers `200`.

To try a build without replacing the live site, leave out `--prod`. Netlify then gives a separate test address.

**Going back to an earlier version:** in the Netlify dashboard, open the site, go to **Deploys**, choose an
earlier deploy, then **Publish deploy**. Nothing needs to be rebuilt.

## After the address changes (first time, or a new site name)

The app only works fully when Supabase knows its address.

1. **Supabase dashboard > Authentication > URL Configuration:**
   - Site URL: `https://intakequeue-luisiana.netlify.app`
   - Redirect URLs: `https://intakequeue-luisiana.netlify.app` and `https://intakequeue-luisiana.netlify.app/**`.
     Keep `http://localhost:8080` and `http://localhost:8080/**` while the team still works on the app;
     remove them before any real patient data.

   Without this, the links in password reset and sign-up emails open the wrong address.
2. **The `login` function's allowed addresses:** Supabase dashboard > Edge Functions > Secrets, set
   `ALLOWED_ORIGIN` to `https://intakequeue-luisiana.netlify.app,http://localhost:8080` (no spaces needed,
   separated by a comma). Log in by username or mobile number only works from these addresses.
3. **Check everything:** in `supabase/tests` run

   ```
   npm install
   node preflight.mjs https://intakequeue-luisiana.netlify.app
   ```

   Every line must say PASS. It checks the database, the login function and the security headers.

## Check the headers by hand

```
curl -I https://intakequeue-luisiana.netlify.app
```

The answer must include `strict-transport-security`, `content-security-policy` (with `frame-ancestors 'none'`),
`x-frame-options: DENY`, `x-content-type-options: nosniff`, `referrer-policy` and `permissions-policy`.
https://securityheaders.com gives the same check in the browser.

**Two expected console errors.** On the free plan Netlify adds its own badge script to every page. It tries to
run inline code, which the app's Content-Security-Policy refuses, so the browser console shows two "Executing
inline script violates the following Content Security Policy directive" errors and the badge does not appear.
They come from Netlify, not from the app, and change nothing for users. Do not loosen the policy to allow them.

## Optional: publish automatically when `main` changes

Netlify can build the app itself every time `main` changes. This needs the owner of the GitHub repository to
allow the Netlify app on it, so ask before setting it up.

1. Netlify dashboard > the site > **Site configuration > Build & deploy > Link repository**, choose GitHub and
   `joshua9285/intakequeue-app`, branch `main`.
2. Netlify reads `netlify.toml`: it downloads Flutter 3.50.1, runs `flutter build web --release` and serves
   `build/web`. A build takes about 5 minutes. The free plan has 300 build minutes a month.

This path has not been tried yet. If a build fails, the site keeps the last good version; publish from a
computer instead.

## Costs and limits (free plan)

Netlify's free plan is enough for the pilot: 100 GB of traffic a month. The first visit downloads about 30 MB, so
that is roughly 3,000 first visits a month; later visits use the browser's cache.
