# widgets_skia.nim — Skia scene renderer (the SDL+Skia backend).
#
# Renders the same demos/*.json scene spec as sdl/nim/src/widgets.nim (the
# Cairo+Pango backend), but with native Skia + SkShaper (HarfBuzz) shaped text,
# to a raster surface -> raw RGBA. No window/input (parity deferred).

import std/[json, strutils, math]
import ./skia_bindings
include ./skia_includes

const
  LW* = 640.0
  LH* = 480.0
  FONT_PATH* = "/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf"

proc jf(n: JsonNode; key: string; dflt: float): float =
  if n.hasKey(key):
    let v = n[key]
    if v.kind == JInt: return float(v.getInt())
    if v.kind == JFloat: return v.getFloat()
  dflt

proc js(n: JsonNode; key, dflt: string): string =
  if n.hasKey(key) and n[key].kind == JString: n[key].getStr() else: dflt

proc ascent(f: SkFont): float =
  var m: SkFontMetrics
  fontGetMetrics(f, addr m)
  float(m.fAscent)

proc descent(f: SkFont): float =
  var m: SkFontMetrics
  fontGetMetrics(f, addr m)
  float(m.fDescent)

# measure advance width (unshaped; matches the browser's measureText closely)
proc measureWidth(f: SkFont; text: string): float =
  float(fontMeasureText(f, text.cstring, text.len.csize_t))

# shape + draw, top-anchored (matches canvas textBaseline='top')
proc drawTextTop(c: ptr SkCanvas; s: ptr SkShaper; f: SkFont; p: SkPaint;
                 text: string; x, topY: float) =
  let h = newRunHandler(text.cstring)
  shaperShape(s, text.cstring, text.len.csize_t, f, true, 1.0e9, h)
  let blob = handlerMakeBlob(h)
  drawTextBlob(c, blob, cfloat(x), cfloat(topY - ascent(f)), p)

# shape + draw, middle-anchored (matches canvas textBaseline='middle')
proc drawTextMiddle(c: ptr SkCanvas; s: ptr SkShaper; f: SkFont; p: SkPaint;
                    text: string; x, centerY: float) =
  let h = newRunHandler(text.cstring)
  shaperShape(s, text.cstring, text.len.csize_t, f, true, 1.0e9, h)
  let blob = handlerMakeBlob(h)
  drawTextBlob(c, blob, cfloat(x), cfloat(centerY - (ascent(f) + descent(f)) / 2.0), p)

# greedy word wrap (mirrors the shared wrap algorithm), using measured widths
proc wrapShaped(f: SkFont; text: string; maxW: float): seq[string] =
  let words = text.splitWhitespace()
  var lines: seq[string] = @[]
  var cur = ""
  for word in words:
    let cand = if cur.len > 0: cur & " " & word else: word
    if cur.len == 0 or measureWidth(f, cand) <= maxW:
      cur = cand
    else:
      lines.add(cur); cur = word
  if cur.len > 0: lines.add(cur)
  if lines.len == 0: lines.add("")
  lines
proc renderScene*(scene: JsonNode; canvas: ptr SkCanvas) =
  canvasClear(canvas, skColor(js(scene, "background", "#1a2230")))

  let fontMgr = skFontMgrNewFontConfig()
  let typeface = makeTypefaceFromFile(fontMgr, FONT_PATH)
  let shaper = skShaperMake(fontMgr)

  var font: SkFont
  fontSetTypeface(font, typeface)
  fontSetSize(font, 14.0)

  var paint: SkPaint
  paintSetAntiAlias(paint, true)

  for w in scene["widgets"]:
    let kind = w["type"].getStr()
    let size = jf(w, "size", 14.0)
    fontSetSize(font, cfloat(size))
    case kind
    of "text", "paragraph":
      let x = jf(w, "x", 0.0) * LW
      let y = jf(w, "y", 0.0) * LH
      let ww = jf(w, "w", 0.9) * LW
      let lineH = size * jf(w, "lineHeight", 1.3)
      let align = js(w, "align", "left")
      paintSetStyle(paint, 0)
      paintSetColor(paint, skColor(js(w, "color", "#ffffff")))
      let lines = wrapShaped(font, js(w, "text", ""), ww)
      for i in 0 ..< lines.len:
        let lw = measureWidth(font, lines[i])
        var lx = x
        if align == "center": lx = x + (ww - lw) / 2.0
        elif align == "right": lx = x + ww - lw
        drawTextTop(canvas, shaper, font, paint, lines[i], lx, y + float(i) * lineH)
    of "text-field", "text-area":
      let rx = jf(w, "x", 0.0) * LW
      let ry = jf(w, "y", 0.0) * LH
      let rw = jf(w, "w", 0.2) * LW
      let rh = jf(w, "h", 0.1) * LH
      let radius = min(8.0, rh / 2.0)
      paintSetStyle(paint, 0)
      paintSetColor(paint, skColor("#ffffff", 15))
      drawRoundRect(canvas, skRectMakeXYWH(cfloat(rx), cfloat(ry), cfloat(rw), cfloat(rh)), cfloat(radius), cfloat(radius), paint)
      paintSetStyle(paint, 1)
      paintSetStrokeWidth(paint, 1.5)
      paintSetColor(paint, skColor("#ffffff", 51))
      drawRoundRect(canvas, skRectMakeXYWH(cfloat(rx), cfloat(ry), cfloat(rw), cfloat(rh)), cfloat(radius), cfloat(radius), paint)
      paintSetStyle(paint, 0)
      paintSetColor(paint, skColor("#e8eef7", 115))
      let text = js(w, "placeholder", "")
      let innerX = rx + 10.0
      let lineH = size * 1.3
      let innerY = if kind == "text-field": ry + (rh - lineH) / 2.0 else: ry + 8.0
      drawTextTop(canvas, shaper, font, paint, text, innerX, innerY)
    of "button":
      let rx = jf(w, "x", 0.0) * LW
      let ry = jf(w, "y", 0.0) * LH
      let rw = jf(w, "w", 0.2) * LW
      let rh = jf(w, "h", 0.1) * LH
      paintSetStyle(paint, 0)
      paintSetColor(paint, skColor("#2e4159"))
      drawRoundRect(canvas, skRectMakeXYWH(cfloat(rx), cfloat(ry), cfloat(rw), cfloat(rh)), cfloat(10.0), cfloat(10.0), paint)
      paintSetColor(paint, skColor("#f2f6fb"))
      let label = js(w, "label", "")
      let lw = measureWidth(font, label)
      drawTextMiddle(canvas, shaper, font, paint, label, rx + (rw - lw) / 2.0, ry + rh / 2.0)
    else: discard

proc renderToPng*(scenePath, outPath: string; w, h: int) =
  let scene = parseFile(scenePath)
  let surface = skSurfacesRaster(cint(w), cint(h))
  let canvas = getCanvas(surface)
  renderScene(scene, canvas)
  let info = makeN32Unpremul(cint(w), cint(h))
  let buf = newSeq[uint8](w * h * 4)
  discard readPixels(canvas, info, addr buf[0], csize_t(w * 4), 0, 0)
  writeFile(outPath, cast[string](buf))

