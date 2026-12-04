# text_areas.nim — SDL2/Cairo/Pango demo (mirror of html/tests/text-areas.html).
#
# Build & run (from the repo root):  nim c -r sdl/tests/text_areas.nim
#   Esc / window X  -> quit
#   --smoke         -> render one frame and exit
#   --shot <path>   -> save the first frame to a PNG and exit
#
# Runs under Termux-X11 on Android (DISPLAY=:0) and on desktop Linux.
# For headless rendering:  SDL_VIDEODRIVER=dummy nim c -r sdl/tests/text_areas.nim -- --shot out.png

import std/os
import std/options
import gfx
import ../nim/src/widgets

proc arg(args: seq[string]; name: string): string =
  for i in 0 ..< args.len:
    if args[i] == name and i + 1 < args.len: return args[i + 1]
  ""

proc main() =
  let args = commandLineParams()
  let smoke = "--smoke" in args
  let shot = arg(args, "--shot")

  if "--selftest" in args:
    let r = selfTest()
    if r.len == 0: echo "selftest: OK"
    else: echo "selftest: FAIL - " & r; quit(1)
    return

  let scene = loadScene("demos/text-areas.json")
  let (win, ren) = openWindow("text-areas (SDL2/Cairo/Pango)", 640, 480)
  var app = initApp(win, ren, scene)
  relayout(app)

  var running = true
  var didShot = shot.len == 0
  while running:
    while true:
      let maybe = pollEvent()
      if maybe.isNone: break
      if not handleEvent(app, maybe.get):
        running = false

    render(app)
    present(ren)
    if not didShot:
      savePng(ren, shot)
      didShot = true
    if smoke or shot.len > 0:
      running = false

  close(win, ren)
  shutdown()

main()
