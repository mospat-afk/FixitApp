# FixIt Connect: downloadable demo

- **FixIt-Connect.html**: the whole demo in one file. Opens in a recent browser on a phone or computer, also offline.
- **FixIt-Connect-Demo.apk**: the same demo as an Android app (Android 8 or newer). Allow "Install unknown apps" when asked.

Both run the real Flutter app and the real server rules on the device, with sample people and simulated GPS. Nothing is sent anywhere.
Built by `.github/workflows/demo-download.yml`. The APK is signed with a throwaway key: remove an older copy before installing a newer one, and do not upload it to Google Play.
