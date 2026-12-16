/*
 * FixIt Connect investor demo: loaded into each phone's copy of the real Flutter app, before the app starts.
 * The app runs unchanged apart from these browser stand-ins:
 *   - API calls to https://fixit.demo go to the demo page, which runs the real server code (api.js + core.js)
 *   - GPS comes from the demo page's simulator (Kabo drives to the customer when he accepts)
 *   - map tiles are drawn here from a simplified map of Gaborone
 *   - storage is kept in memory, so every visit starts fresh
 *   - Flutter's Roboto font is served from the demo's own files
 *
 * The one-file demo (demo/onefile.py) sets window.FX before this runs:
 *   FX.embedded  the app's own files come from the page, not the network (the app loads from https://fixit.app/)
 *   FX.live      a FixIt server address: the app talks to it for real, with this phone's GPS, a real street map
 *                and real storage, so phones connected to the same server see each other in real time
 */
(function () {
  'use strict';
  const HOST = 'https://fixit.demo', APP = 'https://fixit.app/';
  const FX = window.FX || {};
  const LIVE = typeof FX.live === 'string' && /^https?:\/\//.test(FX.live) ? FX.live.replace(/\/+$/, '') : null;
  const parentWin = window.parent;
  let seq = 0;
  const pending = new Map(); // id -> resolve
  const streams = new Map(); // id -> ReadableStreamDefaultController
  const watchers = new Map(); // id -> success callback
  const post = (msg) => parentWin.postMessage(Object.assign({ fx: true }, msg), '*');
  // Tells the page the app has drawn its first screen, even one that asks the server nothing (the sign-up screen).
  window.addEventListener('flutter-first-frame', () => post({ kind: 'hello' }));

  window.addEventListener('message', (e) => {
    const m = e.data;
    if (!m || !m.fx || e.source !== parentWin) return;
    if (m.kind === 'res' && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); }
    if (m.kind === 'ev' && streams.has(m.id)) {
      try { streams.get(m.id).enqueue(new TextEncoder().encode(`event: ${m.event}\ndata: ${JSON.stringify(m.data)}\n\n`)); } catch (_) {}
    }
    if (m.kind === 'end' && streams.has(m.id)) { try { streams.get(m.id).close(); } catch (_) {} streams.delete(m.id); }
    if (m.kind === 'pos' && watchers.has(m.id)) watchers.get(m.id)(position(m));
  });
  const ask = (msg) => new Promise((resolve) => { const id = ++seq; pending.set(id, resolve); post(Object.assign({ id }, msg)); });

  // ---------------------------------------------------------------- the app's own files, when packed into one page
  const TYPES = { js: 'text/javascript', mjs: 'text/javascript', wasm: 'application/wasm', json: 'application/json', ttf: 'font/ttf', otf: 'font/otf', woff2: 'font/woff2', png: 'image/png' };
  let files = null;
  const blobUrls = new Map();
  const keyOf = (url) => { try { const u = new URL(String(url), APP); return u.href.startsWith(APP) ? decodeURIComponent(u.pathname.slice(1)) : null; } catch (_) { return null; } };
  const fileResponse = (key) => {
    const buf = files && files[key];
    if (!buf) return new Response('not found', { status: 404 });
    return new Response(buf, { status: 200, headers: { 'Content-Type': TYPES[key.split('.').pop()] || 'application/octet-stream' } });
  };
  // Script URLs the Flutter loader asks for (main.dart.js, canvaskit.js) become blob URLs of the packed files.
  window.__fxUrl = (url) => {
    const key = files && keyOf(url);
    if (!key || !files[key]) return url;
    if (!blobUrls.has(key)) blobUrls.set(key, URL.createObjectURL(new Blob([files[key]], { type: TYPES[key.split('.').pop()] || 'text/javascript' })));
    return blobUrls.get(key);
  };
  // A page written into a frame (about:srcdoc) cannot change its address; Flutter tries to on start. Keep its state, skip the address.
  if (location.protocol === 'about:') {
    for (const k of ['pushState', 'replaceState']) {
      const f = history[k].bind(history);
      history[k] = (st, title, url) => { try { f(st, title, url); } catch (_) { try { f(st, title); } catch (__) {} } };
    }
  }
  window.FX_READY = FX.embedded ? ask({ kind: 'assets' }).then((m) => { files = m.files || {}; }) : Promise.resolve();

  // ---------------------------------------------------------------- storage (memory only)
  const mem = new Map();
  const storage = {
    getItem: (k) => (mem.has(String(k)) ? mem.get(String(k)) : null),
    setItem: (k, v) => { mem.set(String(k), String(v)); },
    removeItem: (k) => { mem.delete(String(k)); },
    clear: () => mem.clear(),
    key: (i) => Array.from(mem.keys())[i] ?? null,
    get length() { return mem.size; }
  };
  const proxied = new Proxy(storage, {
    get: (t, k) => (k in t ? t[k] : t.getItem(k)),
    set: (t, k, v) => { t.setItem(k, v); return true; },
    has: (t, k) => k in t || mem.has(String(k)),
    deleteProperty: (t, k) => { t.removeItem(k); return true; },
    ownKeys: () => Array.from(mem.keys()),
    getOwnPropertyDescriptor: (t, k) => (mem.has(String(k)) ? { value: mem.get(String(k)), enumerable: true, configurable: true, writable: true } : undefined)
  });
  let realStorage = false;
  if (LIVE) { try { localStorage.setItem('fx-check', '1'); localStorage.removeItem('fx-check'); realStorage = true; } catch (_) {} }
  if (!realStorage) {
    for (const name of ['localStorage', 'sessionStorage']) {
      try { Object.defineProperty(window, name, { configurable: true, get: () => proxied }); } catch (_) {}
    }
  }

  // ---------------------------------------------------------------- GPS
  const position = (m) => ({
    coords: { latitude: m.lat, longitude: m.lng, accuracy: 8, altitude: 0, altitudeAccuracy: 0, heading: m.heading ?? 0, speed: m.speed ?? 0 },
    timestamp: Date.now()
  });
  const geolocation = {
    getCurrentPosition(ok) { ask({ kind: 'geo' }).then((m) => setTimeout(() => ok(position(m)), 250)); },
    watchPosition(ok) { const id = ++seq; watchers.set(id, ok); post({ kind: 'watch', id }); return id; },
    clearWatch(id) { watchers.delete(id); post({ kind: 'unwatch', id }); }
  };
  const permissions = { query: (d) => Promise.resolve({ state: d && d.name === 'geolocation' ? 'granted' : 'prompt', onchange: null, addEventListener() {}, removeEventListener() {} }) };
  if (!LIVE) { // live: this phone's own GPS
    try { Object.defineProperty(navigator, 'geolocation', { configurable: true, get: () => geolocation }); } catch (_) {}
    try { Object.defineProperty(navigator, 'permissions', { configurable: true, get: () => permissions }); } catch (_) {}
  }

  // ---------------------------------------------------------------- calls and texts
  // The sample people have made-up numbers that could belong to someone, so the demo never dials or texts them.
  if (!LIVE) {
    const realOpen = window.open.bind(window);
    let note = null, timer = 0;
    window.open = (url, ...rest) => {
      if (!/^(tel|sms):/i.test(String(url))) return realOpen(url, ...rest);
      if (!note) {
        note = document.createElement('div');
        note.setAttribute('role', 'status');
        note.style.cssText = 'position:fixed;left:16px;right:16px;top:16px;z-index:99999;background:#0f1b2a;color:#fff;border-radius:12px;padding:14px 16px;font:600 15px/1.4 Roboto,Arial,sans-serif;box-shadow:0 8px 24px rgba(0,0,0,.3);pointer-events:none';
        document.body.appendChild(note);
      }
      note.textContent = 'Demo: calls are switched off. In the live app this rings the other person.';
      note.style.display = 'block';
      clearTimeout(timer); timer = setTimeout(() => { note.style.display = 'none'; }, 4000);
      return null;
    };
  }

  // ---------------------------------------------------------------- map tiles
  const ROADS = [
    [[-24.55, 25.975], [-24.566, 25.965], [-24.612, 25.938], [-24.655, 25.91], [-24.69, 25.903], [-24.72, 25.9]],
    [[-24.57, 25.893], [-24.6, 25.876], [-24.63, 25.872], [-24.668, 25.882], [-24.7, 25.892], [-24.72, 25.895]],
    [[-24.655, 25.91], [-24.662, 25.935], [-24.672, 25.975], [-24.68, 26.0]],
    [[-24.655, 25.91], [-24.64, 25.885], [-24.627, 25.862], [-24.615, 25.84]],
    [[-24.6, 25.95], [-24.632, 25.932], [-24.65, 25.95], [-24.672, 25.975]],
    [[-24.6, 25.92], [-24.632, 25.932], [-24.66, 25.902], [-24.668, 25.885]],
    [[-24.566, 25.965], [-24.585, 25.99], [-24.6, 26.0]],
    [[-24.612, 25.938], [-24.62, 25.91], [-24.627, 25.862]]
  ];
  const RAIL = [[-24.55, 25.935], [-24.612, 25.925], [-24.66, 25.915], [-24.72, 25.906]];
  const PLACES = [['Gaborone CBD', -24.655, 25.910], ['Tlokweng', -24.672, 25.975], ['Mogoditshane', -24.627, 25.862], ['Phakalane', -24.566, 25.965],
    ['Broadhurst', -24.632, 25.932], ['Gaborone West', -24.668, 25.885], ['Block 8', -24.612, 25.938], ['Village', -24.662, 25.935], ['Gaborone Dam', -24.705, 25.925]];
  const WATER = [[-24.708, 25.928, 2.6, 1.0]], PARKS = [[-24.6, 25.95, 1.4, 0.9], [-24.69, 25.88, 1.2, 1.1]];
  const worldX = (lng, z) => ((lng + 180) / 360) * 256 * 2 ** z;
  const worldY = (lat, z) => { const s = Math.sin((lat * Math.PI) / 180); return (0.5 - Math.log((1 + s) / (1 - s)) / (4 * Math.PI)) * 256 * 2 ** z; };
  const hash = (a, b) => { let h = (a * 374761393 + b * 668265263) | 0; h = (h ^ (h >>> 13)) * 1274126177; return ((h ^ (h >>> 16)) >>> 0) / 4294967296; };
  const inTown = (lat, lng) => lat < -24.55 && lat > -24.72 && lng > 25.84 && lng < 26.0 && !(Math.hypot((lat + 24.708) * 110.6, (lng - 25.928) * 101.2) < 2.4);

  async function tile(z, x, y) {
    const S = 256, c = typeof OffscreenCanvas !== 'undefined' ? new OffscreenCanvas(S, S) : Object.assign(document.createElement('canvas'), { width: S, height: S });
    const g = c.getContext('2d');
    const ox = x * S, oy = y * S;
    const P = (lat, lng) => [worldX(lng, z) - ox, worldY(lat, z) - oy];
    const kmPx = 256 * 2 ** z / 40075 / Math.cos((24.63 * Math.PI) / 180);
    g.fillStyle = '#eef0e6'; g.fillRect(0, 0, S, S);
    const blob = (list, fill) => { g.fillStyle = fill; for (const [lat, lng, rx, ry] of list) { const [cx, cy] = P(lat, lng); g.beginPath(); g.ellipse(cx, cy, rx * kmPx, ry * kmPx, 0, 0, Math.PI * 2); g.fill(); } };
    blob(PARKS, '#dde8cf');
    // a faint street grid in town, from zoom 14
    if (z >= 14) {
      const step = 0.0045, lat0 = Math.floor(-24.72 / step) * step;
      g.strokeStyle = '#ffffff'; g.lineWidth = z >= 16 ? 3 : z === 15 ? 2 : 1.2;
      for (let la = lat0; la < -24.55; la += step) for (let ln = 25.84; ln < 26.0; ln += step) {
        const i = Math.round(la / step), j = Math.round(ln / step);
        if (!inTown(la, ln) || hash(i, j) < 0.18) continue;
        const [x1, y1] = P(la, ln), [x2, y2] = P(la, ln + step), [x3, y3] = P(la + step, ln);
        if (Math.max(x1, x2, x3) < -10 || Math.min(x1, x2, x3) > S + 10 || Math.max(y1, y2, y3) < -10 || Math.min(y1, y2, y3) > S + 10) continue;
        g.beginPath();
        if (hash(j, i) > 0.15) { g.moveTo(x1, y1); g.lineTo(x2, y2); }
        if (hash(i + 7, j) > 0.15) { g.moveTo(x1, y1); g.lineTo(x3, y3); }
        g.stroke();
      }
    }
    blob(WATER, '#bcd7ea');
    const line = (pts, color, width, dash) => {
      g.strokeStyle = color; g.lineWidth = width; g.lineCap = 'round'; g.lineJoin = 'round'; g.setLineDash(dash || []);
      g.beginPath(); pts.forEach(([la, ln], i) => { const [px, py] = P(la, ln); i ? g.lineTo(px, py) : g.moveTo(px, py); }); g.stroke(); g.setLineDash([]);
    };
    const w = Math.max(2, z - 10);
    for (const r of ROADS) line(r, '#ffffff', w * 2.2);
    for (const r of ROADS) line(r, '#f4d58d', w * 1.2);
    line(RAIL, '#9aa5b1', 1.5, [5, 4]);
    if (z >= 12 && z <= 16) {
      g.font = `600 ${z >= 15 ? 15 : 12}px Roboto, Arial, sans-serif`; g.textAlign = 'center';
      for (const [n, lat, lng] of PLACES) {
        const [px, py] = P(lat, lng);
        if (px < -80 || px > S + 80 || py < -20 || py > S + 20) continue;
        g.lineWidth = 4; g.strokeStyle = 'rgba(255,255,255,.9)'; g.strokeText(n, px, py); g.fillStyle = '#4d5a66'; g.fillText(n, px, py);
      }
    }
    return c.convertToBlob ? c.convertToBlob({ type: 'image/png' }) : new Promise((r) => c.toBlob(r, 'image/png'));
  }

  // ---------------------------------------------------------------- fetch
  const realFetch = window.fetch.bind(window);
  const FONT_HOST = 'https://fonts.gstatic.com/';
  window.fetch = async function (input, init) {
    let url = typeof input === 'string' ? input : input instanceof URL ? input.href : input.url;
    try { url = new URL(url, document.baseURI).href; } catch (_) {}
    if (url.startsWith(FONT_HOST)) {
      const local = 'fonts/' + url.slice(FONT_HOST.length).replace(/[^\w./-]+/g, '_').replace(/\.\.+/g, '.');
      if (files) return files[local] ? fileResponse(local) : realFetch(input, init);
      return realFetch(local, init);
    }
    if (files && url.startsWith(APP)) return fileResponse(keyOf(url));
    if (!url.startsWith(HOST + '/')) return realFetch(input, init);
    const u = new URL(url);
    let m;
    if ((m = u.pathname.match(/^\/tiles\/(\d+)\/(\d+)\/(\d+)\.png$/))) {
      if (LIVE) { // a real street map when online; the drawn map when not
        for (const src of [`https://a.basemaps.cartocdn.com/rastertiles/voyager/${m[1]}/${m[2]}/${m[3]}.png`, `https://tile.openstreetmap.org/${m[1]}/${m[2]}/${m[3]}.png`]) {
          try { const r = await realFetch(src); if (r.ok) return r; } catch (_) {}
        }
      }
      return new Response(await tile(+m[1], +m[2], +m[3]), { status: 200, headers: { 'Content-Type': 'image/png' } });
    }
    if (LIVE) { // the real server
      const target = LIVE + u.pathname + u.search;
      return realFetch(input instanceof Request ? new Request(target, input) : target, init);
    }
    const req = input instanceof Request ? input : null;
    const method = ((init && init.method) || (req && req.method) || 'GET').toUpperCase();
    const headers = {};
    new Headers((init && init.headers) || (req && req.headers) || {}).forEach((v, k) => { headers[k.toLowerCase()] = v; });
    let raw = init && init.body;
    if (raw == null && req && !['GET', 'HEAD'].includes(method)) raw = await req.text();
    if (raw && typeof raw !== 'string') raw = await new Response(raw).text();
    let body = {};
    try { body = raw ? JSON.parse(raw) : {}; } catch (_) {}
    const query = Object.fromEntries(u.searchParams);
    if (u.pathname === '/api/stream') {
      const id = ++seq;
      const signal = (init && init.signal) || (req && req.signal);
      const stream = new ReadableStream({
        start(ctrl) { streams.set(id, ctrl); post({ kind: 'stream', id, method, path: u.pathname, query, headers }); },
        cancel() { streams.delete(id); post({ kind: 'unstream', id }); }
      });
      if (signal) signal.addEventListener('abort', () => { const c = streams.get(id); streams.delete(id); post({ kind: 'unstream', id }); try { c && c.error(new DOMException('Aborted', 'AbortError')); } catch (_) {} });
      return new Response(stream, { status: 200, headers: { 'Content-Type': 'text/event-stream' } });
    }
    const r = await ask({ kind: 'req', method, path: u.pathname, query, headers, body });
    await new Promise((res) => setTimeout(res, 60)); // a little network time, so loading states show
    return new Response(JSON.stringify(r.json), { status: r.status, headers: { 'Content-Type': 'application/json' } });
  };
})();
