# widgets.nim — canvas widget layer on nim-gfx (SDL2 + Cairo + Pango).
#
# Mirrors html/js/browser/canvas.js 1:1 — keep the two in sync. Renders a scene
# (demos/*.json) and makes its widgets interactive: text labels, wrapped
# paragraphs, editable text-field / text-area, and a button.
#
# This module imports ONLY the `gfx` facade (+ its `ui/events` hit-testing) and
# never touches SDL/Cairo/Pango directly.

import std/[json, strutils, math]
import gfx

const
  FAMILY = "sans"          # Pango family; the JS side uses "sans-serif"
  LINE_H = 1.3             # default line-height multiplier

# ---- theme (mirrors canvas.js THEME) ----
const
  boxBg = "#ffffff"
  boxBgA = 0.06
  boxBorder = "#ffffff"
  boxBorderA = 0.20
  focusBorder = "#5aa2ff"
  placeholder = "#e8eef7"
  placeholderA = 0.45
  caretColor = "#e8eef7"
  selection = "#5aa2ff"
  selectionA = 0.40
  buttonNormal = "#2e4159"
  buttonHover = "#3a5472"
  buttonPress = "#24324a"
  buttonLabel = "#f2f6fb"
  padX = 10.0
  padY = 8.0
  barsColor = "#0d1117"

# ---- color helpers (mirrors parseColor / tint in canvas.js) ----
proc hexByte(s: string): int =
  try: parseHexInt(s) and 0xff
  except ValueError: 0

proc parseColor(hex: string): Color =
  var h = hex.strip()
  if h.len > 0 and h[0] == '#': h = h[1 .. ^1]
  if h.len == 3: h = $h[0] & $h[0] & $h[1] & $h[1] & $h[2] & $h[2]
  let r = if h.len >= 2: uint8(hexByte(h[0 .. 1])) else: 0'u8
  let g = if h.len >= 4: uint8(hexByte(h[2 .. 3])) else: 0'u8
  let b = if h.len >= 6: uint8(hexByte(h[4 .. 5])) else: 0'u8
  let a = if h.len >= 8: uint8(hexByte(h[6 .. 7])) else: 255'u8
  Color(r: r, g: g, b: b, a: a)

proc tint(c: Color; a: float): Color =
  Color(r: c.r, g: c.g, b: c.b, a: uint8(a * 255.0))

# ---- widget / scene model ----
type
  Widget* = ref object
    id*: string
    kind*: string               # text | paragraph | text-field | text-area | button
    x*, y*, w*, h*: float       # relative 0..1
    align*: string
    size*: float                # font size in logical px
    color*: Color
    lineHeight*: float
    text*, label*, value*, placeholder*: string
    focused*, hovered*, pressed*: bool
    selStart*, selEnd*: int
    clicks*: int
    rx*, ry*, rw*, rh*: float   # computed pixel rect (logical space)

  Scene* = ref object
    logW*, logH*: float          # current logical canvas
    logLandW*, logLandH*, logPortW*, logPortH*: float
    background*: Color
    widgets*: seq[Widget]

  App* = ref object
    scene*: Scene
    win*: Window
    ren*: Renderer
    focused*: Widget
    hasMouse*, hasTouch*: bool
    pointerDown*: bool
    dragging*: Widget

# ---- JSON helpers ----
proc jnum(n: JsonNode; key: string; dflt: float): float =
  if n != nil and n.hasKey(key):
    let v = n[key]
    if v.kind == JInt: return float(v.getInt())
    if v.kind == JFloat: return v.getFloat()
  dflt

proc jstr(n: JsonNode; key, dflt: string): string =
  if n != nil and n.hasKey(key) and n[key].kind == JString: n[key].getStr()
  else: dflt

proc loadScene*(path: string): Scene =
  let root = parseFile(path)
  result = Scene(
    logLandW: 640.0, logLandH: 480.0,
    logPortW: 480.0, logPortH: 640.0,
    background: parseColor("#1a2230"))
  if root.hasKey("logical"):
    let lg = root["logical"]
    if lg.hasKey("landscape"):
      result.logLandW = jnum(lg["landscape"], "w", 640.0)
      result.logLandH = jnum(lg["landscape"], "h", 480.0)
    if lg.hasKey("portrait"):
      result.logPortW = jnum(lg["portrait"], "w", 480.0)
      result.logPortH = jnum(lg["portrait"], "h", 640.0)
  if root.hasKey("background"):
    result.background = parseColor(root["background"].getStr())
  if root.hasKey("widgets"):
    for wn in root["widgets"]:
      let w = Widget(
        id: jstr(wn, "id", ""),
        kind: jstr(wn, "type", "text"),
        x: jnum(wn, "x", 0.0), y: jnum(wn, "y", 0.0),
        w: jnum(wn, "w", 0.2), h: jnum(wn, "h", 0.1),
        align: jstr(wn, "align", "left"),
        size: jnum(wn, "size", 14.0),
        color: parseColor(jstr(wn, "color", "#ffffff")),
        lineHeight: jnum(wn, "lineHeight", LINE_H),
        text: jstr(wn, "text", ""),
        label: jstr(wn, "label", ""),
        value: jstr(wn, "value", ""),
        placeholder: jstr(wn, "placeholder", ""))
      w.selStart = 0; w.selEnd = 0
      result.widgets.add(w)
  result.logW = result.logLandW
  result.logH = result.logLandH
# ---- text helpers (mirrors _measure / wrap in canvas.js) ----
proc measure(ren: Renderer; w: Widget; text: string): float =
  float(textSize(ren, text, w.size, FAMILY)[0])

proc linePx(w: Widget): float = w.size * w.lineHeight

proc wrapText(text: string; maxW: float; meas: proc(s: string): float): seq[string] =
  let words = text.splitWhitespace()
  var lines: seq[string] = @[]
  var cur = ""
  for word in words:
    let cand = if cur.len > 0: cur & " " & word else: word
    if cur.len == 0 or meas(cand) <= maxW: cur = cand
    else: lines.add(cur); cur = word
  if cur.len > 0: lines.add(cur)
  if lines.len == 0: lines.add("")
  lines

# ---- editable-text ops (the SDL mirror of the browser textarea semantics) ----
proc isEditable(w: Widget): bool = w.kind == "text-field" or w.kind == "text-area"

proc before(s: string; i: int): string =
  if i <= 0: "" else: s[0 ..< i]

proc after(s: string; i: int): string =
  if i >= s.len: "" else: s[i .. ^1]

proc insertText(w: Widget; t: string) =
  var s = t
  if w.kind == "text-field": s = s.replace("\n", "").replace("\r", "")
  let a = min(w.selStart, w.selEnd)
  let b = max(w.selStart, w.selEnd)
  w.value = before(w.value, a) & s & after(w.value, b)
  w.selStart = a + s.len
  w.selEnd = w.selStart

proc deleteBackward(w: Widget) =
  let a = min(w.selStart, w.selEnd)
  let b = max(w.selStart, w.selEnd)
  if a != b:
    w.value = before(w.value, a) & after(w.value, b)
    w.selStart = a; w.selEnd = a
  elif w.selStart > 0:
    w.value = before(w.value, w.selStart - 1) & after(w.value, w.selStart)
    dec w.selStart; w.selEnd = w.selStart

proc deleteForward(w: Widget) =
  let a = min(w.selStart, w.selEnd)
  let b = max(w.selStart, w.selEnd)
  if a != b:
    w.value = before(w.value, a) & after(w.value, b)
    w.selStart = a; w.selEnd = a
  elif w.selEnd < w.value.len:
    w.value = before(w.value, w.selEnd) & after(w.value, w.selEnd + 1)

proc moveLeft(w: Widget) =
  if w.selStart != w.selEnd:
    w.selStart = min(w.selStart, w.selEnd); w.selEnd = w.selStart
  elif w.selStart > 0:
    dec w.selStart; w.selEnd = w.selStart

proc moveRight(w: Widget) =
  if w.selStart != w.selEnd:
    w.selStart = max(w.selStart, w.selEnd); w.selEnd = w.selStart
  elif w.selEnd < w.value.len:
    inc w.selStart; w.selEnd = w.selStart

proc moveHome(w: Widget) =
  var i = w.selStart - 1
  while i >= 0 and w.value[i] != '\n': dec i
  w.selStart = i + 1; w.selEnd = w.selStart

proc moveEnd(w: Widget) =
  var i = w.selStart
  while i < w.value.len and w.value[i] != '\n': inc i
  w.selStart = i; w.selEnd = w.selStart

proc lineCol(text: string; caret: int): (int, int) =
  var line = 0; var col = 0
  let lim = min(caret, text.len)
  for i in 0 ..< lim:
    if text[i] == '\n': inc line; col = 0
    else: inc col
  (line, col)

proc caretFromLineCol(text: string; targetLine, col: int): int =
  var line = 0; var c = 0; var i = 0
  while i < text.len:
    if line == targetLine and c == col: return i
    if text[i] == '\n': inc line; c = 0
    else: inc c
    inc i
  text.len

proc moveVertical(w: Widget; dir: int) =
  let (line, col) = lineCol(w.value, w.selStart)
  let i = caretFromLineCol(w.value, max(0, line + dir), col)
  w.selStart = i; w.selEnd = i
# ---- layout (mirrors _relayout in canvas.js) ----
proc relayout*(a: App) =
  let (ww, wh) = windowSize(a.win)
  let portrait = wh > ww
  if portrait:
    a.scene.logW = a.scene.logPortW; a.scene.logH = a.scene.logPortH
  else:
    a.scene.logW = a.scene.logLandW; a.scene.logH = a.scene.logLandH
  setLogicalSize(a.ren, a.scene.logW, a.scene.logH)
  for w in a.scene.widgets:
    w.rx = w.x * a.scene.logW
    w.ry = w.y * a.scene.logH
    w.rw = w.w * a.scene.logW
    w.rh = w.h * a.scene.logH

# ---- render ----
proc drawWidget*(a: App; w: Widget)  # forward declaration (defined below)

proc render*(a: App) =
  clear(a.ren, parseColor(barsColor))
  fillRect(a.ren, 0.0, 0.0, a.scene.logW, a.scene.logH, a.scene.background)
  for w in a.scene.widgets:
    drawWidget(a, w)

# ---- draw helpers ----
proc roundRectPath(r: Renderer; x, y, w, h, rad: float) =
  let rad = min(rad, min(w, h) / 2.0)
  moveTo(r, x + rad, y)
  lineTo(r, x + w - rad, y)
  arcTo(r, x + w - rad, y + rad, rad, -PI / 2.0, 0.0)
  lineTo(r, x + w, y + h - rad)
  arcTo(r, x + w - rad, y + h - rad, rad, 0.0, PI / 2.0)
  lineTo(r, x + rad, y + h)
  arcTo(r, x + rad, y + h - rad, rad, PI / 2.0, PI)
  lineTo(r, x, y + rad)
  arcTo(r, x + rad, y + rad, rad, PI, 3.0 * PI / 2.0)
  closePath(r)

proc fillRoundedRect(a: App; x, y, w, h, rad: float; c: Color) =
  roundRectPath(a.ren, x, y, w, h, rad)
  fillPath(a.ren, c)

proc strokeRoundedRect(a: App; x, y, w, h, rad: float; c: Color; width: float) =
  roundRectPath(a.ren, x, y, w, h, rad)
  strokePath(a.ren, c, width)

proc prefixWidth(a: App; w: Widget; text: string; i: int): float =
  measure(a.ren, w, text[0 ..< min(i, text.len)])

proc drawSelection(a: App; w: Widget; x, y, h: float) =
  let a0 = min(w.selStart, w.selEnd)
  let b0 = max(w.selStart, w.selEnd)
  if a0 == b0: return
  let text = if w.value.len > 0: w.value else: w.placeholder
  let xa = x + prefixWidth(a, w, text, a0)
  let xb = x + prefixWidth(a, w, text, b0)
  fillRect(a.ren, xa, y, xb - xa, h, tint(parseColor(selection), selectionA))

proc drawCaret(a: App; w: Widget; x, y, h: float) =
  let text = if w.value.len > 0: w.value else: w.placeholder
  let cx = x + prefixWidth(a, w, text, w.selEnd)
  fillRect(a.ren, cx, y, 1.5, h, parseColor(caretColor))

proc drawTextLines(a: App; w: Widget; color: Color) =
  let meas = proc(s: string): float = measure(a.ren, w, s)
  let lines = wrapText(w.text, w.rw, meas)
  let lh = linePx(w)
  for i in 0 ..< lines.len:
    var x = w.rx
    let lw = measure(a.ren, w, lines[i])
    if w.align == "center": x = w.rx + (w.rw - lw) / 2.0
    elif w.align == "right": x = w.rx + w.rw - lw
    drawText(a.ren, x, w.ry + float(i) * lh, lines[i], color, w.size, FAMILY)

proc drawField(a: App; w: Widget) =
  let radius = min(8.0, w.rh / 2.0)
  fillRoundedRect(a, w.rx, w.ry, w.rw, w.rh, radius, tint(parseColor(boxBg), boxBgA))
  strokeRoundedRect(a, w.rx, w.ry, w.rw, w.rh, radius,
    if w.focused: parseColor(focusBorder) else: tint(parseColor(boxBorder), boxBorderA), 1.5)
  let text = if w.value.len > 0: w.value else: w.placeholder
  let isPlaceholder = w.value.len == 0
  let innerX = w.rx + padX
  let innerY = w.ry + (w.rh - linePx(w)) / 2.0
  let color = if isPlaceholder: tint(parseColor(placeholder), placeholderA) else: w.color
  drawSelection(a, w, innerX, innerY, linePx(w))
  drawText(a.ren, innerX, innerY, text, color, w.size, FAMILY)
  if w.focused: drawCaret(a, w, innerX, innerY, linePx(w))

proc drawArea(a: App; w: Widget) =
  let radius = min(8.0, w.rh / 2.0)
  fillRoundedRect(a, w.rx, w.ry, w.rw, w.rh, radius, tint(parseColor(boxBg), boxBgA))
  strokeRoundedRect(a, w.rx, w.ry, w.rw, w.rh, radius,
    if w.focused: parseColor(focusBorder) else: tint(parseColor(boxBorder), boxBorderA), 1.5)
  let text = if w.value.len > 0: w.value else: w.placeholder
  let isPlaceholder = w.value.len == 0
  let innerX = w.rx + padX
  let innerY = w.ry + padY
  let color = if isPlaceholder: tint(parseColor(placeholder), placeholderA) else: w.color
  let maxW = w.rw - padX * 2.0
  let meas = proc(s: string): float = measure(a.ren, w, s)
  let lines = wrapText(text, maxW, meas)
  let lh = linePx(w)
  setClipRect(a.ren, w.rx, w.ry, w.rw, w.rh)
  for i in 0 ..< lines.len:
    drawText(a.ren, innerX, innerY + float(i) * lh, lines[i], color, w.size, FAMILY)
  drawSelection(a, w, innerX, innerY, lh)
  if w.focused: drawCaret(a, w, innerX, innerY, lh)
  resetClip(a.ren)

proc drawButton(a: App; w: Widget) =
  let radius = min(10.0, w.rh / 2.0)
  var bg = parseColor(buttonNormal)
  if w.pressed: bg = parseColor(buttonPress)
  elif w.hovered: bg = parseColor(buttonHover)
  fillRoundedRect(a, w.rx, w.ry, w.rw, w.rh, radius, bg)
  if w.focused:
    strokeRoundedRect(a, w.rx, w.ry, w.rw, w.rh, radius, parseColor(focusBorder), 1.5)
  let (tw, th) = textSize(a.ren, w.label, w.size, FAMILY)
  drawText(a.ren, w.rx + (w.rw - float(tw)) / 2.0, w.ry + (w.rh - float(th)) / 2.0,
    w.label, parseColor(buttonLabel), w.size, FAMILY)

proc drawWidget*(a: App; w: Widget) =
  case w.kind
  of "text": drawTextLines(a, w, w.color)
  of "paragraph": drawTextLines(a, w, w.color)
  of "text-field": drawField(a, w)
  of "text-area": drawArea(a, w)
  of "button": drawButton(a, w)
  else: discard

# ---- input (mirrors the pointer/keyboard handling in canvas.js) ----
proc hit(w: Widget; x, y: float): bool =
  x >= w.rx and x <= w.rx + w.rw and y >= w.ry and y <= w.ry + w.rh

proc setFocus(a: App; w: Widget) =
  for it in a.scene.widgets: it.focused = false
  a.focused = w
  if w != nil and isEditable(w):
    w.focused = true
    w.selStart = w.value.len
    w.selEnd = w.selStart

proc cycleFocus(a: App; dir: int) =
  var idx = -1
  if a.focused != nil:
    for i in 0 ..< a.scene.widgets.len:
      if a.scene.widgets[i] == a.focused: idx = i; break
  let n = a.scene.widgets.len
  for k in 1 .. n:
    let j = ((idx + dir * k) mod n + n) mod n
    let w = a.scene.widgets[j]
    if isEditable(w) or w.kind == "button":
      setFocus(a, w); return

proc onPointerDown(a: App; x, y: float) =
  a.pointerDown = true
  var hitW: Widget = nil
  for w in a.scene.widgets:
    if (isEditable(w) or w.kind == "button") and hit(w, x, y):
      hitW = w; break
  setFocus(a, hitW)
  if hitW != nil and hitW.kind == "button":
    hitW.pressed = true
    a.dragging = hitW

proc onPointerMove(a: App; x, y: float) =
  for w in a.scene.widgets:
    if w.kind == "button":
      w.hovered = a.hasMouse and hit(w, x, y)
      if a.dragging == w: w.pressed = hit(w, x, y)

proc onPointerUp(a: App; x, y: float) =
  let btn = a.dragging
  if btn != nil and btn.kind == "button":
    btn.pressed = false
    if hit(btn, x, y):
      inc btn.clicks
      btn.label = "Clicked " & $btn.clicks
  a.pointerDown = false
  a.dragging = nil

proc onTextInput(a: App; text: string) =
  if a.focused != nil and isEditable(a.focused):
    insertText(a.focused, text)

proc onKeyDown(a: App; key: Key) =
  let w = a.focused
  if w == nil: return
  if key == keyTab:
    cycleFocus(a, 1)   # v1: no shift state in the facade; Tab cycles forward
  elif key == keyEscape:
    setFocus(a, nil)
  elif isEditable(w):
    case key
    of keyBackspace: deleteBackward(w)
    of keyDelete: deleteForward(w)
    of keyLeft: moveLeft(w)
    of keyRight: moveRight(w)
    of keyHome: moveHome(w)
    of keyEnd: moveEnd(w)
    of keyUp:
      if w.kind == "text-area": moveVertical(w, -1)
    of keyDown:
      if w.kind == "text-area": moveVertical(w, 1)
    of keyEnter:
      if w.kind == "text-field": setFocus(a, nil)
      else: insertText(w, "\n")
    else: discard

proc handleEvent*(a: App; e: Event): bool =
  ## Handle one event. Returns false when the app should quit.
  case e.kind
  of evQuit: return false
  of evResize: relayout(a)
  of evKeyDown: onKeyDown(a, e.key)
  of evTextInput: onTextInput(a, e.text)
  of evMouseMotion:
    a.hasMouse = true
    onPointerMove(a, float(e.mouseX), float(e.mouseY))
  of evMouseDown:
    a.hasMouse = true
    onPointerDown(a, float(e.mouseX), float(e.mouseY))
  of evMouseUp:
    a.hasMouse = true
    onPointerUp(a, float(e.mouseX), float(e.mouseY))
  of evFingerDown:
    a.hasTouch = true; a.hasMouse = false
    onPointerDown(a, e.fingerX, e.fingerY)
  of evFingerUp:
    a.hasTouch = true
    onPointerUp(a, e.fingerX, e.fingerY)
  of evFingerMotion:
    a.hasTouch = true
    onPointerMove(a, e.fingerX, e.fingerY)
  of evMouseWheel: discard  # text-area scroll deferred in v1
  else: discard
  true

proc initApp*(win: Window; ren: Renderer; scene: Scene): App =
  App(scene: scene, win: win, ren: ren, hasMouse: true, hasTouch: false)

proc selfTest*(): string =
  ## Exercise the editable-text ops headlessly (mirrored from the browser
  ## textarea behaviour). Returns "" on success, else a failure description.
  ## Used by `--selftest`.
  var w = Widget(kind: "text-area", value: "", selStart: 0, selEnd: 0)
  insertText(w, "ab"); insertText(w, "c")   # "abc"
  deleteBackward(w)                          # "ab"
  moveLeft(w); moveLeft(w)                   # caret 0
  insertText(w, "X")                         # "Xab"
  if w.value != "Xab": return "insert/backspace: got '" & w.value & "'"
  deleteForward(w)                           # "Xb"
  moveEnd(w); insertText(w, "!")             # "Xb!"
  if w.value != "Xb!": return "delete/moveEnd: got '" & w.value & "'"
  var f = Widget(kind: "text-field", value: "", selStart: 0, selEnd: 0)
  insertText(f, "a\nb")
  if f.value != "ab": return "text-field newline strip: got '" & f.value & "'"
  var m = Widget(kind: "text-area", value: "one\ntwo\nthree", selStart: 0, selEnd: 0)
  moveEnd(m); moveVertical(m, 1); moveVertical(m, 1)
  if m.selStart != 11: return "moveVertical: got caret " & $m.selStart
  ""



