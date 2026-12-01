"""Draws the DAYBURN app icon: a mini day ring.

A neon arc of slanted bars (teal -> electric blue -> magenta) on a near-black disc,
with a dim stretch for the night and a white needle where "now" is - the same idea as
the watch face's day ring. Drawn big, then shrunk smoothly so the edges stay clean.

Writes:
  resources/drawables/launcher_icon.png        60 x 60  (app-list icon, most watches)
  resources-icon70/drawables/launcher_icon.png 70 x 70  (Venu 2 / 2 Plus, D2 Air X10)
  store-assets/icon_500.png              500 x 500 (for the Connect IQ Store listing)

Run from the project folder:   python3 tools/make_icon.py
"""
import math
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")

BG = (5, 6, 10)
TEAL = (0x19, 0xF5, 0xC2)
BLUE = (0x2B, 0x8C, 0xFF)
MAGENTA = (0xFF, 0x2B, 0xD6)
NIGHT = (0x1B, 0x21, 0x50)
PASSED = (0x2A, 0x10, 0x30)
WHITE = (0xF2, 0xF7, 0xFF)


def mix(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def gradient(t):
    return mix(TEAL, BLUE, t * 2) if t < 0.5 else mix(BLUE, MAGENTA, (t - 0.5) * 2)


def draw(size):
    S = size * 4  # draw at 4x, then shrink
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = S / 2
    d.ellipse([0, 0, S - 1, S - 1], fill=BG + (255,))

    bars = 40
    r_out, r_in = S * 0.46, S * 0.33
    # Layout on the 24-hour ring (noon at top): night from 9 o'clock-ish round the
    # bottom, waking hours over the top, "now" a little past the top.
    wake, bed, now = 0.70, 0.40, 0.08  # fractions of the circle, clockwise from 12
    for i in range(bars):
        f = (i + 0.5) / bars
        awake_len = (bed - wake) % 1.0
        into = (f - wake) % 1.0
        if into < awake_len:
            ahead = (f - now) % 1.0 < (bed - now) % 1.0
            color = gradient(into / awake_len) if ahead else PASSED
        else:
            color = NIGHT
        a = math.radians(90 - f * 360)
        a2 = math.radians(90 - f * 360 - 3)
        d.line([(c + r_in * math.cos(a), c - r_in * math.sin(a)),
                (c + r_out * math.cos(a2), c - r_out * math.sin(a2))],
               fill=color + (255,), width=max(2, round(S * 0.035)))

    # The needle ("now").
    a = math.radians(90 - now * 360)
    d.line([(c + S * 0.27 * math.cos(a), c - S * 0.27 * math.sin(a)),
            (c + r_out * math.cos(a), c - r_out * math.sin(a))],
           fill=WHITE + (255,), width=max(3, round(S * 0.045)))

    # A small magenta/cyan "split" bar in the middle, echoing the face's glitch edges.
    bw, bh = S * 0.30, S * 0.06
    d.rectangle([c - bw / 2 + S * 0.012, c - bh / 2, c + bw / 2 + S * 0.012, c + bh / 2], fill=MAGENTA + (255,))
    d.rectangle([c - bw / 2, c - bh / 2, c + bw / 2, c + bh / 2], fill=(0x22, 0xE6, 0xFF, 255))
    return img.resize((size, size), Image.LANCZOS)


if __name__ == "__main__":
    out1 = os.path.join(ROOT, "resources", "drawables", "launcher_icon.png")
    draw(60).save(out1)
    os.makedirs(os.path.join(ROOT, "resources-icon70", "drawables"), exist_ok=True)
    draw(70).save(os.path.join(ROOT, "resources-icon70", "drawables", "launcher_icon.png"))
    os.makedirs(os.path.join(ROOT, "store-assets"), exist_ok=True)
    out2 = os.path.join(ROOT, "store-assets", "icon_500.png")
    draw(500).save(out2)
    print("wrote", out1, "and", out2)
