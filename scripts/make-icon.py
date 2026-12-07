#!/usr/bin/env python3
"""Draws the K-Drobo app icon: a Drobo front panel with five bays, green bay
lights and the blue capacity gauge. Writes Assets/AppIcon-1024.png and AppIcon.icns."""
import os
import subprocess
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
ASSETS = os.path.join(ROOT, "Assets")
S = 1024


def rounded(draw, box, r, **kw):
    draw.rounded_rectangle(box, radius=r, **kw)


def main():
    os.makedirs(ASSETS, exist_ok=True)
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))

    # Squircle background: deep graphite gradient.
    bg = Image.new("RGBA", (S, S))
    for y in range(S):
        t = y / S
        c = (int(46 - 26 * t), int(48 - 27 * t), int(54 - 30 * t), 255)
        ImageDraw.Draw(bg).line([(0, y), (S, y)], fill=c)
    mask = Image.new("L", (S, S), 0)
    rounded(ImageDraw.Draw(mask), (100, 100, 924, 924), 185, fill=255)
    img.paste(bg, (0, 0), mask)

    d = ImageDraw.Draw(img)
    # Chassis face
    rounded(d, (200, 215, 824, 809), 58, fill=(14, 15, 18, 255), outline=(78, 82, 92, 255), width=10)

    bay_top, bay_h, gap = 262, 76, 20
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for i in range(5):
        y = bay_top + i * (bay_h + gap)
        rounded(d, (250, y, 774, y + bay_h), 18, fill=(34, 36, 42, 255), outline=(56, 59, 67, 255), width=4)
        # drive handle groove
        rounded(d, (286, y + 30, 640, y + 46), 8, fill=(22, 23, 27, 255))
        # bay light
        cx, cy, r = 718, y + bay_h // 2, 20
        gd.ellipse((cx - 44, cy - 44, cx + 44, cy + 44), fill=(76, 217, 102, 150))
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(96, 232, 120, 255))

    # Capacity gauge: ten blue segments, a little under half lit.
    seg_y = 752
    seg_w, seg_gap, x0 = 40, 12, 250
    for i in range(10):
        x = x0 + i * (seg_w + seg_gap)
        lit = i < 5
        if lit:
            gd.rounded_rectangle((x - 10, seg_y - 14, x + seg_w + 10, seg_y + 26), radius=14, fill=(64, 153, 255, 140))
        rounded(d, (x, seg_y, x + seg_w, seg_y + 12), 6,
                fill=(92, 170, 255, 255) if lit else (40, 43, 50, 255))

    glow = glow.filter(ImageFilter.GaussianBlur(18))
    img = Image.alpha_composite(img, glow)
    # Re-draw the crisp lights on top of their glow.
    d = ImageDraw.Draw(img)
    for i in range(5):
        y = bay_top + i * (bay_h + gap)
        cx, cy, r = 718, y + bay_h // 2, 20
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(110, 240, 132, 255))
        d.ellipse((cx - 8, cy - 12, cx + 2, cy - 2), fill=(220, 255, 225, 200))

    out_png = os.path.join(ASSETS, "AppIcon-1024.png")
    img.save(out_png)

    iconset = os.path.join(ASSETS, "AppIcon.iconset")
    os.makedirs(iconset, exist_ok=True)
    for size in (16, 32, 64, 128, 256, 512):
        img.resize((size, size), Image.LANCZOS).save(os.path.join(iconset, f"icon_{size}x{size}.png"))
        img.resize((size * 2, size * 2), Image.LANCZOS).save(os.path.join(iconset, f"icon_{size}x{size}@2x.png"))
    subprocess.run(["iconutil", "-c", "icns", iconset, "-o", os.path.join(ASSETS, "AppIcon.icns")], check=True)
    print("wrote", out_png)


if __name__ == "__main__":
    main()
