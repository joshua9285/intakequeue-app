// Read-only check of the HOSTED project with only the public (publishable) key. No logins, no changes.
// Run:  node preflight.mjs            (checks the project)
//       node preflight.mjs https://where-the-app-is-hosted.example   (also checks the security headers of the app)
// Not part of `npm test`: it needs the internet and looks at the real project.
import { readFileSync } from 'node:fs';

const config = readFileSync(new URL('../../lib/config/supabase_config.dart', import.meta.url), 'utf8');
const url = process.env.SUPABASE_URL ?? config.match(/https:\/\/[a-z0-9]+\.supabase\.co/)[0];
const key = process.env.SUPABASE_KEY ?? config.match(/(sb_publishable_[\w-]+|eyJ[\w.-]+)/)[1];
const appUrl = process.argv[2];

let failed = 0;
const show = (ok, text, note = '') => {
  if (!ok) failed++;
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${text}${note ? `  (${note})` : ''}`);
};
const call = async (method, path, body, headers = {}) => {
  const r = await fetch(url + path, {
    method,
    headers: { apikey: key, Authorization: `Bearer ${key}`, 'Content-Type': 'application/json', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await r.text();
  let json = null;
  try { json = JSON.parse(text); } catch { /* not JSON */ }
  return { status: r.status, json, headers: r.headers };
};

// Anyone not logged in may read the public display data, in the RHU order, and nothing else.
const stations = await call('GET', '/rest/v1/stations?select=station_id,name&order=step_order.asc');
show(stations.status === 200 && stations.json.length >= 4, 'stations are readable without login', `${stations.json?.length} stations`);
const board = await call('GET', '/rest/v1/queue_board?select=queue_label,is_priority,station_name,status,called_at,sort_key');
show(board.status === 200, 'the queue board is readable without login');
show(board.status === 200 && board.json.every((row) => !Object.keys(row).some((k) => /name$/.test(k) && k !== 'station_name')), 'the queue board has no personal columns');
for (const table of ['patients', 'appointments', 'visits', 'patient_consents', 'staff_profiles', 'system_outages', 'audit_logs']) {
  const r = await call('GET', `/rest/v1/${table}?select=*&limit=1`);
  show(r.status === 401 || (r.status === 200 && r.json.length === 0), `${table} gives nothing without login`, `status ${r.status}`);
}
for (const [fn, args] of [['call_next_patient', { p_station_id: 'ST1' }], ['possible_existing_record', { p_first_name: 'a', p_last_name: 'b', p_birthdate: '2000-01-01' }]]) {
  const r = await call('POST', `/rest/v1/rpc/${fn}`, args);
  show(r.status === 401 && r.json?.code === '42501', `${fn} is refused without login`, r.status === 404 ? 'missing: run supabase db push' : `status ${r.status}`);
}
const paper = await call('POST', '/rest/v1/rpc/rhu_working_on_paper', {});
show(paper.status === 200 && typeof paper.json === 'boolean', 'the "working on paper" answer exists (latest migration applied)', paper.status === 404 ? 'missing: run supabase db push' : `answer: ${paper.json}`);

// The login function and its allowed origin.
const login = await call('POST', '/functions/v1/login', { identifier: 'nobody-preflight', password: 'x' });
show(login.status === 400 && login.json?.error === 'invalid_credentials', 'the login function is deployed and refuses an unknown person', `status ${login.status}`);
const cors = await call('OPTIONS', '/functions/v1/login', undefined, { Origin: 'https://example.org', 'Access-Control-Request-Method': 'POST' });
const origin = cors.headers.get('access-control-allow-origin');
console.log(`${origin === '*' ? 'WARN' : 'INFO'}  login allows requests from: ${origin ?? 'nothing'}${origin === '*' ? '  (set the ALLOWED_ORIGIN secret once the app is hosted)' : ''}`);

// Auth settings that anyone can read.
const settings = await (await fetch(`${url}/auth/v1/settings`, { headers: { apikey: key } })).json();
show(settings.mailer_autoconfirm === false, 'email confirmation is required before a new account works');
show(!settings.external?.anonymous_users, 'anonymous sign-ins are off');
console.log('INFO  these cannot be read from outside and must be checked in the dashboard: password rules (letters and digits), custom SMTP, redirect URLs, "Require current password"');

// The host's headers, when an address is given.
if (appUrl) {
  const r = await fetch(appUrl);
  const h = r.headers;
  show(appUrl.startsWith('https://'), 'the app is served over HTTPS');
  show(/max-age=\d{6,}/.test(h.get('strict-transport-security') ?? ''), 'Strict-Transport-Security is sent');
  show(/frame-ancestors/.test(h.get('content-security-policy') ?? '') || !!h.get('x-frame-options'), 'the app cannot be put in a frame (frame-ancestors or X-Frame-Options)');
  show(h.get('x-content-type-options') === 'nosniff', 'X-Content-Type-Options: nosniff is sent');
}

console.log(failed ? `\n${failed} check(s) failed.` : '\nAll checks passed.');
process.exit(failed ? 1 : 0);
