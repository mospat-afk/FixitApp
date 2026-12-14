/*
 * FixIt Connect — backend for the Flutter app (Node 18+, no npm packages)
 *   node server.js                      -> http://0.0.0.0:3000
 *
 * Environment
 *   PORT=3000
 *   ADMIN_TOKEN=change-me               admin endpoints (header X-Admin-Token)
 *   DATA_FILE=./data.json               swap for PostgreSQL + PostGIS before launch
 *   NODE_ENV=production                 hides login codes from API responses (send them by SMS instead)
 *   SHOW_CODES=1                        show login codes even in production (public demo without an SMS gateway)
 *   WEB_DIR=../app/build/web            the Flutter web build, served at / so one deployment hosts app and API
 *
 * Auth
 *   POST /api/otp                 { phone }                         -> { ok, devCode? }   devCode only outside production
 *   POST /api/otp/verify          { phone, code, name, locationConsent }  -> { token, me }
 * Me
 *   GET  /api/me                                                    -> role, name, provider profile if any
 *   GET  /api/services                                              -> 18 services in 4 categories
 *   PUT  /api/me/location         { lat, lng }
 *   PUT  /api/me/consent          { locationConsent: "while-using"|"manual" }
 *   GET  /api/me/export   DELETE /api/me
 * Live updates (Server-Sent Events, kept open while the app is in the foreground)
 *   GET  /api/stream?token=...    events: "snapshot" { me, jobs }, "push" { title, body, data }
 * Customer
 *   GET  /api/nearby?lat&lng&trade
 *   GET  /api/match?trade&lat&lng&sort=near|top|price
 *   GET  /api/providers/:id/profile?lat&lng
 *   POST /api/jobs                { trade, lat, lng, landmark, urgency, note, providerId? }
 *   GET  /api/jobs                my jobs (customer or provider view)
 *   POST /api/jobs/:id/cancel | /rate { stars, text }
 *   POST /api/jobs/:id/share      -> { url }   "Share my trip" link for family, valid until the job ends
 *   GET  /api/jobs/:id/photo      -> { photo } the problem photo (customer; provider only after accepting)
 * Provider
 *   POST /api/provider/register   { name, trade, idNumber, licenceNo, years, languages, fee, bio, lat, lng, idPhoto, selfie, licencePhoto }
 *   PUT  /api/provider/profile    { bio, fee, years, languages }
 *   POST /api/provider/online     { online }
 *   POST /api/jobs/:id/accept | /decline | /arrived | /done | /rate-customer { stars }
 * Public (no login)
 *   GET  /t/:token                the shared-trip page     GET /api/shared/:token   its live data
 * Admin (X-Admin-Token)
 *   GET  /admin/providers   POST /admin/providers/:id/(advance|verify|reject)   GET /admin/applications   GET /admin/reviews   GET /admin/state
 *   GET  /admin                 the verification team's web page (asks for ADMIN_TOKEN)
 */
'use strict';
const http = require('http');
const fs = require('fs');
const crypto = require('crypto');
const { createEngine, seed, SERVICES, CATEGORIES } = require('./core');

const PORT = Number(process.env.PORT || 3000);
const ADMIN_TOKEN = process.env.ADMIN_TOKEN || 'change-me';
const DATA_FILE = process.env.DATA_FILE || './data.json';
const SHOW_CODES = process.env.NODE_ENV !== 'production' || process.env.SHOW_CODES === '1';
const path_ = require('path');
const WEB_DIR = path_.resolve(__dirname, process.env.WEB_DIR || '../app/build/web');
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json', '.css': 'text/css', '.png': 'image/png', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml', '.ico': 'image/x-icon', '.wasm': 'application/wasm', '.otf': 'font/otf', '.ttf': 'font/ttf', '.woff2': 'font/woff2', '.bin': 'application/octet-stream', '.frag': 'application/octet-stream' };
function serveStatic(res, pathname) {
  let rel = decodeURIComponent(pathname);
  if (rel.endsWith('/')) rel += 'index.html';
  const file = path_.resolve(WEB_DIR, '.' + rel);
  if (!file.startsWith(WEB_DIR + path_.sep)) return false;
  let f = file;
  if (!fs.existsSync(f) || !fs.statSync(f).isFile()) {
    if (path_.extname(rel)) return false;
    f = path_.join(WEB_DIR, 'index.html'); // single-page app fallback
    if (!fs.existsSync(f)) return false;
  }
  const ext = path_.extname(f);
  res.writeHead(200, { 'Content-Type': MIME[ext] || 'application/octet-stream', 'Cache-Control': ext === '.html' || f.endsWith('flutter_service_worker.js') ? 'no-cache' : 'public, max-age=3600' });
  fs.createReadStream(f).pipe(res);
  return true;
}

let state;
try { state = JSON.parse(fs.readFileSync(DATA_FILE, 'utf8')); } catch { state = seed(); }
let saveTimer = null;
const save = () => { clearTimeout(saveTimer); saveTimer = setTimeout(() => fs.writeFile(DATA_FILE, JSON.stringify(state), () => {}), 500); };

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

function jobView(j, phone) {
  const A = engine.api;
  const me = providerByPhone(phone);
  const base = {
    id: j.id, trade: j.trade, status: j.status, label: A.label(j.status), area: j.area, urgency: j.urgency, note: j.note,
    distKm: j.distKm, etaMin: j.etaMin, offerExpires: j.offerExpires, rating: j.rating, createdAt: j.createdAt,
    customerRating: j.customerRating == null ? null : j.customerRating
  };
  if (me) { // provider's view
    const accepted = j.providerId === me.id && ACTIVE.includes(j.status) && j.status !== 'offered';
    return Object.assign(base, {
      customerName: first(j.customerName),
      // Exact pin, landmark and number only after acceptance. Replace the number with masked calling before launch.
      loc: accepted ? j.loc : null, landmark: accepted ? j.landmark : null, customerPhone: accepted ? j.customerPhone : null,
      hasPhoto: accepted && !!j.photo,
      track: A.track(j.id, me.id)
    });
  }
  const pid = j.providerId || j.offeredTo;
  const p = pid ? A.findProvider(pid) : null;
  const accepted = j.providerId && ['onway', 'arrived'].includes(j.status);
  return Object.assign(base, {
    loc: j.loc, landmark: j.landmark, hasPhoto: !!j.photo, shared: !!j.shareToken,
    provider: p ? { id: p.id, name: A.short(p.name), trade: p.trade, rating: p.rating, ratingCount: p.ratingCount, fee: p.fee, price: svc(p.trade).price, phone: accepted ? p.phone : null } : null,
    track: A.track(j.id, phone)
  });
}
function jobsFor(phone) {
  const p = providerByPhone(phone);
  const list = p ? engine.api.jobsForProvider(p.id).filter((j) => j.providerId === p.id || j.status === 'offered') : engine.api.jobsFor(phone);
  return list.slice().reverse().map((j) => jobView(j, phone));
}

// ---------- live stream ----------
const streams = new Map(); // phone -> Set(res)
function sendEvent(phone, event, data) {
  for (const res of streams.get(phone) || []) res.write(`event: ${event}\ndata: ${JSON.stringify(data)}\n\n`);
}
const snapshot = (phone) => ({ me: meView(phone), jobs: jobsFor(phone).filter((j) => ACTIVE.includes(j.status) || j.status === 'unmatched') });
let queued = false;
function broadcast() {
  save();
  if (queued) return;
  queued = true;
  setTimeout(() => { queued = false; for (const phone of streams.keys()) sendEvent(phone, 'snapshot', snapshot(phone)); }, 250);
}
function push(to, msg) {
  sendEvent(to, 'push', msg);
  console.log(`[PUSH -> ${to}] ${msg.title}: ${msg.body}`);
  // Production: also send through Firebase Cloud Messaging so it reaches phones with the app closed.
}

const SHARE_PAGE = fs.readFileSync(path_.join(__dirname, 'share.html'), 'utf8');
const ADMIN_PAGE = fs.readFileSync(path_.join(__dirname, 'admin.html'), 'utf8');
const adminOk = (req) => {
  const a = Buffer.from(String(req.headers['x-admin-token'] || '')), b = Buffer.from(ADMIN_TOKEN);
  return a.length === b.length && crypto.timingSafeEqual(a, b);
};
const engine = createEngine({ state, push, log: (e) => console.log(`[${e.type}] ${e.message}`), onChange: broadcast });
setInterval(() => engine.api.expireOffers(), 2000);

// ---------- login by one-time code ----------
const otps = new Map(), tokens = new Map();
function issueOtp(phone) {
  const code = String(crypto.randomInt(100000, 1000000));
  otps.set(phone, { code, exp: Date.now() + 5 * 60e3, tries: 0 });
  console.log(`[LOGIN CODE -> ${phone}] ${code}`); // production: send through your SMS gateway
  return code;
}
function verifyOtp(phone, code) {
  const o = otps.get(phone);
  if (!o || o.exp < Date.now() || ++o.tries > 5 || o.code !== String(code)) return null;
  otps.delete(phone);
  const token = crypto.randomBytes(24).toString('hex');
  tokens.set(token, { phone, exp: Date.now() + 30 * 864e5 });
  return token;
}
function who(req, url) {
  const t = (req.headers.authorization || '').replace(/^Bearer /, '') || url.searchParams.get('token');
  const s = tokens.get(t);
  return s && s.exp > Date.now() ? s.phone : null;
}

// ---------- http ----------
function readBody(req) {
  return new Promise((resolve) => {
    let raw = '';
    req.on('data', (c) => { raw += c; if (raw.length > 3e6) req.destroy(); }); // room for a provider application's three compressed document photos
    req.on('end', () => { try { resolve(JSON.parse(raw || '{}')); } catch { resolve({}); } });
  });
}
const CORS = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'Authorization, Content-Type, X-Admin-Token', 'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS' };
const send = (res, code, body) => { res.writeHead(code, Object.assign({ 'Content-Type': 'application/json', 'Cache-Control': 'no-store' }, CORS)); res.end(JSON.stringify(body)); };
const coord = (lat, lng) => Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180;

http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x');
  const path = url.pathname, A = engine.api, q = (k) => url.searchParams.get(k);
  if (req.method === 'OPTIONS') { res.writeHead(204, CORS); return res.end(); }
  const body = ['POST', 'PUT', 'DELETE'].includes(req.method) ? await readBody(req) : {};
  let m;
  try {
    if (req.method === 'POST' && path === '/api/otp') {
      const phone = A.norm(body.phone);
      if (!/^\+267\d{8}$/.test(phone)) return send(res, 400, { error: 'Enter an 8-digit Botswana mobile number.' });
      const code = issueOtp(phone);
      return send(res, 200, SHOW_CODES ? { ok: true, devCode: code } : { ok: true });
    }
    if (req.method === 'POST' && path === '/api/otp/verify') {
      const phone = A.norm(body.phone);
      const token = verifyOtp(phone, body.code);
      if (!token) return send(res, 401, { error: 'Wrong or expired code.' });
      if (!providerByPhone(phone)) A.consent(phone, String(body.name || '').trim().slice(0, 60) || null, body.locationConsent === 'while-using' ? 'while-using' : 'manual');
      return send(res, 200, { token, me: meView(phone) });
    }
    if ((m = path.match(/^\/t\/([\w-]{10,64})$/)) && req.method === 'GET') {
      res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store', 'Referrer-Policy': 'no-referrer' });
      return res.end(SHARE_PAGE);
    }
    if ((m = path.match(/^\/api\/shared\/([\w-]{10,64})$/)) && req.method === 'GET') {
      const t = A.sharedTrip(m[1]);
      return t ? send(res, 200, t) : send(res, 404, { error: 'This link has expired.' });
    }
    if (path === '/admin' || path === '/admin/') {
      res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store', 'Referrer-Policy': 'no-referrer', 'X-Frame-Options': 'DENY' });
      return res.end(ADMIN_PAGE);
    }
    if (path.startsWith('/admin/')) {
      if (!adminOk(req)) return send(res, 403, { error: 'forbidden' });
      const post = req.method === 'POST';
      if (path === '/admin/providers') return send(res, 200, state.providers.map(({ id, name, phone, trade, verified, online, idMasked }) => ({ id, name, phone, trade, verified, online, idMasked })));
      if (path === '/admin/applications') return send(res, 200, state.providers
        .filter((p) => p.status === 'pending' || p.status === 'rejected')
        .sort((a, b) => (b.appliedAt || 0) - (a.appliedAt || 0))
        .map((p) => ({
          id: p.id, name: p.name, phone: p.phone, trade: p.trade, idMasked: p.idMasked, licenceNo: p.licenceNo, years: p.years, languages: p.languages,
          fee: p.fee, bio: p.bio, lat: p.lat, lng: p.lng, area: A.placeName(p), licensed: engine.LICENSED.includes(p.trade),
          docs: Object.keys(p.docs || {}).filter((k) => p.docs[k]), ...A.applicationStatus(p)
        })));
      if ((m = path.match(/^\/admin\/applications\/([\w-]+)\/docs\/(idPhoto|selfie|licencePhoto)$/))) {
        const p = A.findProvider(m[1]);
        return p && p.docs && p.docs[m[2]] ? send(res, 200, { photo: p.docs[m[2]] }) : send(res, 404, { error: 'No photo.' });
      }
      if (post && (m = path.match(/^\/admin\/providers\/([\w-]+)\/verify$/))) return send(res, 200, { ok: A.verifyProvider(m[1]) });
      if (post && (m = path.match(/^\/admin\/providers\/([\w-]+)\/advance$/))) return send(res, 200, { ok: A.advanceApplication(m[1]) });
      if (post && (m = path.match(/^\/admin\/providers\/([\w-]+)\/reject$/))) return send(res, 200, { ok: A.rejectProvider(m[1], body.reason) });
      if (path === '/admin/reviews') return send(res, 200, {
        providers: state.providers.filter((p) => p.underReview).map(({ id, name, phone, trade, rating, lowRatings }) => ({ id, name, phone, trade, rating, lowRatings })),
        customers: Object.values(state.users).filter((u) => u.underReview).map(({ phone, name, lowRatings }) => ({ phone, name, lowRatings }))
      });
      if (path === '/admin/state') return send(res, 200, state);
      return send(res, 404, { error: 'not found' });
    }
    if (path === '/health') return send(res, 200, { ok: true, service: 'FixIt Connect' });
    if (!path.startsWith('/api/')) {
      if (req.method === 'GET' && serveStatic(res, path)) return;
      return send(res, 200, { ok: true, service: 'FixIt Connect' });
    }
    const phone = who(req, url);
    if (!phone) return send(res, 401, { error: 'Please log in again.' });
    const prov = providerByPhone(phone);

    if (req.method === 'GET' && path === '/api/stream') {
      res.writeHead(200, Object.assign({ 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store', Connection: 'keep-alive' }, CORS));
      if (!streams.has(phone)) streams.set(phone, new Set());
      streams.get(phone).add(res);
      res.write(`event: snapshot\ndata: ${JSON.stringify(snapshot(phone))}\n\n`);
      const ping = setInterval(() => res.write(': ping\n\n'), 20000);
      req.on('close', () => { clearInterval(ping); streams.get(phone).delete(res); });
      return;
    }
    if (req.method === 'GET' && path === '/api/me') return send(res, 200, meView(phone));
    if (req.method === 'GET' && path === '/api/services') return send(res, 200, { categories: CATEGORIES, services: SERVICES });
    if (req.method === 'PUT' && path === '/api/me/consent') { A.consent(phone, null, body.locationConsent === 'while-using' ? 'while-using' : 'manual'); return send(res, 200, meView(phone)); }
    if (req.method === 'PUT' && path === '/api/me/location') {
      const lat = Number(body.lat), lng = Number(body.lng);
      if (!coord(lat, lng)) return send(res, 400, { error: 'bad coordinates' });
      if (prov && !prov.online && !A.jobsForProvider(prov.id).some((j) => j.providerId === prov.id && ['onway', 'arrived'].includes(j.status))) return send(res, 200, { stored: false });
      A.updateLocation(prov ? prov.id : phone, lat, lng);
      return send(res, 200, { stored: true });
    }
    if (req.method === 'GET' && path === '/api/me/export') return send(res, 200, A.exportData(phone));
    if (req.method === 'DELETE' && path === '/api/me') { A.deleteAccount(phone); for (const [t, s] of tokens) if (s.phone === phone) tokens.delete(t); return send(res, 200, { ok: true }); }

    if (req.method === 'GET' && path === '/api/nearby') return send(res, 200, A.nearby(Number(q('lat')), Number(q('lng')), q('trade') || null));
    if (req.method === 'GET' && path === '/api/match') {
      const list = A.match(q('trade'), Number(q('lat')), Number(q('lng')));
      if (q('sort') === 'top') list.sort((a, b) => b.p.rating - a.p.rating || a.km - b.km);
      if (q('sort') === 'price') list.sort((a, b) => a.p.fee - b.p.fee || a.km - b.km);
      return send(res, 200, list.slice(0, 10).map(({ p, km, eta }) => ({
        id: p.id, name: A.short(p.name), trade: p.trade, rating: p.rating, ratingCount: p.ratingCount, fee: p.fee, price: svc(p.trade).price,
        verified: p.verified, km, eta, latestReview: (p.reviews || []).find((r) => r.text) || null
      })));
    }
    if (req.method === 'GET' && (m = path.match(/^\/api\/providers\/([\w-]+)\/profile$/))) {
      const lat = q('lat') == null ? null : Number(q('lat')), lng = q('lng') == null ? null : Number(q('lng'));
      const pr = A.profile(m[1], lat, lng);
      return pr ? send(res, 200, pr) : send(res, 404, { error: 'not found' });
    }
    if (req.method === 'POST' && path === '/api/jobs') {
      const lat = Number(body.lat), lng = Number(body.lng);
      if (prov) return send(res, 403, { error: 'Provider accounts cannot book jobs.' });
      if (!engine.TRADES.includes(body.trade) || !coord(lat, lng)) return send(res, 400, { error: 'Choose a service and set your location.' });
      const j = A.createJob({ phone, trade: body.trade, lat, lng, landmark: String(body.landmark || '').slice(0, 120), urgency: body.urgency, note: String(body.note || '').slice(0, 280), providerId: body.providerId || null, photo: body.photo || null });
      return send(res, 201, jobView(j, phone));
    }
    if (req.method === 'GET' && path === '/api/jobs') return send(res, 200, jobsFor(phone));

    if (req.method === 'POST' && path === '/api/provider/register') {
      if (prov && prov.status !== 'rejected') return send(res, 400, { error: 'Already registered as a provider.' });
      const r = A.registerProvider({
        phone, name: body.name, trade: body.trade, lat: body.lat, lng: body.lng, idNumber: body.idNumber, licenceNo: body.licenceNo, fee: body.fee, bio: body.bio,
        years: body.years, languages: body.languages, idPhoto: body.idPhoto, selfie: body.selfie, licencePhoto: body.licencePhoto
      });
      return r.ok ? send(res, 201, meView(phone)) : send(res, 400, { error: r.msg });
    }
    if (req.method === 'PUT' && path === '/api/provider/profile' && prov) { A.updateProviderProfile(prov.id, body); return send(res, 200, meView(phone)); }
    if (req.method === 'POST' && path === '/api/provider/online' && prov) {
      if (!prov.verified) return send(res, 403, { error: 'You can go online once you are verified.' });
      A.setOnline(prov.id, !!body.online); return send(res, 200, meView(phone));
    }
    if ((m = path.match(/^\/api\/jobs\/(\d+)\/photo$/)) && req.method === 'GET') {
      const j = A.findJob(m[1]);
      const mine = j && (j.customerPhone === phone || (prov && j.providerId === prov.id && ['onway', 'arrived', 'done', 'rated'].includes(j.status)));
      return mine && j.photo ? send(res, 200, { photo: j.photo }) : send(res, 404, { error: 'No photo.' });
    }
    if ((m = path.match(/^\/api\/jobs\/(\d+)\/share$/)) && req.method === 'POST') {
      const r = A.shareTrip(m[1], phone, crypto.randomBytes(12).toString('base64url'));
      if (!r.ok) return send(res, 409, { error: r.msg });
      const base = process.env.PUBLIC_URL || `${req.headers['x-forwarded-proto'] || 'http'}://${req.headers['x-forwarded-host'] || req.headers.host}`;
      return send(res, 200, { url: `${base.replace(/\/$/, '')}/t/${r.token}` });
    }
    if ((m = path.match(/^\/api\/jobs\/(\d+)\/(cancel|rate|rate-customer|accept|decline|arrived|done)$/)) && req.method === 'POST') {
      const [, id, action] = m;
      let r;
      if (action === 'cancel') r = A.cancel(id, phone);
      else if (action === 'rate') r = A.rate(id, phone, body.stars, body.text);
      else if (!prov) return send(res, 403, { error: 'Providers only.' });
      else if (action === 'accept') r = A.accept(id, prov.id);
      else if (action === 'decline') r = A.decline(id, prov.id);
      else if (action === 'rate-customer') r = A.rateCustomer(id, prov.id, body.stars);
      else if (action === 'arrived') r = A.arrive(id, prov.id, false);
      else r = A.markDone(id, prov.id);
      const j = A.findJob(id);
      return r && r.ok ? send(res, 200, j ? jobView(j, phone) : { ok: true }) : send(res, 409, { error: (r && r.msg) || 'That action is no longer possible.' });
    }
    send(res, 404, { error: 'not found' });
  } catch (err) {
    console.error(err);
    send(res, 500, { error: 'Something went wrong. Please try again.' });
  }
}).listen(PORT, () => console.log(`FixIt Connect backend on http://0.0.0.0:${PORT}${SHOW_CODES ? (process.env.NODE_ENV === 'production' ? '  (SHOW_CODES=1: login codes shown on screen until SMS is connected)' : '  (development mode: login codes shown in API responses)') : ''}`));
