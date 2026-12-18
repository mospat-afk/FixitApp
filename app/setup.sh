#!/usr/bin/env bash
# One-time setup: generates the Android and iOS projects, adds permissions, fetches packages.
set -euo pipefail
cd "$(dirname "$0")"
flutter create --org bw.fixit --project-name fixit_connect --platforms android,ios .
dart run tool/patch_platforms.dart
flutter pub get
bash tool/icons.sh
echo
echo "Done. Start the backend (see ../backend), then run:"
echo "  flutter run --dart-define=API_BASE=http://10.0.2.2:3000        # Android emulator"
echo "  flutter run --dart-define=API_BASE=http://<your-computer-ip>:3000   # real phone on the same Wi-Fi"
