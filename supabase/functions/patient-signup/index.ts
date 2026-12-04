// Patient sign-up without an email: a mobile number or a username, and a password.
// Many RHU patients have no email, and "Confirm email" is on for the whole project, so this account is made on the
// server, already confirmed, with a placeholder address that never receives mail (the .invalid domain is reserved
// for exactly that, RFC 2606). The patient logs in with the mobile number or username through the `login` function.
// Sign-up WITH an email does not use this; it goes to Supabase Auth and confirms the email as before.
//
// Deploy: supabase functions deploy patient-signup --no-verify-jwt   (anyone may sign up; it checks its input itself)
// Secrets: ALLOWED_ORIGIN (the same as for `login`).
import { createClient } from "npm:@supabase/supabase-js@2";

const url = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const options = { auth: { persistSession: false, autoRefreshToken: false } };

// Must match placeholderEmailDomain in lib/data/models/new_account.dart, which hides these addresses on screen.
const placeholderDomain = "no-email.intakequeue.invalid";

const allowed = (Deno.env.get("ALLOWED_ORIGIN") ?? "*").split(",").map((o) => o.trim()).filter((o) => o);
const corsFor = (req: Request) => {
  const origin = req.headers.get("Origin") ?? "";
  return {
    "Access-Control-Allow-Origin": allowed.includes("*") ? "*" : allowed.includes(origin) ? origin : allowed[0],
    "Vary": "Origin",
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
  };
};

// The same rules as the app's form and the database (user_profiles checks, PasswordRules).
const usernameRule = /^[A-Za-z][A-Za-z0-9._-]{2,29}$/;
const mobileRule = /^(09\d{9}|\+639\d{9})$/;
const toLoginMobile = (v: string) => (v.startsWith("09") ? "+63" + v.slice(1) : v);
const passwordOk = (p: string) => p.length >= 8 && p.length <= 72 && /[A-Za-z]/.test(p) && /\d/.test(p);

Deno.serve(async (req) => {
  const cors = corsFor(req);
  const reply = (status: number, body: unknown) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "method_not_allowed" });

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return reply(400, { error: "bad_request" });
  }
  const username = typeof body.username === "string" ? body.username.trim() : "";
  const mobile = typeof body.mobile_number === "string" ? body.mobile_number.replace(/[\s-]/g, "") : "";
  const password = typeof body.password === "string" ? body.password : "";

  if (!username && !mobile) return reply(400, { error: "identifier_required" });
  if (username && !usernameRule.test(username)) return reply(400, { error: "bad_request" });
  if (mobile && !mobileRule.test(mobile)) return reply(400, { error: "bad_request" });
  if (!passwordOk(password)) return reply(400, { error: "weak_password" });

  const admin = createClient(url, serviceKey, options);

  // One login per mobile number and per username. The same server-only lookup as `login` (any letter case);
  // the database's unique rules still refuse a duplicate that slips past, see below.
  const loginMobile = mobile ? toLoginMobile(mobile) : null;
  for (const identifier of [username, loginMobile]) {
    if (!identifier) continue;
    const { data: found, error: lookupError } = await admin.rpc("resolve_login_email", { p_identifier: identifier });
    if (lookupError) {
      console.error("lookup failed", lookupError.code);
      return reply(500, { error: "unavailable" });
    }
    if (found) return reply(409, { error: "identifier_taken" });
  }

  const email = `${crypto.randomUUID()}@${placeholderDomain}`;
  const { error: createError } = await admin.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    // Read by the handle_new_user trigger, which can only make a patient here.
    user_metadata: {
      account_type: "patient",
      ...(username ? { username } : {}),
      ...(loginMobile ? { mobile_number: loginMobile } : {}),
    },
  });
  if (createError) {
    console.error("create failed", createError.status, createError.code);
    // Two sign-ups with the same number at the same moment: the database's unique rule refuses the second, and
    // Supabase Auth reports it as a database error.
    const taken = /database error/i.test(createError.message ?? "");
    return reply(taken ? 409 : 500, { error: taken ? "identifier_taken" : "unavailable" });
  }

  // Log the new account in, as an email sign-up without confirmation would.
  const { data, error } = await createClient(url, anonKey, options).auth.signInWithPassword({ email, password });
  if (error || !data.session) {
    console.error("first log in failed", error?.status);
    return reply(500, { error: "unavailable" });
  }
  return reply(200, { refresh_token: data.session.refresh_token });
});
