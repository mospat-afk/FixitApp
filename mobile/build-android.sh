#!/usr/bin/env bash
# Builds the mobile app (www/) as an installable Android app with Capacitor.
# Needs Node 18+, Java 17+ and the Android SDK (ANDROID_HOME). GitHub's ubuntu runners have all three.
# Usage: bash mobile/build-android.sh [output.apk]
set -euo pipefail
OUT="$(realpath -m "${1:-FixIt-Connect-Mobile.apk}")"
cd "$(dirname "$0")"
npm install --no-audit --no-fund
rm -rf android
npx cap add android
RES=android/app/src/main/res
# House-and-wrench launcher icons and a navy start-up screen in place of Capacitor's defaults
find "$RES" -name 'splash.png' -delete
cp -r android-res/. "$RES/"
# Location permission, so "Use Live GPS" can ask for it
M=android/app/src/main/AndroidManifest.xml
sed -i 's|<uses-permission android:name="android.permission.INTERNET" />|&\n    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />\n    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />|' "$M"
grep -q ACCESS_FINE_LOCATION "$M"
npx cap sync android
(cd android && ./gradlew assembleDebug --no-daemon)
cp android/app/build/outputs/apk/debug/app-debug.apk "$OUT"
ls -la "$OUT"
