"""Draws Aurum's app icon: a metallic gold homeopathic vial (a straight
tube with a cork) with "Au", gold's chemical symbol (Latin aurum), cut
into it, on a charcoal gradient. Gold says the name; the vial says what
the app keeps. A band of light down the glass and a soft shadow under the
vial give it depth; the letters have no frame, so the mark is not read as
a two-letter tile, and they stay legible at the smallest sizes.

The letters and vial are drawn from geometric shapes, not typed in a
font, so the mark carries no font licence. Run from the repository root:

    python tool/app_icon.py

It writes assets/branding/app_icon_1024.png and every size in the iOS
AppIcon set listed by its Contents.json. Needs Pillow and numpy.

The gold ramp matches AurumTheme's gold gradient (lib/app/theme.dart).
"""
import json, math, os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 2048; k = S / 1024
# Charcoal, lit from the upper left like the foil.
GROUND_LIGHT = (0x3C, 0x3C, 0x3F)
GROUND_DARK = (0x18, 0x18, 0x1A)
# Gold foil: light catching the upper left, a darker band, a second sheen.
FOIL = [(0, '#FFF3C4'), (.28, '#F2D27A'), (.5, '#D2A23C'),
        (.68, '#B9862A'), (.84, '#E7C463'), (1, '#A9791F')]


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def foil():
    yy, xx = np.mgrid[0:S, 0:S] / S
    t = np.clip(xx * .55 + yy * .75 - .05, 0, 1)
    out = np.zeros((S, S, 3))
    for c in range(3):
        out[..., c] = np.interp(t, [s for s, _ in FOIL], [rgb(h)[c] for _, h in FOIL])
    return out


def pen(d, pts, w):
    """Stamps a round pen along a polyline: smooth caps and joins."""
    r = w * k / 2
    for (x1, y1), (x2, y2) in zip(pts, pts[1:]):
        n = max(1, int(math.hypot(x2 - x1, y2 - y1) * k / 3))
        for i in range(n + 1):
            x = (x1 + (x2 - x1) * i / n) * k; y = (y1 + (y2 - y1) * i / n) * k
            d.ellipse([x - r, y - r, x + r, y + r], fill=255)


def arc(cx, cy, r, a0, a1, n=90):
    return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def au(d, cx, cy, h, w):
    """Geometric "Au" centred at (cx, cy): cap height h, stroke w."""
    s = h / 400
    top, base = cy - h / 2, cy + h / 2
    A, gap, U = 330 * s, w + 30 * s, 230 * s
    ax0 = cx - (A + gap + U) / 2; ax1 = ax0 + A; apex = (ax0 + ax1) / 2
    pen(d, [(ax0, base), (apex, top), (ax1, base)], w)
    y = top + (base - top) * .62
    pen(d, [(apex - (apex - ax0) * .62, y), (apex + (ax1 - apex) * .62, y)], w)
    xh = base - 262 * s; l = ax1 + gap; r = U / 2
    pen(d, [(l, xh), (l, base - r)] + arc(l + r, base - r, r, 180, 0), w)
    pen(d, [(l + U, xh), (l + U, base)], w)


def render():
    cx, half, top, bottom = 512, 196, 96, 936
    vial = Image.new('L', (S, S), 0); d = ImageDraw.Draw(vial)

    def box(x0, y0, x1, y1, r):
        d.rounded_rectangle([x0 * k, y0 * k, x1 * k, y1 * k], radius=r * k, fill=255)

    # Cork: slightly tapered, with a rounded cap; the body takes in the lip,
    # a detail too fine to read on the Home Screen.
    ck = half - 40
    d.polygon([((cx - ck) * k, (top + 24) * k), ((cx + ck) * k, (top + 24) * k),
               ((cx + ck - 12) * k, (top + 150) * k), ((cx - ck + 12) * k, (top + 150) * k)],
              fill=255)
    box(cx - ck - 4, top, cx + ck + 4, top + 52, 24)
    box(cx - half, top + 140, cx + half, bottom, 56)

    # Cut away: the letters, larger than the old framed label held.
    cut = Image.new('L', (S, S), 0)
    au(ImageDraw.Draw(cut), cx, (top + 140 + bottom) / 2 + 30, 150, 42)

    alpha = np.clip(np.asarray(vial, float) - np.asarray(cut, float), 0, 255)[..., None] / 255
    y, x = np.mgrid[0:S, 0:S] / (2 * S - 2)
    t = (x + y)[..., None]
    ground = np.array(GROUND_LIGHT, float) * (1 - t) + np.array(GROUND_DARK, float) * t
    # A soft shadow under the vial, lifting it off the ground.
    shadow = Image.fromarray((alpha[..., 0] * 255).astype(np.uint8)).filter(
        ImageFilter.GaussianBlur(40 * k))
    shadow = np.roll(np.asarray(shadow, float)[..., None] / 255, int(24 * k), axis=0)
    ground = ground * (1 - .45 * shadow)
    # Glass: a soft band of light down the left of the body.
    xx = np.mgrid[0:S, 0:S][1] / S
    band = np.exp(-((xx - .385) / .03) ** 2)[..., None] * .35
    gold = foil() * (1 - band) + 255 * band
    img = ground * (1 - alpha) + gold * alpha
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).resize(
        (1024, 1024), Image.LANCZOS)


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
