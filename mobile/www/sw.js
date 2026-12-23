// Network first, so an installed phone gets updates; the saved copy is used offline.
const CACHE = 'fixit-connect-v6';
const ASSETS = ['./', './index.html', './core.js', './manifest.json', './icons/icon-192.png', './icons/icon-512.png', './icons/icon-180.png',
  './vendor/tailwind.css', './vendor/leaflet.css', './vendor/leaflet.js', './vendor/lucide.min.js', './vendor/inter.woff2',
  './vendor/images/marker-icon.png', './vendor/images/marker-icon-2x.png', './vendor/images/marker-shadow.png'];
self.addEventListener('install', (e) => { self.skipWaiting(); e.waitUntil(caches.open(CACHE).then((c) => c.addAll(ASSETS))); });
self.addEventListener('activate', (e) => e.waitUntil(caches.keys()
  .then((ks) => Promise.all(ks.filter((k) => k.startsWith('fixit-connect-') && k !== CACHE).map((k) => caches.delete(k)))).then(() => self.clients.claim())));
self.addEventListener('fetch', (e) => {
  if (e.request.method !== 'GET' || new URL(e.request.url).origin !== location.origin) return; // map tiles go straight to the network
  e.respondWith(fetch(e.request).then((r) => {
    if (r.ok) { const copy = r.clone(); e.waitUntil(caches.open(CACHE).then((c) => c.put(e.request, copy))); }
    return r;
  }).catch(() => caches.match(e.request, { ignoreSearch: true }).then((r) => r || Response.error())));
});
