# FixIt Connect

Trusted home services, tracked to your door. One Flutter app for Android, iPhone and the web, in two modes (customer and provider), on one Node.js backend.

Built to the brief *FixIt Connect: blueprint for a location-based service app* (13 Dec 2026): a smartphone service (people without one are booked by family or neighbours) that sends each job to the nearest available verified provider using live phone location, then lets the customer watch the provider travel to their door. There is no USSD or SMS channel. The only texts are the one-time login code and, for someone without a smartphone that a customer books for, the provider's name and a safety code.

![Customer home, provider profile, provider's incoming request, live tracking](docs/screenshots/app-flow.png)

![Request with a problem photo, provider's trip screen with the photo, the Share my trip page a family member opens, provider rating the customer](docs/screenshots/brief-features.png)

The prototype: customer app, provider app and operations map side by side, on simulated GPS.

![Prototype with Kabo driving to the customer's pin](docs/screenshots/prototype.png)

Provider registration: "Join as a service provider" on the login screen, the 3-step application, the application tracker, and a declined application with the team's reason.

![Join as a provider, step 1 About you, step 2 Your trade, step 3 Check and send, the application tracker, a declined application](docs/screenshots/provider-registration.png)

![The /admin verification page with one application](docs/screenshots/admin-verification.png)

## Go live

| What | How |
| --- | --- |
| **Interactive prototype** | Published by GitHub Pages on every push to `main`: `https://mospat-afk.github.io/FixitApp/` (one-time: Settings → Pages → Source: **GitHub Actions**) |
| **Full app + backend online** | [![Deploy to Render](https://render.com/images/deploy-to-render-button.svg)](https://render.com/deploy?repo=https://github.com/mospat-afk/FixitApp) — builds the `Dockerfile`: one service that serves the Flutter web app at `/` and the API at `/api`. Open the URL on any phone or computer. |
| **Android APK** | Built by GitHub Actions on every push and attached to the [`latest` release](../../releases/tag/latest). Set the repository variable `API_BASE` to your deployed URL first so the APK talks to it. |
| **Anywhere with Docker** | `docker build -t fixit-connect . && docker run -p 3000:3000 fixit-connect`, then open http://localhost:3000 |

Once the backend is deployed, set the repository variable `API_BASE` (Settings → Secrets and variables → Actions → Variables) to its URL, for example `https://fixit-connect.onrender.com`. The next push then also publishes the Flutter app at `https://mospat-afk.github.io/FixitApp/app/` and builds the APK against that server.

Login codes are shown on screen until an SMS gateway is set; see *Test in real life with real phone numbers*. `SHOW_CODES=1` or `0` overrides that.

## Investor demo

[`demo/`](demo/) is a live, shareable demo for investors and stakeholders. The real Flutter app runs twice in phone frames: a customer, and Kabo the plumber (or a new provider applying). An operations panel shows a live map, jobs, provider applications and what the server is doing. An 8-step guided tour walks through booking, live tracking, ratings both ways and approving a new provider.

It needs no server. `backend/api.js` (the same routes `server.js` uses) and `backend/core.js` run in the browser. `demo/shim.js` stands in for GPS, so Kabo drives to the customer at demo speed, and also provides storage and map tiles drawn from a simplified map of Gaborone. Build it with `bash demo/build.sh` and serve `demo/dist` from any static host. The demo build signs in the sample accounts itself (`--dart-define=DEMO=true`); production builds are unaffected.

Open it at https://claude.ai/artifact/85KSLEFMJKnZb2CBraWP4u, or on GitHub Pages at https://mospat-afk.github.io/FixitApp/demo/ once Pages is on (Settings, Pages, Source: GitHub Actions): the Pages workflow builds and publishes it on every push to `main`.

The "New provider" phone opens the sign-up in provider mode. In the web app, a link ending in `?join=provider` does the same.

### Download the demo

The [`demo-files`](../../tree/demo-files) branch holds the ready-made demo, rebuilt on every push to `main`: `FixIt-Connect-Demo.apk` (Android 8 or newer) and `FixIt-Connect.html` (one file for any computer). Both work offline with sample people, and never dial the sample numbers. The APK in Releases is different: it needs a server (`API_BASE`).

## Test in real life with real phone numbers

The app signs people in with their own mobile number and a 6-digit code. On a server with an SMS gateway the code arrives by text message; without one, it is shown on screen (fine for demos, not for real people).

1. **Deploy the backend** with the *Deploy to Render* button above. Its address (for example `https://fixit-connect.onrender.com`) serves both the app and the API. On Render's free plan the service sleeps after 15 minutes and starts empty again, so accounts and providers are lost: for a real test, choose the Starter plan and add the disk shown in `render.yaml` (mounted at `/data`).
2. **Open an SMS account** with [Africa's Talking](https://africastalking.com) or [Twilio](https://www.twilio.com). Check with them that they deliver to Botswana numbers, their price per message, and whether a sender name such as *FixIt* needs approval.
3. **Add the keys on Render**, in the service's *Environment* tab (never in git):
   - Africa's Talking: `SMS_PROVIDER=africastalking`, `AT_USERNAME`, `AT_API_KEY`, optional `AT_SENDER_ID`
   - Twilio: `SMS_PROVIDER=twilio`, `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, and `TWILIO_FROM` or `TWILIO_MESSAGING_SERVICE_SID`

   After the redeploy, the service log says `Login codes: sent by SMS through …`. The codes stop showing on screen.
4. **Put the app on the phones**, any of these:
   - open the Render address in the phone's browser;
   - Android: set the repository variable `API_BASE` to the Render address and rerun CI, then install the APK from Releases;
   - the one-file demo's *Live on real phones* mode, with the Render address as the server.
5. **Providers** sign up in the app (*Join as a service provider*). Approve them on `<address>/admin` with the `ADMIN_TOKEN` from Render's Environment tab, after checking their Omang and licence and meeting them, as in the brief.

What the server does once SMS is on:

- **Limits on codes.** Each text message costs money, so a number can ask for one code a minute and five an hour, and one device for twenty an hour. The app offers *Send me a new code* after a minute.
- **No sample data.** The server starts without the 28 sample providers, whose made-up numbers could belong to real people, and never texts those numbers. Set `SAMPLE_DATA=on` to keep them for a demo.
- **Sign-ins survive restarts.** Sign-ins are stored only as hashes. Pending changes are written to disk when the host restarts the server.
- **Stand-in gateway for tests.** `SMS_API_URL` sends the messages to a test gateway instead of the real one.

### One-file demo, and live on real phones

`python3 demo/onefile.py` (after `bash demo/build.sh`) packs the whole demo into one file, `demo/dist-file/FixIt-Connect.html` (about 6 MB). Send it by email or WhatsApp: it opens in any recent browser and works offline. The Pages workflow also publishes it at https://mospat-afk.github.io/FixitApp/FixIt-Connect.html, which is the easiest way to open it on an iPhone.

Its **Live on real phones** button (on a phone: Steps, then *Try it live on real phones*) turns each phone into the real app, connected to a FixIt server: the phone's own GPS, a real street map (CARTO and OpenStreetMap tiles, with the drawn map as a fallback offline), and real login. Phones on the same server see each other in real time: book on one, accept and drive on another, watch the provider arrive. It needs the backend running (see *Deploy the backend to Render*); the default address is `https://fixit-connect.onrender.com`. A link ending in `#live=customer` or `#live=provider&server=<address>` opens straight into it. To test with a ready-made verified provider, log in as Kabo the plumber with 72 000 002.

## Verified

- Engine rules (`backend/core.test.js`): nearest provider first, a reminder with 2 minutes left and hand-over after 5 minutes, arrival within 80 m, trail deleted after rating, share links only while a job is active, three ratings of 2 or below trigger a review both ways.
- API (`backend/smoke-test.mjs`): login, matching, profile, booking with a photo, privacy of the pin and photo before acceptance, accept, share my trip (no phone numbers, link expires when the job ends), GPS arrival, done, ratings both ways, licence required for regulated trades, data export.
- Flutter app: `flutter analyze` (no errors or warnings) and `flutter test` pass on Flutter 3.50. The web build was driven in a browser as two people at once, customer and Kabo the plumber: log in, book with a photo, the offer arriving live on Kabo's screen, accept, Kabo sees the photo, live "on the way" tracking, share my trip opened as a family member, arrival, job done, ratings both ways.
- Prototype: every flow in the brief clicked through in a browser with no errors, including refusing location and the hand-over to the next nearest provider.

CI runs the engine rules, the API test, `flutter analyze`, `flutter test`, the APK and web builds, and a check that the prototype was built from the current engine, on every push. The two browser runs were done by hand before release.

| Folder | What it is |
| --- | --- |
| `app/` | The Flutter app: customer mode and provider mode |
| `backend/` | The server the app talks to: login, matching by distance, live updates, privacy rules. Also serves the web build of the app |
| `prototype/` | The clickable prototype from the brief: customer app, provider app and operations map side by side on simulated GPS. `app.html` is the source; `node prototype/build.js` inlines `backend/core.js` into `index.html`, so it runs the server's exact rules |
| `Dockerfile`, `render.yaml` | One-container deployment of the web app and backend |
| `.github/workflows/` | CI (tests, APK, web build) and the GitHub Pages demo |

## What the app does

**Customer mode**
- Log in with a one-time code; accept the terms.
- Choose live GPS or set a pin by hand. The app works fully without GPS.
- Home map of providers online nearby, shown only to within about 500 m. 18 services in four groups.
- Request a service: landmark, urgency, description and an optional photo (camera or gallery), which the provider sees only after accepting.
- Results sorted by nearest, top rated or lowest price, each with its latest review.
- Provider profile before booking: checks (ID, phone, licence, met in person), rating breakdown, written reviews, experience, languages, price, availability and distance.
- Live job screen: a countdown (5 minutes by default) while the provider decides, automatic hand-over to the next nearest, then the provider moving on the map with ETA and distance, arrival detected by GPS, call, cancel.
- Share my trip: a link for a family member showing who is coming and where they are (destination only to about 500 m), valid until the job ends.
- Rate 1 to 5 stars with a written review, which appears on the provider's profile.
- **FixIt Protect**: a switch on the booking form, on by default. It covers damage to the customer's property during the job and work that fails within 7 days, up to a limit. The name, fee, limit, number of days and insurer are server settings (`COVER_NAME`, `COVER_FEE`, `COVER_LIMIT`, `COVER_DAYS`, `COVER_INSURER`); the defaults (included free, up to P5,000, 7 days) are example figures to replace with what your insurer partner agrees. The terms are fixed on each job when it is booked.
- **Book for someone else**: under *Who is it for?* on the booking form, *Someone else* is for people without a smartphone, such as a parent or a neighbour. The customer enters their name and a number that takes calls (8-digit mobile or 7-digit landline), taps the map where they live, and confirms the person agreed to a call and a text. Providers are matched near that pin. Before accepting, the provider only sees that they will need to call someone; after accepting, they get the name, the number and a 4-digit safety code to say at the door. At the same moment the person gets one text (plain letters, under 160 characters) with the provider's name, number and the code, through the same SMS gateway as login codes; if the customer cancels after that, a second text says nobody is coming. Landlines cannot get texts, so the customer is asked to phone the code through instead, and the job screen says whether the text was sent. Texts go only to real numbers with a gateway set (`SMS_PROVIDER`); the server log keeps only the start of the number. The customer follows, rates and reports the job as usual. Free follow-up jobs keep the same person. Deleting the customer's account removes the other person's details from their jobs.
- **Report a problem**: from the job, from the provider's arrival until 7 days after it ends (or a no-show once a provider accepted). The customer picks what went wrong (not fixed, poor work, damage, no-show, overcharged, behaviour or safety, something else), describes it, adds an optional photo and, on a protected job, a claim amount (capped at the limit). The provider is notified, sees the report (not the amount) and replies from their Jobs tab. The operations team decides in `/admin`, under *Customer queries*: send another provider free (a follow-up job goes to the nearest other provider), the provider refunds the call-out, pay the claim, or not upheld. Both sides are notified. An upheld query counts against the provider: two, or one upheld safety report, put them on the review list. A rating of 2 or less suggests reporting a problem. Once the provider has been, the list also offers *None: no problem*: the customer confirms the job went well (the provider is told, nothing is opened) and the job stays covered for the rest of its window.
- **In-app ads**: a second income line. A strip of sponsored cards from local businesses turns every 6 seconds on the customer home screen, while a customer waits for a provider to answer (ads for the service being booked come first), and on the provider's home screen (trade offers such as hardware and tool hire). Never on an incoming offer, a trip or a report. Each card says *Sponsored*; a tap opens the details with a call or website button. Advertisers pay per 1,000 views and per tap; a view counts once per person per 30 minutes, and ads are not targeted by location. The team adds, pauses and resumes ads in `/admin`, under *In-app ads*, which also shows views, taps and earnings. Five made-up sample ads (`SAMPLE_ADS=1`) are for the demo and testing only; the rates shown with them (P40 per 1,000 views, P2 per tap) are examples, not prices.
- Jobs history; account with GPS switch, download my data, delete my account; "Become a provider" to apply.

**Provider mode**
- **Provider registration**: "Join as a service provider" on the login screen (or "Become a provider" from a customer account) opens a 3-step application:
  1. *About you*: full name, Omang number, and optional photos of the Omang and a selfie for the verification team.
  2. *Your trade*: the one trade you do, picked from the services list (customers searching for it nearby can find you), trade licence number and optional licence photo (required for electrician, plumber or pest control), years of experience, languages, fee, about, and a base pin on the map.
  3. *Check and send*: a summary with tap-to-edit lines, what happens next, and the provider agreement.
- Application tracker: received, documents checked, met in person, verified, with a notification at each step. A declined application shows the team's reason and an "Apply again" button with the details filled in.
- Online switch. Location is shared only while online with the app open.
- Incoming request card: service, area, distance, drive time and note, but not the exact address, with a 5-minute countdown, a reminder push with 2 minutes left, and a notice if it passes to someone else; Accept or Decline. The window is the server setting `OFFER_MINUTES` (default and minimum 5).
- Trip screen after accepting: the customer's exact pin and landmark, Navigate (opens Google Maps), Call, "I've arrived" (also detected automatically within 80 m), Job done. Location keeps updating with the screen off, through a foreground service with a visible notification.
- Rate the customer after the job. Three ratings of 2 or below, either way, put the person on the operations team's review list (`/admin/reviews`).
- Profile editing (about, price, years, languages), jobs history, download or delete data.

**Live location**, as the brief sets out: customers send their position every 8 s while the app is open (or set a pin by hand); online providers every 15 s; providers on a trip every 4 s through a foreground service started by Accept. Offline providers send nothing and the server ignores stray updates. Trip trails are deleted when the job is rated or cancelled.

**Live updates** come over one Server-Sent Events connection while the app is open; in-app notifications show as banners.

## Run it

### 1. Backend (any computer with Node.js 18 or newer)

```bash
cd backend
node server.js
```

It listens on port 3000. Outside production it returns login codes in the API response so you can test without SMS; the app shows the code on screen. With `NODE_ENV=production` it does not.

### 2. App (needs Flutter 3.27 or newer, with Android Studio or Xcode)

```bash
cd app
./setup.sh          # once: generates android/ and ios/, adds permissions, gets packages
flutter run --dart-define=API_BASE=http://10.0.2.2:3000
```

- **Android emulator:** `10.0.2.2` is your computer.
- **Real phone:** connect it to the same Wi-Fi and use your computer's local IP address, for example `--dart-define=API_BASE=http://192.168.1.20:3000`.
- **Windows:** run the three commands inside `setup.sh` by hand.
- **Web:** `flutter build web --no-web-resources-cdn`, then start the backend: it serves the app at http://localhost:3000.
- **Tests:** `flutter test`.

### 3. Try both sides

Run the app on two devices or emulators, pointed at the same backend.

Emulators start in California, so first set each one's location to Gaborone (about -24.65, 25.91) in the emulator's Extended controls, Location panel. Otherwise providers are more than 15 km from every customer. To start again with fresh sample data, stop the backend and delete `backend/data.json`.

1. **Customer:** log in with any 8-digit number, for example 74000003. Pick live GPS or set a pin near Gaborone.
2. **Provider:** on the second device, log in as Kabo the plumber with **72000002**. All 28 sample providers use numbers 72000002 and 72000010 to 72000036. Switch Online.
3. **Customer:** choose Plumber, open Kabo's profile, and book him.
4. **Provider:** accept within 5 minutes. Then walk or drive toward the pin, or change the emulator's location, and watch the customer's map.
5. **Finish:** tap Job done as Kabo, then rate the job as the customer.

**To test a new provider:** on the login screen tap "Join as a service provider" and apply. Then open the verification page at `/admin` (for example `localhost:3000/admin`), sign in with the `ADMIN_TOKEN` (`change-me` locally; on Render it is in the service's Environment tab), and move the application along: Documents checked, Met in person, then Approve or Decline with a reason. Document photos are shown only on this page and are deleted when you approve or decline.

## Before you publish to the app stores

| Area | What to do |
| --- | --- |
| Push notifications | Add Firebase Cloud Messaging so alerts arrive when the app is closed (the server marks the spot in `push()`) |
| Private calls | Replace the revealed phone numbers with masked calling through a voice provider |
| Drive times | Use a routing API for real ETAs and road routes; the starter uses straight-line distance with a road factor |
| Map tiles | Switch from OpenStreetMap's own servers to a tile provider with a key (`TILE_URL`) |
| Data | Move from `data.json` to PostgreSQL with PostGIS, keep live positions in Redis, encrypt Omang numbers |
| Security | HTTPS only; remove `usesCleartextTraffic` and `NSAllowsLocalNetworking`; rate limits; login codes by SMS (`NODE_ENV=production`) |
| Admin | The `/admin` page covers provider verification, customer queries, in-app ads and the review list; add staff accounts and a support line. Move document and problem photos to encrypted storage |
| Ads | Sell to real advertisers and set their rates in `/admin` (leave `SAMPLE_ADS` off); invoice outside the app; add an advertising policy and check offers before they go live |
| FixIt Protect | Sign with a licensed insurer, set `COVER_*` to the agreed terms, publish the policy wording in the app, and pay claims outside the app (the app records the decision, it does not move money) |
| Store review | Location explanation screen (built in), privacy labels matching the privacy notice, Google Play's foreground-service declaration for the trip notification |
| Testing | Low-cost Android phones on slow data, battery use during trips, Setswana text |

## Status

The backend was tested end to end. That covered login, matching, profiles, booking, the offer timeout, acceptance, tracking, arrival, rating, provider sign-up, verification, and the privacy filtering of what each side sees.

The Flutter app compiles and passes its tests on Flutter 3.50, and the full customer–provider flow was run in the web build (see Verified above). The Android APK is built by CI; the iOS build needs a Mac with Xcode and an Apple developer account for signing.
