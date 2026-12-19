"""Draws Aurum's app icon: a metallic gold homeopathic vial (a straight
tube with a cork) with a glass window onto three gold pellets, on a
charcoal gradient. Gold says the name (Latin aurum); the vial of pellets
says what the app keeps. A band of light down the glass and a soft
shadow under the vial give it depth. Three large pellets, not more, so
it still reads as pellets at Home Screen and Settings sizes.

Drawn from geometric shapes, with no font. Run from the repository root:

    python tool/app_icon.py

It writes assets/branding/app_icon_1024.png and every size in the iOS
AppIcon set listed by its Contents.json. Needs Pillow and numpy.

The gold ramp matches AurumTheme's gold gradient (lib/app/theme.dart).
"""
import json, os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 2048; k = S / 1024
# The vial is drawn on a 1024 grid (spanning y 92-940), then scaled about
# its centre and placed so it leaves 12% of the tile above and 13% below.
# At full size it crowded the tile's top and bottom edges. The extra 1%
# below balances the shadow under the vial.
SCALE = .9
CENTRE_Y = 508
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


def X(v):
    return 512 + (v - 512) * SCALE


def Y(v):
    return CENTRE_Y + (v - 516) * SCALE


def L(v):
    return v * SCALE


def render():
    cx, half, top, bottom = 512, 214, 92, 940
    vial = Image.new('L', (S, S), 0); d = ImageDraw.Draw(vial)

    def box(x0, y0, x1, y1, r):
        d.rounded_rectangle([X(x0) * k, Y(y0) * k, X(x1) * k, Y(y1) * k],
                            radius=L(r) * k, fill=255)

    # Cork: slightly tapered, with a rounded cap; then the body.
    ck = half - 40
    d.polygon([(X(cx - ck) * k, Y(top + 24) * k), (X(cx + ck) * k, Y(top + 24) * k),
               (X(cx + ck - 12) * k, Y(top + 150) * k), (X(cx - ck + 12) * k, Y(top + 150) * k)],
              fill=255)
    box(cx - ck - 4, top, cx + ck + 4, top + 52, 24)
    box(cx - half, top + 140, cx + half, bottom, 56)

    # The window: a tall rounded opening onto the pellets.
    window = Image.new('L', (S, S), 0)
    x0, x1, y0, y1 = cx - half + 50, cx + half - 50, 360, 884
    ImageDraw.Draw(window).rounded_rectangle(
        [X(x0) * k, Y(y0) * k, X(x1) * k, Y(y1) * k], radius=L((x1 - x0) / 2) * k, fill=255)

    alpha = np.clip(np.asarray(vial, float) - np.asarray(window, float), 0, 255)[..., None] / 255
    win = np.asarray(window, float)[..., None] / 255
    y, x = np.mgrid[0:S, 0:S] / (2 * S - 2)
    t = (x + y)[..., None]
    ground = np.array(GROUND_LIGHT, float) * (1 - t) + np.array(GROUND_DARK, float) * t
    # A soft shadow under the vial, lifting it off the ground.
    body = np.clip(alpha + win, 0, 1)
    shadow = Image.fromarray((body[..., 0] * 255).astype(np.uint8)).filter(
        ImageFilter.GaussianBlur(L(40) * k))
    shadow = np.roll(np.asarray(shadow, float)[..., None] / 255, int(L(24) * k), axis=0)
    ground = ground * (1 - .45 * shadow)
    # Glass: a soft band of light down the left of the body.
    xx = np.mgrid[0:S, 0:S][1] / S
    band = np.exp(-((xx - X(.385 * 1024) / 1024) / (.03 * SCALE)) ** 2)[..., None] * .35
    gold = foil()
    img = ground * (1 - alpha) + (gold * (1 - band) + 255 * band) * alpha
    img = img * (1 - win) + np.array([26, 24, 22], float) * win  # dark glass

    # Three pellets, lit from the upper left, each with a glint.
    yy, xx = np.mgrid[0:S, 0:S]
    r = 76
    for px, py in [(cx - 52, 790), (cx + 56, 718), (cx - 30, 594)]:
        dx, dy = xx - X(px) * k, yy - Y(py) * k
        rr = L(r) * k
        inside = (np.hypot(dx, dy) <= rr)[..., None]
        light = np.clip(1 - np.hypot(dx + rr * .4, dy + rr * .45) / (rr * 1.7), 0, 1)
        glint = (np.hypot(dx + rr * .38, dy + rr * .42) < rr * .16)[..., None] * 90
        img = np.where(inside, np.clip(gold * (.45 + .65 * light)[..., None] + glint, 0, 255), img)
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
