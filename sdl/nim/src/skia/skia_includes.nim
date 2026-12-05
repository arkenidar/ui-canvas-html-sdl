# skia_includes.nim — shared Skia C++ headers. `include`d by the Skia backend
# modules so the importcpp symbols resolve in every compilation unit.
{.emit: """
#include "core/SkCanvas.h"
#include "core/SkPaint.h"
#include "core/SkFont.h"
#include "core/SkSurface.h"
#include "core/SkTypeface.h"
#include "core/SkFontMgr.h"
#include "core/SkRect.h"
#include "core/SkImageInfo.h"
#include "core/SkPoint.h"
#include "core/SkTextBlob.h"
#include "core/SkFontMetrics.h"
#include "ports/SkFontMgr_fontconfig.h"
#include "ports/SkFontScanner_FreeType.h"
#include "modules/skshaper/include/SkShaper.h"
#include <cstddef>
""".}
