"""The game icon: a white square with Nano's eyes, 16 x 16 art pixels.
Writes every icon file the project uses, all scaled by whole numbers
(nearest neighbour) so the pixels stay sharp.  python3 tools/icon/make_icon.py
"""
from PIL import Image

ART = [
    ".##############.",
    "################",
    "################",
    "################",
    "################",
    "################",
    "#####k#####k####",
    "####kk####kk####",
    "####kk####kk####",
    "################",
    "################",
    "################",
    "################",
    "################",
    "################",
    ".##############.",
]
WHITE = (255, 255, 255, 255)
EYE = (0, 0, 0, 255)


def art(size):
    """The icon at size x size (a multiple of 16 where possible)."""
    base = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    for y, row in enumerate(ART):
        for x, ch in enumerate(row):
            if ch == "#":
                base.putpixel((x, y), WHITE)
            elif ch == "k":
                base.putpixel((x, y), EYE)
    scale = max(1, size // 16)
    img = base.resize((16 * scale, 16 * scale), Image.NEAREST)
    if img.size[0] != size:  # pad to the exact size, centred
        out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        off = (size - img.size[0]) // 2
        out.paste(img, (off, off))
        img = out
    return img


def main():
    art(256).save("icon.png")
    art(1024).save("assets/icon_1024.png")
    art(96).save(".icon.png")
    art(180).save(".apple-touch-icon.png")
    sizes = [16, 32, 48, 64, 128, 256]
    art(256).save("icon.ico", sizes=[(s, s) for s in sizes],
                  append_images=[art(s) for s in sizes[:-1]])
    # web boot splash: the icon in the middle of the game's background colour
    splash = Image.new("RGBA", (800, 600), (27, 26, 33, 255))
    icon = art(192)
    splash.paste(icon, ((800 - 192) // 2, (600 - 192) // 2), icon)
    splash.save(".png", format="PNG")


if __name__ == "__main__":
    main()
