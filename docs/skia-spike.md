# Skia native spike (pixel-fidelity experiment)

Replaces the Cairo+Pango "hackitecture" with **native Skia** (the browser's own
renderer) as a `gfx`-facade backend — to reach pixel-fidelity with the browser
canvas, and to get a first-class renderer for the Android NDK path.

## Status: NOT pixel-perfect yet (work in progress)

This is a working proof, not a finished backend. Measured against the browser
reference (`html.png`, 640×480):

| renderer | diff vs browser | shapes | text (region differ) |
|---|---|---|---|
| Cairo+Pango (native) | 21,772 px (7.09%) | pixel-perfect | 9.8–29.5% |
| **Skia (this spike)** | **14,734 px (4.80%)** | **pixel-perfect** | **4.6–12.3%** |

- Shapes / background / boxes / button: **bit-identical** to the browser.
- Text: closer than Cairo+Pango, but **not bit-identical yet**.

## Why text isn't pixel-perfect yet (and what's being done)

1. **Unshaped text** — the spike uses `SkCanvas::drawString` (no HarfBuzz
   shaping/kerning; the browser kerns). → *being fixed:* SkShaper + HarfBuzz.
2. **Approximate baseline** — `ascent = 0.8*size` guess. → *being fixed:*
   `SkFont::getMetrics()` for exact ascent/descent.
3. **AA/hinting/gamma** — Skia defaults vs Chromium's canvas-2D config. →
   *being tuned.*

## Expected outcome (attempted, not guaranteed)

These fixes should take the text diff toward ~0 for a pinned font. Bit-exact
equality with Chromium is *attempted but not guaranteed*: Chromium's Blink text
stack has version-specific AA heuristics and font fallback that must be matched
deliberately. This file will be updated with the re-measured numbers.

## Reproduce

```sh
vcpkg install 'skia[core,freetype,fontconfig,harfbuzz]' --triplet x64-linux-release
# link all installed static libs (see spike/skia_render.nim for the importcpp bindings)
nim cpp -d:release --passL:"-Wl,--start-group <all .a> -Wl,--end-group -lpthread -ldl -lm" spike/skia_render.nim
./spike/skia_render
convert -size 640x480 -depth 8 bgra:screenshots/skia_raw.bin screenshots/skia.png
compare -metric AE screenshots/skia.png screenshots/html.png null:
```
