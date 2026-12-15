"""Writes levels/machines/computer.json (the demo), computer-pi.json (digits of pi)
and video.json (the 8 x 8 video player)."""
import json, os, subprocess
from computer import level, DEMO, PI
import video
from run import G, ROOT, TMP

GD = '''extends SceneTree
func _init():
	var a := OS.get_cmdline_user_args()
	var L := LevelData.from_json(FileAccess.get_file_as_string(a[0]))
	var f := FileAccess.open(a[1], FileAccess.WRITE)
	f.store_string(LevelData.to_json(L))
	f.close()
	quit()
'''
gd = os.path.join(TMP, "pretty.gd")
open(gd, "w").write(GD)
for make, fn in [(lambda: level(DEMO, "Computer"), "computer"),
                 (lambda: level(PI, "Computer (pi)", True), "computer-pi"),
                 (lambda: video.level("Video"), "video")]:
    lvl, org = make()
    raw = os.path.join(TMP, fn + "_raw.json")
    json.dump(lvl, open(raw, "w"))
    out = os.path.join(ROOT, "levels", "machines", fn + ".json")
    subprocess.run([G, "--headless", "--path", ROOT, "-s", gd, "--", raw, out], check=True, capture_output=True)
    print(out, lvl["width"], "x", lvl["height"])
