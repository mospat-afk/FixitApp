#!/usr/bin/env bash
# Opens the mobile app on the running emulator, signs in, sets a pin, books a plumber and takes screenshots
# into demo/out/check-mobile. Buttons are found by their text in the screen's accessibility tree.
set -uo pipefail
C=demo/out/check-mobile; mkdir -p "$C"
P=bw.fixitconnect.app
shot() { adb exec-out screencap -p > "$C/$1.png"; }
tap_text() {  # tap the first element whose text or description contains $1
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml "$C/ui.xml" >/dev/null 2>&1
  local b; b=$(python3 - "$1" "$C/ui.xml" <<'PY'
import re, sys
want, xml = sys.argv[1], open(sys.argv[2], encoding='utf-8', errors='replace').read()
for node in re.findall(r'<node [^>]*>', xml):
    t = re.search(r' text="([^"]*)"', node).group(1) + ' ' + re.search(r'content-desc="([^"]*)"', node).group(1)
    if want.lower() in t.lower():
        x1, y1, x2, y2 = map(int, re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node).groups())
        print((x1 + x2) // 2, (y1 + y2) // 2); break
PY
)
  if [ -n "$b" ]; then echo "tap '$1' at $b"; adb shell input tap $b; sleep "${2:-3}"; else echo "not found: '$1'"; fi
}
adb shell cmd connectivity airplane-mode disable || true
adb install -r demo/out/FixIt-Connect-Mobile.apk
adb shell pm grant $P android.permission.ACCESS_FINE_LOCATION || true
adb logcat -c
adb shell am start -W -n $P/.MainActivity
sleep 25; shot 1-start
tap_text "Continue"; tap_text "Continue"
tap_text "Set My Pin by Hand" 4; tap_text "Confirm Pin" 5
shot 2-customer-home
tap_text "Plumber" 3; tap_text "Just send the nearest" 4; tap_text "Send Job Request" 6
shot 3-waiting
tap_text "Provider" 5
shot 4-provider
adb logcat -d | grep -E 'E AndroidRuntime|Capacitor|chromium' | tail -60 > "$C/log.txt"
adb shell pidof $P && echo "still running"
