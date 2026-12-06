# Time Capsule — ui-canvas-html-sdl

> A self-contained record of the design discourse and its reversals, so the
> reasoning survives without the original conversation. Written as "what
> happened and why", not a transcript.
>
> **Date:** December 2026 · **Status:** FROZEN — historical record. Active
> development continues at **[arkenidar/nim-gui](https://github.com/arkenidar/nim-gui)**.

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
