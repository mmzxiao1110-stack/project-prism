import glob, os, sys
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0, "/home/user/project-prism/tools/computer")
D = "/tmp/claude-0/s/957571154970/scratchpad"
TW, TH, PQ = 32, 108, None
import lanecomp
t = lanecomp.build_full()
TW, TH, PQ = t.W, t.H, t.pq
frames = sorted(glob.glob(D + "/lifeframes/f*.png"))
out = D + "/lifevid"
os.makedirs(out, exist_ok=True)
try:
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 34)
    small = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 22)
except OSError:
    font = small = ImageFont.load_default()
VH = 1080
for k, f in enumerate(frames):
    im = Image.open(f).convert("RGB")
    mach = im.resize((round(im.width * VH / im.height), VH), Image.LANCZOS)
    canvas = Image.new("RGB", (1920, VH), (24, 24, 29))
    canvas.paste(mach, (40, 0))
    # the screen, read from each cell's lamp in the frame
    S, X0, Y0 = 26, 40 + mach.width + 120, 150
    d = ImageDraw.Draw(canvas)
    for ty in range(32):
        for tx in range(32):
            r, g, b = im.getpixel((tx * TW + PQ[0], ty * TH + PQ[1]))
            on = (r + g + b) / 3 > 140
            d.rectangle([X0 + tx * S, Y0 + ty * S, X0 + tx * S + S - 3, Y0 + ty * S + S - 3],
                        fill=(236, 236, 242) if on else (10, 10, 14))
    d.text((X0, 50), "Game of Life in TESERRA  -  generation %d" % k, font=font, fill=(240, 240, 245))
    d.text((X0, Y0 + 32 * S + 20), "left: the whole 32 x 32 machine (relays, power blocks, lamps)", font=small, fill=(170, 170, 180))
    d.text((X0, Y0 + 32 * S + 50), "right: its lamps, one per cell  -  1 E press = 1 generation", font=small, fill=(170, 170, 180))
    canvas.save(out + "/v%03d.png" % k)
print(len(frames), "frames")
