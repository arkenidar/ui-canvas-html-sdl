# text_areas_skia.nim — SDL+Skia demo (mirror of text_areas.nim, render-to-PNG).
# Build + run:  sdl/nim/build_skia.sh   (from the repo root)

import ../nim/src/skia/widgets_skia

proc main() =
  renderToPng("demos/text-areas.json", "screenshots/skia_raw.bin", 640, 480)
  echo "wrote screenshots/skia_raw.bin (raw RGBA, 640x480)"

main()
