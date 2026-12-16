# FixIt Connect backend

Node.js 18+, no packages. `node server.js` starts it on port 3000. If `../app/build/web` exists it also serves the Flutter web app at `/`. `node smoke-test.mjs http://localhost:3000` runs the end-to-end API test.

- `core.js`: services, matching by distance, in-app ads (by audience, views counted once per person per 30 minutes, earnings per ad; made-up sample ads with `SAMPLE_ADS=1`), offers with a 5-minute window (`OFFER_MINUTES`, never less) and a reminder at 2 minutes left, live tracking, arrival detection, ratings both ways with review flags, share my trip, problem photos, provider sign-up with licence numbers, privacy rules (export, delete, blurred pins). The prototype inlines this same file.
- `share.html`: the public "Share my trip" page served at `/t/<token>`.
- `admin.html`: the verification team's page at `/admin` (asks for `ADMIN_TOKEN`): review applications, view document photos, record checks, approve or decline with a reason.
- `server.js`: the HTTP API the app uses, a live event stream, login by one-time code, provider applications and their verification. The endpoint list is at the top of the file.

Data is kept in `data.json` (delete it to reset the sample data). Move to PostgreSQL with PostGIS before launch; see `../README.md`.
