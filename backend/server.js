/*
 * FixIt Connect — backend for the Flutter app (Node 18+, no npm packages)
 *   node server.js                      -> http://0.0.0.0:3000
 *
 * Environment
 *   PORT=3000
 *   ADMIN_TOKEN=change-me               admin endpoints (header X-Admin-Token)
 *   DATA_FILE=./data.json               swap for PostgreSQL + PostGIS before launch
 *   NODE_ENV=production                 production settings
 *   OFFER_MINUTES=5                     how long each provider has to answer a request before it goes to the next nearest. Never less than 5
 *   SHOW_CODES=1|0                      show login codes on screen, or not. Default: shown only while no SMS gateway is set
 *   SAMPLE_ADS=1                        show the five made-up sample ads (for testing). Default: off; add real ads in /admin
 *   SAMPLE_DATA=on|off                  the 28 sample providers on a new data file. Default: off once an SMS gateway is set
 *
 * SMS, to real phone numbers: login codes, and the text to someone without a smartphone that a customer booked for
 * once a provider accepts (pick one gateway; keys go in the host's environment, never in git)
 *   SMS_PROVIDER=africastalking         AT_USERNAME, AT_API_KEY, AT_SENDER_ID (optional, an approved sender name)
 *   SMS_PROVIDER=twilio                 TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN, and TWILIO_FROM or TWILIO_MESSAGING_SERVICE_SID
 *   SMS_API_URL                         tests only: send to this address instead of the gateway
 *   WEB_DIR=../app/build/web            the Flutter web build, served at / so one deployment hosts app and API
 *
 * The routes live in api.js (shared with the in-browser demo); this file is the HTTP shell.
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
const path_ = require('path');
const { seed } = require('./core');
const { createApi } = require('./api');

const PORT = Number(process.env.PORT || 3000);
const DATA_FILE = process.env.DATA_FILE || './data.json';
const E = process.env;

// ---------------------------------------------------------------- SMS: login codes and texts to people booked for
const SMS = (() => {
  const kind = String(E.SMS_PROVIDER || '').toLowerCase();
  const message = (code) => `${code} is your FixIt Connect code. It expires in 5 minutes. Never share it.`;
  const form = (o) => new URLSearchParams(Object.entries(o).filter(([, v]) => v != null && v !== ''));
  async function post(url, headers, body) {
    const r = await fetch(url, { method: 'POST', headers, body, signal: AbortSignal.timeout(15000) });
    const text = await r.text();
    if (!r.ok) throw new Error(`HTTP ${r.status}: ${text.slice(0, 200)}`);
    return text;
  }
  if (kind === 'africastalking') {
    if (!E.AT_USERNAME || !E.AT_API_KEY) throw new Error('SMS_PROVIDER=africastalking needs AT_USERNAME and AT_API_KEY');
    const url = E.SMS_API_URL || (E.AT_USERNAME === 'sandbox' ? 'https://api.sandbox.africastalking.com/version1/messaging' : 'https://api.africastalking.com/version1/messaging');
    return {
      name: "Africa's Talking",
      send(phone, code) { return this.text(phone, message(code)); },
      async text(phone, body) {
        const text = await post(url, { apiKey: E.AT_API_KEY, Accept: 'application/json', 'Content-Type': 'application/x-www-form-urlencoded' },
          form({ username: E.AT_USERNAME, to: phone, message: body, from: E.AT_SENDER_ID }));
        let j = {}; try { j = JSON.parse(text); } catch {}
        const rec = j.SMSMessageData && j.SMSMessageData.Recipients && j.SMSMessageData.Recipients[0];
        if (!rec || !/^(Success|Sent|Queued)$/i.test(String(rec.status))) throw new Error(`not sent: ${text.slice(0, 200)}`);
      }
    };
  }
  if (kind === 'twilio') {
    if (!E.TWILIO_ACCOUNT_SID || !E.TWILIO_AUTH_TOKEN || !(E.TWILIO_FROM || E.TWILIO_MESSAGING_SERVICE_SID)) throw new Error('SMS_PROVIDER=twilio needs TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN and TWILIO_FROM or TWILIO_MESSAGING_SERVICE_SID');
    const url = E.SMS_API_URL || `https://api.twilio.com/2010-04-01/Accounts/${encodeURIComponent(E.TWILIO_ACCOUNT_SID)}/Messages.json`;
    const auth = 'Basic ' + Buffer.from(`${E.TWILIO_ACCOUNT_SID}:${E.TWILIO_AUTH_TOKEN}`).toString('base64');
    return {
      name: 'Twilio',
      send(phone, code) { return this.text(phone, message(code)); },
      async text(phone, body) {
        await post(url, { Authorization: auth, 'Content-Type': 'application/x-www-form-urlencoded' },
          form({ To: phone, Body: body, From: E.TWILIO_MESSAGING_SERVICE_SID ? null : E.TWILIO_FROM, MessagingServiceSid: E.TWILIO_MESSAGING_SERVICE_SID }));
      }
    };
  }
  if (kind) throw new Error(`Unknown SMS_PROVIDER "${E.SMS_PROVIDER}": use africastalking or twilio`);
  return null;
})();
const SHOW_CODES = E.SHOW_CODES === '1' ? true : E.SHOW_CODES === '0' ? false : !SMS;
const SAMPLE_DATA = E.SAMPLE_DATA ? E.SAMPLE_DATA !== 'off' : !SMS;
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
try { state = JSON.parse(fs.readFileSync(DATA_FILE, 'utf8')); } catch {
  state = seed();
  if (!SAMPLE_DATA) state.providers = []; // real-life testing: real people only
}
// The sample providers' numbers are made up and may belong to real people: never text them.
const SAMPLE_PHONES = new Set(seed().providers.map((p) => p.phone));
let saveTimer = null;
const save = () => { clearTimeout(saveTimer); saveTimer = setTimeout(() => fs.writeFile(DATA_FILE, JSON.stringify(state), () => {}), 500); };
// Hosts stop the server with SIGTERM on every deploy and restart: write the latest state first.
for (const sig of ['SIGTERM', 'SIGINT']) process.on(sig, () => { clearTimeout(saveTimer); try { fs.writeFileSync(DATA_FILE, JSON.stringify(state)); } catch (e) { console.error(e); } process.exit(0); });

const api = createApi({
  state,
  adminToken: process.env.ADMIN_TOKEN || 'change-me',
  showCodes: SHOW_CODES,
  sendCode: SMS ? (phone, code) => SMS.send(phone, code) : null,
  sendText: SMS ? (phone, text) => SMS.text(phone, text) : null,
  offerMinutes: Number(process.env.OFFER_MINUTES) || undefined,
  sampleAds: process.env.SAMPLE_ADS === '1',
  isSample: (phone) => SAMPLE_PHONES.has(phone),
  hashToken: (t) => crypto.createHash('sha256').update(t).digest('hex'),
  publicUrl: process.env.PUBLIC_URL || null,
  // FixIt Protect terms. Set them to what the insurer partner agreed; unset values use the defaults in core.js.
  cover: Object.fromEntries(Object.entries({
    name: E.COVER_NAME, insurer: E.COVER_INSURER,
    fee: E.COVER_FEE != null ? Number(E.COVER_FEE) : undefined,
    limit: E.COVER_LIMIT != null ? Number(E.COVER_LIMIT) : undefined,
    days: E.COVER_DAYS != null ? Number(E.COVER_DAYS) : undefined
  }).filter(([, v]) => v !== undefined && v !== '' && !Number.isNaN(v))),
  randomCode: () => String(crypto.randomInt(100000, 1000000)),
  randomToken: (n) => crypto.randomBytes(n).toString(n === 12 ? 'base64url' : 'hex'),
  safeEqual: (a, b) => { const x = Buffer.from(a), y = Buffer.from(b); return x.length === y.length && crypto.timingSafeEqual(x, y); },
  // Production: login codes go through your SMS gateway and pushes through Firebase Cloud Messaging.
  log: (e) => console.log(e.to ? `[${e.type.toUpperCase()} -> ${e.to}] ${e.message}` : `[${e.type}] ${e.message}`),
  onSave: save
});
setInterval(() => api.engine.api.expireOffers(), 2000);

const PAGES = {
  share: { html: fs.readFileSync(path_.join(__dirname, 'share.html'), 'utf8'), headers: { 'Referrer-Policy': 'no-referrer' } },
  admin: { html: fs.readFileSync(path_.join(__dirname, 'admin.html'), 'utf8'), headers: { 'Referrer-Policy': 'no-referrer', 'X-Frame-Options': 'DENY' } }
};

function readBody(req) {
  return new Promise((resolve) => {
    let raw = '';
    req.on('data', (c) => { raw += c; if (raw.length > 3e6) req.destroy(); }); // room for a provider application's three compressed document photos
    req.on('end', () => { try { resolve(JSON.parse(raw || '{}')); } catch { resolve({}); } });
  });
}
const CORS = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'Authorization, Content-Type, X-Admin-Token', 'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS' };
const send = (res, code, body) => { res.writeHead(code, Object.assign({ 'Content-Type': 'application/json', 'Cache-Control': 'no-store' }, CORS)); res.end(JSON.stringify(body)); };

http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x');
  if (req.method === 'OPTIONS') { res.writeHead(204, CORS); return res.end(); }
  const body = ['POST', 'PUT', 'DELETE'].includes(req.method) ? await readBody(req) : {};
  try {
    const origin = `${req.headers['x-forwarded-proto'] || 'http'}://${req.headers['x-forwarded-host'] || req.headers.host}`;
    const ip = String(req.headers['x-forwarded-for'] || '').split(',')[0].trim() || req.socket.remoteAddress;
    const r = await api.handle({ method: req.method, path: url.pathname, query: Object.fromEntries(url.searchParams), headers: req.headers, body, origin, ip });
    if (!r) {
      if (req.method === 'GET' && serveStatic(res, url.pathname)) return;
      return send(res, 200, { ok: true, service: 'FixIt Connect' });
    }
    if (r.page) {
      res.writeHead(200, Object.assign({ 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' }, PAGES[r.page].headers));
      return res.end(PAGES[r.page].html);
    }
    if (r.stream) {
      res.writeHead(200, Object.assign({ 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store', Connection: 'keep-alive' }, CORS));
      const write = (event, data) => res.write(`event: ${event}\ndata: ${JSON.stringify(data)}\n\n`);
      write('snapshot', api.snapshot(r.stream));
      const off = api.subscribe(r.stream, write);
      const ping = setInterval(() => res.write(': ping\n\n'), 20000);
      req.on('close', () => { clearInterval(ping); off(); });
      return;
    }
    send(res, r.status, r.json);
  } catch (err) {
    console.error(err);
    send(res, 500, { error: 'Something went wrong. Please try again.' });
  }
}).listen(PORT, () => {
  console.log(`FixIt Connect backend on http://0.0.0.0:${PORT}`);
  console.log(SMS ? `  Login codes: sent by SMS through ${SMS.name}${SHOW_CODES ? ', and also shown on screen (SHOW_CODES=1)' : ''}` : '  Login codes: shown on screen (no SMS gateway set: see SMS_PROVIDER)');
  console.log(`  ${state.providers.length} providers${SAMPLE_DATA ? ' (sample data on)' : ''}`);
});
