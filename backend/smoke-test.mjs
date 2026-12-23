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
// booking for someone without a smartphone
const away = { lat: -24.640, lng: 25.930 };
const forOther = { name: 'Mma Dineo Kgari', phone: '71234567', consent: true };
ok((await call('POST', '/api/jobs', { trade: 'Plumber', ...away, providerId: 'p1', forOther: { ...forOther, consent: false } }, C)).status === 400, 'someone else: they must agree to a call');
ok((await call('POST', '/api/jobs', { trade: 'Plumber', ...away, providerId: 'p1', forOther: { ...forOther, phone: '74000003' } }, C)).status === 400, 'someone else: not your own number');
const oj = await call('POST', '/api/jobs', { trade: 'Plumber', ...away, providerId: 'p1', forOther }, C);
ok(oj.status === 201 && oj.json.forOther.phone === '+26771234567' && /^\d{4}$/.test(oj.json.forOther.code), 'someone else: booked, customer sees the safety code');
ok(oj.json.loc.lat === away.lat, 'someone else: job at their address');
let ko = (await call('GET', '/api/jobs', null, K)).json.find((j) => j.id === oj.json.id);
ok(ko.forOther && ko.forOther.name === null && ko.forOther.phone === null && ko.forOther.code === null, 'someone else: provider sees no name, number or code before accepting');
await call('POST', `/api/jobs/${oj.json.id}/accept`, {}, K);
ko = (await call('GET', '/api/jobs', null, K)).json.find((j) => j.id === oj.json.id);
ok(ko.forOther.name === 'Mma Dineo Kgari' && ko.forOther.code === oj.json.forOther.code, 'someone else: provider gets name, number and code after accepting');
await call('POST', `/api/jobs/${oj.json.id}/cancel`, {}, C);
const E = await login('74000009', 'New Electrician');
ok((await call('POST', '/api/provider/register', { name: 'Test Sparky', trade: 'Electrician', idNumber: '123456789', ...loc }, E)).status === 400, 'licence required for electricians');
const reg = await call('POST', '/api/provider/register', { name: 'Test Sparky', trade: 'Electrician', idNumber: '123456789', licenceNo: 'EL-2231', years: 4, languages: ['English'], idPhoto: PHOTO, selfie: PHOTO, licencePhoto: PHOTO, ...loc }, E);
ok(reg.status === 201 && reg.json.role === 'provider' && reg.json.provider.application.status === 'pending', 'register with licence and document photos');
ok(reg.json.provider.application.steps.filter((s) => s.done).length === 1, 'application tracker: received');
ok((await call('POST', '/api/provider/online', { online: true }, E)).status === 403, 'cannot go online before verification');
ok((await call('POST', '/api/provider/register', { name: 'Test Sparky', trade: 'Electrician', idNumber: '123456789', licenceNo: 'EL-2231', ...loc }, E)).status === 400, 'cannot apply twice while pending');
ok((await fetch(B + '/admin')).headers.get('content-type').startsWith('text/html'), 'admin page');
ok((await call('GET', '/admin/applications', null, null)).status === 403, 'admin API needs the token');
const ADMIN = process.argv[3] || process.env.ADMIN_TOKEN;
if (ADMIN) {
  const admin = async (method, path, body) => {
    const r = await fetch(B + path, { method, headers: { 'Content-Type': 'application/json', 'X-Admin-Token': ADMIN }, body: body ? JSON.stringify(body) : undefined });
    return { status: r.status, json: await r.json().catch(() => null) };
  };
  const apps = await admin('GET', '/admin/applications');
  const app = apps.json.find((a) => a.phone === '+26774000009');
  ok(app && app.docs.length === 3 && !JSON.stringify(app).includes('base64'), 'application listed without inline photos');
  ok((await admin('GET', `/admin/applications/${app.id}/docs/idPhoto`)).json.photo === PHOTO, 'admin sees the Omang photo');
  ok((await admin('GET', `/admin/providers/${app.id}/verify`)).status === 404, 'decisions need POST');
  ok((await admin('POST', `/admin/providers/${app.id}/advance`)).json.ok, 'documents checked');
  ok((await admin('POST', `/admin/providers/${app.id}/reject`, { reason: 'Licence number does not match.' })).json.ok, 'decline with a reason');
  let em = await call('GET', '/api/me', null, E);
  ok(em.json.provider.application.status === 'rejected' && em.json.provider.application.rejectReason === 'Licence number does not match.', 'applicant sees the reason');
  ok((await admin('GET', `/admin/applications/${app.id}/docs/idPhoto`)).status === 404, 'document photos deleted after the decision');
  const again = await call('POST', '/api/provider/register', { name: 'Test Sparky', trade: 'Electrician', idNumber: '123456789', licenceNo: 'EL-2232', ...loc }, E);
  ok(again.status === 201 && again.json.provider.application.status === 'pending', 're-apply after a decline');
  ok((await admin('POST', `/admin/providers/${app.id}/verify`)).json.ok, 'approve');
  em = await call('GET', '/api/me', null, E);
  ok(em.json.provider.verified && em.json.provider.checks.includes('Licence checked'), 'verified with checks');
  ok((await call('POST', '/api/provider/online', { online: true }, E)).status === 200, 'goes online after approval');
  // in-app ads: added by the team, shown to the right audience, views and taps counted
  const added = await admin('POST', '/admin/ads', { advertiser: 'Smoke Test Hardware', headline: 'Trade prices on fittings', audience: 'customers', cpm: 40, cpc: 2 });
  ok(added.status === 201, 'admin adds an ad');
  const ad = added.json.ads.find((a) => a.advertiser === 'Smoke Test Hardware');
  ok((await call('GET', '/api/ads', null, C)).json.some((a) => a.id === ad.id), 'customer sees the ad');
  ok(!(await call('GET', '/api/ads', null, E)).json.some((a) => a.id === ad.id), 'a provider does not see a customer ad');
  ok((await call('POST', `/api/ads/${ad.id}/view`, {}, C)).status === 200 && (await call('POST', `/api/ads/${ad.id}/tap`, {}, C)).status === 200, 'view and tap recorded');
  const st = (await admin('GET', '/admin/ads')).json.ads.find((a) => a.id === ad.id);
  ok(st.views === 1 && st.taps === 1 && st.earned === 2.04, 'ad earnings: 1 view and 1 tap = P2.04');
  ok((await admin('POST', `/admin/ads/${ad.id}/pause`)).json.ok && !(await call('GET', '/api/ads', null, C)).json.some((a) => a.id === ad.id), 'paused ad hidden');
  ok((await call('POST', `/api/ads/${ad.id}/view`, {}, C)).status === 404, 'paused ad takes no views');
} else console.log('skip - admin flow (pass the ADMIN_TOKEN as the second argument)');
// a provider deletes their account: not mid-job, then profile and sign-in are gone and the customer's history still loads
const dj = await call('POST', '/api/jobs', { trade: 'Plumber', ...loc, providerId: 'p1' }, C);
await call('POST', `/api/jobs/${dj.json.id}/accept`, {}, K);
ok((await call('DELETE', '/api/me', null, K)).status === 409, 'provider cannot delete the account mid-job');
await call('POST', `/api/jobs/${dj.json.id}/done`, {}, K);
const kx = (await call('GET', '/api/me/export', null, K)).json.provider;
ok(kx && kx.profile.name === 'Kabo Molefe' && kx.jobs.some((j) => j.id === dj.json.id) && !JSON.stringify(kx).includes('74000003'), 'provider downloads profile and jobs, no customer number');
ok((await call('DELETE', '/api/me', null, K)).status === 200, 'provider deletes the account');
ok((await call('GET', '/api/me', null, K)).status === 401, 'and is signed out');
ok((await call('GET', '/api/providers/p1/profile', null, C)).status === 404, 'profile gone');
const hist = await call('GET', '/api/jobs', null, C);
ok(hist.status === 200 && hist.json.find((j) => j.id === dj.json.id).provider.name === 'Former provider' && !JSON.stringify(hist.json.map((j) => j.provider)).includes('Kabo'), 'past jobs show "Former provider"');
if (process.argv[3]) {
  const h = { Authorization: 'Bearer ' + process.argv[3], 'X-Admin-Token': process.argv[3] };
  for (const p of ['providers', 'applications', 'reviews', 'queries']) ok((await fetch(B + '/admin/' + p, { headers: h })).status === 200, 'admin ' + p + ' still loads');
}
const exp = await call('GET', '/api/me/export', null, C); ok(exp.status === 200, 'export data');
const web = await fetch(B + '/'); ok(web.status === 200, 'root responds ' + web.headers.get('content-type'));
console.log('ALL PASSED');
