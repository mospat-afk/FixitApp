#!/usr/bin/env bash
# Builds the investor demo into demo/dist: the real Flutter app (demo flags) plus the in-browser server.
#   bash demo/build.sh            then serve demo/dist with any static server, or publish it as is
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=demo/dist
(cd app && flutter build web --release --no-web-resources-cdn -o build/demo-web \
  --dart-define=DEMO=true \
  --dart-define=API_BASE=https://fixit.demo \
  '--dart-define=TILE_URL=https://fixit.demo/tiles/{z}/{x}/{y}.png')
WEB=app/build/demo-web
rm -rf "$OUT" && mkdir -p "$OUT/app/canvaskit/chromium" "$OUT/app/fonts"
cp demo/index.html backend/core.js backend/api.js "$OUT/"
cp demo/shim.js "$OUT/app/"
cp -r "$WEB/assets" "$OUT/app/"
cp "$WEB"/{main.dart.js,flutter_bootstrap.js,manifest.json,version.json,favicon.png} "$OUT/app/"
cp "$WEB"/canvaskit/canvaskit.{js,wasm} "$OUT/app/canvaskit/"
cp "$WEB"/canvaskit/chromium/canvaskit.{js,wasm} "$OUT/app/canvaskit/chromium/"
cp -r demo/fonts/. "$OUT/app/fonts/"
# The app page: no fixed base path, the demo stand-ins load first, no service worker.
sed -e 's#<base href="/">##' \
    -e 's#<script src="flutter_bootstrap.js" async></script>#<script src="shim.js"></script>\n  <script src="flutter_bootstrap.js" async></script>#' \
    -e 's#<title>fixit_connect</title>#<title>FixIt Connect</title>#' \
    "$WEB/index.html" > "$OUT/app/index.html"
grep -q 'src="shim.js"' "$OUT/app/index.html" || { echo "shim not injected" >&2; exit 1; }
python3 - "$OUT/app/flutter_bootstrap.js" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p).read()
s2 = re.sub(r'_flutter\.loader\.load\(\{[\s\S]*?\}\);\s*$', '_flutter.loader.load({});\n', s)
assert s2 != s, 'loader call not found'
open(p, 'w').write(s2)
PY
# The web app does not use these, and the artifact host does not serve their types.
rm -f "$OUT/app/assets/AssetManifest.bin" "$OUT/app/assets/NOTICES" "$OUT"/app/assets/shaders/*.frag
rmdir "$OUT/app/assets/shaders" 2>/dev/null || true
echo "demo built in $OUT ($(du -sh "$OUT" | cut -f1), $(find "$OUT" -type f | wc -l) files)"
