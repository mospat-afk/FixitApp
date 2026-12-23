// Engine rules from the brief. Run: node --test
'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { createEngine } = require('./core');

function finishedJob(e, customer, stars) {
  const A = e.api;
  const j = A.createJob({ phone: customer, name: 'Test C', trade: 'Plumber', lat: -24.67, lng: 25.96, providerId: 'p1' });
  assert.ok(A.accept(j.id, 'p1').ok);
  assert.ok(A.markDone(j.id, 'p1').ok);
  if (stars) assert.ok(A.rate(j.id, customer, stars, '').ok);
  return j;
}

test('three ratings of 2 or below put a provider under review', () => {
  const e = createEngine();
  for (let i = 0; i < 2; i++) finishedJob(e, '7400001' + i, 2);
  assert.ok(!e.api.findProvider('p1').underReview);
  finishedJob(e, '74000019', 1);
  assert.ok(e.api.findProvider('p1').underReview);
});

test('three low ratings from providers put a customer under review', () => {
  const e = createEngine();
  for (let i = 0; i < 3; i++) {
    const j = finishedJob(e, '74000020', 0);
    assert.ok(e.api.rateCustomer(j.id, 'p1', 2).ok);
  }
  assert.ok(e.state.users['+26774000020'].underReview);
});

test('the nearest free provider gets 5 minutes, a reminder, then the offer moves on', () => {
  let t = 0;
  const pushes = [];
  const e = createEngine({ now: () => t, push: (to, m) => pushes.push({ to, title: m.title, body: m.body }) });
  const j = e.api.createJob({ phone: '74000030', trade: 'Plumber', lat: -24.669, lng: 25.971 });
  assert.strictEqual(j.offeredTo, 'p1'); // Kabo is closest to Tlokweng
  assert.strictEqual(j.offerExpires, 5 * 60000);
  assert.ok(pushes.some((p) => p.title === 'New job request' && /5 min to accept/.test(p.body)));
  t = 2.5 * 60000; e.api.expireOffers();
  assert.strictEqual(j.offeredTo, 'p1', 'still his after 2.5 minutes');
  assert.ok(!pushes.some((p) => p.title === 'Still waiting for you'), 'no reminder yet');
  t = 3 * 60000; e.api.expireOffers(); e.api.expireOffers();
  assert.strictEqual(pushes.filter((p) => p.title === 'Still waiting for you').length, 1, 'one reminder with 2 minutes left');
  assert.ok(/2 min left/.test(pushes.find((p) => p.title === 'Still waiting for you').body));
  t = 5 * 60000 + 1000; e.api.expireOffers();
  assert.notStrictEqual(j.offeredTo, 'p1');
  assert.strictEqual(j.status, 'offered');
  assert.ok(pushes.some((p) => p.title === 'Request passed on' && p.to === '+26772000002'), 'Kabo is told it moved on');
  // the window can be longer, never shorter
  assert.strictEqual(createEngine({ offerMinutes: 2 }).OFFER_SECONDS, 5 * 60);
  assert.strictEqual(createEngine({ offerMinutes: 10 }).OFFER_SECONDS, 10 * 60);
});

test('arrival is detected within 80 m and the trail is deleted after rating', () => {
  const e = createEngine();
  const A = e.api;
  const j = A.createJob({ phone: '74000040', trade: 'Plumber', lat: -24.67, lng: 25.96, providerId: 'p1' });
  A.accept(j.id, 'p1');
  A.updateLocation('p1', -24.66, 25.96);
  assert.strictEqual(j.status, 'onway');
  A.updateLocation('p1', -24.6705, 25.96);
  assert.strictEqual(j.status, 'arrived');
  A.markDone(j.id, 'p1'); A.rate(j.id, '74000040', 5, '');
  assert.deepStrictEqual(j.trail, []);
});

test('share links only work while the job is active', () => {
  const e = createEngine();
  const A = e.api;
  const j = A.createJob({ phone: '74000050', trade: 'Plumber', lat: -24.67, lng: 25.96, providerId: 'p1' });
  A.accept(j.id, 'p1');
  assert.ok(A.shareTrip(j.id, '74000050', 'tok-1234567890').ok);
  assert.ok(A.sharedTrip('tok-1234567890').position);
  assert.ok(!A.shareTrip(j.id, '74000099', 'x').ok, 'only the customer can share');
  A.cancel(j.id, '74000050');
  assert.strictEqual(A.sharedTrip('tok-1234567890'), null);
});

test('provider applications move through checks, can be declined and re-applied', () => {
  const e = createEngine();
  const A = e.api;
  const PHOTO = 'data:image/png;base64,iVBORw0KGgo=';
  assert.ok(!A.registerProvider({ phone: '74000060', name: 'Neo K', trade: 'Electrician', idNumber: '123456789' }).ok, 'licence required');
  const r = A.registerProvider({ phone: '74000060', name: 'Neo K', trade: 'Electrician', idNumber: '123456789', licenceNo: 'EL-1', years: 6, idPhoto: PHOTO, licencePhoto: PHOTO });
  assert.ok(r.ok);
  const p = r.provider;
  assert.strictEqual(A.applicationStatus(p).status, 'pending');
  assert.ok(p.docs.idPhoto && p.docs.licencePhoto && !p.docs.selfie);
  assert.ok(!A.match('Electrician', -24.655, 25.91).some((x) => x.p.id === p.id), 'not matched before verification');
  assert.ok(A.advanceApplication(p.id));
  assert.ok(p.checks.includes('Licence checked'));
  assert.ok(A.rejectProvider(p.id, 'Licence expired'));
  assert.strictEqual(p.docs, null, 'documents deleted after the decision');
  assert.ok(!A.verifyProvider(p.id), 'a declined application cannot be approved');
  const again = A.registerProvider({ phone: '74000060', name: 'Neo K', trade: 'Electrician', idNumber: '123456789', licenceNo: 'EL-2' });
  assert.ok(again.ok);
  assert.strictEqual(again.provider.id, p.id);
  assert.ok(A.verifyProvider(p.id));
  const now = A.findProvider(p.id);
  assert.strictEqual(A.applicationStatus(now).status, 'verified');
  assert.ok(A.applicationStatus(now).steps.every((s) => s.done));
  assert.ok(!A.registerProvider({ phone: '74000060', name: 'Neo K', trade: 'Plumber', idNumber: '123456789', licenceNo: 'x12' }).ok, 'verified providers cannot re-apply');
});

test('each provider has one trade', () => {
  const e = createEngine();
  const A = e.api;
  assert.ok(!A.registerProvider({ phone: '74000070', name: 'Kago M', idNumber: '123456780' }).ok, 'a trade is needed');
  assert.ok(!A.registerProvider({ phone: '74000070', name: 'Kago M', trade: 'Astronaut', idNumber: '123456780' }).ok, 'only known trades');
  assert.ok(!A.registerProvider({ phone: '74000070', name: 'Kago M', trades: ['Painter', 'Tiler'], idNumber: '123456780' }).ok, 'one trade only');
  const noLic = A.registerProvider({ phone: '74000070', name: 'Kago M', trade: 'Electrician', idNumber: '123456780' });
  assert.ok(!noLic.ok && /electrician/.test(noLic.msg), 'licensed trades need the licence');
  const r = A.registerProvider({ phone: '74000070', name: 'Kago M', trade: 'Electrician', idNumber: '123456780', licenceNo: 'EL-9' });
  assert.ok(r.ok);
  assert.strictEqual(r.provider.trade, 'Electrician');
  assert.strictEqual(r.provider.trades, undefined);
  A.verifyProvider(r.provider.id);
  assert.ok(r.provider.checks.includes('Licence checked'));
  A.setOnline(r.provider.id, true);
  A.updateLocation(r.provider.id, -24.655, 25.91);
  assert.ok(A.match('Electrician', -24.655, 25.91).some((x) => x.p.id === r.provider.id), 'matched for their trade');
  assert.ok(!A.match('Painter', -24.655, 25.91).some((x) => x.p.id === r.provider.id), 'not for other trades');
  // older clients that send a one-item list still work
  assert.strictEqual(A.registerProvider({ phone: '74000071', name: 'Old App', trades: ['Gardener'], idNumber: '123456781' }).provider.trade, 'Gardener');
  // sample providers have one trade each
  assert.ok(e.state.providers.every((p) => !p.trades));
  assert.ok(!A.match('Tiler', -24.669, 25.971).some((x) => x.p.id === 'p1'), 'Kabo is a plumber only');
});


test('customers can report a problem; FixIt Protect claims; the team decides', () => {
  let t = 1000000;
  const e = createEngine({ now: () => t, cover: { limit: 3000 } });
  const A = e.api;
  const C = '74000080';
  const job = A.createJob({ phone: C, name: 'Lesedi', trade: 'Plumber', lat: -24.632, lng: 25.932, providerId: 'p1' });
  assert.deepStrictEqual(job.cover, { name: 'FixIt Protect', fee: 0, limit: 3000, days: 7 });
  assert.ok(!A.canReport(job), 'nothing to report before anyone accepted');
  A.accept(job.id, 'p1'); A.arrive(job.id, 'p1'); A.markDone(job.id, 'p1'); A.rate(job.id, C, 1, 'Still leaking');
  assert.ok(!A.openCase({ jobId: job.id, phone: '74000099', reason: 'damage', details: 'Water on the floor everywhere' }).ok, 'only the customer');
  assert.ok(!A.openCase({ jobId: job.id, phone: C, reason: 'no_show', details: 'He never came at all to us' }).ok, 'he arrived');
  assert.ok(!A.openCase({ jobId: job.id, phone: C, reason: 'overcharged', details: 'Charged me P400 not P150', claimAmount: 250 }).ok, 'claims only for damage, poor work, not fixed');
  const r = A.openCase({ jobId: job.id, phone: C, reason: 'damage', details: 'The pipe burst after he left and flooded the kitchen', claimAmount: 4500 });
  assert.ok(r.ok);
  assert.strictEqual(r.case.claim.amount, 3000, 'capped at the cover limit');
  assert.ok(!A.openCase({ jobId: job.id, phone: C, reason: 'other', details: 'And another thing here' }).ok, 'one open query per job');
  assert.ok(A.replyToCase(r.case.id, 'p1', 'The pipe was old; I told her it needed replacing.').ok);
  assert.ok(!A.replyToCase(r.case.id, 'p2', 'Not my job at all').ok, 'only the job\'s provider replies');
  assert.ok(A.resolveCase(r.case.id, { outcome: 'redo', note: 'A second plumber will replace the pipe.' }).ok);
  const follow = A.findJob(r.case.followUpJobId);
  assert.ok(follow && follow.followUpOf === job.id && follow.offeredTo !== 'p1', 'free follow-up goes to another provider');
  assert.strictEqual(r.case.claim.status, 'declined', 'a redo instead of a payout');
  assert.strictEqual(A.findProvider('p1').upheldCases, 1);
  assert.ok(!A.resolveCase(r.case.id, { outcome: 'refund' }).ok, 'decided once');
  // a booking without cover, then the 7-day window
  const j2 = A.createJob({ phone: C, trade: 'Plumber', lat: -24.632, lng: 25.932, providerId: 'p1', protect: false });
  assert.strictEqual(j2.cover, null);
  A.accept(j2.id, 'p1'); A.arrive(j2.id, 'p1'); A.markDone(j2.id, 'p1');
  assert.ok(!A.openCase({ jobId: j2.id, phone: C, reason: 'poor_work', details: 'Very messy work left behind', claimAmount: 200 }).ok, 'no claim without cover');
  t += 8 * 86400000;
  assert.ok(!A.canReport(j2), 'window closed after 7 days');
  // a safety report upheld puts the provider under review at once
  const j3 = A.createJob({ phone: C, trade: 'Electrician', lat: -24.65, lng: 25.925, providerId: 'p3' });
  A.accept(j3.id, 'p3');
  const s = A.openCase({ jobId: j3.id, phone: C, reason: 'conduct', details: 'He was rude and threatening at the gate' });
  assert.ok(s.ok && s.case.urgent);
  A.resolveCase(s.case.id, { outcome: 'refund' });
  assert.ok(A.findProvider('p3').underReview);
});

test('a customer can confirm there was no problem; the cover stays', () => {
  const e = createEngine();
  const A = e.api;
  const C = '74000081';
  const job = A.createJob({ phone: C, trade: 'Plumber', lat: -24.632, lng: 25.932, providerId: 'p1' });
  A.accept(job.id, 'p1');
  assert.ok(!A.confirmNoProblem(job.id, C).ok, 'not before the provider arrived');
  A.arrive(job.id, 'p1'); A.markDone(job.id, 'p1');
  assert.ok(!A.confirmNoProblem(job.id, '74000099').ok, 'only the customer');
  assert.ok(A.confirmNoProblem(job.id, C).ok);
  assert.ok(job.noProblemAt > 0);
  assert.strictEqual(e.state.cases.length, 0, 'nothing is opened');
  assert.ok(A.canReport(job), 'can still report later while covered');
  assert.ok(A.openCase({ jobId: job.id, phone: C, reason: 'not_fixed', details: 'It started leaking again today' }).ok);
  assert.ok(!A.confirmNoProblem(job.id, C).ok, 'not while a report is open');
});

test('a customer can book for someone without a smartphone', () => {
  const e = createEngine({ random: () => 0.5 });
  const A = e.api;
  const C = '74000082';
  const at = { lat: -24.640, lng: 25.930 }; // the grandmother's house, not where the booker is
  const base = { phone: C, name: 'Neo', trade: 'Plumber', lat: at.lat, lng: at.lng, providerId: 'p1' };
  assert.ok(A.createJob(Object.assign({}, base, { forOther: { name: 'M', phone: '71234567', consent: true } })).error, 'a name is needed');
  assert.ok(A.createJob(Object.assign({}, base, { forOther: { name: 'Mma Dineo', phone: '123', consent: true } })).error, 'a usable number');
  assert.ok(A.createJob(Object.assign({}, base, { forOther: { name: 'Mma Dineo', phone: C, consent: true } })).error, 'not your own number');
  assert.ok(A.createJob(Object.assign({}, base, { forOther: { name: 'Mma Dineo', phone: '71234567' } })).error, 'they agreed to a call');
  assert.strictEqual(e.state.jobs.length, 0, 'nothing booked on an error');
  const job = A.createJob(Object.assign({}, base, { forOther: { name: 'Mma Dineo Kgari', phone: '71 234 567', consent: true } }));
  assert.deepStrictEqual(job.forOther, { name: 'Mma Dineo Kgari', phone: '+26771234567', code: '5500' });
  assert.deepStrictEqual(job.loc, at, 'the job is at their address');
  assert.strictEqual(job.customerPhone, '+26774000082', 'the booker tracks, rates and reports');
  A.accept(job.id, 'p1');
  const told = e.state.jobs.length && A.jobsFor(C)[0];
  assert.ok(told.forOther.code === '5500');
  // landline numbers work too: 7 digits
  assert.ok(!A.createJob(Object.assign({}, base, { providerId: 'p2', forOther: { name: 'Rra Pule', phone: '3912345', consent: true } })).error);
  // deleting the booker's account removes the other person's details
  A.deleteAccount(C);
  assert.ok(e.state.jobs.every((j) => j.forOther === null));
});

test('the person booked for gets a text when a provider accepts, and if it is cancelled', () => {
  const texts = [];
  let reply = 'sent';
  const e = createEngine({ random: () => 0.5, sms: (to, text, done) => { texts.push({ to, text }); done(reply); } });
  const A = e.api;
  const C = '74000083';
  A.createJob({ phone: C, name: 'Neo Sebina', trade: 'Electrician', lat: -24.65, lng: 25.925 }); // makes the user, with a name
  e.state.jobs.length = 0;
  const job = A.createJob({ phone: C, trade: 'Plumber', lat: -24.64, lng: 25.93, providerId: 'p1', forOther: { name: 'Mma Dineo Kgari', phone: '71234567', consent: true } });
  assert.strictEqual(texts.length, 0, 'nothing before a provider accepts');
  A.accept(job.id, 'p1');
  assert.strictEqual(texts.length, 1);
  assert.strictEqual(texts[0].to, '+26771234567');
  assert.strictEqual(texts[0].text, 'FixIt: Kabo M, a verified plumber, is coming, booked by Neo. At your door they will say 5500. Only open for that code. Kabo M: +267 72 000 002');
  assert.ok(texts[0].text.length <= 160 && /^[\x20-\x7e]+$/.test(texts[0].text), 'one standard text message');
  assert.strictEqual(job.forOther.sms, 'sent');
  A.cancel(job.id, C);
  assert.strictEqual(texts.length, 2);
  assert.ok(/cancelled\. Nobody from FixIt is coming/.test(texts[1].text));
  assert.strictEqual(job.forOther.sms, 'sent', 'the status is about the first text');
  // a failed text is recorded; a landline gets none
  reply = 'failed';
  const j2 = A.createJob({ phone: C, trade: 'Plumber', lat: -24.64, lng: 25.93, providerId: 'p1', forOther: { name: 'Mma Dineo', phone: '71234567', consent: true } });
  A.accept(j2.id, 'p1');
  assert.strictEqual(j2.forOther.sms, 'failed');
  A.cancel(j2.id, C);
  const j3 = A.createJob({ phone: C, trade: 'Plumber', lat: -24.64, lng: 25.93, providerId: 'p1', forOther: { name: 'Rra Pule', phone: '3912345', consent: true } });
  const before = texts.length;
  A.accept(j3.id, 'p1');
  assert.strictEqual(texts.length, before, 'landlines cannot get texts');
  assert.strictEqual(j3.forOther.sms, undefined);
  // without a gateway nothing is sent and the customer is told
  const e2 = createEngine();
  const j4 = e2.api.createJob({ phone: C, trade: 'Plumber', lat: -24.64, lng: 25.93, providerId: 'p1', forOther: { name: 'Mma Dineo', phone: '71234567', consent: true } });
  e2.api.accept(j4.id, 'p1');
  assert.strictEqual(j4.forOther.sms, 'off');
});


test('ads: sample ads only when asked, by audience, trade first, views counted once per 30 minutes', () => {
  let t = 0;
  assert.strictEqual(createEngine({}).api.adsFor('+26774000003').length, 0, 'no sample ads unless switched on');
  const e = createEngine({ sampleAds: true, now: () => t });
  const forCustomer = e.api.adsFor('+26774000003', 'Gardener');
  assert.ok(forCustomer.length >= 3 && forCustomer.every((a) => a.sample));
  assert.strictEqual(forCustomer[0].advertiser, 'Tshimo Garden Centre', 'the ad for the service being booked comes first');
  const forKabo = e.api.adsFor('+26772000002');
  assert.ok(forKabo.length >= 2 && !forKabo.some((a) => forCustomer.some((c) => c.id === a.id)), 'providers see their own ads');
  const id = forCustomer[0].id;
  e.api.adSeen(id, '74000003'); e.api.adSeen(id, '74000003');
  t = 31 * 60000; e.api.adSeen(id, '74000003');
  e.api.adTapped(id);
  const row = e.api.adStats().ads.find((a) => a.id === id);
  assert.strictEqual(row.views, 2);
  assert.strictEqual(row.taps, 1);
  assert.strictEqual(row.earned, Math.round((2 / 1000 * row.cpm + row.cpc) * 100) / 100);
  e.api.setAdActive(id, false);
  assert.ok(!e.api.adsFor('+26774000003').some((a) => a.id === id), 'a paused ad is not shown');
  assert.ok(!e.api.adSeen(id, '74000004').ok);
  const r = e.api.addAd({ advertiser: 'A real shop', headline: 'Open late on Fridays', audience: 'providers', cpm: 0, cpc: 0, url: 'javascript:alert(1)' });
  assert.ok(r.ok && r.ad.cpm === 0 && r.ad.url === null && !r.ad.sample);
  assert.ok(!e.api.addAd({ advertiser: 'X', headline: '' }).ok);
});

test('deleting a provider account removes the profile and leaves past jobs readable', () => {
  const e = createEngine();
  const A = e.api, K = '+26772000002', C = '74000091';
  const rated = finishedJob(e, C, 5), unrated = finishedJob(e, '74000092', 0);
  const waiting = A.createJob({ phone: '74000093', trade: 'Plumber', lat: -24.67, lng: 25.96, providerId: 'p1' });
  const report = A.openCase({ jobId: rated.id, phone: C, reason: 'poor_work', details: 'The tap still drips a lot' }).case;
  assert.deepStrictEqual(A.deleteAccount(K), { ok: true });
  const left = A.findProvider('p1');
  assert.strictEqual(left.name, 'Former provider');
  assert.strictEqual(A.short(left.name), 'Former provider');
  for (const k of ['idMasked', 'licenceNo', 'bio', 'docs']) assert.strictEqual(left[k], undefined, k + ' is gone');
  assert.strictEqual(left.lat, null);
  // only the open report still names them, for the team
  const rest = JSON.stringify(Object.assign({}, e.state, { cases: [] }));
  assert.ok(!rest.includes(K) && !rest.includes('Kabo'), 'no name or number anywhere else');
  assert.deepStrictEqual(report.formerProvider, { name: 'Kabo Molefe', phone: K });
  // a waiting request goes to someone else, and nobody can find or book them
  assert.ok(waiting.offeredTo !== 'p1' && waiting.declined.includes('p1'));
  assert.strictEqual(A.profile('p1'), null);
  assert.ok(!A.match('Plumber', -24.67, 25.96).some((x) => x.p.id === 'p1'));
  assert.strictEqual(A.verifyProvider('p1'), false);
  assert.notStrictEqual(A.createJob({ phone: '74000094', trade: 'Plumber', lat: -24.67, lng: 25.96, providerId: 'p1' }).offeredTo, 'p1');
  // customers can still finish up
  assert.deepStrictEqual(unrated.trail, []);
  assert.ok(A.rate(unrated.id, '74000092', 1, 'Late').ok);
  assert.strictEqual(left.ratingCount, 0);
  assert.strictEqual(A.exportData(C).jobs[0].provider, 'Former provider');
  assert.ok(!JSON.stringify(A.exportData(C)).match(/formerProvider|72000002|Molefe/), 'the customer download does not name them');
  assert.ok(A.resolveCase(report.id, { outcome: 'refund' }).ok);
  assert.ok(!JSON.stringify(e.state).includes(K) && !JSON.stringify(e.state).includes('Kabo'), 'erased once the report is settled');
  // the number can apply again as someone new
  const again = A.registerProvider({ phone: K, name: 'Kabo Molefe', trade: 'Painter', idNumber: '123456789' });
  assert.ok(again.ok && again.provider.id !== 'p1' && again.provider.ratingCount === 0);
});

test('a provider cannot delete the account in the middle of a job', () => {
  const e = createEngine();
  const A = e.api, K = '72000002';
  const j = A.createJob({ phone: '74000095', trade: 'Plumber', lat: -24.67, lng: 25.96, providerId: 'p1' });
  A.accept(j.id, 'p1');
  const r = A.deleteAccount(K);
  assert.ok(!r.ok && /job in progress/.test(r.msg));
  assert.strictEqual(A.findProvider('p1').name, 'Kabo Molefe', 'nothing was removed');
  A.markDone(j.id, 'p1');
  assert.ok(A.deleteAccount(K).ok);
});

test('an applicant can delete an application, photos included', () => {
  const e = createEngine();
  const A = e.api, P = '74000096', photo = 'data:image/png;base64,AAAA';
  const { provider } = A.registerProvider({ phone: P, name: 'Neo Tester', trade: 'Painter', idNumber: '123456789', idPhoto: photo, selfie: photo });
  assert.ok(A.deleteAccount(P).ok);
  assert.ok(!JSON.stringify(e.state).includes('Neo Tester') && !JSON.stringify(e.state).includes(photo));
  assert.strictEqual(A.findProvider(provider.id).status, 'deleted');
});

test('a provider can download the profile, jobs and reports we hold, without customers\' details', () => {
  const e = createEngine();
  const A = e.api, C = '+26774000097', photo = 'data:image/png;base64,AAAA';
  const j = A.createJob({ phone: C, name: 'Naledi Secret', trade: 'Plumber', lat: -24.6712, lng: 25.9634, landmark: 'Green gate', note: 'Key under pot', photo, providerId: 'p1', forOther: { name: 'Mma Hidden', phone: '71234567', consent: true } });
  A.accept(j.id, 'p1'); A.markDone(j.id, 'p1'); A.rateCustomer(j.id, 'p1', 4); A.rate(j.id, C, 5, 'Neat work');
  A.openCase({ jobId: j.id, phone: C, reason: 'damage', details: 'Tile cracked near the sink', claimAmount: 777 });
  const other = A.createJob({ phone: C, trade: 'Electrician', lat: -24.65, lng: 25.925, providerId: 'p3' });
  A.accept(other.id, 'p3');
  const d = A.exportData('72000002').provider;
  assert.strictEqual(d.profile.name, 'Kabo Molefe');
  assert.ok(d.profile.idMasked && d.profile.lat && d.profile.reviews[0].text === 'Neat work' && d.profile.application.status === 'verified');
  assert.deepStrictEqual(d.jobs.map((x) => [x.id, x.ratingReceived, x.ratingYouGave]), [[j.id, 5, 4]], 'only their own jobs');
  assert.ok(d.reports.length === 1 && d.reports[0].reason === 'Damage to my property' && d.reports[0].timeline.length === 1);
  const text = JSON.stringify(d);
  for (const x of [C, 'Secret', 'Green gate', 'Key under', 'Hidden', '71234567', photo, '777', '-24.6712']) assert.ok(!text.includes(x), x + ' must not be in it');
  assert.strictEqual(A.exportData(C).provider, undefined, 'customers get no provider section');
  // an applicant sees which photos are held
  A.registerProvider({ phone: '74000098', name: 'Neo Tester', trade: 'Painter', idNumber: '123456789', idPhoto: photo });
  const ap = A.exportData('74000098').provider;
  assert.deepStrictEqual([ap.profile.application.status, ap.profile.documentPhotosHeld, ap.jobs], ['pending', ['idPhoto'], []]);
  assert.ok(!JSON.stringify(ap).includes(photo));
});
