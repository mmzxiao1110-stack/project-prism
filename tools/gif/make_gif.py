"""Make a small GIF of a level running: just the board, no UI.

  python3 tools/gif/make_gif.py <level.json> "<steps>" <out.gif> [options]

  steps    actions in order: E (the E key), U D L R (a step), _ (a pause).
           e.g. "E _ E _ E" or "R R E".
  --hold N        frames each action gets to animate (default 12)
  --fps N         GIF frames per second (default 15)
  --shrink N      divide the size by N (default 2: still pixel-sharp)
  --colors N      palette size, 2-256 (default 32: smaller files)
  --margin PX     empty space round the board, in game pixels (default 12)
  --no-grid       no floor grid behind the blocks
  --godot PATH    the Godot binary (default: $GODOT, else "godot")

Levels without a Nano work too (players: []): drive them with E. The
background is the game's dark grey. Needs ffmpeg; on Linux without a screen,
run it under xvfb-run.
"""
import json
import os
import subprocess
import sys
import tempfile

TILE, CELL = 96, 102


def opt(args, name, default):
    if name in args:
        return type(default)(args[args.index(name) + 1])
    return default


def main():
    a = sys.argv[1:]
    if len(a) < 3:
        sys.exit(__doc__)
    level, steps, out = a[0], a[1], a[2]
    hold = opt(a, "--hold", 12)
    fps = opt(a, "--fps", 15)
    shrink = opt(a, "--shrink", 2)
    colors = opt(a, "--colors", 32)
    margin = opt(a, "--margin", 12)
    godot = opt(a, "--godot", os.environ.get("GODOT", "godot"))
    grid = "0" if "--no-grid" in a else "1"
    L = json.load(open(level))
    w = int(L["width"]) * CELL - (CELL - TILE) + margin * 2
    h = int(L["height"]) * CELL - (CELL - TILE) + margin * 2
    w += (-w) % (2 * shrink)   # even sizes for the video encoder
    h += (-h) % (2 * shrink)
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run([godot, "--path", root, "--fixed-fps", "30", "-s", "tools/gif/gif_scene.gd", "--",
                        os.path.abspath(level), steps, str(hold), str(margin), grid, tmp],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        if not os.path.exists(os.path.join(tmp, "f00000.png")):
            sys.exit("Godot didn't record anything (is there a display? try xvfb-run)")
        vf = ("pad=%d:%d:0:0:0x15141c,fps=%d,scale=iw/%d:ih/%d:flags=neighbor,split[a][b];[a]palettegen=max_colors=%d:stats_mode=diff[p];"
              "[b][p]paletteuse=dither=none:diff_mode=rectangle") % (w, h, fps, shrink, shrink, colors)
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-framerate", "30", "-i", os.path.join(tmp, "f%05d.png"), "-vf", vf, "-loop", "0", out], check=True)
    print("%s  %d x %d  %.1f KB" % (out, w // shrink, h // shrink, os.path.getsize(out) / 1024))


main()
