#!/usr/bin/env sh
# Build + link + run the SDL+Skia demo, producing screenshots/skia.png.
# Requires a vcpkg Skia install (skia[core,freetype,fontconfig,harfbuzz],
# triplet x64-linux-release). Override the vcpkg root with VCPKG_ROOT.
set -e
cd "$(dirname "$0")/../.."   # repo root

VCPKG_INSTALLED="${VCPKG_ROOT:-$HOME/vcpkg}/installed/x64-linux-release"
SKIA_INC="$VCPKG_INSTALLED/include/skia"
BIN="bin/text_areas_skia"

# gather all static libs; --start-group resolves the circular deps
LIBS=""
for a in "$VCPKG_INSTALLED"/lib/*.a; do LIBS="$LIBS $a"; done

nim cpp -d:release -d:SKIA_INC="$SKIA_INC" \
  --passL:"-Wl,--start-group $LIBS -Wl,--end-group -lpthread -ldl -lm" \
  -o:"$BIN" sdl/tests/text_areas_skia.nim

"$BIN"
convert -size 640x480 -depth 8 bgra:screenshots/skia_raw.bin screenshots/skia.png
echo "-> screenshots/skia.png"
