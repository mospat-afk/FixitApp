// End-to-end smoke test against a running backend. Usage: node smoke.mjs http://localhost:3000
const B = process.argv[2] || 'http://localhost:3000';
const ok = (c, m) => { if (!c) { console.error('FAIL:', m); process.exit(1); } console.log('ok -', m); };
async function call(method, path, body, token) {
  const r = await fetch(B + path, { method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}) }, body: body ? JSON.stringify(body) : undefined });
  return { status: r.status, json: await r.json().catch(() => null) };
}
async function login(phone, name) {
  const o = await call('POST', '/api/otp', { phone });
  const v = await call('POST', '/api/otp/verify', { phone, code: o.json.devCode, name, locationConsent: 'manual' });
  return v.json.token;
}
const C = await login('74000003', 'Test Customer'); ok(C, 'customer login');
const K = await login('72000002'); ok(K, 'provider (Kabo) login');
const me = await call('GET', '/api/me', null, K); ok(me.json.role === 'provider', 'Kabo is provider');
await call('POST', '/api/provider/online', { online: true }, K);
const loc = { lat: -24.67, lng: 25.96 };
const near = await call('GET', `/api/nearby?lat=${loc.lat}&lng=${loc.lng}`, null, C); ok(Array.isArray(near.json) || near.json, 'nearby');
const m = await call('GET', `/api/match?trade=Plumber&lat=${loc.lat}&lng=${loc.lng}`, null, C); ok(m.json.length > 0, 'match plumbers: ' + m.json.length);
const prof = await call('GET', `/api/providers/p1/profile?lat=${loc.lat}&lng=${loc.lng}`, null, C); ok(prof.json && prof.json.name, 'profile');
const PHOTO = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
const job = await call('POST', '/api/jobs', { trade: 'Plumber', ...loc, landmark: 'Blue gate', urgency: 'Now', note: 'Leak', providerId: 'p1', photo: PHOTO }, C); ok(job.status === 201 && job.json.hasPhoto, 'job created with photo #' + job.json.id);
ok((await call('GET', `/api/jobs/${job.json.id}/photo`, null, K)).status === 404, 'provider cannot see photo before accepting');
let pj = await call('GET', '/api/jobs', null, K); const pjob = pj.json.find((j) => j.id === job.json.id); ok(pjob && pjob.loc === null, 'provider sees offer without exact pin');
ok((await call('POST', `/api/jobs/${job.json.id}/accept`, {}, K)).status === 200, 'accept');
pj = await call('GET', '/api/jobs', null, K); ok(pj.json.find((j) => j.id === job.json.id).loc, 'pin revealed after accept');
ok((await call('GET', `/api/jobs/${job.json.id}/photo`, null, K)).json.photo === PHOTO, 'provider sees photo after accepting');
const share = await call('POST', `/api/jobs/${job.json.id}/share`, {}, C); ok(share.json.url && share.json.url.includes('/t/'), 'share link ' + share.json.url);
const tok = share.json.url.split('/t/')[1];
const sv = await call('GET', '/api/shared/' + tok); ok(sv.status === 200 && sv.json.position && sv.json.provider.name === 'Kabo M', 'shared trip shows provider live');
ok(!JSON.stringify(sv.json).includes('+267'), 'shared trip has no phone numbers');
ok((await fetch(B + '/t/' + tok)).headers.get('content-type').startsWith('text/html'), 'shared trip page');
await call('PUT', '/api/me/location', { lat: loc.lat + 0.0003, lng: loc.lng }, K);
const cj = await call('GET', '/api/jobs', null, C); ok(['arrived', 'onway'].includes(cj.json[0].status), 'customer status: ' + cj.json[0].status);
ok((await call('POST', `/api/jobs/${job.json.id}/done`, {}, K)).status === 200, 'done');
ok((await call('POST', `/api/jobs/${job.json.id}/rate-customer`, { stars: 5 }, K)).status === 200, 'provider rates customer');
ok((await call('POST', `/api/jobs/${job.json.id}/rate-customer`, { stars: 4 }, K)).status === 409, 'only once');
ok((await call('POST', `/api/jobs/${job.json.id}/rate`, { stars: 5, text: 'Great work' }, C)).status === 200, 'rate');
ok((await call('GET', '/api/shared/' + tok)).status === 404, 'share link expires when the job ends');
const E = await login('74000009', 'New Electrician');
ok((await call('POST', '/api/provider/register', { name: 'Test Sparky', trade: 'Electrician', idNumber: '123456789', ...loc }, E)).status === 400, 'licence required for electricians');
ok((await call('POST', '/api/provider/register', { name: 'Test Sparky', trade: 'Electrician', idNumber: '123456789', licenceNo: 'EL-2231', ...loc }, E)).status === 201, 'register with licence');
const exp = await call('GET', '/api/me/export', null, C); ok(exp.status === 200, 'export data');
const web = await fetch(B + '/'); ok(web.status === 200, 'root responds ' + web.headers.get('content-type'));
console.log('ALL PASSED');
