# Skia native backend (pixel-fidelity experiment)

Native **Skia** (the browser's own renderer) as a second backend, co-existing
with the Cairo+Pango backend (`sdl/nim/src/widgets.nim`) — to push toward
pixel-fidelity with the browser canvas and get a first-class renderer for the
Android NDK path.

## About Skia

> Skia is an open source 2D graphics library which provides common APIs that work
> across a variety of hardware and software platforms. It serves as the graphics
> engine for Google Chrome and ChromeOS, Android, Flutter, Mozilla Firefox and
> Firefox OS, and many other products.
>
> — [skia.org/docs](https://skia.org/docs/)

- Cairo+Pango backend: `sdl/nim/src/widgets.nim` (nim-gfx) — unchanged.
- Skia backend: `sdl/nim/src/skia/` (skia_bindings.nim + widgets_skia.nim).

## Status: NOT pixel-perfect yet (work in progress)

Working proof, not a finished backend. Measured against the browser reference
(`html.png`, 640×480), fuzz 0:

| renderer | diff vs browser | shapes |
|---|---|---|
| Cairo+Pango (native) | 21,772 px (7.09%) | pixel-perfect |
| **Skia (this backend, HarfBuzz+metrics)** | **17,896 px (5.82%)** | **pixel-perfect** |
| *(naive drawString spike, unshaped)* | 14,734 px (4.80%) | pixel-perfect |

- Shapes / background / boxes / button: **bit-identical** to the browser.
- Text: **closer than Cairo+Pango (~18% fewer differing px)**, but not bit-identical.
- The naive `drawString` spike scored 4.80% by luck (unshaped + a guessed
  baseline); the principled backend (SkShaper + exact metrics + fontconfig font)
  lands at 5.82% — better than Cairo+Pango, not yet zero.

## What's already applied (the "pixel-perfect push")

1. **SkShaper (HarfBuzz)** — shaped/kerning text, not `drawString`.
2. **`SkFont::getMetrics()`** — exact ascent/descent for the `top`/`middle` baseline.
3. **fontconfig-resolved font** — Noto Sans (what `sans-serif` resolves to here).

## Why it's still not bit-exact (known, tuneable)

- **Blink's exact shaping/AA/hinting/gamma config** — Chromium wraps Skia with its
  own text stack; bare Skia+SkShaper defaults don't reproduce it bit-for-bit.
- **The exact `top` baseline metric** and subpixel positioning need matching.
- Font fallback + version differences (HarfBuzz/Skia/FreeType) remain a moving target.

## Reproduce

```sh
# one-time: build Skia + HarfBuzz via vcpkg
vcpkg install 'skia[core,freetype,fontconfig,harfbuzz]' --triplet x64-linux-release
# build + link + render (see sdl/nim/build_skia.sh for the link flags)
./sdl/nim/build_skia.sh            # -> screenshots/skia.png
compare -metric AE screenshots/skia.png screenshots/html.png null:
```

