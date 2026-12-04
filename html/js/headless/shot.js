#!/usr/bin/env node
// Headless render harness: screenshot the demo page to a PNG via headless
// Chromium (a real browser, so the reference is pixel-true to the HTML side).
//
// The repo root must be served (tools/serve.sh) so the page can fetch its scene.
//
//   node html/js/headless/shot.js http://localhost:8000/html/tests/text-areas.html screenshots/html.png 640 480

const { spawnSync } = require('child_process');

const url = process.argv[2];
const out = process.argv[3];
const w = process.argv[4] || '640';
const h = process.argv[5] || '480';

if (!url || !out) {
  console.error('usage: node html/js/headless/shot.js <url> <out.png> [width] [height]');
  process.exit(1);
}

const r = spawnSync('chromium', [
  '--headless',
  '--disable-gpu',
  '--hide-scrollbars',
  `--window-size=${w},${h}`,
  `--screenshot=${out}`,
  url
], { stdio: 'inherit' });

process.exit(r.status === null ? 1 : r.status);
