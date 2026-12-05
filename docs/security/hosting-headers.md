# Security headers the host must send

`web/index.html` sets a Content Security Policy and a referrer policy in meta tags. A page cannot set the headers
below from inside itself, so whoever hosts the built app (`flutter build web`) must send them. Check with
https://securityheaders.com or `curl -I <address>` after deploying.

**Netlify (the team's host):** `web/_headers` sends all of them; see `docs/deploy/netlify.md`.

| Header | Value | Why |
|---|---|---|
| `Strict-Transport-Security` | `max-age=31536000; includeSubDomains` | Browsers use HTTPS only. Serve the app over HTTPS only. |
| `Content-Security-Policy` | the same value as the meta tag, plus `; frame-ancestors 'none'` | Stops other sites from putting the app in a frame (clickjacking). |
| `X-Content-Type-Options` | `nosniff` | Browsers do not guess file types. |
| `Referrer-Policy` | `strict-origin-when-cross-origin` | Links never leak full addresses. |
| `Permissions-Policy` | `camera=(), microphone=(), geolocation=(), payment=()` | The app uses none of these. |
| `X-Robots-Tag` | `noindex, nofollow` | Search engines do not list the pilot site. `web/robots.txt` and a meta tag say the same. |
| `Cache-Control` for `index.html` | `no-cache` | A fixed bug or security patch reaches people on the next visit. |

If the app is pointed at another Supabase project, `connect-src` already allows any `*.supabase.co` address.
A custom Supabase domain must be added to `connect-src`.
