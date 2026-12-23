/*
 * FixIt Connect HTTP API as a plain function, shared by the Node server (server.js) and the
 * in-browser demo (demo/), so both run exactly the same rules.
 *
 *   const api = createApi({ state, adminToken, showCodes, randomCode, randomToken, log, onSave, publicUrl,
 *                           sendCode, hashToken, isSample, cover })
 *   cover: FixIt Protect terms { name, fee, limit, days, insurer }, agreed with the insurer partner.
 *   sendCode(phone, code) -> Promise: texts the login code (real phones). Without it, codes are only logged.
 *   sendText(phone, text) -> Promise: texts someone booked for by another person (no smartphone). Without it, nothing is texted.
 *   showSms: log the full text of those messages (the demo). Off on a server: the log keeps only the start of the number.
 *   hashToken(token) -> string: how sign-ins are kept in state, so they survive a restart.
 *   api.handle({ method, path, query, headers, body }) -> { status, json } | { status, page: 'share' | 'admin' } | { stream: phone }
 *   api.subscribe(phone, (event, data) => ...) -> unsubscribe     live events for one person
 *   api.snapshot(phone)                                           the first event of a stream
 *   api.engine                                                    the matching engine (core.js)
 */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('./core'));
  else root.FixItApi = factory(root.FixItCore);
})(typeof self !== 'undefined' ? self : this, function (core) {
  'use strict';
  const { createEngine, SERVICES, CATEGORIES } = core;

  function createApi(opts) {
    const state = opts.state;
    const ADMIN_TOKEN = String(opts.adminToken || 'change-me');
    const SHOW_CODES = !!opts.showCodes;
    const randomCode = opts.randomCode;
    const randomToken = opts.randomToken;
    const log = opts.log || (() => {});
    const onSave = opts.onSave || (() => {});
    const now = opts.now || Date.now;
    const safeEqual = opts.safeEqual || ((a, b) => a === b);
    const sendCode = opts.sendCode || null;
    const sendText = opts.sendText || null;
    const hashToken = opts.hashToken || ((t) => t);
    const isSample = opts.isSample || (() => false);

    // ---------- views: what each person may see ----------
    const providerByPhone = (phone) => state.providers.find((p) => p.phone === phone);
    const svc = (trade) => SERVICES.find((s) => s.name === trade) || {};
    const first = (name) => String(name || 'Customer').split(' ')[0];
    const ACTIVE = ['offered', 'onway', 'arrived', 'done'];

    function meView(phone) {
      const u = state.users[phone] || {};
      const p = providerByPhone(phone);
      return {
        phone, name: p ? p.name : u.name || null, role: p ? 'provider' : 'customer', locationConsent: u.locationConsent || null,
        provider: p ? {
          id: p.id, name: p.name, trade: p.trade, verified: p.verified, online: p.online, rating: p.rating, ratingCount: p.ratingCount,
          fee: p.fee, price: svc(p.trade).price, bio: p.bio, years: p.years, languages: p.languages, checks: p.checks, lat: p.lat, lng: p.lng,
          licenceNo: p.licenceNo || null, application: engine.api.applicationStatus(p)
        } : null
      };
    }

    // A customer query as the customer or the provider sees it. The claim amount is the customer's and the team's business.
    function caseView(c, forProvider) {
      if (!c) return null;
      const r = engine.CASE_REASONS.find((x) => x.id === c.reason) || {};
      return {
        id: c.id, reason: c.reason, reasonLabel: r.label || c.reason, details: c.details, status: c.status,
        outcome: c.outcome, outcomeLabel: c.outcome ? engine.CASE_OUTCOMES[c.outcome] : null, note: c.note,
        claim: forProvider ? (c.claim ? { status: c.claim.status } : null) : c.claim, followUpJobId: c.followUpJobId,
        createdAt: c.createdAt, resolvedAt: c.resolvedAt,
        timeline: c.timeline.map(({ at, by, text }) => ({ at, by, text }))
      };
    }

    function jobView(j, phone) {
      const A = engine.api;
      const me = providerByPhone(phone);
      const base = {
        id: j.id, trade: j.trade, status: j.status, label: A.label(j.status), area: j.area, urgency: j.urgency, note: j.note,
        distKm: j.distKm, etaMin: j.etaMin, offerExpires: j.offerExpires, rating: j.rating, createdAt: j.createdAt,
        customerRating: j.customerRating == null ? null : j.customerRating,
        cover: j.cover || null, followUpOf: j.followUpOf || null, noProblemAt: j.noProblemAt || null,
        query: caseView(A.caseFor(j.id), !!me)
      };
      if (me) { // provider's view
        const accepted = j.providerId === me.id && ACTIVE.includes(j.status) && j.status !== 'offered';
        return Object.assign(base, {
          customerName: first(j.customerName),
          // Exact pin, landmark and number only after acceptance. Replace the number with masked calling before launch.
          loc: accepted ? j.loc : null, landmark: accepted ? j.landmark : null, customerPhone: accepted ? j.customerPhone : null,
          // Booked for someone without the app: before accepting the provider only learns that they will call them.
          forOther: j.forOther ? (accepted ? { name: j.forOther.name, phone: j.forOther.phone, code: j.forOther.code } : { name: null, phone: null, code: null }) : null,
          hasPhoto: accepted && !!j.photo,
          track: A.track(j.id, me.id)
        });
      }
      const pid = j.providerId || j.offeredTo;
      const p = pid ? A.findProvider(pid) : null;
      const accepted = j.providerId && ['onway', 'arrived'].includes(j.status);
      return Object.assign(base, {
        loc: j.loc, landmark: j.landmark, hasPhoto: !!j.photo, shared: !!j.shareToken, canReport: A.canReport(j),
        forOther: j.forOther ? { name: j.forOther.name, phone: j.forOther.phone, code: j.forOther.code, sms: j.forOther.sms || null } : null,
        provider: p ? { id: p.id, name: A.short(p.name), trade: p.trade, rating: p.rating, ratingCount: p.ratingCount, fee: p.fee, price: svc(p.trade).price, phone: accepted ? p.phone : null } : null,
        track: A.track(j.id, phone)
      });
    }
    function jobsFor(phone) {
      const p = providerByPhone(phone);
      const list = p ? engine.api.jobsForProvider(p.id).filter((j) => j.providerId === p.id || j.status === 'offered') : engine.api.jobsFor(phone);
      return list.slice().reverse().map((j) => jobView(j, phone));
    }

    // ---------- live events ----------
    const listeners = new Map(); // phone -> Set(fn)
    function emit(phone, event, data) { for (const fn of listeners.get(phone) || []) fn(event, data); }
    const snapshot = (phone) => ({ me: meView(phone), jobs: jobsFor(phone).filter((j) => ACTIVE.includes(j.status) || j.status === 'unmatched' || j.query) });
    let queued = false;
    function broadcast() {
      onSave(state);
      if (queued) return;
      queued = true;
      setTimeout(() => { queued = false; for (const phone of listeners.keys()) emit(phone, 'snapshot', snapshot(phone)); }, 250);
    }
    function push(to, msg) {
      emit(to, 'push', msg); // the engine already logged it
      // Production: also send through Firebase Cloud Messaging so it reaches phones with the app closed.
    }
    function subscribe(phone, fn) {
      if (!listeners.has(phone)) listeners.set(phone, new Set());
      listeners.get(phone).add(fn);
      return () => { const s = listeners.get(phone); if (s) { s.delete(fn); if (!s.size) listeners.delete(phone); } };
    }

    // A text to someone booked for by another person. The log names the number only in part, unless showSms (the demo).
    function sms(to, text, done) {
      const who = opts.showSms ? to : to.slice(0, 7) + '…';
      if (!sendText || isSample(to)) {
        log({ type: 'sms', message: `Not texted (${sendText ? 'sample number' : 'no SMS gateway'}): ${who}` });
        return done('off');
      }
      Promise.resolve()
        .then(() => sendText(to, text))
        .then(() => { log({ type: 'sms', message: opts.showSms ? `To ${who}: ${text}` : `Texted ${who}` }); done('sent'); },
          (err) => { log({ type: 'sms', message: `Could not text ${who}: ${String((err && err.message) || err).slice(0, 200)}` }); done('failed'); });
    }

    const engine = createEngine({ state, push, log, sms, onChange: broadcast, cover: opts.cover, offerMinutes: opts.offerMinutes, sampleAds: opts.sampleAds });

    // ---------- login by one-time code ----------
    // Sign-ins are kept in state (hashed on the server), so a restart does not log everyone out.
    const otps = new Map();
    if (!state.sessions || typeof state.sessions !== 'object') state.sessions = {};
    const sessions = state.sessions;
    // Each text message costs money and can be abused: a number gets one code a minute and five an hour,
    // and one device (IP address) twenty an hour.
    const sent = new Map(); // key -> [times]
    function allowSend(key, perHour, gapMs) {
      const t = now(), list = (sent.get(key) || []).filter((x) => t - x < 3600e3);
      if (list.length >= perHour || (gapMs && list.length && t - list[list.length - 1] < gapMs)) { sent.set(key, list); return false; }
      list.push(t); sent.set(key, list);
      if (sent.size > 50000) sent.clear();
      return true;
    }
    function issueOtp(phone) {
      const code = randomCode();
      otps.set(phone, { code, exp: now() + 5 * 60e3, tries: 0 });
      log({ type: 'login', to: phone, message: sendCode ? 'Login code sent by SMS' : `Login code ${code}` });
      return code;
    }
    function verifyOtp(phone, code) {
      const o = otps.get(phone);
      if (!o || o.exp < now() || ++o.tries > 5 || o.code !== String(code)) return null;
      otps.delete(phone);
      const token = randomToken(24);
      const t = now();
      for (const [k, v] of Object.entries(sessions)) if (!v || v.exp < t) delete sessions[k];
      sessions[hashToken(token)] = { phone, exp: t + 30 * 864e5 };
      onSave();
      return token;
    }
    function who(headers, query) {
      const t = String(headers.authorization || '').replace(/^Bearer /, '') || query.token;
      if (!t) return null;
      const s = sessions[hashToken(String(t))];
      return s && s.exp > now() ? s.phone : null;
    }
    const adminOk = (headers) => safeEqual(String(headers['x-admin-token'] || ''), ADMIN_TOKEN);

    const ok = (status, json) => ({ status, json });
    const coord = (lat, lng) => Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180;

    function handle(req) {
      const method = req.method, path = req.path, headers = req.headers || {}, query = req.query || {}, body = req.body || {};
      const A = engine.api, q = (k) => (query[k] == null ? null : query[k]);
      let m;
      if (method === 'POST' && path === '/api/otp') {
        const phone = A.norm(body.phone);
        if (!/^\+267\d{8}$/.test(phone)) return ok(400, { error: 'Enter an 8-digit Botswana mobile number.' });
        if (sendCode && isSample(phone) && !SHOW_CODES) return ok(400, { error: 'This is a sample account. Use your own number.' });
        if (sendCode) { // limits only where codes are real text messages
          if (!allowSend('n:' + phone, 5, 60e3)) return ok(429, { error: 'Please wait a minute before asking for another code.' });
          if (!allowSend('ip:' + (req.ip || '?'), 20, 0)) return ok(429, { error: 'Too many codes from this device. Try again later.' });
        }
        const code = issueOtp(phone);
        const answer = SHOW_CODES ? { ok: true, devCode: code } : { ok: true };
        if (!sendCode || (isSample(phone) && SHOW_CODES)) return ok(200, answer);
        return Promise.resolve(sendCode(phone, code)).then(() => ok(200, answer), (err) => {
          otps.delete(phone);
          log({ type: 'sms', message: `Could not text ${phone.slice(0, 6)}…: ${String((err && err.message) || err).slice(0, 200)}` });
          return ok(502, { error: 'We could not send the code by SMS. Check the number and try again.' });
        });
      }
      if (method === 'POST' && path === '/api/otp/verify') {
        const phone = A.norm(body.phone);
        const token = verifyOtp(phone, body.code);
        if (!token) return ok(401, { error: 'Wrong or expired code.' });
        if (!providerByPhone(phone)) A.consent(phone, String(body.name || '').trim().slice(0, 60) || null, body.locationConsent === 'while-using' ? 'while-using' : 'manual');
        return ok(200, { token, me: meView(phone) });
      }
      if ((m = path.match(/^\/t\/([\w-]{10,64})$/)) && method === 'GET') return { status: 200, page: 'share' };
      if ((m = path.match(/^\/api\/shared\/([\w-]{10,64})$/)) && method === 'GET') {
        const t = A.sharedTrip(m[1]);
        return t ? ok(200, t) : ok(404, { error: 'This link has expired.' });
      }
      if (path === '/admin' || path === '/admin/') return { status: 200, page: 'admin' };
      if (path.startsWith('/admin/')) {
        if (!adminOk(headers)) return ok(403, { error: 'forbidden' });
        const post = method === 'POST';
        if (path === '/admin/providers') return ok(200, state.providers.filter((p) => !p.deleted).map((p) => ({ id: p.id, name: p.name, phone: p.phone, trade: p.trade, verified: p.verified, online: p.online, idMasked: p.idMasked })));
        if (path === '/admin/applications') return ok(200, state.providers
          .filter((p) => p.status === 'pending' || p.status === 'rejected')
          .sort((a, b) => (b.appliedAt || 0) - (a.appliedAt || 0))
          .map((p) => Object.assign({
            id: p.id, name: p.name, phone: p.phone, trade: p.trade, idMasked: p.idMasked, licenceNo: p.licenceNo, years: p.years, languages: p.languages,
            fee: p.fee, bio: p.bio, lat: p.lat, lng: p.lng, area: A.placeName(p), licensed: engine.LICENSED.includes(p.trade),
            docs: Object.keys(p.docs || {}).filter((k) => p.docs[k])
          }, A.applicationStatus(p))));
        if ((m = path.match(/^\/admin\/applications\/([\w-]+)\/docs\/(idPhoto|selfie|licencePhoto)$/))) {
          const p = A.findProvider(m[1]);
          return p && p.docs && p.docs[m[2]] ? ok(200, { photo: p.docs[m[2]] }) : ok(404, { error: 'No photo.' });
        }
        if (post && (m = path.match(/^\/admin\/providers\/([\w-]+)\/verify$/))) return ok(200, { ok: A.verifyProvider(m[1]) });
        if (post && (m = path.match(/^\/admin\/providers\/([\w-]+)\/advance$/))) return ok(200, { ok: A.advanceApplication(m[1]) });
        if (post && (m = path.match(/^\/admin\/providers\/([\w-]+)\/reject$/))) return ok(200, { ok: A.rejectProvider(m[1], body.reason) });
        if (path === '/admin/reviews') return ok(200, {
          providers: state.providers.filter((p) => p.underReview).map(({ id, name, phone, trade, rating, lowRatings }) => ({ id, name, phone, trade, rating, lowRatings })),
          customers: Object.values(state.users).filter((u) => u.underReview).map(({ phone, name, lowRatings }) => ({ phone, name, lowRatings }))
        });
        if (path === '/admin/queries') return ok(200, state.cases.slice().reverse().map((c) => {
          const p = A.findProvider(c.providerId), j = A.findJob(c.jobId);
          return Object.assign(caseView(c, false), {
            jobId: c.jobId, trade: c.trade, urgent: c.urgent, customerName: c.customerName, customerPhone: c.customerPhone,
            provider: p ? { id: p.id, name: c.formerProvider ? `${c.formerProvider.name} (account deleted)` : p.name, phone: c.formerProvider ? c.formerProvider.phone : p.phone, upheldCases: p.upheldCases || 0 } : null,
            cover: j ? j.cover : null, hasPhoto: !!c.photo, area: j ? j.area : null
          });
        }));
        if ((m = path.match(/^\/admin\/queries\/(Q\d+)\/photo$/))) { const c = A.findCase(m[1]); return c && c.photo ? ok(200, { photo: c.photo }) : ok(404, { error: 'No photo.' }); }
        if (post && (m = path.match(/^\/admin\/queries\/(Q\d+)\/resolve$/))) {
          const r = A.resolveCase(m[1], { outcome: body.outcome, note: body.note, amount: body.amount });
          return r.ok ? ok(200, { ok: true }) : ok(400, { error: r.msg });
        }
        if (path === '/admin/ads' && !post) return ok(200, A.adStats());
        if (path === '/admin/ads' && post) { const r = A.addAd(body, false); return r.ok ? ok(201, A.adStats()) : ok(400, { error: r.msg }); }
        if (post && (m = path.match(/^\/admin\/ads\/(ad\d+)\/(pause|resume)$/))) return ok(200, { ok: A.setAdActive(m[1], m[2] === 'resume') });
        if (path === '/admin/state') return ok(200, state);
        return ok(404, { error: 'not found' });
      }
      if (path === '/health') return ok(200, { ok: true, service: 'FixIt Connect' });
      if (!path.startsWith('/api/')) return null; // static files: the caller serves them

      const phone = who(headers, query);
      if (!phone) return ok(401, { error: 'Please log in again.' });
      const prov = providerByPhone(phone);

      if (method === 'GET' && path === '/api/stream') return { stream: phone };
      if (method === 'GET' && path === '/api/me') return ok(200, meView(phone));
      if (method === 'GET' && path === '/api/services') return ok(200, { categories: CATEGORIES, services: SERVICES, cover: engine.COVER, queryReasons: engine.CASE_REASONS, offerMinutes: engine.OFFER_SECONDS / 60 });
      if (method === 'PUT' && path === '/api/me/consent') { A.consent(phone, null, body.locationConsent === 'while-using' ? 'while-using' : 'manual'); return ok(200, meView(phone)); }
      if (method === 'PUT' && path === '/api/me/location') {
        const lat = Number(body.lat), lng = Number(body.lng);
        if (!coord(lat, lng)) return ok(400, { error: 'bad coordinates' });
        if (prov && !prov.online && !A.jobsForProvider(prov.id).some((j) => j.providerId === prov.id && ['onway', 'arrived'].includes(j.status))) return ok(200, { stored: false });
        A.updateLocation(prov ? prov.id : phone, lat, lng);
        return ok(200, { stored: true });
      }
      if (method === 'GET' && path === '/api/me/export') return ok(200, A.exportData(phone));
      if (method === 'DELETE' && path === '/api/me') { const r = A.deleteAccount(phone); if (!r.ok) return ok(409, { error: r.msg }); for (const [k, v] of Object.entries(sessions)) if (v && v.phone === phone) delete sessions[k]; onSave(); return ok(200, { ok: true }); }

      if (method === 'GET' && path === '/api/ads') return ok(200, A.adsFor(phone, q('trade')));
      if ((m = path.match(/^\/api\/ads\/(ad\d+)\/(view|tap)$/)) && method === 'POST') {
        const r = m[2] === 'view' ? A.adSeen(m[1], phone) : A.adTapped(m[1]);
        return r.ok ? ok(200, { ok: true }) : ok(404, { error: 'This ad has ended.' });
      }
      if (method === 'GET' && path === '/api/nearby') return ok(200, A.nearby(Number(q('lat')), Number(q('lng')), q('trade') || null));
      if (method === 'GET' && path === '/api/match') {
        const list = A.match(q('trade'), Number(q('lat')), Number(q('lng')));
        if (q('sort') === 'top') list.sort((a, b) => b.p.rating - a.p.rating || a.km - b.km);
        if (q('sort') === 'price') list.sort((a, b) => a.p.fee - b.p.fee || a.km - b.km);
        return ok(200, list.slice(0, 10).map(({ p, km, eta }) => ({
          id: p.id, name: A.short(p.name), trade: p.trade, rating: p.rating, ratingCount: p.ratingCount, fee: p.fee, price: svc(p.trade).price,
          verified: p.verified, km, eta, latestReview: (p.reviews || []).find((r) => r.text) || null
        })));
      }
      if (method === 'GET' && (m = path.match(/^\/api\/providers\/([\w-]+)\/profile$/))) {
        const lat = q('lat') == null ? null : Number(q('lat')), lng = q('lng') == null ? null : Number(q('lng'));
        const pr = A.profile(m[1], lat, lng);
        return pr ? ok(200, pr) : ok(404, { error: 'not found' });
      }
      if (method === 'POST' && path === '/api/jobs') {
        const lat = Number(body.lat), lng = Number(body.lng);
        if (prov) return ok(403, { error: 'Provider accounts cannot book jobs.' });
        if (!engine.TRADES.includes(body.trade) || !coord(lat, lng)) return ok(400, { error: 'Choose a service and set your location.' });
        const forOther = body.forOther && typeof body.forOther === 'object' ? { name: body.forOther.name, phone: body.forOther.phone, consent: body.forOther.consent === true } : null;
        const j = A.createJob({ phone, trade: body.trade, lat, lng, landmark: String(body.landmark || '').slice(0, 120), urgency: body.urgency, note: String(body.note || '').slice(0, 280), providerId: body.providerId || null, photo: body.photo || null, protect: body.protect !== false, forOther });
        if (j.error) return ok(400, { error: j.error });
        return ok(201, jobView(j, phone));
      }
      if (method === 'GET' && path === '/api/jobs') return ok(200, jobsFor(phone));

      if (method === 'POST' && path === '/api/provider/register') {
        if (prov && prov.status !== 'rejected') return ok(400, { error: 'Already registered as a provider.' });
        const r = A.registerProvider({
          phone, name: body.name, trade: body.trade, trades: body.trades, lat: body.lat, lng: body.lng, idNumber: body.idNumber, licenceNo: body.licenceNo, fee: body.fee, bio: body.bio,
          years: body.years, languages: body.languages, idPhoto: body.idPhoto, selfie: body.selfie, licencePhoto: body.licencePhoto
        });
        return r.ok ? ok(201, meView(phone)) : ok(400, { error: r.msg });
      }
      if (method === 'PUT' && path === '/api/provider/profile' && prov) { A.updateProviderProfile(prov.id, body); return ok(200, meView(phone)); }
      if (method === 'POST' && path === '/api/provider/online' && prov) {
        if (!prov.verified) return ok(403, { error: 'You can go online once you are verified.' });
        A.setOnline(prov.id, !!body.online); return ok(200, meView(phone));
      }
      if ((m = path.match(/^\/api\/jobs\/(\d+)\/photo$/)) && method === 'GET') {
        const j = A.findJob(m[1]);
        const mine = j && (j.customerPhone === phone || (prov && j.providerId === prov.id && ['onway', 'arrived', 'done', 'rated'].includes(j.status)));
        return mine && j.photo ? ok(200, { photo: j.photo }) : ok(404, { error: 'No photo.' });
      }
      if ((m = path.match(/^\/api\/jobs\/(\d+)\/report$/)) && method === 'POST') {
        if (prov) return ok(403, { error: 'Customers only.' });
        const r = A.openCase({ jobId: m[1], phone, reason: body.reason, details: body.details, photo: body.photo, claimAmount: body.claimAmount });
        return r.ok ? ok(201, jobView(A.findJob(m[1]), phone)) : ok(400, { error: r.msg });
      }
      if ((m = path.match(/^\/api\/jobs\/(\d+)\/no-problem$/)) && method === 'POST') {
        if (prov) return ok(403, { error: 'Customers only.' });
        const r = A.confirmNoProblem(m[1], phone);
        return r.ok ? ok(200, jobView(A.findJob(m[1]), phone)) : ok(400, { error: r.msg });
      }
      if ((m = path.match(/^\/api\/queries\/(Q\d+)\/reply$/)) && method === 'POST') {
        if (!prov) return ok(403, { error: 'Providers only.' });
        const r = A.replyToCase(m[1], prov.id, body.text);
        const c = A.findCase(m[1]);
        return r.ok ? ok(200, jobView(A.findJob(c.jobId), phone)) : ok(400, { error: r.msg });
      }
      if ((m = path.match(/^\/api\/jobs\/(\d+)\/share$/)) && method === 'POST') {
        const r = A.shareTrip(m[1], phone, randomToken(12));
        if (!r.ok) return ok(409, { error: r.msg });
        const base = opts.publicUrl || req.origin || '';
        return ok(200, { url: `${String(base).replace(/\/$/, '')}/t/${r.token}` });
      }
      if ((m = path.match(/^\/api\/jobs\/(\d+)\/(cancel|rate|rate-customer|accept|decline|arrived|done)$/)) && method === 'POST') {
        const id = m[1], action = m[2];
        let r;
        if (action === 'cancel') r = A.cancel(id, phone);
        else if (action === 'rate') r = A.rate(id, phone, body.stars, body.text);
        else if (!prov) return ok(403, { error: 'Providers only.' });
        else if (action === 'accept') r = A.accept(id, prov.id);
        else if (action === 'decline') r = A.decline(id, prov.id);
        else if (action === 'rate-customer') r = A.rateCustomer(id, prov.id, body.stars);
        else if (action === 'arrived') r = A.arrive(id, prov.id, false);
        else r = A.markDone(id, prov.id);
        const j = A.findJob(id);
        return r && r.ok ? ok(200, j ? jobView(j, phone) : { ok: true }) : ok(409, { error: (r && r.msg) || 'That action is no longer possible.' });
      }
      return ok(404, { error: 'not found' });
    }

    return { handle, subscribe, snapshot, engine, state, meView };
  }

  return { createApi };
});
