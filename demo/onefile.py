#!/usr/bin/env python3
"""Packs the investor demo into ONE html file that can be sent by email or WhatsApp and opened anywhere.

    bash demo/build.sh && python3 demo/onefile.py      ->  demo/dist-file/FixIt-Connect.html

Everything the demo needs is inside the file, compressed: the Flutter app, CanvasKit, fonts, the server code.
It works offline. Its "Live on real phones" mode connects each phone to a real FixIt server instead.
"""
import base64, gzip, json, os, re, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
DIST = os.path.join(ROOT, 'dist')
OUT_DIR = os.path.join(ROOT, 'dist-file')
OUT = os.path.join(OUT_DIR, 'FixIt-Connect.html')

def read(*p, mode='r'):
    with open(os.path.join(*p), mode, **({} if 'b' in mode else {'encoding': 'utf-8'})) as f:
        return f.read()

def once(text, old, new, what):
    if text.count(old) != 1:
        sys.exit(f'onefile: {what}: expected one match, found {text.count(old)}')
    return text.replace(old, new)

def inline_js(code):
    return code.replace('</script', '<\\/script')

if not os.path.isfile(os.path.join(DIST, 'index.html')):
    sys.exit('onefile: run bash demo/build.sh first')

# ---------------------------------------------------------------- the app page each phone frame runs
boot = read(DIST, 'app', 'flutter_bootstrap.js')
boot = once(boot, 'p=await import(d)', 'p=await import(window.__fxUrl(d))', 'CanvasKit import')
boot = once(boot, 'r.src=t,r}', 'r.src=window.__fxUrl(String(t)),r}', 'entrypoint script tag')
boot = once(boot, '_flutter.loader.load({});', '_flutter.loader.load({config:{canvasKitVariant:"full"}});', 'loader call')
shim = read(ROOT, 'shim.js')
app_doc = ('<!DOCTYPE html><html><head><meta charset="UTF-8"><base href="https://fixit.app/">'
           '<meta name="viewport" content="width=device-width, initial-scale=1.0"><title>FixIt Connect</title></head><body>'
           '<script>window.FX=__FX__;window.fxAs=__AS__;</script>'
           f'<script>{inline_js(shim)}</script>'
           f'<script>FX_READY.then(function(){{\n{inline_js(boot)}\n}});</script>'
           '</body></html>')

# ---------------------------------------------------------------- the app's files, gzip + base64
files = {}
for base, _, names in os.walk(os.path.join(DIST, 'app')):
    for n in names:
        rel = os.path.relpath(os.path.join(base, n), os.path.join(DIST, 'app')).replace(os.sep, '/')
        if rel in ('index.html', 'shim.js', 'flutter_bootstrap.js', 'manifest.json', 'favicon.png', 'version.json') or rel.startswith('canvaskit/chromium/'):
            continue
        files[rel] = read(base, n, mode='rb')
for need in ('main.dart.js', 'canvaskit/canvaskit.js', 'canvaskit/canvaskit.wasm', 'assets/FontManifest.json'):
    if need not in files:
        sys.exit(f'onefile: {need} missing from demo/dist/app')
blocks = ''.join(
    f'<script type="text/plain" class="fxa" data-p="{rel}">{base64.b64encode(gzip.compress(data, 9, mtime=0)).decode()}</script>\n'
    for rel, data in sorted(files.items()))

runtime = """<script>
// One-file demo: unpacks the app's files once, hands them to each phone frame, and writes each frame's page.
(function () {
  'use strict';
  const APP_DOC = __APP_DOC__;
  async function unpack(el) {
    const s = atob(el.textContent), bin = new Uint8Array(s.length);
    for (let i = 0; i < s.length; i++) bin[i] = s.charCodeAt(i);
    return new Response(new Blob([bin]).stream().pipeThrough(new DecompressionStream('gzip'))).arrayBuffer();
  }
  const FILES = (async () => {
    if (document.readyState === 'loading') await new Promise((r) => document.addEventListener('DOMContentLoaded', r, { once: true }));
    const out = {};
    for (const el of document.querySelectorAll('script.fxa')) { out[el.dataset.p] = await unpack(el); el.remove(); }
    return out;
  })();
  window.addEventListener('message', async (e) => {
    const m = e.data;
    if (!m || !m.fx || m.kind !== 'assets' || !e.source) return;
    e.source.postMessage({ fx: true, kind: 'res', id: m.id, files: await FILES }, '*');
  });
  const js = (v) => JSON.stringify(v).replace(/</g, '\\\\u003c');
  window.fxDoc = ({ live = null, as = null } = {}) =>
    APP_DOC.replace('__FX__', () => js({ embedded: true, live })).replace('__AS__', () => js(as));
})();
</script>
"""
runtime = runtime.replace('__APP_DOC__', json.dumps(app_doc).replace('<', '\\u003c'))

# ---------------------------------------------------------------- the demo page
page = read(DIST, 'index.html')
live = read(ROOT, 'onefile', 'live.html')
page = once(page, '<script src="core.js"></script>', live + f'<script>{inline_js(read(DIST, "core.js"))}</script>', 'core.js')
page = once(page, '<script src="api.js"></script>', f'<script>{inline_js(read(DIST, "api.js"))}</script>', 'api.js')
page = once(page, "f.src = 'app/index.html?as=' + (slot === 'applicant' ? 'new' : slot) + '&r=' + Date.now();",
            "f.removeAttribute('src'); f.srcdoc = window.fxDoc({ as: slot === 'applicant' ? 'new' : slot });", 'frame load')
page = once(page, "frames.kabo.src = 'about:blank';", "frames.kabo.removeAttribute('srcdoc'); frames.kabo.src = 'about:blank';", 'kabo reset')
page = once(page, "$('f-applicant').src = 'about:blank';", "$('f-applicant').removeAttribute('srcdoc'); $('f-applicant').src = 'about:blank';", 'applicant reset')
page = once(page, '<div class="acts"><button class="hbtn" id="reset">Start over</button></div>',
            '<div class="acts"><button class="hbtn livebtn" data-live-open>Live on real phones</button> <button class="hbtn" id="reset">Start over</button></div>', 'header button')
page = once(page, '<button class="restart" id="reset2">Start over</button>',
            '<button class="restart" id="reset2">Start over</button>\n      <button class="livelink" data-live-open>Try it live on real phones</button>', 'tour button')
page = once(page, '  fit(); boot(); render();\n  setInterval(tick, TICK);',
            '  fit();\n  if (window.fxLiveFirst && window.fxLiveFirst()) window.fxStartDemo = () => { boot(); render(); };\n  else { boot(); render(); }\n  setInterval(() => { if (state) tick(); }, TICK);', 'startup')
page = once(page, "const slotOf = (win) => Object.keys(frames)", "const slotOf = (win) => Object.keys(frames || {})", 'slotOf')
# fxDoc exists before anything asks for a frame; the packed files go last so the page draws first
page = once(page, '<header>', runtime + '<header>', 'runtime')
page = once(page, '</body>', blocks + '</body>', 'packed files')

os.makedirs(OUT_DIR, exist_ok=True)
with open(OUT, 'w', encoding='utf-8') as f:
    f.write(page)
print(f'one-file demo: {OUT} ({os.path.getsize(OUT) / 1e6:.1f} MB)')
