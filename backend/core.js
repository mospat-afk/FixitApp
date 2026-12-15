/*
 * FixIt Connect v2 — core engine (smartphone-only, live location)
 * Pure JavaScript, no dependencies. Used by server.js (Node) and by the browser prototype.
 *
 * Location rules built into the engine (privacy by design):
 *  - Customers browsing see providers only at ~500 m precision and only while those providers are online.
 *  - A customer sees a provider's exact live position only after that provider accepts the job, until it is done.
 *  - A provider sees the customer's exact pin only after accepting.
 *  - The trip trail is kept only while the job is active and deleted once the job is rated or cancelled.
 */
(function (root) {
  'use strict';

  // Each service: name shown on tiles, noun used in sentences, category, and how its price is shown.
  const SERVICES = [
    ['Plumber', 'plumber', 'Home repairs'], ['Electrician', 'electrician', 'Home repairs'], ['Handyman', 'handyman', 'Home repairs'],
    ['Carpenter', 'carpenter', 'Home repairs'], ['Painter', 'painter', 'Home repairs'], ['Tiler', 'tiler', 'Home repairs'], ['Locksmith', 'locksmith', 'Home repairs'],
    ['Cleaner / maid', 'cleaner', 'Cleaning and garden'], ['Carpet cleaner', 'carpet cleaner', 'Cleaning and garden'], ['Gardener', 'gardener', 'Cleaning and garden'], ['Pest control', 'pest control technician', 'Cleaning and garden'],
    ['Fridge repair', 'fridge technician', 'Appliances and cars'], ['Appliance repair', 'appliance technician', 'Appliances and cars'], ['Mobile mechanic', 'mechanic', 'Appliances and cars'],
    ['Hairdresser', 'hairdresser', 'Beauty and grooming'], ['Barber', 'barber', 'Beauty and grooming'], ['Makeup artist', 'makeup artist', 'Beauty and grooming'], ['Nail technician', 'nail technician', 'Beauty and grooming']
  ].map(([name, noun, cat]) => ({ name, noun, cat, price: cat === 'Beauty and grooming' ? 'from' : 'call-out' }));
  const CATEGORIES = [...new Set(SERVICES.map((x) => x.cat))];
  const TRADES = SERVICES.map((x) => x.name);
  const noun = (t) => (SERVICES.find((x) => x.name === t) || { noun: String(t).toLowerCase() }).noun;
  const URGENCY = ['Now', 'Today', 'This week'];
  const PLACES = [
    ['Gaborone CBD', -24.655, 25.910], ['Tlokweng', -24.672, 25.975], ['Mogoditshane', -24.627, 25.862],
    ['Phakalane', -24.566, 25.965], ['Broadhurst', -24.632, 25.932], ['Gaborone West', -24.668, 25.885],
    ['Block 8', -24.612, 25.938], ['Village', -24.662, 25.935], ['Gaborone Dam', -24.705, 25.925]
  ];
  const SEARCH_RADIUS_KM = 15;
  const OFFER_SECONDS = 30;
  const ARRIVE_KM = 0.08;
  const CITY_KMH = 28;
  const LOW_RATINGS_FOR_REVIEW = 3; // three ratings of 2 or below trigger a review, both ways
  const UPHELD_FOR_REVIEW = 2; // two upheld customer queries put a provider under review

  // FixIt Protect: cover a customer can keep on for a booking. The figures are settings, agreed with the insurer partner.
  const COVER_DEFAULTS = { name: 'FixIt Protect', fee: 0, limit: 5000, days: 7, insurer: '' };
  // What a customer can report about a job. `claim` reasons can carry a claim under FixIt Protect.
  const CASE_REASONS = [
    { id: 'not_fixed', label: "The problem isn't fixed", claim: true },
    { id: 'poor_work', label: 'Poor quality work', claim: true },
    { id: 'damage', label: 'Damage to my property', claim: true },
    { id: 'no_show', label: "The provider didn't come", claim: false },
    { id: 'overcharged', label: 'Charged more than agreed', claim: false },
    { id: 'conduct', label: 'Behaviour or safety', claim: false, urgent: true },
    { id: 'other', label: 'Something else', claim: false }
  ];
  const CASE_OUTCOMES = {
    redo: 'Another provider sent to fix it, free of charge',
    refund: 'Call-out fee refunded by the provider',
    claim_paid: 'Claim paid under FixIt Protect',
    not_upheld: 'Not upheld'
  };

  // ---------- sample profiles and reviews (demo data) ----------
  const REVIEWS = {
    'Home repairs': [[5, 'Arrived on time and fixed it in under an hour.'], [5, 'Explained the problem and the price before starting. Clean work.'], [4, 'A bit late, but I could see him coming on the map. Good job.'], [5, 'Came back the next day to check everything was fine.'], [5, 'Polite and tidy. Will book again.']],
    'Cleaning and garden': [[5, 'House was spotless, even the windows.'], [5, 'Very thorough and trustworthy. Brought her own supplies.'], [4, 'Good job, just missed a corner of the kitchen.'], [5, 'On time and friendly. Booked again for next month.'], [5, 'Worth every pula.']],
    'Appliances and cars': [[5, 'Working again the same day.'], [5, 'Found the fault quickly and had the part with him.'], [4, 'Fixed it, but needed a second visit for a part.'], [5, 'Honest advice about repairing versus replacing.'], [5, 'Fair price and clear explanation.']],
    'Beauty and grooming': [[5, 'Beautiful, neat work and so convenient at home.'], [5, 'Perfect look for my sister\'s wedding.'], [4, 'Lovely result, ran about 15 minutes late.'], [5, 'Best I have had, and I did not leave the house.'], [5, 'Professional, clean tools, great chat.']]
  };
  const BIOS = {
    'Home repairs': 'Brings own tools and spare parts for common jobs. Gives a price before starting.',
    'Cleaning and garden': 'Brings own supplies on request. Regular weekly or monthly visits available.',
    'Appliances and cars': 'Diagnoses on site and carries common spare parts. Explains repair versus replace honestly.',
    'Beauty and grooming': 'Comes to your home with clean, sanitised tools. Bookings for events and groups welcome.'
  };
  const REVIEWERS = ['Tshepo M', 'Boitumelo K', 'Neo S', 'Kelebogile D', 'Mpho T', 'Goitse R', 'Onkemetse P', 'Lorato B'];
  const LICENSED = ['Electrician', 'Plumber', 'Pest control'];
  const MAX_TRADES = 5;
  // A provider can offer several trades. `trade` stays as the main (first) one for older data and clients.
  const tradesOf = (p) => (Array.isArray(p.trades) && p.trades.length ? p.trades : p.trade ? [p.trade] : []);
  const licensedIn = (trades) => trades.filter((t) => LICENSED.includes(t));
  function spread(r, n) { // rating breakdown [5,4,3,2,1] close to average r
    const A = [0.40, 0.32, 0.18, 0.06, 0.04], B = [0.92, 0.06, 0.01, 0.005, 0.005];
    const t = Math.max(0, Math.min(1, (r - 3.98) / 0.905));
    const c = A.map((a, i) => Math.round((a + (B[i] - a) * t) * n));
    c[0] += n - c.reduce((x, y) => x + y, 0);
    return c;
  }
  function decorate(p, i) {
    const svc = SERVICES.find((x) => x.name === p.trade);
    p.dist = spread(p.rating, p.ratingCount);
    p.rating = Math.round((p.dist.reduce((a, c, k) => a + c * (5 - k), 0) / p.ratingCount) * 100) / 100;
    p.years = 2 + ((i * 7) % 12);
    p.languages = i % 3 ? ['English', 'Setswana'] : ['Setswana', 'English', 'Kalanga'];
    p.bio = BIOS[svc.cat];
    p.checks = ['ID checked', 'Phone verified'].concat(licensedIn(tradesOf(p)).length ? ['Licence checked'] : [], 'Met in person');
    p.reviews = [0, 1, 2, 3].map((k) => { const [stars, text] = REVIEWS[svc.cat][(i + k) % 5]; return { stars, text, by: REVIEWERS[(i * 3 + k) % 8], daysAgo: 2 + k * 9 + (i % 5) }; });
    return p;
  }

  function seed() {
    const p = (id, name, phone, trade, lat, lng, rating, count, fee, more) => ({
      id, name, phone, trade, trades: [trade].concat(more || []), rating, ratingCount: count, fee, verified: true,
      online: true, lat, lng, locAt: 0, idMasked: '*****' + String(1000 + (Number(id.slice(1)) * 7333) % 9000)
    });
    const st = {
      nextJobId: 4821,
      users: {},
      providers: [
        p('p1', 'Kabo Molefe', '+26772000002', 'Plumber', -24.669, 25.971, 4.8, 36, 150, ['Tiler']),
        p('p2', 'Tumelo Kgosi', '+26772000010', 'Plumber', -24.630, 25.870, 4.6, 21, 120),
        p('p3', 'Boitumelo Sebele', '+26772000011', 'Electrician', -24.650, 25.925, 4.9, 52, 200, ['Appliance repair']),
        p('p4', 'Onalenna Pule', '+26772000012', 'Electrician', -24.600, 25.950, 4.7, 18, 180),
        p('p5', 'Kagiso Ntsima', '+26772000013', 'Handyman', -24.660, 25.902, 4.5, 40, 100, ['Painter', 'Carpenter']),
        p('p6', 'Mpho Ditshwanelo', '+26772000014', 'Carpenter', -24.620, 25.915, 4.4, 12, 150),
        p('p7', 'Lorato Seretse', '+26772000015', 'Painter', -24.676, 25.955, 4.7, 27, 130),
        p('p8', 'Thabo Mosweu', '+26772000016', 'Gardener', -24.636, 25.880, 4.3, 9, 80),
        p('p9', 'Gorata Kebonang', '+26772000017', 'Plumber', -24.574, 25.960, 4.8, 15, 140),
        p('p10', 'Neo Moagi', '+26772000018', 'Handyman', -24.690, 25.893, 4.6, 22, 110),
        p('p11', 'Kefilwe Tau', '+26772000019', 'Electrician', -24.667, 25.986, 4.5, 11, 170),
        p('p12', 'Oratile Ramotswa', '+26772000020', 'Tiler', -24.655, 25.920, 4.6, 14, 160),
        p('p13', 'Kitso Modise', '+26772000021', 'Locksmith', -24.630, 25.945, 4.7, 19, 150),
        p('p14', 'Mmapula Segokgo', '+26772000022', 'Cleaner / maid', -24.648, 25.950, 4.8, 44, 120, ['Carpet cleaner']),
        p('p15', 'Dineo Kgari', '+26772000023', 'Cleaner / maid', -24.622, 25.900, 4.6, 30, 100),
        p('p16', 'Tebogo Masire', '+26772000024', 'Carpet cleaner', -24.660, 25.930, 4.5, 17, 250),
        p('p17', 'Lame Phiri', '+26772000025', 'Pest control', -24.610, 25.925, 4.4, 10, 300),
        p('p18', 'Mothusi Dintwa', '+26772000026', 'Fridge repair', -24.652, 25.945, 4.7, 23, 200),
        p('p19', 'Kagelelo Moremi', '+26772000027', 'Fridge repair', -24.675, 25.900, 4.5, 12, 180),
        p('p20', 'Bonolo Seane', '+26772000028', 'Appliance repair', -24.628, 25.960, 4.6, 16, 180),
        p('p21', 'Thato Rakgare', '+26772000029', 'Mobile mechanic', -24.665, 25.915, 4.6, 25, 250),
        p('p22', 'Naledi Tshane', '+26772000030', 'Hairdresser', -24.636, 25.926, 4.9, 61, 150, ['Nail technician']),
        p('p23', 'Masego Pheto', '+26772000031', 'Hairdresser', -24.670, 25.960, 4.7, 33, 180),
        p('p24', 'Kabelo Mmusi', '+26772000032', 'Barber', -24.646, 25.940, 4.8, 57, 60),
        p('p25', 'Ofentse Gabaake', '+26772000033', 'Barber', -24.600, 25.950, 4.5, 20, 50),
        p('p26', 'Refilwe Bogosi', '+26772000034', 'Makeup artist', -24.620, 25.935, 4.9, 38, 350),
        p('p27', 'Amogelang Keabetswe', '+26772000035', 'Makeup artist', -24.660, 25.890, 4.6, 15, 300),
        p('p28', 'Goitseone Leburu', '+26772000036', 'Nail technician', -24.642, 25.915, 4.7, 29, 150)
      ],
      jobs: []
    };
    st.providers.forEach(decorate);
    return st;
  }

  // ---------- geo helpers ----------
  const rad = (d) => (d * Math.PI) / 180;
  function km(a, b) {
    const dLat = rad(b.lat - a.lat), dLng = rad(b.lng - a.lng);
    const h = Math.sin(dLat / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
    return 6371 * 2 * Math.asin(Math.sqrt(h));
  }
  const etaMin = (d) => Math.max(1, Math.round((d * 1.3) / CITY_KMH * 60)); // 1.3 = road detour factor
  const coarse = (v) => Math.round(v / 0.005) * 0.005;                     // ~500 m grid
  const placeName = (pt) => PLACES.map(([n, lat, lng]) => [n, km(pt, { lat, lng })]).sort((a, b) => a[1] - b[1])[0][0];

  function createEngine(opts) {
    opts = opts || {};
    const state = opts.state || seed();
    const now = opts.now || (() => Date.now());
    const log = opts.log || (() => {});
    const onChange = opts.onChange || (() => {});
    const pushOut = opts.push || (() => {});
    const COVER = Object.assign({}, COVER_DEFAULTS, opts.cover || {});
    state.cases = state.cases || [];
    state.nextCaseId = state.nextCaseId || 101;

    const norm = (ph) => {
      let s = String(ph || '').replace(/[^\d+]/g, '');
      if (/^\d{8}$/.test(s)) s = '+267' + s;
      if (/^267\d{8}$/.test(s)) s = '+' + s;
      return s;
    };
    const short = (name) => { const [f, l] = name.split(' '); return l ? `${f} ${l[0]}` : f; };
    const findProvider = (id) => state.providers.find((x) => x.id === id);
    const findJob = (id) => state.jobs.find((j) => String(j.id) === String(id));
    const label = (s) => ({ offered: 'Finding your provider', onway: 'On the way', arrived: 'Arrived', done: 'Done - please rate', rated: 'Completed', unmatched: 'No provider free yet', cancelled: 'Cancelled' }[s] || s);
    const ACTIVE = ['offered', 'onway', 'arrived', 'done'];

    function push(to, title, body, data) {
      log({ type: 'push', to, message: `${title}: ${body}` });
      pushOut(to, { title, body, data: data || {} });
    }
    function touch(job, status) { job.status = status; job.history.push({ status, at: now() }); }
    function ensureUser(phone, name) {
      if (!state.users[phone]) state.users[phone] = { phone, name: name || null, consentAt: null, locationConsent: null, lat: null, lng: null };
      if (name) state.users[phone].name = name;
      return state.users[phone];
    }

    // ---------- consent ----------
    function consent(phone, name, locationChoice) {
      const u = ensureUser(norm(phone), name);
      u.consentAt = u.consentAt || now();
      u.locationConsent = locationChoice || u.locationConsent || 'none'; // 'while-using' | 'manual' | 'none'
      log({ type: 'engine', message: `Consent recorded for ${short(u.name || 'user')}: terms + location "${u.locationConsent}"` });
      onChange();
      return u;
    }

    // ---------- live location ----------
    // Called by the phone every few seconds while the app is open (customers) or while online / on a trip (providers).
    function updateLocation(who, lat, lng) {
      const prov = findProvider(who) || state.providers.find((p) => p.phone === norm(who));
      if (prov) {
        prov.lat = lat; prov.lng = lng; prov.locAt = now();
        const job = state.jobs.find((j) => j.providerId === prov.id && j.status === 'onway');
        if (job) {
          job.trail.push([lat, lng]);
          if (job.trail.length > 400) job.trail.shift();
          const d = km(prov, job.loc);
          job.etaMin = etaMin(d);
          job.distKm = d;
          if (d <= ARRIVE_KM) arrive(job.id, prov.id, true);
        }
      } else {
        const u = ensureUser(norm(who));
        u.lat = lat; u.lng = lng;
      }
      onChange();
    }

    function setOnline(providerId, online) {
      const p = findProvider(providerId);
      if (!p) return;
      p.online = online;
      log({ type: 'engine', message: `${short(p.name)} is ${online ? 'online (sharing location)' : 'offline (location sharing stopped)'}` });
      onChange();
    }

    // What a customer may see before booking: online, verified providers, rounded to ~500 m.
    function nearby(lat, lng, trade) {
      return state.providers
        .filter((p) => p.verified && p.online && (!trade || tradesOf(p).includes(trade)) && !busy(p.id))
        .map((p) => ({ id: p.id, trade: trade || p.trade, trades: tradesOf(p), lat: coarse(p.lat), lng: coarse(p.lng), km: Math.round(km({ lat, lng }, p) * 10) / 10 }))
        .filter((p) => p.km <= SEARCH_RADIUS_KM);
    }
    const busy = (pid) => state.jobs.some((j) => j.providerId === pid && ['onway', 'arrived'].includes(j.status));

    function match(trade, lat, lng, exclude) {
      exclude = exclude || [];
      return state.providers
        .filter((p) => p.verified && p.online && tradesOf(p).includes(trade) && !exclude.includes(p.id) && !busy(p.id))
        .map((p) => { const d = km({ lat, lng }, p); return { p, km: Math.round(d * 10) / 10, eta: etaMin(d) }; })
        .filter((x) => x.km <= SEARCH_RADIUS_KM)
        .sort((a, b) => a.km - b.km || b.p.rating - a.p.rating);
    }

    // ---------- jobs ----------
    // A problem photo, kept small: a JPEG or PNG data URL from the phone's camera or gallery.
    const cleanPhoto = (ph) => (typeof ph === 'string' && /^data:image\/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$/.test(ph) && ph.length <= 900000 ? ph : null);

    function createJob({ phone, name, trade, lat, lng, landmark, urgency, note, providerId, photo, protect, followUpOf, exclude }) {
      phone = norm(phone);
      const u = ensureUser(phone, name);
      const job = {
        id: state.nextJobId++, customerPhone: phone, customerName: u.name, trade, urgency: urgency || 'Now', note: note || '',
        loc: { lat, lng }, landmark: landmark || '', area: placeName({ lat, lng }),
        status: 'new', offeredTo: null, offerExpires: null, providerId: null, declined: [], rating: null,
        distKm: null, etaMin: null, trail: [], createdAt: now(), history: [],
        photo: cleanPhoto(photo), customerRating: null, shareToken: null,
        // FixIt Protect is on unless the customer turned it off; the terms are fixed at booking time.
        cover: protect === false ? null : { name: COVER.name, fee: COVER.fee, limit: COVER.limit, days: COVER.days },
        followUpOf: followUpOf || null
      };
      state.jobs.push(job);
      log({ type: 'engine', message: `Job #${job.id}: ${trade} near ${job.area}${job.cover ? ' (protected)' : ''}${followUpOf ? `, free follow-up for #${followUpOf}` : ''}` });
      const first = providerId ? findProvider(providerId) : (match(trade, lat, lng, exclude)[0] || {}).p;
      if (first) offer(job, first); else noneFree(job);
      onChange();
      return job;
    }

    function offer(job, prov) {
      const d = km(prov, job.loc);
      job.offeredTo = prov.id;
      job.offerExpires = now() + OFFER_SECONDS * 1000;
      job.distKm = d; job.etaMin = etaMin(d);
      touch(job, 'offered');
      // Provider sees distance and area only, not the exact pin, until they accept.
      push(prov.phone, 'New job request', `${job.trade}, ${job.area}, ${d.toFixed(1)} km away. ${OFFER_SECONDS}s to accept.`, { jobId: job.id });
      push(job.customerPhone, 'Request sent', `Asking ${short(prov.name)} (${d.toFixed(1)} km away).`, { jobId: job.id });
    }

    function noneFree(job) {
      job.offeredTo = null; job.offerExpires = null;
      touch(job, 'unmatched');
      push(job.customerPhone, 'No one free yet', `No ${noun(job.trade)} is free within ${SEARCH_RADIUS_KM} km. We'll notify you when one comes online.`, { jobId: job.id });
    }

    function accept(jobId, providerId) {
      const job = findJob(jobId), prov = findProvider(providerId);
      if (!job || !prov || job.status !== 'offered' || job.offeredTo !== prov.id) return { ok: false, msg: 'This request is no longer available.' };
      job.providerId = prov.id; job.offeredTo = null; job.offerExpires = null;
      job.trail = [[prov.lat, prov.lng]];
      touch(job, 'onway');
      push(job.customerPhone, `${short(prov.name)} is on the way`, `About ${job.etaMin} min away. Track them live in the app.`, { jobId: job.id });
      onChange();
      return { ok: true, msg: 'Accepted. Navigate to the customer.' };
    }

    function decline(jobId, providerId, reason) {
      const job = findJob(jobId);
      if (!job || job.status !== 'offered' || job.offeredTo !== providerId) return { ok: false };
      job.declined.push(providerId);
      log({ type: 'engine', message: `#${job.id}: ${short(findProvider(providerId).name)} ${reason || 'declined'}` });
      const next = (match(job.trade, job.loc.lat, job.loc.lng, job.declined)[0] || {}).p;
      if (next) offer(job, next); else noneFree(job);
      onChange();
      return { ok: true };
    }

    // Call on a timer: offers older than OFFER_SECONDS move to the next nearest provider.
    function expireOffers() {
      state.jobs.filter((j) => j.status === 'offered' && j.offerExpires && j.offerExpires <= now())
        .forEach((j) => decline(j.id, j.offeredTo, 'did not answer in time'));
    }

    function arrive(jobId, providerId, auto) {
      const job = findJob(jobId);
      if (!job || job.providerId !== providerId || job.status !== 'onway') return { ok: false };
      touch(job, 'arrived');
      job.etaMin = 0; job.distKm = 0;
      push(job.customerPhone, `${short(findProvider(providerId).name)} has arrived`, auto ? 'Detected by GPS at your pin.' : 'They marked themselves as arrived.', { jobId: job.id });
      onChange();
      return { ok: true };
    }

    function markDone(jobId, providerId) {
      const job = findJob(jobId);
      if (!job || job.providerId !== providerId || !['arrived', 'onway'].includes(job.status)) return { ok: false };
      touch(job, 'done');
      push(job.customerPhone, 'Job done', `How did ${short(findProvider(providerId).name)} do? Rate them in the app.`, { jobId: job.id });
      onChange();
      return { ok: true };
    }

    function rate(jobId, phone, stars, text) {
      const job = findJob(jobId); stars = Number(stars);
      if (!job || job.customerPhone !== norm(phone) || job.status !== 'done' || !(stars >= 1 && stars <= 5)) return { ok: false };
      const p = findProvider(job.providerId);
      p.rating = Math.round(((p.rating * p.ratingCount + stars) / (p.ratingCount + 1)) * 100) / 100;
      p.ratingCount += 1;
      if (p.dist) p.dist[5 - stars] += 1;
      if (p.reviews) p.reviews.unshift({ stars, text: String(text || '').trim().slice(0, 300), by: short(job.customerName || 'Customer'), daysAgo: 0, jobId: job.id });
      job.rating = stars;
      job.trail = []; // trip trail deleted once the job is closed
      job.shareToken = null; // "Share my trip" links stop working when the job ends
      if (stars <= 2) {
        p.lowRatings = (p.lowRatings || 0) + 1;
        if (p.lowRatings >= LOW_RATINGS_FOR_REVIEW && !p.underReview) {
          p.underReview = true;
          log({ type: 'review', message: `${short(p.name)} has ${p.lowRatings} ratings of 2 or below: review by the operations team` });
        }
      }
      touch(job, 'rated');
      push(p.phone, 'New rating', `${stars} star${stars > 1 ? 's' : ''} for job #${job.id}. You're now at ${p.rating.toFixed(1)}.`, { jobId: job.id });
      onChange();
      return { ok: true };
    }

    function cancel(jobId, phone) {
      const job = findJob(jobId);
      if (!job || job.customerPhone !== norm(phone) || !['offered', 'onway', 'unmatched'].includes(job.status)) return { ok: false };
      const pid = job.providerId || job.offeredTo;
      job.offeredTo = null; job.trail = []; job.shareToken = null;
      touch(job, 'cancelled');
      if (pid) push(findProvider(pid).phone, 'Job cancelled', `The customer cancelled #${job.id}.`, { jobId: job.id });
      onChange();
      return { ok: true };
    }

    // Ratings both ways: the provider rates the customer once the job is done.
    function rateCustomer(jobId, providerId, stars) {
      const job = findJob(jobId); stars = Number(stars);
      if (!job || job.providerId !== providerId || !['done', 'rated'].includes(job.status) || job.customerRating != null || !(stars >= 1 && stars <= 5)) return { ok: false, msg: 'This job cannot be rated.' };
      job.customerRating = stars;
      const u = state.users[job.customerPhone];
      if (u) {
        u.ratings = (u.ratings || []).concat(stars);
        u.lowRatings = u.ratings.filter((x) => x <= 2).length;
        if (u.lowRatings >= LOW_RATINGS_FOR_REVIEW && !u.underReview) {
          u.underReview = true;
          log({ type: 'review', message: `Customer ${short(u.name || 'customer')} has ${u.lowRatings} ratings of 2 or below: review by the operations team` });
        }
      }
      log({ type: 'engine', message: `#${job.id}: ${short(findProvider(providerId).name)} rated the customer ${stars} star${stars > 1 ? 's' : ''}` });
      onChange();
      return { ok: true };
    }

    // Share my trip: a link for a family member, showing who is coming and where they are, until the job ends.
    function shareTrip(jobId, phone, token) {
      const job = findJob(jobId);
      if (!job || job.customerPhone !== norm(phone) || !['offered', 'onway', 'arrived'].includes(job.status)) return { ok: false, msg: 'You can share a trip while a job is active.' };
      job.shareToken = job.shareToken || token;
      log({ type: 'engine', message: `#${job.id}: customer shared the trip with family` });
      onChange();
      return { ok: true, token: job.shareToken };
    }
    function sharedTrip(token) {
      const job = token ? state.jobs.find((j) => j.shareToken === token) : null;
      if (!job) return null;
      const prov = findProvider(job.providerId || job.offeredTo);
      const live = ['onway', 'arrived'].includes(job.status) && prov && job.providerId;
      return {
        id: job.id, trade: job.trade, status: job.status, label: label(job.status), area: job.area,
        ended: !['offered', 'onway', 'arrived'].includes(job.status),
        provider: job.providerId && prov ? { name: short(prov.name), trade: job.trade, rating: prov.rating, verified: prov.verified, checks: prov.checks || [] } : null,
        // The family member sees the provider live and the destination only to about 500 m.
        position: live ? { lat: prov.lat, lng: prov.lng } : null,
        destination: { lat: coarse(job.loc.lat), lng: coarse(job.loc.lng) },
        etaMin: live ? job.etaMin : null, distKm: live ? job.distKm : null
      };
    }

    // Live tracking, filtered by who is asking.
    function track(jobId, asker) {
      const job = findJob(jobId);
      if (!job) return null;
      const live = ['onway', 'arrived'].includes(job.status);
      const prov = findProvider(job.providerId);
      if (norm(asker) === job.customerPhone) {
        return live && prov ? { provider: { lat: prov.lat, lng: prov.lng }, trail: job.trail, etaMin: job.etaMin, distKm: job.distKm } : null;
      }
      const askerProv = findProvider(asker) || state.providers.find((p) => p.phone === norm(asker));
      if (askerProv && askerProv.id === job.providerId && ACTIVE.includes(job.status)) return { customer: job.loc, landmark: job.landmark };
      if (askerProv && askerProv.id === job.offeredTo) return { area: job.area, distKm: job.distKm };
      return null;
    }

    // Public profile a customer may see before booking: no phone number, no exact position.
    function profile(providerId, lat, lng, forTrade) {
      const p = findProvider(providerId);
      if (!p || !p.verified) return null;
      const d = lat != null ? km({ lat, lng }, p) : null;
      const trades = tradesOf(p);
      const trade = trades.includes(forTrade) ? forTrade : trades[0];
      const svc = SERVICES.find((x) => x.name === trade) || {};
      return {
        id: p.id, name: short(p.name), trade, trades, category: svc.cat, price: svc.price, fee: p.fee,
        rating: p.rating, ratingCount: p.ratingCount, dist: p.dist || null, years: p.years, languages: p.languages || [],
        bio: p.bio || '', checks: p.checks || ['ID checked'], areas: [placeName(p)], online: p.online, busy: busy(p.id),
        jobsDone: p.ratingCount + state.jobs.filter((j) => j.providerId === p.id && j.status === 'done').length,
        km: d == null ? null : Math.round(d * 10) / 10, eta: d == null ? null : etaMin(d),
        reviews: (p.reviews || []).filter((r) => r.text).slice(0, 10)
      };
    }

    // A provider signs up in the app; they get no jobs until the team checks them in person.
    // Document photos are for the verification team only and are deleted once a decision is made.
    const APPLICATION_STEPS = ['Application received', 'Documents checked', 'Met in person', 'Verified'];
    function registerProvider({ phone, name, trade, trades, lat, lng, idNumber, licenceNo, fee, bio, years, languages, idPhoto, selfie, licencePhoto }) {
      phone = norm(phone);
      const prev = state.providers.find((x) => x.phone === phone);
      if (prev && prev.status !== 'rejected') return { ok: false, msg: 'This number is already registered as a provider.' };
      if (String(name || '').trim().length < 3) return { ok: false, msg: 'Enter your full name.' };
      trades = Array.from(new Set((Array.isArray(trades) && trades.length ? trades : [trade]).map(String)));
      if (!trades.length || !trades.every((t) => TRADES.includes(t))) return { ok: false, msg: 'Choose at least one trade from the list.' };
      if (trades.length > MAX_TRADES) return { ok: false, msg: `Choose up to ${MAX_TRADES} trades.` };
      trade = trades[0];
      const needLicence = licensedIn(trades);
      if (!/^\d{9}$/.test(String(idNumber || ''))) return { ok: false, msg: 'Omang number must be 9 digits.' };
      const licence = String(licenceNo || '').trim().slice(0, 40);
      if (needLicence.length && licence.length < 3) return { ok: false, msg: `A trade licence number is required for ${needLicence.map(noun).join(' and ')} work.` };
      const docs = { idPhoto: cleanPhoto(idPhoto), selfie: cleanPhoto(selfie), licencePhoto: needLicence.length ? cleanPhoto(licencePhoto) : null };
      if (idPhoto && !docs.idPhoto) return { ok: false, msg: 'The Omang photo could not be read. Try another photo.' };
      if (selfie && !docs.selfie) return { ok: false, msg: 'The selfie could not be read. Try another photo.' };
      const p = {
        id: prev ? prev.id : 'p' + (state.providers.length + 1) + '_' + now().toString(36).slice(-4), name: String(name).trim().slice(0, 60), phone, trade, trades,
        rating: 0, ratingCount: 0, fee: Number(fee) > 0 ? Math.round(Number(fee)) : null, verified: false, online: false,
        lat: Number(lat) || -24.655, lng: Number(lng) || 25.910, locAt: now(),
        idMasked: '*****' + String(idNumber).slice(-4), // full ID never stored here: keep it encrypted, for the verification team only
        dist: [0, 0, 0, 0, 0], years: Math.max(0, Math.min(60, Math.round(Number(years) || 0))),
        languages: Array.isArray(languages) && languages.length ? languages.map((l) => String(l).slice(0, 20)).slice(0, 6) : ['English', 'Setswana'],
        bio: String(bio || '').slice(0, 300), checks: ['Phone verified'], reviews: [],
        licenceNo: licence || null, // checked in person with the original document for regulated trades
        status: 'pending', appliedAt: now(), progress: 1, rejectReason: null, docs
      };
      if (prev) state.providers[state.providers.indexOf(prev)] = p; else state.providers.push(p);
      log({ type: 'engine', message: `Provider application: ${short(p.name)}, ${trades.join(', ')}${prev ? ' (re-applied)' : ''}` });
      push(phone, 'Application received', 'We will check your documents, then call you to meet in person. You can get jobs once verified.');
      onChange();
      return { ok: true, provider: p };
    }

    // The verification team moves an application along: documents checked (2), then met in person (3).
    function advanceApplication(id) {
      const p = findProvider(id);
      if (!p || p.status !== 'pending' || (p.progress || 1) >= 3) return false;
      p.progress = (p.progress || 1) + 1;
      if (p.progress === 2) {
        p.checks = Array.from(new Set(p.checks.concat(['ID checked'], licensedIn(tradesOf(p)).length ? ['Licence checked'] : [])));
        push(p.phone, 'Documents checked', 'Thanks. Our team will call you to arrange a short meeting in person.');
      } else {
        p.checks = Array.from(new Set(p.checks.concat(['Met in person'])));
        push(p.phone, 'Meeting done', 'Thanks for meeting us. Your final approval is on its way.');
      }
      onChange();
      return true;
    }

    function rejectProvider(id, reason) {
      const p = findProvider(id);
      if (!p || p.status !== 'pending') return false;
      p.status = 'rejected';
      p.rejectReason = String(reason || '').trim().slice(0, 200) || 'We could not verify your details.';
      p.docs = null; p.online = false;
      push(p.phone, 'Application not approved', p.rejectReason + ' You can fix this and apply again in the app.');
      log({ type: 'engine', message: `Provider application declined: ${short(p.name)}` });
      onChange();
      return true;
    }

    function applicationStatus(p) {
      const status = p.status || (p.verified ? 'verified' : 'pending');
      const done = status === 'verified' ? 4 : status === 'pending' ? (p.progress || 1) : 0;
      return { status, rejectReason: p.rejectReason || null, appliedAt: p.appliedAt || null, steps: APPLICATION_STEPS.map((label, i) => ({ label, done: i < done })) };
    }

    function updateProviderProfile(providerId, { bio, fee, years, languages }) {
      const p = findProvider(providerId);
      if (!p) return { ok: false };
      if (bio != null) p.bio = String(bio).slice(0, 300);
      if (fee != null && Number(fee) > 0) p.fee = Math.round(Number(fee));
      if (years != null && Number(years) >= 0) p.years = Math.min(60, Math.round(Number(years)));
      if (Array.isArray(languages)) p.languages = languages.map(String).slice(0, 6);
      onChange();
      return { ok: true };
    }

    // A provider changes their trades. Before verification the team checks the whole list anyway, so it changes at once.
    // After verification, trades without a licence are added at once; a trade that needs a licence waits for the team
    // to check the licence. Removing a trade is always immediate.
    function updateTrades(providerId, wanted, licenceNo) {
      const p = findProvider(providerId);
      if (!p || p.status === 'rejected') return { ok: false, msg: 'Apply again to change your trades.' };
      wanted = Array.from(new Set((Array.isArray(wanted) ? wanted : []).map(String)));
      if (!wanted.length || !wanted.every((t) => TRADES.includes(t))) return { ok: false, msg: 'Choose at least one trade from the list.' };
      if (wanted.length > MAX_TRADES) return { ok: false, msg: `Choose up to ${MAX_TRADES} trades.` };
      const licence = String(licenceNo || '').trim().slice(0, 40);
      const current = tradesOf(p), waiting = p.pendingTrades || [];
      if (!p.verified) {
        const need = licensedIn(wanted);
        if (need.length && (licence || p.licenceNo || '').length < 3) return { ok: false, msg: `A trade licence number is required for ${need.map(noun).join(' and ')} work.` };
        p.trades = wanted; p.trade = wanted[0];
        if (licence) p.licenceNo = licence;
        log({ type: 'engine', message: `${short(p.name)} changed their application to ${wanted.join(', ')}` });
        onChange();
        return { ok: true, added: [], waiting: [] };
      }
      const added = wanted.filter((t) => !current.includes(t));
      const direct = added.filter((t) => !LICENSED.includes(t));
      const fresh = added.filter((t) => LICENSED.includes(t) && !waiting.some((x) => x.trade === t));
      if (fresh.length && licence.length < 3) return { ok: false, msg: `A trade licence number is required for ${fresh.map(noun).join(' and ')} work.` };
      const now_ = wanted.filter((t) => current.includes(t) || direct.includes(t));
      if (!now_.length) return { ok: false, msg: 'Keep at least one trade you can work in while the new one is checked.' };
      const removed = current.filter((t) => !wanted.includes(t));
      p.trades = now_; p.trade = now_[0];
      p.pendingTrades = waiting.filter((x) => wanted.includes(x.trade)).concat(fresh.map((trade) => ({ trade, licenceNo: licence, requestedAt: now() })));
      if (!licensedIn(p.trades).length) p.checks = (p.checks || []).filter((c) => c !== 'Licence checked');
      const parts = [direct.length && 'added ' + direct.join(', '), removed.length && 'removed ' + removed.join(', '), fresh.length && 'asked to add ' + fresh.join(', ')].filter(Boolean);
      if (parts.length) log({ type: 'engine', message: `${short(p.name)} ${parts.join('; ')}` });
      if (fresh.length) push(p.phone, 'Trade request received', `We will check your licence for ${fresh.map(noun).join(' and ')} work, then add it to your profile.`);
      onChange();
      return { ok: true, added: direct, waiting: fresh };
    }

    function approveTrade(providerId, trade) {
      const p = findProvider(providerId);
      const req = p && (p.pendingTrades || []).find((x) => x.trade === trade);
      if (!req) return false;
      p.pendingTrades = p.pendingTrades.filter((x) => x !== req);
      p.trades = tradesOf(p).concat(tradesOf(p).includes(trade) ? [] : [trade]).slice(0, MAX_TRADES);
      p.trade = p.trades[0];
      p.checks = Array.from(new Set((p.checks || []).concat(['Licence checked'])));
      push(p.phone, `${trade} added`, `Your licence is checked. You can now get ${noun(trade)} jobs.`);
      log({ type: 'engine', message: `${short(p.name)} can now take ${trade} jobs` });
      onChange();
      return true;
    }

    function declineTrade(providerId, trade, reason) {
      const p = findProvider(providerId);
      const req = p && (p.pendingTrades || []).find((x) => x.trade === trade);
      if (!req) return false;
      p.pendingTrades = p.pendingTrades.filter((x) => x !== req);
      const why = String(reason || '').trim().slice(0, 200) || 'We could not check your licence.';
      push(p.phone, `${trade} not added`, why + ' You can ask again from your profile.');
      log({ type: 'engine', message: `${trade} request declined for ${short(p.name)}` });
      onChange();
      return true;
    }

    function verifyProvider(id) {
      const p = findProvider(id);
      if (!p || p.verified || p.status === 'rejected') return false;
      p.verified = true; p.status = 'verified'; p.progress = 4; p.docs = null; p.rejectReason = null;
      p.checks = Array.from(new Set((p.checks || []).concat(['ID checked'], licensedIn(tradesOf(p)).length ? ['Licence checked'] : [], ['Met in person'])));
      push(p.phone, "You're verified", 'Go online to start receiving nearby jobs.');
      onChange();
      return true;
    }

    // ---------- customer queries and FixIt Protect claims ----------
    const reasonOf = (id) => CASE_REASONS.find((r) => r.id === id);
    const findCase = (id) => state.cases.find((c) => c.id === id);
    const caseFor = (jobId) => state.cases.slice().reverse().find((c) => String(c.jobId) === String(jobId)) || null;
    const jobEndedAt = (job) => { const h = job.history.filter((x) => ['done', 'rated', 'cancelled'].includes(x.status)); return h.length ? h[0].at : null; };
    // A customer can report a problem from the provider's arrival until COVER.days after the job ended,
    // and a no-show once a provider accepted.
    function canReport(job) {
      if (!job.providerId) return false;
      if (caseFor(job.id) && caseFor(job.id).status === 'open') return false;
      if (['onway', 'arrived'].includes(job.status)) return true;
      const ended = jobEndedAt(job);
      return ['done', 'rated', 'cancelled'].includes(job.status) && ended != null && now() - ended <= COVER.days * 86400000;
    }

    function openCase({ jobId, phone, reason, details, photo, claimAmount }) {
      const job = findJob(jobId);
      if (!job || job.customerPhone !== norm(phone)) return { ok: false, msg: 'Job not found.' };
      if (!canReport(job)) return { ok: false, msg: caseFor(job.id) && caseFor(job.id).status === 'open' ? 'You already reported a problem with this job. We will be in touch.' : `Problems can be reported up to ${COVER.days} days after a job.` };
      const r = reasonOf(reason);
      if (!r) return { ok: false, msg: 'Choose what went wrong.' };
      details = String(details || '').trim().slice(0, 1000);
      if (details.length < 10) return { ok: false, msg: 'Tell us a little more about what happened.' };
      if (r.id === 'no_show' && !['onway', 'cancelled'].includes(job.status)) return { ok: false, msg: 'This provider arrived at your pin. Choose another reason.' };
      let claim = null;
      const amount = Math.round(Number(claimAmount) || 0);
      if (amount > 0) {
        if (!job.cover) return { ok: false, msg: 'This job was booked without FixIt Protect, so there is no claim to make. We will still look into it.' };
        if (!r.claim) return { ok: false, msg: 'A claim can be made for damage, poor work or a problem that is not fixed.' };
        claim = { amount: Math.min(amount, job.cover.limit), asked: amount, status: 'pending' };
      }
      const prov = findProvider(job.providerId);
      const c = {
        id: 'Q' + state.nextCaseId++, jobId: job.id, trade: job.trade, customerPhone: job.customerPhone, customerName: job.customerName,
        providerId: job.providerId, reason: r.id, details, photo: cleanPhoto(photo), claim, urgent: !!r.urgent,
        status: 'open', outcome: null, note: null, createdAt: now(), resolvedAt: null, followUpJobId: null,
        timeline: [{ at: now(), by: 'customer', text: `${r.label}: ${details}` }]
      };
      state.cases.push(c);
      log({ type: r.urgent ? 'review' : 'engine', message: `Query ${c.id} on #${job.id}: ${r.label}${claim ? `, claim P${claim.amount}` : ''}${r.urgent ? ' (urgent)' : ''}` });
      push(job.customerPhone, 'We got your report', `Our team will look into job #${job.id} and get back to you${claim ? ' about your claim' : ''}.`, { jobId: job.id, caseId: c.id });
      push(prov.phone, 'A customer reported a problem', `Job #${job.id}: ${r.label}. Reply in the app so our team hears your side.`, { jobId: job.id, caseId: c.id });
      onChange();
      return { ok: true, case: c };
    }

    function replyToCase(caseId, providerId, text) {
      const c = findCase(caseId);
      text = String(text || '').trim().slice(0, 1000);
      if (!c || c.providerId !== providerId || c.status !== 'open') return { ok: false, msg: 'This query is closed.' };
      if (text.length < 5) return { ok: false, msg: 'Write a short reply.' };
      c.timeline.push({ at: now(), by: 'provider', text });
      push(c.customerPhone, 'The provider replied', `About job #${c.jobId}: our team has their side and will decide.`, { jobId: c.jobId, caseId: c.id });
      onChange();
      return { ok: true };
    }

    // The operations team decides. Anything but "not upheld" counts against the provider.
    function resolveCase(caseId, { outcome, note, amount }) {
      const c = findCase(caseId);
      if (!c || c.status !== 'open' || !CASE_OUTCOMES[outcome]) return { ok: false, msg: 'Nothing to resolve.' };
      if (outcome === 'claim_paid' && !c.claim) return { ok: false, msg: 'This query has no claim.' };
      const job = findJob(c.jobId), prov = findProvider(c.providerId);
      c.status = 'resolved'; c.outcome = outcome; c.resolvedAt = now();
      c.note = String(note || '').trim().slice(0, 300) || null;
      if (c.claim) {
        if (outcome === 'claim_paid') { c.claim.status = 'paid'; c.claim.amount = Math.min(Math.round(Number(amount) || c.claim.amount), job.cover.limit); } else c.claim.status = 'declined';
      }
      if (outcome === 'redo' && job) {
        const f = createJob({ phone: job.customerPhone, trade: job.trade, lat: job.loc.lat, lng: job.loc.lng, landmark: job.landmark, urgency: 'Today', note: `Free follow-up for #${job.id}: ${c.details}`.slice(0, 280), protect: true, followUpOf: job.id, exclude: [c.providerId] });
        c.followUpJobId = f.id;
      }
      const words = CASE_OUTCOMES[outcome] + (outcome === 'claim_paid' ? ` (P${c.claim.amount})` : '');
      c.timeline.push({ at: now(), by: 'team', text: words + (c.note ? `. ${c.note}` : '') });
      if (outcome !== 'not_upheld' && prov) {
        prov.upheldCases = (prov.upheldCases || 0) + 1;
        if ((c.urgent || prov.upheldCases >= UPHELD_FOR_REVIEW) && !prov.underReview) {
          prov.underReview = true;
          log({ type: 'review', message: `${short(prov.name)}: ${c.urgent ? 'a safety report was upheld' : `${prov.upheldCases} upheld customer queries`}, review by the operations team` });
        }
      }
      log({ type: 'engine', message: `Query ${c.id} resolved: ${words}` });
      push(c.customerPhone, 'Your report is resolved', words + '.' + (c.note ? ' ' + c.note : ''), { jobId: c.jobId, caseId: c.id });
      if (prov) push(prov.phone, `Query on job #${c.jobId} resolved`, words + '.' + (c.note ? ' ' + c.note : ''), { jobId: c.jobId, caseId: c.id });
      onChange();
      return { ok: true, case: c };
    }

    function exportData(phone) {
      phone = norm(phone);
      return {
        exportedAt: new Date(now()).toISOString(),
        user: state.users[phone] || null,
        jobs: state.jobs.filter((j) => j.customerPhone === phone).map((j) => Object.assign({}, j, { provider: j.providerId ? short(findProvider(j.providerId).name) : null })),
        queries: state.cases.filter((c) => c.customerPhone === phone)
      };
    }

    function deleteAccount(phone) {
      phone = norm(phone);
      state.jobs.forEach((j) => {
        if (j.customerPhone === phone) {
          if (['offered', 'onway', 'unmatched'].includes(j.status)) touch(j, 'cancelled');
          j.customerPhone = 'deleted'; j.customerName = null; j.note = ''; j.landmark = '';
          j.loc = { lat: coarse(j.loc.lat), lng: coarse(j.loc.lng) }; j.trail = []; j.photo = null; j.shareToken = null;
        }
      });
      state.cases.forEach((c) => { if (c.customerPhone === phone) { c.customerPhone = 'deleted'; c.customerName = null; c.photo = null; } });
      delete state.users[phone];
      log({ type: 'engine', message: 'Account deleted; job pins blurred to 500 m, trails removed' });
      onChange();
    }

    return {
      state, TRADES, SERVICES, CATEGORIES, URGENCY, PLACES, OFFER_SECONDS, LICENSED, MAX_TRADES, tradesOf, COVER, CASE_REASONS, CASE_OUTCOMES,
      api: {
        consent, updateLocation, setOnline, nearby, match, profile, registerProvider, updateProviderProfile, updateTrades, approveTrade, declineTrade, createJob, accept, decline, expireOffers,
        arrive, markDone, rate, rateCustomer, cancel, track, shareTrip, sharedTrip, verifyProvider, advanceApplication, rejectProvider, applicationStatus, exportData, deleteAccount,
        jobsFor: (phone) => state.jobs.filter((j) => j.customerPhone === norm(phone)),
        jobsForProvider: (pid) => state.jobs.filter((j) => j.providerId === pid || j.offeredTo === pid),
        openCase, replyToCase, resolveCase, canReport, caseFor, findCase,
        findProvider, findJob, label, short, norm, km, etaMin, placeName, noun
      }
    };
  }

  const exported = { createEngine, seed, COVER_DEFAULTS, CASE_REASONS, CASE_OUTCOMES, TRADES, SERVICES, CATEGORIES, URGENCY, LICENSED, MAX_TRADES, tradesOf, PLACES, km };
  if (typeof module !== 'undefined' && module.exports) module.exports = exported;
  else root.FixItCore = exported;
})(typeof window !== 'undefined' ? window : this);
