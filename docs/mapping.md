# html ⇄ sdl mapping

The single contract that keeps the two runtimes pixel-equivalent: a **scene spec**
(JSON) + four shared models, each implemented twice — once in JavaScript on top
of the native HTML **Canvas 2D** API, once in Nim on top of **nim-gfx**'s `gfx`
facade (which is **SDL2 + Cairo + Pango**). No new API is invented on either side.

## The four shared models

| Model | HTML side | SDL side |
|---|---|---|
| **draw** | Canvas 2D context | `gfx` facade → Cairo (shapes) + Pango (text) |
| **layout** | relative `0..1` coords × logical canvas, letterboxed | `setLogicalSize` + letterbox |
| **input** | Pointer Events (mouse/touch/pen unified) + hidden `<textarea>` funnel | SDL2 mouse + finger(finger) + text input, normalized to the same event shape |
| **capabilities** | `matchMedia`/pointer type | inferred from arriving events (`evMouse*` vs `evFinger*`) |

## Canvas-2D API surface → gfx facade

| Concept | Canvas 2D (JS) | gfx (Nim) |
|---|---|---|
| clear | `ctx.fillStyle` + `fillRect` | `clear` |
| fill rect | `fillRect` | `fillRect` |
| rounded rect | path (`arcTo`) | `roundedRect` |
| line | `moveTo`/`lineTo` + `stroke` | `drawLine` / `moveTo`/`lineTo`/`strokePath` |
| circle/arc | `arc` | `drawCircle` / `arc` |
| clip | `clip` | `setClipRect`/`resetClip` |
| **draw text** | `fillText` | `drawText` |
| **measure text** | `measureText().width` | `textSize` |
| **word wrap** | shared greedy wrap (mirrored) | shared greedy wrap (mirrored) |
| **text input** | hidden `<textarea>` → `input`/`keydown` | `evTextInput`/`evKeyDown` (`SDL_StartTextInput`) |
| pointer down/move/up | `pointerdown/move/up` | `evMouseDown/Motion/Up` + `evFingerDown/Motion/Up` |
| wheel | `wheel` | `evMouseWheel` |
| resize/orientation | `resize` | `evResize` |
| frame loop | `requestAnimationFrame` | poll loop + `present` |

## Scene spec conventions

- All `x, y, w, h` are **fractions of the logical canvas** (`0..1`).
- `x, y` is the **top-left** corner. `align` (`left`/`center`/`right`) aligns text
  lines within `[x, x+w]`.
- Font `size` is in **logical pixels** (fixed at the logical-canvas scale; the
  letterbox scales it with the window).
- Colors are `#rrggbb` or `#rrggbbaa` hex strings.
- `logical.landscape` / `logical.portrait` give the two logical canvas sizes; the
  runtime picks one from the window aspect and re-letterboxes on resize.

## Widgets

| type | editable | notes |
|---|---|---|
| `text` | no | single line |
| `paragraph` | no | word-wrapped, `lineHeight` |
| `text-field` | **yes** | single line, `placeholder` |
| `text-area` | **yes** | multi-line wrapped, scrollable, `placeholder`, `lineHeight` |
| `button` | no | hover/press/focus states, increments its own label on click |

## Capability degradation (mirrored)

- **hover** is only meaningful with a mouse; on touch-only it is skipped.
- **activation** = tap (touch) or click/Enter (mouse+keyboard).
- **text entry** = hidden `<textarea>` (HTML, summons the OS keyboard) or
  `SDL_StartTextInput` + `SDL_EVENT_TEXT_INPUT` (SDL).
- **scroll in text-area** = wheel (mouse) / touch drag / arrow keys.

## Deferred (hardening)

clipboard copy/paste · drag-select + click-to-caret-x parity · IME composition
events · multi-touch gestures · `image` widget · bold/`weight` · per-orientation
re-positioning (portrait vs landscape already re-scales via relative coords).
