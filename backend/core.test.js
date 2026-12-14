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
