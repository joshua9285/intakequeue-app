# Supabase Auth settings for password reset (one-time, in the dashboard)

The forgot-password page asks Supabase Auth to email a link. These settings are not in git, so someone with
access to the project (ref `iziadwqrzpoolkzxjuzs`) must set them once. Without step 1 the link will not work.

1. **Authentication > URL Configuration**
   - Site URL: the address the app is served from (for local work `http://localhost:<port>`).
   - Redirect URLs: add the same address, with and without `/#/reset-password`, for every place the app runs.
     Supabase refuses links to any address not on this list, which stops a link being sent to another site.
2. **Authentication > Emails**: check the "Reset password" template still contains `{{ .ConfirmationURL }}`.
   Set the link lifetime (Providers > Email > "OTP expiry") to 3600 seconds or less.
3. **Authentication > Rate limits**: note the emails-per-hour limit. The built-in mailer on the free plan allows
   only a few emails an hour, which is enough for testing but not for a busy pilot day; set up a custom SMTP
   sender if the pilot needs more.
4. **Authentication > Providers > Email**: turn on "Secure password change" and set a minimum password length of 8
   and "Password requirements" to letters and digits (the app asks for 8 or more, a letter and a number, so the server
   must not be weaker: someone can call the sign-up address directly). `supabase/config.jsonc` has both settings, but the
   hosted project only changes when someone sets them in the dashboard or runs `supabase config push`.
   The Account page changes a password without asking for the old one, so "Secure password change" must be on.
   For the `login` function, set the secret `ALLOWED_ORIGIN` to the address where the app is hosted.
5. **Optional, stronger:** Authentication > Attack Protection > enable CAPTCHA (Turnstile or hCaptcha). The app
   would then need the site key added to the reset form.
6. Test once per role: ask for a link, open it, set a password, confirm the old password no longer works and
   other browsers are logged out.

The app only asks for the link and sets the new password; it never sees a secret key.
