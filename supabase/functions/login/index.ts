// Log in with a mobile number or username. The lookup to an email stays on the
// server, so nobody can search for patients' emails. Email log in does not use this.
import { createClient } from "npm:@supabase/supabase-js@2";

const url = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const options = { auth: { persistSession: false, autoRefreshToken: false } };

// ALLOWED_ORIGIN (a Supabase function secret): the addresses the app is served from, separated by commas,
// for example "https://intakequeue.netlify.app,http://localhost:8080". "*" only until it is set.
const allowed = (Deno.env.get("ALLOWED_ORIGIN") ?? "*").split(",").map((o) => o.trim()).filter((o) => o);

// A browser accepts one address in the answer: the asking page's own, when it is on the list.
const corsFor = (req: Request) => {
  const origin = req.headers.get("Origin") ?? "";
  return {
    "Access-Control-Allow-Origin": allowed.includes("*") ? "*" : allowed.includes(origin) ? origin : allowed[0],
    "Vary": "Origin",
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
  };
};

Deno.serve(async (req) => {
  const cors = corsFor(req);
  const reply = (status: number, body: unknown) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "method_not_allowed" });

  let identifier: unknown, password: unknown;
  try {
    ({ identifier, password } = await req.json());
  } catch {
    return reply(400, { error: "bad_request" });
  }
  if (
    typeof identifier !== "string" || typeof password !== "string" ||
    !identifier.trim() || !password || identifier.length > 254 || password.length > 200
  ) {
    return reply(400, { error: "bad_request" });
  }

  const { data: email, error: lookupError } = await createClient(url, serviceKey, options)
    .rpc("resolve_login_email", { p_identifier: identifier });
  if (lookupError) {
    console.error("lookup failed", lookupError.code);
    return reply(500, { error: "unavailable" });
  }

  // An unknown name still goes through one password check, so both cases look the same.
  const { data, error } = await createClient(url, anonKey, options).auth.signInWithPassword({
    email: email ?? "nobody@invalid.example",
    password,
  });
  if (error || !data.session) {
    if (error?.code === "email_not_confirmed") return reply(400, { error: "email_not_confirmed" });
    if (error?.status === 429) return reply(429, { error: "too_many_attempts" });
    return reply(400, { error: "invalid_credentials" });
  }
  return reply(200, { refresh_token: data.session.refresh_token });
});
