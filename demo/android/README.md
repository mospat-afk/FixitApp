# FixIt Connect: downloadable demo

- **FixIt-Connect.html**: the whole demo in one file. Opens in a recent browser on a phone or computer, also offline.
- **FixIt-Connect-Demo.apk**: the same demo as an Android app (Android 8 or newer). Allow "Install unknown apps" when asked.
- **FixIt-Connect-Mobile.apk**: the mobile app (Customer and Provider modes on one phone, from `mobile/www`) as an Android app, built with Capacitor. Live GPS asks for location permission; the map needs an internet connection.

Both run the real Flutter app and the real server rules on the device, with sample people and simulated GPS. Nothing is sent anywhere.
Built by `.github/workflows/demo-download.yml`. Both APKs are signed with a throwaway key: remove an older copy before installing a newer one, and do not upload it to Google Play.
