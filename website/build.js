// Builds the FixIt Connect website: node website/build.js
//   website/dist/          the site, one file per page: upload this folder to any web host
//   website/dist-preview/  the same site packed into one page, for sharing a private preview
// Facts about the business live in config.json. Services come from the app's own engine, so the two always match.
const fs = require('fs'), path = require('path');
const D = (...p) => path.join(__dirname, ...p);
const read = (...p) => fs.readFileSync(D(...p), 'utf8');
const cfg = JSON.parse(read('config.json'));
const core = require('../backend/core.js');
const lucide = require('../mobile/www/vendor/lucide.min.js');
const esc = (t) => String(t).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

const GAPS = {
  company: 'registered company name', companyNumber: 'CIPA company number', address: 'physical address, Gaborone', phone: 'phone number',
  whatsapp: 'WhatsApp number', email: 'email address', privacyEmail: 'privacy email', privacyOfficer: 'data protection officer',
  effectiveDate: 'start date', jobRecordsKept: 'period, to agree with your attorney', applicationRecordsKept: 'period, to agree with your attorney',
  smsProvider: 'text message company', siteUrl: 'web address'
};
const missing = Object.keys(GAPS).filter((k) => !cfg[k]);
const ready = !missing.length && cfg.legalReviewed;

const icon = (n) => {
  const i = lucide.icons[n]; if (!i) throw new Error('No icon ' + n);
  return `<svg class="i" viewBox="0 0 24 24" aria-hidden="true">${i[2].map(([t, a]) => `<${t} ${Object.entries(a).filter(([k]) => k !== 'key').map(([k, v]) => `${k}="${v}"`).join(' ')}/>`).join('')}</svg>`;
};
const phone = (n, alt) => `<div class="phone"><img src="img/${n}.webp" width="480" height="918" loading="lazy" alt="${esc(alt)}"></div>`;

const ICONS = { Plumber: 'Wrench', Electrician: 'Zap', Handyman: 'Hammer', Carpenter: 'Axe', Painter: 'PaintRoller', Tiler: 'Grid3x3', Locksmith: 'KeyRound', 'Cleaner / maid': 'Brush', 'Carpet cleaner': 'Sparkles', Gardener: 'Sprout', 'Pest control': 'Bug', 'Fridge repair': 'Refrigerator', 'Appliance repair': 'WashingMachine', 'Mobile mechanic': 'Car', Hairdresser: 'Scissors', Barber: 'Scissors', 'Makeup artist': 'Palette', 'Nail technician': 'Hand' };
const JOBS = { Plumber: 'burst geyser, leak, blocked sink or toilet', Electrician: 'no power, tripping switch, plugs, lights', Handyman: 'shelves, hinges, small fixes', Carpenter: 'doors, cupboards, frames', Painter: 'rooms, outside walls, touch-ups', Tiler: 'floors, bathrooms, cracked tiles', Locksmith: 'locked out, lost keys, new locks', 'Cleaner / maid': 'one-off or weekly house cleaning', 'Carpet cleaner': 'carpets, rugs, sofas', Gardener: 'lawn, hedges, yard clearing', 'Pest control': 'cockroaches, termites, rats, bedbugs', 'Fridge repair': 'not cooling, leaking, noisy', 'Appliance repair': 'washing machine, stove, microwave', 'Mobile mechanic': 'flat battery, won’t start, service', Hairdresser: 'braids, weaves, relaxing, styling', Barber: 'haircut, fade, beard', 'Makeup artist': 'weddings, graduations, events', 'Nail technician': 'manicure, pedicure, gel, acrylic' };
const services = () => core.CATEGORIES.map((c) => `<section class="grp" data-g="${esc(c)}"><h3>${esc(c)}</h3><div class="svc">${core.SERVICES.filter((s) => s.cat === c).map((s) =>
  `<article data-t="${esc((s.name + ' ' + JOBS[s.name]).toLowerCase())}">${icon(ICONS[s.name])}<div><h4>${esc(s.name)}</h4><p>${esc(JOBS[s.name][0].toUpperCase() + JOBS[s.name].slice(1))}</p><small>${s.price === 'from' ? 'Shows a “from” price' : 'Shows a call-out fee'}${core.LICENSED.includes(s.name) ? ' · <b>licence checked</b>' : ''}</small></div></article>`).join('')}</div></section>`).join('');

const PAGES = [ // file, menu label, title, description
  ['index', 'Home', 'FixIt Connect: home services in Gaborone', 'Find a checked plumber, electrician, cleaner or barber near you in Gaborone and watch them arrive on the map. Launching soon on Android.'],
  ['how-it-works', 'How it works', 'How it works', 'Book, see who accepts, follow them on the map, rate each other. You can also book for someone without a smartphone.'],
  ['services', 'Services', 'Services', '18 home services in and around Gaborone, from plumbers to nail technicians.'],
  ['safety', 'Safety', 'Safety and problems', 'How providers are checked, how your location is protected and what happens when a job goes wrong.'],
  ['providers', 'For providers', 'For providers', 'Get jobs near you in Gaborone. Set your own call-out fee and choose when you work.'],
  ['advertise', 'Advertise', 'Advertise with us', 'Reach households in Gaborone while they are fixing, cleaning and improving their homes.'],
  ['help', 'Help', 'Help and contact', 'Answers to common questions, and how to reach FixIt Connect.'],
  ['privacy', '', 'Privacy notice', 'What personal information FixIt Connect uses, why, and your rights.'],
  ['terms', '', 'Terms for customers', 'The agreement between customers and FixIt Connect.'],
  ['provider-terms', '', 'Terms for providers', 'The agreement between service providers and FixIt Connect.'],
  ['complaints', '', 'Complaints', 'How to complain and who to go to next.'],
  ['delete-account', '', 'Delete your account', 'How to delete your FixIt Connect account and data.'],
  ['404', '', 'Page not found', 'That page does not exist.']
];
const LEGAL = ['privacy', 'terms', 'provider-terms'];

const fill = (html) => html
  .replace(/<!--if (\w+)-->([\s\S]*?)<!--else-->([\s\S]*?)<!--end-->/g, (_, k, a, b) => (cfg[k] ? a : b))
  .replace(/\{\{icon (\w+)\}\}/g, (_, n) => icon(n))
  .replace(/\{\{phone (\S+) \| (.*?)\}\}/g, (_, n, alt) => phone(n, alt))
  .replace(/\{\{services\}\}/g, services)
  .replace(/\{\{demoUrl\}\}/g, esc(cfg.demoUrl))
  .replace(/\{\{(\w+)\}\}/g, (m, k) => { if (!(k in GAPS)) throw new Error('Unknown ' + m); return cfg[k] ? esc(cfg[k]) : `<mark>[${GAPS[k]}]</mark>`; });

const header = (cur) => `<a class="skip" href="#main">Skip to content</a>
<header class="top"><div class="wrap"><a class="logo" href="index.html"><img src="mark.svg" alt="" width="34" height="31">FixIt Connect</a>
<button id="menu" aria-expanded="false" aria-controls="nav">${icon('Menu')}<span>Menu</span></button>
<nav id="nav" aria-label="Main">${PAGES.filter((p) => p[1] && p[0] !== 'index').map((p) => `<a href="${p[0]}.html"${p[0] === cur ? ' aria-current="page"' : ''}>${p[1]}</a>`).join('')}<a class="btn dark" href="{{demoUrl}}">Try the demo</a></nav></div></header>`;
const footer = `<footer><div class="wrap foot">
<div><b class="logo"><img src="mark.svg" alt="" width="34" height="31">FixIt Connect</b><p>Home services in and around Gaborone.<br>Coming soon to Google Play for Android.</p></div>
<div><h2>The app</h2><a href="how-it-works.html">How it works</a><a href="services.html">Services</a><a href="safety.html">Safety</a><a href="{{demoUrl}}">Try the demo</a></div>
<div><h2>Work with us</h2><a href="providers.html">For providers</a><a href="advertise.html">Advertise</a><a href="help.html">Help and contact</a></div>
<div><h2>Legal</h2><a href="privacy.html">Privacy notice</a><a href="terms.html">Terms for customers</a><a href="provider-terms.html">Terms for providers</a><a href="complaints.html">Complaints</a><a href="delete-account.html">Delete your account</a></div>
</div><div class="wrap co">FixIt Connect is a service of {{company}}, company number {{companyNumber}}, {{address}}. Phone {{phone}}. Email {{email}}.<br>App pictures show sample people and sample adverts. This website uses no cookies and no tracking.</div></footer>`;
const draft = `<div class="draft"><b>Draft.</b> This page has not been reviewed by an attorney and is not in force yet.</div>`;
const body = (n) => (LEGAL.includes(n) && !cfg.legalReviewed ? draft : '') + read('src/pages', n + '.html');
const js = () => `const SITE=${JSON.stringify({ wa: cfg.whatsapp.replace(/\D/g, ''), email: cfg.email })};\n${read('src/site.js')}`;

function out(dir) { fs.rmSync(D(dir), { recursive: true, force: true }); fs.cpSync(D('public'), D(dir), { recursive: true }); fs.writeFileSync(D(dir, 'site.css'), read('src/site.css')); fs.writeFileSync(D(dir, 'site.js'), js()); }
const page = (title, desc, inner, extra = '') => `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>${esc(title)}</title>
${extra}<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="description" content="${esc(desc)}">
${ready ? '' : '<meta name="robots" content="noindex">\n'}<meta name="theme-color" content="#F16820">
<meta property="og:title" content="${esc(title)}"><meta property="og:description" content="${esc(desc)}">
<link rel="icon" href="icon-48.png"><link rel="apple-touch-icon" href="icon-180.png">
<link rel="stylesheet" href="site.css">
</head>
<body>
${inner}
<script src="site.js"></script>
</body>
</html>
`;

out('dist');
for (const [n, , title, desc] of PAGES) {
  const t = n === 'index' ? title : `${title} | FixIt Connect`;
  fs.writeFileSync(D('dist', n + '.html'), page(t, desc, fill(`${header(n)}\n<main id="main">${body(n)}</main>\n${footer}`)));
}
if (ready) {
  const u = cfg.siteUrl.replace(/\/$/, '');
  fs.writeFileSync(D('dist/sitemap.xml'), `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">${PAGES.filter((p) => p[0] !== '404').map((p) => `<url><loc>${esc(u)}/${p[0] === 'index' ? '' : p[0] + '.html'}</loc></url>`).join('')}</urlset>\n`);
  fs.writeFileSync(D('dist/robots.txt'), `User-agent: *\nAllow: /\nSitemap: ${u}/sitemap.xml\n`);
} else fs.writeFileSync(D('dist/robots.txt'), 'User-agent: *\nDisallow: /\n');

// One-page preview: every page is a section, and links between pages become #names.
out('dist-preview');
const names = PAGES.map((p) => p[0]).filter((n) => n !== '404');
const hash = (h) => h.replace(new RegExp(`href="(${names.join('|')})\\.html"`, 'g'), 'href="#$1"');
const search = '<meta name="claude:search" content="Website for FixIt Connect, a home-services booking app for Gaborone, Botswana. Pages cover how booking works, 18 services, safety, providers, advertising, help, and draft privacy notice and terms. Orange and navy brand with an illustrated street scene and app screenshots. A company website or landing page.">\n';
fs.writeFileSync(D('dist-preview/index.html'), page('FixIt Connect website', PAGES[0][3],
  hash(fill(`${header('')}\n<main id="main">${names.map((n) => `<div class="pg" id="${n}"${n === 'index' ? '' : ' hidden'}>${body(n)}</div>`).join('\n')}</main>\n${footer}`)), search)
  .replace('</body>', () => read('src/preview.html') + '</body>'));

console.log(`Built ${PAGES.length} pages.` + (ready ? ' Ready to go live.' : ` Hidden from search engines. Still to fill in: ${missing.map((k) => GAPS[k]).join('; ')}${cfg.legalReviewed ? '' : '; attorney review of the legal pages'}.`));
