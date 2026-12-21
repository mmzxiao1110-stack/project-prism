"""Writes levels/machines/badapple.json (the 32 x 24 Bad Apple!! player)."""
import json, os
import badapple
from lifeexport import compact
from run import ROOT

(lvl, org), pix = badapple.level("Bad Apple")
out = os.path.join(ROOT, "levels", "machines", "badapple.json")
with open(out, "w") as f:
    json.dump(compact(lvl), f, separators=(",", ":"))
print(out, lvl["width"], "x", lvl["height"], os.path.getsize(out) // 1024, "KB")
