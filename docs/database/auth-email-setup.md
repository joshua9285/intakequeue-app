# Supabase Auth settings for password reset (one-time, in the dashboard)

The forgot-password page asks Supabase Auth to email a link. These settings are not in git, so someone with
access to the project (ref `iziadwqrzpoolkzxjuzs`) must set them once. Without step 1 the link will not work.

Status: steps 1 to 4 were set on 3 December 2026 for `http://localhost:8080`. Password reset, log in by username and mobile
number, email to outside addresses, sign-up and email confirmation were then tried and work.
On 4 December the hosted address `https://intakequeue-luisiana.netlify.app` was added to step 1 (localhost kept while the
team still works locally; remove it before any real patient data) and `ALLOWED_ORIGIN` was set to both addresses.

1. **Authentication > URL Configuration**
   - Site URL: the address the app is served from (for local work `http://localhost:8080`).
   - Redirect URLs: the same address, alone and followed by `/**`, for every place the app runs
     (`http://localhost:8080` and `http://localhost:8080/**`). The app returns to the plain address.
     Supabase refuses links to any address not on this list, which stops a link being sent to another site.
     When the app is hosted, use its exact address and remove the localhost ones.
2. **Authentication > Emails**: the "Reset password" template must contain `{{ .ConfirmationURL }}`. The default templates are used;
   the dashboard only opens their source once custom SMTP is set.
3. **Email sending**: the built-in mailer sends **only to members of the Supabase organization**, a few emails an hour.
   Patients and most staff get nothing, so custom SMTP is on: a Gmail account made for the project (`smtp.gmail.com`, port 465,
   an app password). The password is entered in the dashboard only, never in git or the app.
   Authentication > Rate limits allows 30 emails an hour.
4. **Authentication > Providers > Email**
   - Minimum password length 8, "Letters and digits" (the forms ask for the same), "Email OTP expiration" 3600 seconds or less.
   - "Secure password change" **off**: when on, anyone logged in for more than 24 hours must type an emailed code, and the app
     has no field for it, so Change password would fail.
   - "Require current password when updating" **off**: the app does not send the current password with the change, so turning it on
     would stop the patient Account page and the staff Set your password page. The Account page checks it by signing in again instead.
   - "Confirm email" **on** (needs step 3). The link opened in the same browser logs the person in: a patient continues with the
     basic information, staff wait for approval. On another device they log in after opening it.
     The link works for one hour. "Send the link again" is on the sign-up page and appears when log in is refused as not confirmed.
   - For the `login` function, set the secret `ALLOWED_ORIGIN` to the address where the app is hosted.
5. **Optional, stronger:** Authentication > Attack Protection > enable CAPTCHA (Turnstile or hCaptcha). Not before
   the app sends its token: it would block log in, sign-up and reset.
6. Test once per role: ask for a link, open it in the same browser, set a password, confirm the old password no longer works and
   other browsers are logged out.

The app only asks for the link and sets the new password; it never sees a secret key.
