# Time Capsule — ui-canvas-html-sdl

> A self-contained record of the design discourse and its reversals, so the
> reasoning survives without the original conversation. Written as "what
> happened and why", not a transcript.
>
> **Date:** December 2026 · **Status:** FROZEN — historical record. Active
> development continues at **[arkenidar/nim-gui](https://github.com/arkenidar/nim-gui)**.
> ⚠️ Superseded in places — see the **Postscript** at the end (appended 2026-12-07).

## Provenance & purpose

This repo began as **"html ⇄ sdl mapping"** and ended with a different conclusion:
*don't map two renderers — ship **one** Nim codebase that draws into the browser
`<canvas>` as **WASM** via a C-based SDL stack.* This document records the journey,
including the dead ends and reversals.

## The arc (chronological pivot log)

1. **`html ⇄ sdl mapping`** — map an HTML canvas UI to a native SDL renderer,
   bidirectionally, canvas-to-canvas (and Nim ⇄ JS).
2. **Widget system + scene spec** — widgets (`text`, `paragraph`, `text-field`,
   `text-area`, `button`, `image`) driven by one JSON scene spec.
3. **Reuse nim-gfx** — full reuse of the SDL2 + Cairo + Pango facade, not a rewrite.
4. **Prototype-first via HTML** — `canvas.js` as the fast-iteration definition vehicle.
5. **Mobile / capabilities** — touch, responsive layout, and the no-keyboard /
   no-mouse / no-touchscreen modality model.
6. **nim→js spike** — Nim compiled to JS rendered *pixel-identically* to hand-written JS.
7. **"Should Skia replace Cairo+Pango?"** — a deep-dive into native Skia (C++).
8. **Pixel-fidelity retired** — realized it's arbitrary (Firefox vs Chromium vs
   platform all differ), so bit-exactness with one engine is a non-goal.
9. **"What is this repo for?"** — reframe: a demonstrated pattern + hard-won FFI
   knowledge + a parity harness.
10. **Nim GUI everywhere** — the trio (desktop/web/mobile) → *drop Pango → drop
    C++ → drop JS → **just WASM**.*

## Decision log (with reversals)

| decision | reason | later |
|---|---|---|
| **SDL2** (not SDL3) | nim-gfx is already SDL2, proven on Termux/Android/Win | kept; SDL3 = "possible later migration behind the facade" |
| reuse **nim-gfx** | proven FFI + Termux support | kept → becomes the foundation |
| **Cairo+Pango** backend | mature, packaged | Pango later **dropped** (→ HarfBuzz+FreeType) |
| **Skia** backend (C++) | browser's engine, GPU | **dropped** (dropping the C++ backend) |
| **pixel-fidelity** | nice-to-have | **retired** (arbitrary target) |
| **JS backend** (`nim js`) | easy web | **dropped** (WASM instead) |
| native **desktop/mobile** | the trio | **dormant** (WASM-first; native is a free side effect) |

## Measurements (diff vs browser `html.png`, 640×480, fuzz 0)

| renderer | diff | shapes |
|---|---|---|
| Cairo+Pango (native) | 21,772 px (7.09%) | pixel-perfect |
| Skia (native, HarfBuzz+metrics) | 17,896 px (5.82%) | pixel-perfect |
| nim→js | **0 px (identical)** | — |

The **entire** gap is text glyphs; shapes/layout/geometry/colors are bit-identical.

## Hard-won technical findings

- **Skia build** (vcpkg): release-only triplet; `gperf` needs autotools;
  fontconfig needs `gperf`; HarfBuzz pulls ICU; ~2.5 h on a 2-core machine.
- **importcpp gotchas**: Skia-148 renames (`SkSurfaces::Raster`,
  `SkFontMgr_New_FontConfig`, `SkShaper::Make`); `string`-vs-`cstring` (char-array
  bug); `sk_sp` refcounted wrappers; **BGRA** byte order on `MakeN32`; sharing C++
  includes across Nim modules via `include`.
- **Nim targets**: `nim c` (C) · `nim cpp` (C++) · `nim js` (JS) ·
  `nim c --os:emscripten` (WASM) · `nim c --os:android` (NDK).

## The destination — "wasm-canvas via wasm-c-sdl"

```
Nim (widgets / scene / layout)  →  nim c  →  C  →  Emscripten  →  WASM  →  <canvas>
                                    SDL2 (shell/input) + Cairo (shapes)
                                    + HarfBuzz (shape) + FreeType (raster)
```

- **Drop Pango** → HarfBuzz + FreeType (all C, no GLib/fontconfig).
- **Drop the C++ backend** → no native Skia.
- **Drop the JS backend** → the browser is reached via WASM, not `nim js`.
- **Just WASM** → the browser is the universal runtime (Windows/macOS/Linux/
  Android/iOS — including Apple, no Apple toolchain needed).
- Native desktop/Android remain as **free side effects** of the same C code.

## Three-repo topology

| repo | role |
|---|---|
| **ui-canvas-html-sdl** | ⏳ time-capsule (this document), frozen |
| **nim-gfx** | foundation — `gfx` facade, all-C after drop-Pango |
| **nim-gui** | the toolkit — widgets/scene/layout, WASM-first, MIT |

**Nim's role:** the single authoring language + the C backend (`nim c`). Nim is the
author, C is the substrate, SDL2/Cairo/HarfBuzz/FreeType are the workers, and
gcc/clang · Emscripten · NDK are the shippers.

## Repo map (current state)

- `demos/text-areas.json` — the shared scene spec (the contract).
- `docs/mapping.md` — the Canvas-2D ⇄ Cairo/Pango ⇄ Skia mapping (the four models).
- `docs/skia-spike.md` — the Skia experiment + measurements.
- `html/js/browser/canvas.js` + `html/tests/*.html` — the HTML prototype (archived).
- `html/tests/text_areas_js.nim` — the nim→js spike (archived).
- `sdl/nim/src/widgets.nim` + `sdl/tests/text_areas.nim` — the Cairo+Pango backend.
- `sdl/nim/src/skia/` — the Skia backend (archived; C++ effort).
- `spike/skia_render.nim` — the first drawString spike (historical).
- `tools/` — serve + parity-diff scripts.

## Glossary

- **canvas-to-canvas** — one UI, two renderers, same scene spec.
- **tech-mean necessity** — the Nim ⇄ JS mirroring requirement.
- **hackitecture** — the duct-taped Cairo+Pango+GLib stack.
- **pixel-fidelity** — *(retired)* bit-exact equality with one browser engine.
- **the trio** — desktop, web, mobile.
- **WASM-first** — ship WASM; native is a free side effect.

## Hand-off

The story continues at **[arkenidar/nim-gui](https://github.com/arkenidar/nim-gui)**
(the toolkit) on **[arkenidar/nim-gfx](https://github.com/arkenidar/nim-gfx)**
(the foundation, after the drop-Pango refactor).

## Postscript — what happened next (appended 2026-12-07)

> The frozen record above ends at "the story continues at nim-gui". This
> postscript records what actually happened next — including two corrections and
> one reversal. It only appends; the frozen text above is left intact.

### Corrections (superseding the frozen text)

- **WASM target** (the "Nim targets" line): `nim c --os:emscripten` was **removed
  in Nim 2.x**. The working invocation is
  `nim c --os:standalone --cpu:wasm32 -d:emscripten --threads:off`, plus a
  `panicoverride.nim` in the project dir (`--os:standalone` requires `proc panic`
  and `proc rawoutput`). Recipe + rationale: `nim-gfx/wasm/README.md`.
- **pixel-fidelity** was **not** retired — the WASM port re-achieved it (below).

### Reversal — pixel-fidelity, via WASM

The frozen text retired pixel-fidelity because *matching the browser's own canvas*
was arbitrary (each browser is a different engine). The WASM port inverts this:
**ship our own deterministic renderer as WASM, and the browser is demoted to a dumb
framebuffer** — so the render buffer is bit-identical across vendors.

Proven by `hash_test.nim` (shapes + text → an in-memory ARGB surface → FNV-1a of the
whole buffer), run as the same WASM in three engines:

| engine | hash |
|---|---|
| node (V8) | `898BFE09` |
| Chromium (V8) | `898BFE09` |
| Firefox (SpiderMonkey) | `898BFE09` |

The determinism comes from pixman (fixed-point software rasterizer — no GPU/driver
variance) + HarfBuzz shaping + FreeType grayscale AA + an **embedded** font (no
system-font fallback) + WASM's fixed float semantics. Caveat: only the *display*
step (ICC colour management) remains a per-vendor variable; the render buffer itself
is exact. Commit: `3580808`.

### The destination was built (milestones A–E)

The "wasm-canvas via wasm-c-sdl" diagram was a plan; it is now implemented and
verified piece-by-piece, then assembled:

| milestone | what | commit |
|---|---|---|
| A | `nim → C → Emscripten → WASM` pipeline (`node`) | `8bcc080` |
| B | SDL2 shell in WASM → `<canvas>` | `f3d0fc0` |
| C | Cairo (shapes) in WASM | `30fc48b` |
| D | HarfBuzz + FreeType (text) in WASM | `fe39e62` |
| E | the full `gfx` facade (`import gfx`) compiles to WASM | `c2e2161` |

A real usage — `rememe-for-nim-gfx` — was then WASM-ified **additively** (native
build unchanged; the same loop driven by `emscripten_set_main_loop`): `e6eb92d`.

### New measurements

- **drop-Pango parity**: the HarfBuzz+FreeType backend *improved* the browser-parity
  diff from **7.09%** (Pango, 21,772 px) to **4.12%** (12,667 px) — dropping Pango
  was a fidelity win, not a regression.
- **cross-vendor**: bit-identical (the `898BFE09` table above).

### Cross-compile deps (the enabling recipe)

pixman 0.44.2 · cairo 1.18.6 (image + freetype backends) · freetype 2.13.3 ·
harfbuzz 10.2.0 were cross-compiled to `wasm32-emscripten` with Meson + Emscripten
(no Pango, no fontconfig, no GLib). The full reproducible recipe — including the
three non-obvious patches (`pkgconfig` in the cross-file, pthread-off, and
`CAIRO_NO_MUTEX`/`PIXMAN_NO_TLS`) — is in `nim-gfx/wasm/deps-build.md`.

### Published

- <https://arkenidar.com/web/wasm/> — hub
- <https://arkenidar.com/web/wasm/gfx/> — nim-gfx shapes + text demo
- <https://arkenidar.com/web/wasm/rememe/> — the memory game (WASM)

### Other fixes (fallout from the arc)

- **Font loading** (the drop-Pango `family`-no-op): a `setFontFile(path)` override +
  candidate probing of DejaVu Sans across Linux/Termux paths — commit `73e13ef`
  (fixes text on Termux).
- **Responsive canvas**: JS-driven canvas sizing (`innerWidth`/`innerHeight`) fixing
  the mobile `100vh` overflow + rotation layout — `f5d74f8`/`90b9384` (nim-gfx),
  `5091ad7`/`f5c10fc`/`4d14a87` (rememe-for-nim-gfx).

### Hand-off (updated)

`nim-gfx` is now the all-C, WASM-capable foundation (native + WASM both working).
`nim-gui` is **still spec-only** — the toolkit (widgets/scene/layout, WASM-first) is
the actual next step, not something already underway.
