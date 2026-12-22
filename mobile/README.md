# FixIt Connect — Smart Device Mobile App

Dual-mode mobile app (**Customer** & **Provider**) built on the FixIt Connect v2 engine (`www/core.js`) and Botswana Data Protection Act 18 of 2024 privacy rules.

## Option 1: Install Immediately on Any Smartphone (PWA)
1. GitHub Pages hosts it at `https://mospat-afk.github.io/FixitApp/mobile/` (repository Settings, Pages, Source: GitHub Actions). Every push to `main` updates it. Any other HTTPS host works too; plain HTTP does not allow GPS or offline use.
2. Open the URL on your smartphone:
   - **Android (Chrome):** Tap **Menu → Install app** (or **Add to Home screen**).
   - **iPhone / iPad (Safari):** Tap **Share → Add to Home Screen**.

## Option 2: Build Native Android (.apk) or iOS (.ipa) with Capacitor
GitHub builds the Android app on every push to `main` (`.github/workflows/demo-download.yml`, using `build-android.sh`) and puts **FixIt-Connect-Mobile.apk** on the `demo-files` branch, after opening it on an Android emulator (`check.sh`).
To build it yourself with Node, Java 17+ and the Android SDK: `bash mobile/build-android.sh`. By hand:

```bash
npm install
npx cap add android   # or: npx cap add ios
npx cap sync
npx cap open android  # opens Android Studio to build APK / AAB
```

## Notes
- A demo: sample providers, simulated trips, and everything stays on the one phone. `www/core.js` is a copy of `backend/core.js`.
- Each provider has 5 minutes to answer a request, as in the main app.
- In-app ads: five made-up local businesses, each labelled "sample", rotate every 6 seconds on the customer's home screen, while a customer waits for an answer, and on the provider's screen when no job is open. Never on offers, trips or reports. Tapping one opens its details; views (one per person per ad every 30 minutes) and taps are counted by the engine, as in the main app.
- The libraries are in `www/vendor`. After changing Tailwind classes in `index.html`, rebuild `vendor/tailwind.css` with Tailwind 3.4.17 (`--content www/index.html`).
