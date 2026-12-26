"""Draws the bundled demo covers in ARIA's black and white.

Demo mode, the onboarding welcome wall and the screen audit all use these
12 covers (assets/artwork/<id>.png, one per demo song). Each is a full-bleed
480 px square with one geometric motif in ink, paper and three neutral
greys, after the logo's ring-and-stem shapes. There is no text in the image
(the UI prints titles) and no rounded corners (`Art` clips). Run from the
repo root:

    python tool/demo_covers.py

Needs Pillow.
"""

import math
import os
from pathlib import Path

from PIL import Image, ImageDraw

INK = (8, 8, 8)
PAPER = (245, 245, 245)
GREY_DARK = (46, 46, 46)
GREY = (138, 138, 138)
GREY_LIGHT = (214, 214, 214)

SIZE = 480
SUPERSAMPLE = 4
S = SIZE * SUPERSAMPLE  # drawing artboard


def px(value):
    """A length on the 480 px design grid, on the supersampled artboard."""
    return round(value * SUPERSAMPLE)


def circle(draw, cx, cy, r, fill=None, outline=None, width=0):
    draw.ellipse(
        (px(cx - r), px(cy - r), px(cx + r), px(cy + r)),
        fill=fill,
        outline=outline,
        width=px(width) if width else 0,
    )


def stem(draw, left, top, right, bottom, fill):
    """A bar with fully rounded ends, like the logo's stem."""
    radius = px((right - left) / 2)
    draw.rounded_rectangle((px(left), px(top), px(right), px(bottom)), radius, fill=fill)


def afterimage(draw):
    # A ring and its fading echoes.
    for offset, colour in ((96, GREY_DARK), (48, GREY), (0, PAPER)):
        circle(draw, 210 + offset, 240, 110, outline=colour, width=34)


def blue_hours(draw):
    for i, r in enumerate(range(210, 0, -30)):
        circle(draw, 240, 240, r, fill=GREY_LIGHT if i % 2 == 0 else PAPER)
    circle(draw, 240, 240, 22, fill=INK)


def distant(draw):
    draw.rectangle((0, px(318), S, px(322)), fill=GREY)
    circle(draw, 300, 300, 18, fill=PAPER)
    for i, x in enumerate(range(60, 420, 40)):
        draw.rectangle((px(x), px(342 + i * 6), px(x + 20), px(346 + i * 6)), fill=GREY_DARK)


def ember_lines(draw):
    width = 34
    for i, start in enumerate(range(-480, 480, 68)):
        colour = INK if i % 3 else GREY
        draw.polygon(
            [
                (px(start), S),
                (px(start + width), S),
                (px(start + width + 480), 0),
                (px(start + 480), 0),
            ],
            fill=colour,
        )
    circle(draw, 240, 240, 92, fill=PAPER)
    circle(draw, 240, 240, 52, fill=INK)


def glass_tides(draw):
    for row in range(7):
        y0 = 96 + row * 48
        colour = PAPER if row % 2 == 0 else GREY
        points = [
            (px(x), px(y0 + 16 * math.sin((x / 480) * math.tau * 2 + row * 0.6)))
            for x in range(-10, 491, 4)
        ]
        draw.line(points, fill=colour, width=px(10), joint="curve")


def high(draw):
    heights = (120, 220, 300, 180, 340, 260, 140)
    for i, h in enumerate(heights):
        left = 66 + i * 52
        stem(draw, left, 400 - h, left + 30, 400, INK if i != 4 else GREY_DARK)


def lunar_field(draw):
    for x in range(40, 480, 48):
        for y in range(40, 480, 48):
            circle(draw, x, y, 2.5, fill=GREY_DARK)
    circle(draw, 240, 240, 150, fill=PAPER)
    circle(draw, 300, 200, 140, fill=INK)


def paper(draw):
    draw.polygon([(0, 0), (S, 0), (0, S)], fill=GREY_LIGHT)
    draw.polygon([(px(120), px(120)), (px(360), px(120)), (px(120), px(360))], fill=INK)
    draw.polygon([(px(360), px(120)), (px(360), px(360)), (px(120), px(360))], fill=GREY)


def quiet(draw):
    stem(draw, 120, 236, 360, 244, INK)
    circle(draw, 240, 160, 6, fill=GREY)


def salt(draw):
    for i, x in enumerate(range(48, 480, 32)):
        for j, y in enumerate(range(48, 480, 32)):
            distance = math.hypot(x - 240, y - 240)
            r = max(1.5, 9 - distance / 26)
            circle(draw, x, y, r, fill=INK if (i + j) % 5 else GREY)


def slow(draw):
    for i, r in enumerate(range(220, 40, -36)):
        colour = PAPER if i % 2 == 0 else GREY
        draw.arc(
            (px(240 - r), px(380 - r), px(240 + r), px(380 + r)),
            180,
            360,
            fill=colour,
            width=px(18),
        )
    draw.rectangle((0, px(380), S, S), fill=INK)


def soft(draw):
    circle(draw, 330, 330, 260, fill=GREY_LIGHT)
    circle(draw, 330, 330, 170, fill=PAPER)
    circle(draw, 120, 120, 40, fill=INK)


# id: (background, motif). Light and dark grounds alternate so a wall of
# them reads in both themes.
COVERS = {
    "after": (INK, afterimage),
    "blue": (PAPER, blue_hours),
    "distant": (INK, distant),
    "ember": (PAPER, ember_lines),
    "glass": (INK, glass_tides),
    "high": (GREY_LIGHT, high),
    "lunar": (INK, lunar_field),
    "paper": (PAPER, paper),
    "quiet": (PAPER, quiet),
    "salt": (GREY_LIGHT, salt),
    "slow": (INK, slow),
    "soft": (GREY_DARK, soft),
}


def write(image, path):
    """Saves through a temporary file: Windows sometimes refuses to rewrite
    an existing file in place."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_name(path.name + ".tmp")
    image.save(temp, format="PNG", optimize=True)
    os.replace(temp, path)


def main():
    for name, (background, motif) in COVERS.items():
        image = Image.new("RGB", (S, S), background)
        motif(ImageDraw.Draw(image))
        write(image.resize((SIZE, SIZE), Image.LANCZOS), f"assets/artwork/{name}.png")
    print(f"Wrote {len(COVERS)} covers to assets/artwork")


if __name__ == "__main__":
    main()
