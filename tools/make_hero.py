"""Draws the 1440x720 store banner (Hero Image): name, tagline and two screenshots.

Run from the project folder:   python3 tools/make_hero.py
Writes store-assets/hero_1440x720.png
"""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
A = os.path.join(ROOT, "store-assets")
W, H = 1440, 720
img = Image.new("RGB", (W, H), (5, 6, 10))
d = ImageDraw.Draw(img)
for y in range(0, H, 4):                      # faint scanlines
    d.line([(0, y), (W, y)], fill=(13, 14, 22))
# skyline along the bottom with a neon roofline
import random
rnd = random.Random(265)
x, pts = 0, []
while x < W:
    w = rnd.randint(30, 90); top = H - rnd.randint(40, 150)
    pts += [(x, top), (x + w, top)]; x += w
poly = [(0, H)] + pts + [(W, H)]
d.polygon(poly, fill=(42, 15, 51))
d.line([(px + 3, py) for px, py in pts], fill=(255, 43, 214), width=3)
d.line(pts, fill=(34, 230, 255), width=3)
# two round screenshots on the right
for i, (name, cx) in enumerate([("screenshot_1_morning.png", 1000), ("screenshot_2_evening.png", 1290)]):
    s = Image.open(os.path.join(A, name)).convert("RGB").resize((300, 300), Image.LANCZOS)
    m = Image.new("L", (300, 300), 0); ImageDraw.Draw(m).ellipse([0, 0, 299, 299], fill=255)
    img.paste(s, (cx - 150, 190 if i == 0 else 230), m)
# title + tagline
title = ImageFont.truetype(os.path.join(ROOT, "fonts-src", "Orbitron.ttf"), 120)
title.set_variation_by_axes([800])
mono = ImageFont.truetype(os.path.join(ROOT, "fonts-src", "ShareTechMono.ttf"), 40)
d.text((86, 216), "DAYBURN", font=title, fill=(255, 43, 214))
d.text((80, 210), "DAYBURN", font=title, fill=(34, 230, 255))
d.text((84, 370), "Your waking hours, as a neon dial.", font=mono, fill=(201, 211, 230))
d.text((84, 425), "BED IN 6H 40M", font=mono, fill=(255, 43, 214))
img.save(os.path.join(A, "hero_1440x720.png"), optimize=True)
print("wrote", os.path.join(A, "hero_1440x720.png"), img.size)
