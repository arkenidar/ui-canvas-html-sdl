# skia_bindings.nim — raw Skia C++ FFI (importcpp) for the SDL+Skia backend.
#
# Hand-rolled minimal binding for the Skia subset we use: raster surface, canvas,
# paint, font, typeface, fontconfig font manager, and SkShaper (HarfBuzz) shaped
# text. Build via sdl/nim/build_skia.sh (links the vcpkg static libs).

import std/strutils

const SKIA_INC* {.strdefine.} = "/home/arkenidar/vcpkg/installed/x64-linux-release/include/skia"

{.passC: "-I" & SKIA_INC.}
include ./skia_includes

type
  SkSurface* {.importcpp: "SkSurface".} = object
  SkCanvas* {.importcpp: "SkCanvas".} = object
  SkTypeface* {.importcpp: "SkTypeface".} = object
  SkFontMgr* {.importcpp: "SkFontMgr".} = object
  SkShaper* {.importcpp: "SkShaper".} = object
  SkTextBlob* {.importcpp: "SkTextBlob".} = object
  SkTextBlobBuilderRunHandler* {.importcpp: "SkTextBlobBuilderRunHandler".} = object
  SkPaint* {.importcpp: "SkPaint", bycopy.} = object
  SkFont* {.importcpp: "SkFont", bycopy.} = object
  SkImageInfo* {.importcpp: "SkImageInfo", bycopy.} = object
  SkRect* {.importcpp: "SkRect", bycopy.} = object
    fLeft*, fTop*, fRight*, fBottom*: cfloat

# ---- factories (`.release()` intentionally leaks the ref-counted wrappers: this
#      backend is a one-shot render-to-PNG, so the objects live for the process) ----
proc skSurfacesRaster*(w, h: cint): ptr SkSurface
  {.importcpp: "SkSurfaces::Raster(SkImageInfo::MakeN32Premul(#, #)).release()".}
proc skFontMgrNewFontConfig*(): ptr SkFontMgr
  {.importcpp: "SkFontMgr_New_FontConfig(nullptr, SkFontScanner_Make_FreeType()).release()".}
proc makeTypefaceFromFile*(mgr: ptr SkFontMgr; path: cstring): ptr SkTypeface
  {.importcpp: "#->makeFromFile(#).release()".}
proc skShaperMake*(mgr: ptr SkFontMgr): ptr SkShaper
  {.importcpp: "SkShaper::Make(sk_sp<SkFontMgr>(#)).release()".}
proc newRunHandler*(text: cstring): ptr SkTextBlobBuilderRunHandler
  {.importcpp: "new SkTextBlobBuilderRunHandler(#, SkPoint{0.0f, 0.0f})", constructor.}
proc skRectMakeXYWH*(x, y, w, h: cfloat): SkRect
  {.importcpp: "SkRect::MakeXYWH(#, #, #, #)".}
proc makeN32Unpremul*(w, h: cint): SkImageInfo
  {.importcpp: "SkImageInfo::MakeN32(#, #, SkAlphaType::kUnpremul_SkAlphaType)".}

# ---- canvas ----
proc getCanvas*(s: ptr SkSurface): ptr SkCanvas {.importcpp: "#->getCanvas()".}
proc canvasClear*(c: ptr SkCanvas; color: uint32) {.importcpp: "#->clear(#)".}
proc drawRect*(c: ptr SkCanvas; r: SkRect; p: SkPaint) {.importcpp: "#->drawRect(#, #)".}
proc drawRoundRect*(c: ptr SkCanvas; r: SkRect; rx, ry: cfloat; p: SkPaint)
  {.importcpp: "#->drawRoundRect(#, #, #, #)".}
proc drawTextBlob*(c: ptr SkCanvas; blob: ptr SkTextBlob; x, y: cfloat; p: SkPaint)
  {.importcpp: "#->drawTextBlob(sk_sp<SkTextBlob>(#), #, #, #)".}
proc readPixels*(c: ptr SkCanvas; info: SkImageInfo; dst: pointer; rowBytes: csize_t; x, y: cint): bool
  {.importcpp: "#->readPixels(#, #, #, #, #)".}

# ---- paint ----
proc paintSetColor*(p: var SkPaint; color: uint32) {.importcpp: "#.setColor(#)".}
proc paintSetStyle*(p: var SkPaint; style: cint) {.importcpp: "#.setStyle((SkPaint::Style)#)".}
proc paintSetAntiAlias*(p: var SkPaint; b: bool) {.importcpp: "#.setAntiAlias(#)".}
proc paintSetStrokeWidth*(p: var SkPaint; w: cfloat) {.importcpp: "#.setStrokeWidth(#)".}

# ---- font (AA/hinting tuning toward Chromium's canvas-2D config) ----
proc fontSetSize*(f: var SkFont; s: cfloat) {.importcpp: "#.setSize(#)".}
proc fontSetTypeface*(f: var SkFont; t: ptr SkTypeface) {.importcpp: "#.setTypeface(sk_sp<SkTypeface>(#))".}
proc fontSetEdging*(f: var SkFont; e: cint) {.importcpp: "#.setEdging((SkFont::Edging)#)".}
proc fontSetHinting*(f: var SkFont; h: cint) {.importcpp: "#.setHinting((SkFontHinting)#)".}

# ---- font metrics (exact ascent/descent for baseline alignment) ----
type
  SkFontMetrics* {.importcpp: "SkFontMetrics", bycopy.} = object
    fFlags*: uint32
    fTop*, fAscent*, fDescent*, fBottom*, fLeading*: cfloat
    fAvgCharWidth*, fMaxCharWidth*: cfloat
    fXMin*, fXMax*, fXHeight*, fCapHeight*: cfloat
    fUnderlineThickness*, fUnderlinePosition*: cfloat
    fStrikeoutThickness*, fStrikeoutPosition*: cfloat

proc fontGetMetrics*(f: SkFont; m: ptr SkFontMetrics) {.importcpp: "#.getMetrics(#)".}
proc fontMeasureText*(f: SkFont; text: cstring; n: csize_t): cfloat
  {.importcpp: "#.measureText(#, #, SkTextEncoding::kUTF8)".}
proc fontGetSize*(f: SkFont): cfloat {.importcpp: "#.getSize()".}

# ---- SkShaper (HarfBuzz shaped text) ----
proc shaperShape*(s: ptr SkShaper; utf8: cstring; n: csize_t; font: SkFont;
                  ltr: bool; width: cfloat; handler: ptr SkTextBlobBuilderRunHandler)
  {.importcpp: "#->shape(#, #, #, #, #, #)".}
proc handlerMakeBlob*(h: ptr SkTextBlobBuilderRunHandler): ptr SkTextBlob
  {.importcpp: "#->makeBlob().release()".}
proc blobBounds*(b: ptr SkTextBlob): SkRect {.importcpp: "#->bounds()".}

# ---- colors (SkColor = 0xAARRGGBB) ----
proc hexByte(s: string): int =
  try: parseHexInt(s) and 0xff
  except ValueError: 0

proc skColor*(hex: string; alpha: uint8 = 255): uint32 =
  var h = hex.strip()
  if h.len > 0 and h[0] == '#': h = h[1 .. ^1]
  if h.len == 3: h = $h[0] & $h[0] & $h[1] & $h[1] & $h[2] & $h[2]
  let r = if h.len >= 2: uint8(hexByte(h[0 .. 1])) else: 0'u8
  let g = if h.len >= 4: uint8(hexByte(h[2 .. 3])) else: 0'u8
  let b = if h.len >= 6: uint8(hexByte(h[4 .. 5])) else: 0'u8
  (uint32(alpha) shl 24) or (uint32(r) shl 16) or (uint32(g) shl 8) or uint32(b)
