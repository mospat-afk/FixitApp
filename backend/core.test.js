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

test('the nearest free provider gets the offer, then the next after 30 s', () => {
  let t = 0;
  const e = createEngine({ now: () => t });
  const j = e.api.createJob({ phone: '74000030', trade: 'Plumber', lat: -24.669, lng: 25.971 });
  assert.strictEqual(j.offeredTo, 'p1'); // Kabo is closest to Tlokweng
  t += 31000; e.api.expireOffers();
  assert.notStrictEqual(j.offeredTo, 'p1');
  assert.strictEqual(j.status, 'offered');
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

test('a provider can offer more than one trade', () => {
  const e = createEngine();
  const A = e.api;
  assert.ok(!A.registerProvider({ phone: '74000070', name: 'Kago M', trades: [], idNumber: '123456780' }).ok, 'at least one trade');
  assert.ok(!A.registerProvider({ phone: '74000070', name: 'Kago M', trades: ['Painter', 'Astronaut'], idNumber: '123456780' }).ok, 'only known trades');
  assert.ok(!A.registerProvider({ phone: '74000070', name: 'Kago M', trades: ['Painter', 'Tiler', 'Gardener', 'Handyman', 'Carpenter', 'Locksmith'], idNumber: '123456780' }).ok, 'five at most');
  const noLic = A.registerProvider({ phone: '74000070', name: 'Kago M', trades: ['Painter', 'Electrician'], idNumber: '123456780' });
  assert.ok(!noLic.ok && /electrician/.test(noLic.msg), 'any licensed trade needs the licence');
  const r = A.registerProvider({ phone: '74000070', name: 'Kago M', trades: ['Painter', 'Electrician', 'Painter'], idNumber: '123456780', licenceNo: 'EL-9' });
  assert.ok(r.ok);
  assert.deepStrictEqual(r.provider.trades, ['Painter', 'Electrician'], 'duplicates dropped, order kept');
  assert.strictEqual(r.provider.trade, 'Painter', 'first trade is the main one');
  A.verifyProvider(r.provider.id);
  assert.ok(r.provider.checks.includes('Licence checked'));
  A.setOnline(r.provider.id, true);
  A.updateLocation(r.provider.id, -24.655, 25.91);
  assert.ok(A.match('Painter', -24.655, 25.91).some((x) => x.p.id === r.provider.id), 'matched as a painter');
  assert.ok(A.match('Electrician', -24.655, 25.91).some((x) => x.p.id === r.provider.id), 'matched as an electrician');
  assert.ok(!A.match('Plumber', -24.655, 25.91).some((x) => x.p.id === r.provider.id), 'not for trades not chosen');
  assert.strictEqual(A.profile(r.provider.id, null, null, 'Electrician').trade, 'Electrician');
  assert.deepStrictEqual(A.profile(r.provider.id, null, null).trades, ['Painter', 'Electrician']);
  // older clients still send one trade
  assert.deepStrictEqual(A.registerProvider({ phone: '74000071', name: 'Old App', trade: 'Gardener', idNumber: '123456781' }).provider.trades, ['Gardener']);
  // seeded providers with a second trade
  assert.ok(A.match('Tiler', -24.669, 25.971).some((x) => x.p.id === 'p1'), 'Kabo also tiles');
});

test('verified providers can add and remove trades; licensed ones wait for a check', () => {
  const e = createEngine();
  const A = e.api;
  const kabo = A.findProvider('p1'); // Plumber, Tiler
  A.setOnline('p1', true);
  assert.ok(A.updateTrades('p1', ['Plumber', 'Tiler', 'Painter']).ok);
  assert.deepStrictEqual(kabo.trades, ['Plumber', 'Tiler', 'Painter'], 'no licence needed: added at once');
  assert.ok(A.match('Painter', kabo.lat, kabo.lng).some((x) => x.p.id === 'p1'));
  const noLic = A.updateTrades('p1', ['Plumber', 'Painter', 'Electrician']);
  assert.ok(!noLic.ok && /electrician/.test(noLic.msg));
  const r = A.updateTrades('p1', ['Plumber', 'Painter', 'Electrician'], 'EL-77');
  assert.ok(r.ok);
  assert.deepStrictEqual(r.waiting, ['Electrician']);
  assert.deepStrictEqual(kabo.trades, ['Plumber', 'Painter'], 'Tiler removed at once, Electrician waits');
  assert.ok(!A.match('Electrician', kabo.lat, kabo.lng).some((x) => x.p.id === 'p1'), 'no electrician jobs before the check');
  assert.strictEqual(kabo.pendingTrades[0].licenceNo, 'EL-77');
  assert.ok(A.approveTrade('p1', 'Electrician'));
  assert.ok(kabo.trades.includes('Electrician') && !kabo.pendingTrades.length);
  assert.ok(A.match('Electrician', kabo.lat, kabo.lng).some((x) => x.p.id === 'p1'), 'electrician jobs after the check');
  // a declined request
  A.updateTrades('p1', ['Plumber', 'Pest control'], 'PC-1');
  assert.ok(A.declineTrade('p1', 'Pest control', 'Licence expired'));
  assert.deepStrictEqual(kabo.trades, ['Plumber']);
  assert.ok(!A.updateTrades('p1', ['Electrician'], 'EL-2').ok, 'must keep one trade they can work in now');
  assert.ok(!A.updateTrades('p1', ['Plumber', 'Painter', 'Tiler', 'Gardener', 'Handyman', 'Carpenter']).ok, 'five at most');
});
