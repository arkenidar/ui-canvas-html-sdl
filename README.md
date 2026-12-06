# ui-canvas-html-sdl

> ⏳ **Time capsule** — historical record, frozen. See
> [`docs/time-capsule.md`](docs/time-capsule.md) for the full design discourse and its
> conclusion. Active development continues at
> **[arkenidar/nim-gui](https://github.com/arkenidar/nim-gui)**.


Two **equivalent, interactive canvas demos** driven by one shared scene spec —
the mapping between the HTML `<canvas>` and a native SDL build. The HTML side is
the prototype/definition vehicle; the SDL side mirrors it 1:1.

- **HTML**: `html/js/browser/canvas.js` (widget layer on the native Canvas 2D API)
  + `html/tests/text-areas.html` (demo page).
- **SDL**: `sdl/nim/src/widgets.nim` (the same widget layer on
  [nim-gfx](https://github.com/arkenidar/nim-gfx) — SDL2 + Cairo + Pango)
  + `sdl/tests/text_areas.nim` (demo entry).
- **Contract**: `demos/text-areas.json` (single source of truth) + `docs/mapping.md`.

## Dependencies

The SDL side builds on [nim-gfx](https://github.com/arkenidar/nim-gfx) (SDL2 +
Cairo + Pango). `config.nims` points at it as a **sibling** directory, so clone
nim-gfx next to this repo:

```
000-categories/
├── games/nim-gfx/        # arkenidar/nim-gfx  (config.nims -> ../../games/nim-gfx/src)
└── ui-tech/ui-canvas-html-sdl/
```

If your layout differs, edit `config.nims` (the `switch("path", …)` line) to
point at your nim-gfx `src/` checkout — or `nimble install nim-gfx`. On Termux,
install the native deps with nim-gfx's `scripts/termux-setup.sh`
(`pkg install sdl2 libcairo pango ttf-dejavu openbox`).

## Run the HTML demo

```sh
./tools/serve.sh          # serves the repo root on :8000
# open http://localhost:8000/html/tests/text-areas.html
```

## Run the SDL demo

```sh
nim c -r sdl/tests/text_areas.nim            # desktop (or Termux-X11)
# headless render to PNG:
SDL_VIDEODRIVER=dummy nim c -r sdl/tests/text_areas.nim -- --shot screenshots/sdl.png
```

## Parity check

```sh
./tools/compare.sh        # headless Chromium PNG vs SDL PNG, tolerance diff
# or, for just the HTML reference PNG:
node html/js/headless/shot.js http://localhost:8000/html/tests/text-areas.html screenshots/html.png 640 480
```

## Widgets

`text` (label) · `paragraph` (wrapped) · `text-field` (editable) ·
`text-area` (editable, multi-line) · `button`

## Deferred (see docs/mapping.md)

clipboard · drag-select + click-to-caret-x parity · IME composition events ·
multi-touch gestures · `image` widget · bold weight · per-orientation re-layout ·
text-area inner scroll.

## Nim → JS spike (single-source proof)

`html/tests/text_areas_js.nim` compiles the same scene to JavaScript via Nim's
JS backend and renders it on a `<canvas>` through thin `importjs` bindings —
proving one Nim source could drive both SDL2 and the browser.

```sh
nim js html/tests/text_areas_js.nim       # -> html/tests/text_areas_js.js
./tools/serve.sh                           # then open http://localhost:8000/html/tests/text-areas-js.html
```

The render is **pixel-identical** to `canvas.js` (`compare -metric AE` → 0),
because both go through Chromium's canvas + Skia. This is a proof-of-concept,
not wired into the app; the production path remains the mirrored JS + Nim pair.

## Skia native spike (pixel-fidelity experiment)

`spike/skia_render.nim` renders the same scene with **native Skia** (via Nim
`importcpp`), the browser's own renderer — aiming at pixel-fidelity with the
HTML canvas. It already matches shapes bit-exactly and beats Cairo+Pango on
text; the remaining text gap (HarfBuzz shaping + exact metrics + AA) is being
closed. See `docs/skia-spike.md`.

## License

[MIT](LICENSE) — see also nim-gfx's [NOTICE.md](https://github.com/arkenidar/nim-gfx/blob/main/NOTICE.md)
for the third-party native libraries (SDL2, Cairo, Pango, FreeType, fontconfig).
