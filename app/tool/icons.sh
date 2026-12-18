#!/usr/bin/env bash
# Puts the FixIt Connect icon (branding/) on the generated platform folders. Run after `flutter create .` and `flutter pub get`.
# Android and iOS icons come from flutter_launcher_icons (config in pubspec.yaml); the web ones are ready-made in branding/web.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -d web ]; then
  mkdir -p web/icons
  cp branding/web/favicon.png web/
  cp branding/web/icons/*.png web/icons/
  [ -f web/manifest.json ] && sed -i.bak -E 's/"(background_color|theme_color)": *"[^"]*"/"\1": "#0F1B29"/' web/manifest.json && rm -f web/manifest.json.bak
fi
if [ -d android ] && [ -d ios ]; then
  dart run flutter_launcher_icons
fi
