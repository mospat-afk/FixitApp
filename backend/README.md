# FixIt Connect backend

Node.js 18+, no packages. `node server.js` starts it on port 3000. If `../app/build/web` exists it also serves the Flutter web app at `/`. `node smoke-test.mjs http://localhost:3000` runs the end-to-end API test.

- `core.js`: services, matching by distance, offers with a 30-second timeout, live tracking, arrival detection, ratings and reviews, provider sign-up, privacy rules (export, delete, blurred pins).
- `server.js`: the HTTP API the app uses, a live event stream, login by one-time code, admin verification. The endpoint list is at the top of the file.

Data is kept in `data.json` (delete it to reset the sample data). Move to PostgreSQL with PostGIS before launch; see `../README.md`.
