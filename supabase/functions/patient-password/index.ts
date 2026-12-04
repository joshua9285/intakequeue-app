// A temporary password for a patient who forgot theirs, given at the RHU desk after staff check the person in front of
// them. Needed because a patient who signed up without an email cannot use "Forgot password".
// Only approved, active front desk staff and admins may call it, only for a patient account, and every use is written to
// the audit log. The new password is returned once, to be told to the patient, who changes it on the Account page.
//
// Deploy: supabase functions deploy patient-password --no-verify-jwt   (it checks the caller's login itself)
// Secrets: ALLOWED_ORIGIN (the same as for `login`).
import { createClient } from "npm:@supabase/supabase-js@2";

const url = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const options = { auth: { persistSession: false, autoRefreshToken: false } };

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

// Easy to read aloud and to type on a phone: no 0/O, 1/l/I. Letters and digits, so it meets the password rules.
const letters = "abcdefghjkmnpqrstuvwxyz";
const digits = "23456789";
const pick = (set: string) => set[crypto.getRandomValues(new Uint32Array(1))[0] % set.length];
const temporaryPassword = () =>
  Array.from({ length: 6 }, () => pick(letters)).join("") + Array.from({ length: 4 }, () => pick(digits)).join("");

Deno.serve(async (req) => {
  const cors = corsFor(req);
  const reply = (status: number, body: unknown) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "method_not_allowed" });

  const admin = createClient(url, serviceKey, options);

  // Who is asking: the staff member's own login, sent by the app.
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: caller } = await admin.auth.getUser(token);
  if (!caller?.user) return reply(401, { error: "not_logged_in" });
  const { data: staff } = await admin.from("staff_profiles").select("role, approval_status").eq("user_id", caller.user.id)
    .maybeSingle();
  const { data: callerProfile } = await admin.from("user_profiles").select("is_active").eq("user_id", caller.user.id)
    .maybeSingle();
  if (
    !staff || staff.approval_status !== "approved" || !["front_desk", "admin"].includes(staff.role) ||
    !callerProfile?.is_active
  ) {
    return reply(403, { error: "not_allowed" });
  }

  let patientId: unknown;
  try {
    ({ patient_id: patientId } = await req.json());
  } catch {
    return reply(400, { error: "bad_request" });
  }
  if (typeof patientId !== "number") return reply(400, { error: "bad_request" });

  // Only the account holder's own record leads to a login, and only a patient login may be changed here.
  const { data: patient } = await admin.from("patients").select("account_user_id, relationship_to_holder")
    .eq("id", patientId).maybeSingle();
  if (!patient?.account_user_id || patient.relationship_to_holder !== "self") return reply(404, { error: "no_account" });
  const { data: account } = await admin.from("user_profiles").select("account_type, is_active")
    .eq("user_id", patient.account_user_id).maybeSingle();
  if (!account || account.account_type !== "patient" || !account.is_active) return reply(404, { error: "no_account" });

  const password = temporaryPassword();
  const { error: updateError } = await admin.auth.admin.updateUserById(patient.account_user_id, { password });
  if (updateError) {
    console.error("update failed", updateError.status);
    return reply(500, { error: "unavailable" });
  }

  await admin.from("audit_logs").insert({
    actor_user_id: caller.user.id,
    actor_role: staff.role,
    action: "override",
    table_name: "auth.users",
    record_id: patient.account_user_id,
    patient_id: patientId,
    changed_fields: ["password"],
    reason: "Temporary password given at the RHU desk",
  });

  return reply(200, { temporary_password: password });
});
