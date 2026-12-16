#!/usr/bin/env bash
# Opens the demo app on the running emulator and takes screenshots into demo/out/check.
set -uo pipefail
C=demo/out/check; mkdir -p "$C"
adb install -r demo/out/FixIt-Connect-Demo.apk
adb logcat -c
adb shell cmd connectivity airplane-mode enable || true   # the demo must work offline
adb shell am start -W -n bw.fixit.demo/.MainActivity
sleep 100
adb exec-out screencap -p > "$C/1-customer.png"
W=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1); X=${W%x*}; Y=${W#*x}; echo "screen ${X}x${Y}"
adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$C/ui.xml" || true
tap() { # centre of the first node whose text starts with $1
  read -r a b c d < <(tr '>' '\n' < "$C/ui.xml" | grep -m1 "text=\"$1" | grep -oE 'bounds="[^"]+"' | grep -oE '[0-9]+' | tr '\n' ' ')
  [ -n "${d:-}" ] && adb shell input tap $(((a+c)/2)) $(((b+d)/2)) && echo "tapped $1"
}
tap Provider; sleep 25; adb exec-out screencap -p > "$C/2-provider.png"
tap Operations; sleep 6; adb exec-out screencap -p > "$C/3-operations.png"
adb logcat -d | grep -E 'chromium|AndroidRuntime|bw.fixit' | tail -80 > "$C/log.txt"
adb shell pidof bw.fixit.demo && echo "still running"
