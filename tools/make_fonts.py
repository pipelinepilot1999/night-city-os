"""Turns the downloaded TrueType fonts into the bitmap fonts the watch needs.

The watch can't scale custom fonts, so each size we use becomes its own pair of files:
  <name>.fnt  - a text list saying where each character sits in the picture
  <name>.png  - one grayscale picture holding every character, white on black
Only the characters the face actually shows are included, to save memory.

Run from the project folder:   python3 tools/make_fonts.py
Needs Pillow (a Python image library).
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "fonts-src")
OUT = os.path.join(HERE, "..", "resources", "fonts")

DIGITS = "0123456789:"
TEXT = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:%/,.-+ "

# name, source file, weight (for the variable time font), pixel size, characters,
# and how much to squeeze each character sideways (1.0 = not at all).
# The output names avoid the original font names, as the fonts' licence asks for
# when a font has been changed (here: cut down to a few characters).
FONTS = [
    # Orbitron's digits are wider than they are tall; the time is squeezed to 64.5% so
    # 101 px tall digits still fit inside the ring (tall, condensed look).
    ("neon_time",  "Orbitron.ttf",      700, 140, DIGITS, 0.645), # big raised-wrist time (tall)
    ("neon_aod",   "Orbitron.ttf",      400, 62,  DIGITS, 0.82),  # thin always-on time
    ("term_small", "ShareTechMono.ttf", None, 20, TEXT,   1.0),   # header, steps, always-on battery
    ("term_med",   "ShareTechMono.ttf", None, 22, TEXT,   1.0),   # date
    ("neon_mid",   "Orbitron.ttf",      700, 42,  "0123456789:HM+ ", 0.82),  # "6H 40M" bedtime readout
]

PAD = 2  # empty pixels around every character so they don't bleed into each other


def build(name, src, weight, size, chars, xscale):
    font = ImageFont.truetype(os.path.join(SRC, src), size)
    if weight is not None:
        font.set_variation_by_axes([weight])
    ascent, descent = font.getmetrics()
    line_height = ascent + descent

    # Measure each character.
    glyphs = []
    for ch in chars:
        left, top, right, bottom = font.getbbox(ch)
        full_w, h = max(right - left, 0), max(bottom - top, 0)
        w = round(full_w * xscale)
        advance = round(font.getlength(ch) * xscale)
        glyphs.append((ch, left, top, w, h, advance, full_w))

    # Pack them left to right in rows inside a square-ish picture.
    sheet_w = 256
    while True:
        x = y = row_h = 0
        spots = []
        for ch, left, top, w, h, adv, full_w in glyphs:
            if x + w + PAD * 2 > sheet_w:
                x, y, row_h = 0, y + row_h, 0
            spots.append((x + PAD, y + PAD))
            x += w + PAD * 2
            row_h = max(row_h, h + PAD * 2)
        sheet_h = y + row_h
        if sheet_h <= sheet_w:
            break
        sheet_w *= 2
    sheet_h = max(sheet_h, 1)

    img = Image.new("L", (sheet_w, sheet_h), 0)
    draw = ImageDraw.Draw(img)
    lines = []
    for (ch, left, top, w, h, adv, full_w), (sx, sy) in zip(glyphs, spots):
        if w and h:
            # Draw the character at full width, squeeze it, then paste it in.
            one = Image.new("L", (full_w, h), 0)
            ImageDraw.Draw(one).text((-left, -top), ch, font=font, fill=255)
            if w != full_w:
                one = one.resize((w, h), Image.LANCZOS)
            img.paste(one, (sx, sy))
        lines.append(
            f"char id={ord(ch)} x={sx} y={sy} width={w} height={h} "
            f"xoffset={round(left * xscale)} yoffset={top} xadvance={adv} page=0 chnl=15"
        )

    os.makedirs(OUT, exist_ok=True)
    img.save(os.path.join(OUT, f"{name}.png"))
    with open(os.path.join(OUT, f"{name}.fnt"), "w") as f:
        f.write(f'info face="{name}" size={size} bold=0 italic=0 charset="" unicode=1 '
                f"stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=1,1 outline=0\n")
        f.write(f"common lineHeight={line_height} base={ascent} scaleW={sheet_w} scaleH={sheet_h} "
                f"pages=1 packed=0 alphaChnl=1 redChnl=0 greenChnl=0 blueChnl=0\n")
        f.write(f'page id=0 file="{name}.png"\n')
        f.write(f"chars count={len(lines)}\n")
        f.write("\n".join(lines) + "\n")
    digit_h = font.getbbox("0")[3] - font.getbbox("0")[1]
    time_w = round(font.getlength("08:08") * xscale)
    print(f"{name:11s} {sheet_w}x{sheet_h} px picture, {len(chars)} chars, "
          f"digits {digit_h} px tall, '08:08' is {time_w} px wide")


if __name__ == "__main__":
    for spec in FONTS:
        build(*spec)
    sys.exit(0)
