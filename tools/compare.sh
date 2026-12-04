#!/usr/bin/env sh
# Render both backends to PNG and diff them (with tolerance).
#
#   html.png  <- headless Chromium screenshot of the demo
#   sdl.png   <- SDL build (--smoke --shot <path>)
#
# Requires: chromium, python3 (for the static server) and ImageMagick (compare).
set -e
cd "$(dirname "$0")/.."
mkdir -p screenshots

# 1) HTML reference: serve the repo, screenshot at 640x480 (landscape logical size).
python3 -m http.server 8123 >/tmp/ui_serve.log 2>&1 &
SERVER_PID=$!
trap 'kill $SERVER_PID 2>/dev/null || true' EXIT
sleep 1
chromium --headless --disable-gpu --hide-scrollbars --window-size=640,480 \
  --screenshot="screenshots/html.png" \
  "http://localhost:8123/html/tests/text-areas.html" >/tmp/ui_chrome.log 2>&1

# 2) SDL render.
nim c -r --hints:off sdl/tests/text_areas.nim -- --smoke --shot screenshots/sdl.png

# 3) Compare (allow a small per-pixel tolerance for font rasterisation differences).
if command -v compare >/dev/null 2>&1; then
  compare -metric AE -fuzz 12% screenshots/html.png screenshots/sdl.png screenshots/diff.png 2>/tmp/ui_ae || true
  echo "diff written to screenshots/diff.png (see /tmp/ui_ae for pixel count)"
else
  echo "ImageMagick 'compare' not installed — skipping diff (html.png and sdl.png are available to eyeball)."
fi
