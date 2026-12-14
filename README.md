# FixIt Connect

Trusted home services, tracked to your door. One Flutter app for Android, iPhone and the web, in two modes (customer and provider), on one Node.js backend.

![Customer home, provider profile, provider's incoming request, live tracking](docs/screenshots/app-flow.png)

## Go live

| What | How |
| --- | --- |
| **Interactive prototype** | Published by GitHub Pages on every push to `main`: `https://mospat-afk.github.io/FixitApp/` (one-time: Settings → Pages → Source: **GitHub Actions**) |
| **Full app + backend online** | [![Deploy to Render](https://render.com/images/deploy-to-render-button.svg)](https://render.com/deploy?repo=https://github.com/mospat-afk/FixitApp) — builds the `Dockerfile`: one service that serves the Flutter web app at `/` and the API at `/api`. Open the URL on any phone or computer. |
| **Android APK** | Built by GitHub Actions on every push and attached to the [`latest` release](../../releases/tag/latest). Set the repository variable `API_BASE` to your deployed URL first so the APK talks to it. |
| **Anywhere with Docker** | `docker build -t fixit-connect . && docker run -p 3000:3000 -e SHOW_CODES=1 fixit-connect`, then open http://localhost:3000 |

Once the backend is deployed, set the repository variable `API_BASE` (Settings → Secrets and variables → Actions → Variables) to its URL, for example `https://fixit-connect.onrender.com`. The next push then also publishes the Flutter app at `https://mospat-afk.github.io/FixitApp/app/` and builds the APK against that server.

`SHOW_CODES=1` shows login codes on screen, because no SMS gateway is connected yet. Remove it once SMS is wired up.

## Verified

- Backend: `backend/smoke-test.mjs` runs login, matching, profile, booking, privacy of the pin before acceptance, accept, GPS arrival, done, rating and data export. It runs in CI on every push.
- Flutter app: `flutter analyze` (no errors or warnings) and `flutter test` pass on Flutter 3.50. The web build was driven in a browser as two people at once, customer and Kabo the plumber: log in, book, the offer arriving live on Kabo's screen, accept, live "on the way" tracking, arrival, job done, 5-star rating.

| Folder | What it is |
| --- | --- |
| `app/` | The Flutter app: customer mode and provider mode |
| `backend/` | The server the app talks to: login, matching by distance, live updates, privacy rules. Also serves the web build of the app |
| `prototype/` | A single-page interactive prototype: basic phones on USSD and SMS plus a smartphone app, on the same engine |
| `Dockerfile`, `render.yaml` | One-container deployment of the web app and backend |
| `.github/workflows/` | CI (tests, APK, web build) and the GitHub Pages demo |

## What the app does

**Customer mode**
- Log in with a one-time code; accept the terms.
- Choose live GPS or set a pin by hand. The app works fully without GPS.
- Home map of providers online nearby, shown only to within about 500 m. 18 services in four groups.
- Request a service: landmark, urgency, description.
- Results sorted by nearest, top rated or lowest price, each with its latest review.
- Provider profile before booking: checks (ID, phone, licence, met in person), rating breakdown, written reviews, experience, languages, price, availability and distance.
- Live job screen: 30-second countdown while the provider decides, automatic hand-over to the next nearest, then the provider moving on the map with ETA and distance, arrival detected by GPS, call, cancel.
- Rate 1 to 5 stars with a written review, which appears on the provider's profile.
- Jobs history; account with GPS switch, download my data, delete my account; "Offer your services" to apply as a provider.

**Provider mode**
- Apply with name, service, Omang number, price and bio; wait for in-person verification.
- Online switch. Location is shared only while online with the app open.
- Incoming request card: service, area, distance, drive time and note, but not the exact address, with a 30-second countdown; Accept or Decline.
- Trip screen after accepting: the customer's exact pin and landmark, Navigate (opens Google Maps), Call, "I've arrived" (also detected automatically within 80 m), Job done. Location keeps updating with the screen off, through a foreground service with a visible notification.
- Profile editing (about, price, years, languages), jobs history, download or delete data.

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
4. **Provider:** accept within 30 seconds. Then walk or drive toward the pin, or change the emulator's location, and watch the customer's map.
5. **Finish:** tap Job done as Kabo, then rate the job as the customer.

**To test a new provider:** apply from a customer account (Account, then Offer your services), then verify them:

```bash
curl -H "X-Admin-Token: change-me" localhost:3000/admin/providers
curl -X POST -H "X-Admin-Token: change-me" localhost:3000/admin/providers/<id>/verify
```

## Before you publish to the app stores

| Area | What to do |
| --- | --- |
| Push notifications | Add Firebase Cloud Messaging so alerts arrive when the app is closed (the server marks the spot in `push()`) |
| Private calls | Replace the revealed phone numbers with masked calling through a voice provider |
| Drive times | Use a routing API for real ETAs and road routes; the starter uses straight-line distance with a road factor |
| Map tiles | Switch from OpenStreetMap's own servers to a tile provider with a key (`TILE_URL`) |
| Data | Move from `data.json` to PostgreSQL with PostGIS, keep live positions in Redis, encrypt Omang numbers |
| Security | HTTPS only; remove `usesCleartextTraffic` and `NSAllowsLocalNetworking`; rate limits; login codes by SMS (`NODE_ENV=production`) |
| Admin | A web dashboard for verification, disputes and support, in place of the curl commands |
| Store review | Location explanation screen (built in), privacy labels matching the privacy notice, Google Play's foreground-service declaration for the trip notification |
| Testing | Low-cost Android phones on slow data, battery use during trips, Setswana text |

## Status

The backend was tested end to end. That covered login, matching, profiles, booking, the offer timeout, acceptance, tracking, arrival, rating, provider sign-up, verification, and the privacy filtering of what each side sees.

The Flutter app compiles and passes its tests on Flutter 3.50, and the full customer–provider flow was run in the web build (see Verified above). The Android APK is built by CI; the iOS build needs a Mac with Xcode and an Apple developer account for signing.
