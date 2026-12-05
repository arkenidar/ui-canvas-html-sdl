# skia_render.nim — spike: render demos/text-areas.json with native Skia (via Nim C++ interop).
#
# Measures how close bare Skia (FreeType raster) gets to the browser (html.png).
# Build after `vcpkg install 'skia[core,freetype]'`:
#   nim cpp -r -d:release spike/skia_render.nim
# Outputs screenshots/skia_raw.bin (RGBA) -> converted to PNG by tools.

import std/[json, strutils, math]

const SKIA_INC = "/home/arkenidar/vcpkg/installed/x64-linux-release/include/skia"

{.passC: "-I" & SKIA_INC.}
{.emit: """
#include "core/SkCanvas.h"
#include "core/SkPaint.h"
#include "core/SkFont.h"
#include "core/SkSurface.h"
#include "core/SkTypeface.h"
#include "core/SkFontMgr.h"
#include "core/SkRect.h"
#include "core/SkImageInfo.h"
#include "ports/SkFontMgr_fontconfig.h"
#include "ports/SkFontScanner_FreeType.h"
#include <cstddef>
""".}

type
  SkSurface* {.importcpp: "SkSurface".} = object
  SkCanvas* {.importcpp: "SkCanvas".} = object
  SkTypeface* {.importcpp: "SkTypeface".} = object
  SkPaint* {.importcpp: "SkPaint", bycopy.} = object
  SkFont* {.importcpp: "SkFont", bycopy.} = object
  SkRect* {.importcpp: "SkRect", bycopy.} = object
  SkImageInfo* {.importcpp: "SkImageInfo", bycopy.} = object

# ---- factories (`.release()` intentionally leaks the sk_sp for this one-shot spike) ----
proc makeRasterSurface*(w, h: cint): ptr SkSurface {.importcpp: "SkSurfaces::Raster(SkImageInfo::MakeN32Premul(#, #)).release()".}
proc makeTypefaceFromFile*(path: cstring): ptr SkTypeface {.importcpp: "SkFontMgr_New_FontConfig(nullptr, SkFontScanner_Make_FreeType())->makeFromFile(#).release()".}
proc skRectMakeXYWH*(x, y, w, h: cfloat): SkRect {.importcpp: "SkRect::MakeXYWH(#, #, #, #)".}
proc makeN32Unpremul*(w, h: cint): SkImageInfo {.importcpp: "SkImageInfo::MakeN32(#, #, SkAlphaType::kUnpremul_SkAlphaType)".}

# ---- canvas methods ----
proc getCanvas*(s: ptr SkSurface): ptr SkCanvas {.importcpp: "#->getCanvas()".}
proc canvasClear*(c: ptr SkCanvas; color: uint32) {.importcpp: "#->clear(#)".}
proc drawRect*(c: ptr SkCanvas; r: SkRect; p: SkPaint) {.importcpp: "#->drawRect(#, #)".}
proc drawRoundRect*(c: ptr SkCanvas; r: SkRect; rx, ry: cfloat; p: SkPaint) {.importcpp: "#->drawRoundRect(#, #, #, #)".}
proc drawString*(c: ptr SkCanvas; text: cstring; x, y: cfloat; f: SkFont; p: SkPaint) {.importcpp: "#->drawString(#, #, #, #, #)".}
proc readPixels*(c: ptr SkCanvas; info: SkImageInfo; dst: pointer; rowBytes: csize_t; x, y: cint): bool {.importcpp: "#->readPixels(#, #, #, #, #)".}

# ---- paint methods ----
proc paintSetColor*(p: var SkPaint; color: uint32) {.importcpp: "#.setColor(#)".}
proc paintSetStyle*(p: var SkPaint; style: cint) {.importcpp: "#.setStyle((SkPaint::Style)#)".}
proc paintSetAntiAlias*(p: var SkPaint; b: bool) {.importcpp: "#.setAntiAlias(#)".}
proc paintSetStrokeWidth*(p: var SkPaint; w: cfloat) {.importcpp: "#.setStrokeWidth(#)".}

# ---- font methods ----
proc fontSetSize*(f: var SkFont; s: cfloat) {.importcpp: "#.setSize(#)".}
proc fontSetTypeface*(f: var SkFont; t: ptr SkTypeface) {.importcpp: "#.setTypeface(sk_sp<SkTypeface>(#))".}
proc fontMeasureText*(f: SkFont; text: cstring; n: csize_t): cfloat {.importcpp: "#.measureText(#, #, SkTextEncoding::kUTF8)".}

# ---- colors (SkColor = 0xAARRGGBB) ----
proc hexByte(s: string): int =
  try: parseHexInt(s) and 0xff
  except ValueError: 0

proc skColor(hex: string; alpha: uint8 = 255): uint32 =
  var h = hex.strip()
  if h.len > 0 and h[0] == '#': h = h[1 .. ^1]
  if h.len == 3: h = $h[0] & $h[0] & $h[1] & $h[1] & $h[2] & $h[2]
  let r = if h.len >= 2: uint8(hexByte(h[0 .. 1])) else: 0'u8
  let g = if h.len >= 4: uint8(hexByte(h[2 .. 3])) else: 0'u8
  let b = if h.len >= 6: uint8(hexByte(h[4 .. 5])) else: 0'u8
  (uint32(alpha) shl 24) or (uint32(r) shl 16) or (uint32(g) shl 8) or uint32(b)
# ---- json helpers ----
proc jf(n: JsonNode; key: string; dflt: float): float =
  if n.hasKey(key):
    let v = n[key]
    if v.kind == JInt: return float(v.getInt())
    if v.kind == JFloat: return v.getFloat()
  dflt

proc js(n: JsonNode; key, dflt: string): string =
  if n.hasKey(key) and n[key].kind == JString: n[key].getStr() else: dflt

const
  LW = 640
  LH = 480
  FONT_PATH = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"

# greedy wrap + draw (mirrors the shared wrap algorithm); baseline = topY + ascent
proc drawText(c: ptr SkCanvas; f: SkFont; p: SkPaint; text: string;
              x, y, w, size, lineH: float; align: string) =
  let words = text.splitWhitespace()
  var lines: seq[string] = @[]
  var cur = ""
  for word in words:
    let cand = if cur.len > 0: cur & " " & word else: word
    if cur.len == 0 or float(fontMeasureText(f, cand.cstring, cand.len.csize_t)) <= w:
      cur = cand
    else:
      lines.add(cur); cur = word
  if cur.len > 0: lines.add(cur)
  if lines.len == 0: lines.add("")
  let ascent = size * 0.8
  for i in 0 ..< lines.len:
    let lw = float(fontMeasureText(f, lines[i].cstring, lines[i].len.csize_t))
    var lx = x
    if align == "center": lx = x + (w - lw) / 2.0
    elif align == "right": lx = x + w - lw
    drawString(c, lines[i].cstring, cfloat(lx), cfloat(y + float(i) * lineH + ascent), f, p)

proc render(scene: JsonNode; canvas: ptr SkCanvas) =
  # background
  canvasClear(canvas, skColor(js(scene, "background", "#1a2230")))

  # one font (DejaVu Sans) + one paint, mutated per widget
  var font: SkFont
  fontSetSize(font, 14.0)
  fontSetTypeface(font, makeTypefaceFromFile(FONT_PATH))
  var paint: SkPaint
  paintSetAntiAlias(paint, true)

  for w in scene["widgets"]:
    let kind = w["type"].getStr()
    let size = jf(w, "size", 14.0)
    fontSetSize(font, cfloat(size))
    case kind
    of "text", "paragraph":
      let x = jf(w, "x", 0.0) * float(LW)
      let y = jf(w, "y", 0.0) * float(LH)
      let ww = jf(w, "w", 0.9) * float(LW)
      let lineH = size * jf(w, "lineHeight", 1.3)
      paintSetStyle(paint, 0)  # kFill
      paintSetColor(paint, skColor(js(w, "color", "#ffffff")))
      drawText(canvas, font, paint, js(w, "text", ""), x, y, ww, size, lineH, js(w, "align", "left"))
    of "text-field", "text-area":
      let rx = jf(w, "x", 0.0) * float(LW)
      let ry = jf(w, "y", 0.0) * float(LH)
      let rw = jf(w, "w", 0.2) * float(LW)
      let rh = jf(w, "h", 0.1) * float(LH)
      let radius = min(8.0, rh / 2.0)
      # box fill (white 6%)
      paintSetStyle(paint, 0)
      paintSetColor(paint, skColor("#ffffff", 15))  # 15/255 ~ 6%
      drawRoundRect(canvas, skRectMakeXYWH(cfloat(rx), cfloat(ry), cfloat(rw), cfloat(rh)), cfloat(radius), cfloat(radius), paint)
      # box border (white 20%, 1.5px)
      paintSetStyle(paint, 1)  # kStroke
      paintSetStrokeWidth(paint, 1.5)
      paintSetColor(paint, skColor("#ffffff", 51))  # 51/255 ~ 20%
      drawRoundRect(canvas, skRectMakeXYWH(cfloat(rx), cfloat(ry), cfloat(rw), cfloat(rh)), cfloat(radius), cfloat(radius), paint)
      # placeholder text (dimmed)
      paintSetStyle(paint, 0)
      paintSetColor(paint, skColor("#e8eef7", 115))  # ~45%
      let text = js(w, "placeholder", "")
      let innerX = rx + 10.0
      let lineH = size * 1.3
      let innerY = if kind == "text-field": ry + (rh - lineH) / 2.0 else: ry + 8.0
      drawString(canvas, text.cstring, cfloat(innerX), cfloat(innerY + size * 0.8), font, paint)
    of "button":
      let rx = jf(w, "x", 0.0) * float(LW)
      let ry = jf(w, "y", 0.0) * float(LH)
      let rw = jf(w, "w", 0.2) * float(LW)
      let rh = jf(w, "h", 0.1) * float(LH)
      paintSetStyle(paint, 0)
      paintSetColor(paint, skColor("#2e4159"))
      drawRoundRect(canvas, skRectMakeXYWH(cfloat(rx), cfloat(ry), cfloat(rw), cfloat(rh)), cfloat(10.0), cfloat(10.0), paint)
      # label (centered, roughly)
      paintSetColor(paint, skColor("#f2f6fb"))
      let label = js(w, "label", "")
      let lw = float(fontMeasureText(font, label.cstring, label.len.csize_t))
      let lx = rx + (rw - lw) / 2.0
      let baseline = ry + rh / 2.0 + size * 0.35
      drawString(canvas, label.cstring, cfloat(lx), cfloat(baseline), font, paint)
    else: discard

proc main() =
  let scene = parseFile("demos/text-areas.json")
  let surface = makeRasterSurface(LW.cint, LH.cint)
  let canvas = getCanvas(surface)
  render(scene, canvas)

  # read RGBA (unpremultiplied) and dump raw
  let info = makeN32Unpremul(LW.cint, LH.cint)
  let buf = newSeq[uint8](LW * LH * 4)
  discard readPixels(canvas, info, addr buf[0], csize_t(LW * 4), 0, 0)
  writeFile("screenshots/skia_raw.bin", cast[string](buf))
  echo "wrote screenshots/skia_raw.bin (", buf.len, " bytes)"

main()

