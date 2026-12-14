"""Draws Aurum's app icon: an ivory "Au" (gold's chemical symbol, Latin
aurum) on a flat gold field, matching VeraLume's construction of one bold
mark on a solid colour.

The letters are drawn from geometric strokes, not typed in a font, so the
mark carries no font licence. Run from the repository root:

    python tool/app_icon.py

It writes assets/branding/app_icon_1024.png and every size in the iOS
AppIcon set listed by its Contents.json. Needs Pillow.
"""
import json, math, os
from PIL import Image, ImageDraw
S = 4096; k = S / 1024
GOLD, IVORY = (0x9A, 0x71, 0x18), (0xFB, 0xF6, 0xEA)

def path(d, pts, w):
    """Stamps round pen along a polyline: smooth caps and joins."""
    r = w * k / 2
    for (x1, y1), (x2, y2) in zip(pts, pts[1:]):
        n = max(1, int(math.hypot(x2 - x1, y2 - y1) * k / 3))
        for i in range(n + 1):
            x = (x1 + (x2 - x1) * i / n) * k; y = (y1 + (y2 - y1) * i / n) * k
            d.ellipse([x - r, y - r, x + r, y + r], fill=IVORY)

def arc(cx, cy, r, a0, a1, n=90):
    return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]

def render(dx=-8):
    img = Image.new('RGB', (S, S), GOLD); d = ImageDraw.Draw(img)
    W, top, base = 76, 312, 712
    ax0, ax1 = 200 + dx, 530 + dx; apex = (ax0 + ax1) / 2
    path(d, [(ax0, base), (apex, top), (ax1, base)], W)
    t = 0.62; y = top + (base - top) * t
    path(d, [(apex - (apex - ax0) * t, y), (apex + (ax1 - apex) * t, y)], W)
    xh, l, rr = 450, 610 + dx, 840 + dx; r = (rr - l) / 2; cx = l + r
    path(d, [(l, xh), (l, base - r)] + arc(cx, base - r, r, 180, 0), W)
    path(d, [(rr, xh), (rr, base)], W)
    return img.resize((1024, 1024), Image.LANCZOS)


if __name__ == '__main__':
    master = render()
    master.save('assets/branding/app_icon_1024.png')
    folder = 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
    with open(os.path.join(folder, 'Contents.json')) as f:
        images = json.load(f)['images']
    for entry in images:
        name = entry.get('filename')
        if not name:
            continue
        points = float(entry['size'].split('x')[0])
        px = round(points * int(entry['scale'][0]))
        # No transparency: the App Store rejects an icon with an alpha channel.
        master.resize((px, px), Image.LANCZOS).convert('RGB').save(os.path.join(folder, name))
        print(name, px)
