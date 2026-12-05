# text_areas_js.nim — SPIKE: render the shared scene via Nim compiled to JavaScript.
#
# Proves the "nim -> js" bridge: the same scene spec (demos/text-areas.json) is
# parsed and laid out in Nim, then drawn through thin `importjs` bindings to the
# browser Canvas 2D API. This is the proof-of-concept for a single-source widget
# layer that could compile to BOTH SDL2 (widgets.nim) and the browser.
#
# Build:  nim js html/tests/text_areas_js.nim      # -> html/tests/text_areas_js.js
# Then open html/tests/text-areas-js.html (script tag is after the canvas).

import std/[json, strutils]

# ---- canvas 2D bindings (importjs = the JS backend's FFI) ----
type Ctx = ref object

proc getContext2d(id: cstring): Ctx {.importjs: "document.getElementById(#).getContext('2d')".}
proc fillRect(c: Ctx; x, y, w, h: float) {.importjs: "#.fillRect(#, #, #, #)".}
proc setFillStyle(c: Ctx; v: cstring) {.importjs: "#.fillStyle = #".}
proc setStrokeStyle(c: Ctx; v: cstring) {.importjs: "#.strokeStyle = #".}
proc setLineWidth(c: Ctx; w: float) {.importjs: "#.lineWidth = #".}
proc setFont(c: Ctx; v: cstring) {.importjs: "#.font = #".}
proc setTextBaseline(c: Ctx; v: cstring) {.importjs: "#.textBaseline = #".}
proc setTextAlign(c: Ctx; v: cstring) {.importjs: "#.textAlign = #".}
proc fillText(c: Ctx; text: cstring; x, y: float) {.importjs: "#.fillText(#, #, #)".}
proc measureWidth(c: Ctx; text: cstring): float {.importjs: "#.measureText(#).width".}
proc beginPath(c: Ctx) {.importjs: "#.beginPath()".}
proc moveTo(c: Ctx; x, y: float) {.importjs: "#.moveTo(#, #)".}
proc lineTo(c: Ctx; x, y: float) {.importjs: "#.lineTo(#, #)".}
proc arcTo(c: Ctx; x1, y1, x2, y2, r: float) {.importjs: "#.arcTo(#, #, #, #, #)".}
proc closePath(c: Ctx) {.importjs: "#.closePath()".}
proc fill(c: Ctx) {.importjs: "#.fill()".}
proc stroke(c: Ctx) {.importjs: "#.stroke()".}
proc save(c: Ctx) {.importjs: "#.save()".}
proc restore(c: Ctx) {.importjs: "#.restore()".}
proc clip(c: Ctx) {.importjs: "#.clip()".}

# ---- color helpers (mirrors widgets.nim / canvas.js) ----
proc hexByte(s: string): int =
  try: parseHexInt(s) and 0xff
  except ValueError: 0

proc tintCss(hex: string; a: float): string =
  var h = hex.strip()
  if h.len > 0 and h[0] == '#': h = h[1 .. ^1]
  if h.len == 3: h = $h[0] & $h[0] & $h[1] & $h[1] & $h[2] & $h[2]
  let r = if h.len >= 2: hexByte(h[0 .. 1]) else: 0
  let g = if h.len >= 4: hexByte(h[2 .. 3]) else: 0
  let b = if h.len >= 6: hexByte(h[4 .. 5]) else: 0
  "rgba(" & $r & "," & $g & "," & $b & "," & $a & ")"

proc fmtSize(s: float): string =
  if s == float(s.int): $s.int else: $s

# ---- json helpers ----
proc jf(n: JsonNode; key: string; dflt: float): float =
  if n.hasKey(key):
    let v = n[key]
    if v.kind == JInt: return float(v.getInt())
    if v.kind == JFloat: return v.getFloat()
  dflt

proc js(n: JsonNode; key, dflt: string): string =
  if n.hasKey(key) and n[key].kind == JString: n[key].getStr() else: dflt

# ---- shared greedy word wrap (mirrors widgets.nim / canvas.js) ----
proc wrap(c: Ctx; text: string; maxW, size: float): seq[string] =
  setFont(c, (fmtSize(size) & "px sans-serif").cstring)
  let words = text.splitWhitespace()
  var lines: seq[string] = @[]
  var cur = ""
  for word in words:
    let cand = if cur.len > 0: cur & " " & word else: word
    if cur.len == 0 or measureWidth(c, cand.cstring) <= maxW: cur = cand
    else: lines.add(cur); cur = word
  if cur.len > 0: lines.add(cur)
  if lines.len == 0: lines.add("")
  lines

proc roundRectPath(c: Ctx; x, y, w, h, r: float) =
  let r = min(r, min(w, h) / 2.0)
  beginPath(c)
  moveTo(c, x + r, y)
  arcTo(c, x + w, y, x + w, y + h, r)
  arcTo(c, x + w, y + h, x, y + h, r)
  arcTo(c, x, y + h, x, y, r)
  arcTo(c, x, y, x + w, y, r)
  closePath(c)
# ---- widget drawing (mirrors canvas.js render) ----
proc drawTextLines(c: Ctx; text, color, align: string; x, y, w, size, lh: float) =
  setFillStyle(c, color.cstring)
  setTextBaseline(c, "top")
  setTextAlign(c, "left")
  let lines = wrap(c, text, w, size)
  for i in 0 ..< lines.len:
    let lw = measureWidth(c, lines[i].cstring)
    var lx = x
    if align == "center": lx = x + (w - lw) / 2.0
    elif align == "right": lx = x + w - lw
    fillText(c, lines[i].cstring, lx, y + float(i) * lh)

proc drawLabel(c: Ctx; w: JsonNode; lw, lh: float) =
  let rx = jf(w, "x", 0.0) * lw
  let ry = jf(w, "y", 0.0) * lh
  let rw = jf(w, "w", 0.9) * lw
  let size = jf(w, "size", 14.0)
  let lineH = size * jf(w, "lineHeight", 1.3)
  drawTextLines(c, js(w, "text", ""), js(w, "color", "#ffffff"),
    js(w, "align", "left"), rx, ry, rw, size, lineH)

proc drawField(c: Ctx; w: JsonNode; lw, lh: float) =
  let rx = jf(w, "x", 0.0) * lw
  let ry = jf(w, "y", 0.0) * lh
  let rw = jf(w, "w", 0.2) * lw
  let rh = jf(w, "h", 0.1) * lh
  let radius = min(8.0, rh / 2.0)
  roundRectPath(c, rx, ry, rw, rh, radius)
  setFillStyle(c, tintCss("#ffffff", 0.06).cstring); fill(c)
  setLineWidth(c, 1.5); setStrokeStyle(c, tintCss("#ffffff", 0.20).cstring); stroke(c)
  let size = jf(w, "size", 14.0)
  let value = js(w, "value", "")
  let text = if value.len > 0: value else: js(w, "placeholder", "")
  let color = if value.len > 0: js(w, "color", "#ffffff") else: tintCss("#e8eef7", 0.45)
  setFont(c, (fmtSize(size) & "px sans-serif").cstring)
  setTextBaseline(c, "top"); setTextAlign(c, "left")
  setFillStyle(c, color.cstring)
  fillText(c, text.cstring, rx + 10.0, ry + (rh - size * 1.3) / 2.0)

proc drawArea(c: Ctx; w: JsonNode; lw, lh: float) =
  let rx = jf(w, "x", 0.0) * lw
  let ry = jf(w, "y", 0.0) * lh
  let rw = jf(w, "w", 0.2) * lw
  let rh = jf(w, "h", 0.1) * lh
  let radius = min(8.0, rh / 2.0)
  roundRectPath(c, rx, ry, rw, rh, radius)
  setFillStyle(c, tintCss("#ffffff", 0.06).cstring); fill(c)
  setLineWidth(c, 1.5); setStrokeStyle(c, tintCss("#ffffff", 0.20).cstring); stroke(c)
  let size = jf(w, "size", 14.0)
  let lineH = size * jf(w, "lineHeight", 1.4)
  let value = js(w, "value", "")
  let text = if value.len > 0: value else: js(w, "placeholder", "")
  let color = if value.len > 0: js(w, "color", "#ffffff") else: tintCss("#e8eef7", 0.45)
  save(c)
  roundRectPath(c, rx, ry, rw, rh, radius); clip(c)
  setTextBaseline(c, "top"); setTextAlign(c, "left")
  setFillStyle(c, color.cstring)
  let lines = wrap(c, text, rw - 20.0, size)
  for i in 0 ..< lines.len:
    fillText(c, lines[i].cstring, rx + 10.0, ry + 8.0 + float(i) * lineH)
  restore(c)

proc drawButton(c: Ctx; w: JsonNode; lw, lh: float) =
  let rx = jf(w, "x", 0.0) * lw
  let ry = jf(w, "y", 0.0) * lh
  let rw = jf(w, "w", 0.2) * lw
  let rh = jf(w, "h", 0.1) * lh
  roundRectPath(c, rx, ry, rw, rh, min(10.0, rh / 2.0))
  setFillStyle(c, "#2e4159"); fill(c)
  let size = jf(w, "size", 15.0)
  setFont(c, (fmtSize(size) & "px sans-serif").cstring)
  setFillStyle(c, "#f2f6fb")
  setTextBaseline(c, "middle"); setTextAlign(c, "center")
  fillText(c, js(w, "label", "").cstring, rx + rw / 2.0, ry + rh / 2.0)

# ---- boot: parse the (compile-time embedded) scene and render once ----
const sceneJson = staticRead("../../demos/text-areas.json")
let scene = parseJson(sceneJson)
let ctx = getContext2d("stage")
let LW = 640.0
let LH = 480.0
setFillStyle(ctx, js(scene, "background", "#1a2230").cstring)
fillRect(ctx, 0.0, 0.0, LW, LH)
for w in scene["widgets"]:
  case w["type"].getStr()
  of "text": drawLabel(ctx, w, LW, LH)
  of "paragraph": drawLabel(ctx, w, LW, LH)
  of "text-field": drawField(ctx, w, LW, LH)
  of "text-area": drawArea(ctx, w, LW, LH)
  of "button": drawButton(ctx, w, LW, LH)
  else: discard

