#!/usr/bin/env bash
# Opens the demo app on the running emulator and takes screenshots into demo/out/check.
set -uo pipefail
C=demo/out/check; mkdir -p "$C"
adb install -r demo/out/FixIt-Connect-Demo.apk
adb logcat -c
adb shell cmd connectivity airplane-mode enable || true   # the demo must work offline
adb shell am start -W -n bw.fixit.demo/.MainActivity
sleep 100
adb exec-out screencap -p > "$C/1-start.png"
tap() { adb shell input tap "$1" "$2"; sleep "$3"; }  # positions for a 1080x2400 screen (pixel_6 profile)
tap 541 2043 20; adb exec-out screencap -p > "$C/2-customer-home.png"
tap 541 200 25; adb exec-out screencap -p > "$C/3-provider.png"
tap 883 200 8; adb exec-out screencap -p > "$C/4-operations.png"
adb logcat -d | grep -E 'E AndroidRuntime|bw.fixit|I chromium' | tail -60 > "$C/log.txt"
adb shell pidof bw.fixit.demo && echo "still running"
