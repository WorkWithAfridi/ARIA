"""Draws ARIA social media posts (1080x1350, 4:5, rendered at 2x).

Minimal and monochrome like the README cover: Obsidian ink, Ivory paper,
the monogram in sound rings, Manrope headlines, Inter copy, the
SpaceGrotesk wordmark, and app screenshots in grayscale. Run from the
repo root:

    python tool/social_posts.py

Writes docs/assets/social/aria-0N-*.png. Needs Pillow
(`uv run --no-project --with pillow python tool/social_posts.py`).

Sources: docs/screenshots/ios (posts 2-4), macos, tv (Google TV emulator,
release TV build), android (Pixel emulator, release build) and the notch
renders in docs/screenshots/macos/notch-*.png.
"""

import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps

sys.path.insert(0, str(Path(__file__).resolve().parent))
from brand_icons import INK, PAPER, STEM, write  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "docs/assets/social"
SHOTS = ROOT / "docs/screenshots"

W, H = 1080, 1350  # logical canvas
SS = 4  # draw at 4x, save at 2x
U = SS

MUTED = (163, 163, 163)
FAINT = (110, 110, 110)
LINE = (46, 46, 46)
BEZEL = (28, 28, 28)


def px(v):
    return int(round(v * U))


def face(name, size, axes):
    f = ImageFont.truetype(str(ROOT / "assets/fonts" / name), px(size))
    f.set_variation_by_axes(axes)
    return f


def manrope(size, weight=700):
    return face("ManropeVariable.ttf", size, [weight])


def inter(size, weight=400):
    return face("InterVariable.ttf", size, [min(max(size, 14), 32), weight])


def grotesk(size, weight=600):
    return face("SpaceGrotesk-Variable.ttf", size, [weight])


class Post:
    def __init__(self):
        self.image = Image.new("RGB", (px(W), px(H)), INK)
        self.pen = ImageDraw.Draw(self.image, "RGBA")

    # Text ------------------------------------------------------------------

    def width(self, text, font, tracking=0.0):
        return self.pen.textlength(text, font=font) + tracking * font.size * (len(text) - 1)

    def text(self, xy, text, font, fill=PAPER, tracking=0.0, align="left"):
        x, y = px(xy[0]), px(xy[1])
        w = self.width(text, font, tracking)
        if align == "center":
            x -= w / 2
        elif align == "right":
            x -= w
        for char in text:
            self.pen.text((x, y), char, font=font, fill=fill, anchor="ls")
            x += self.pen.textlength(char, font=font) + tracking * font.size
        return w / U

    def label(self, xy, text, fill=FAINT, align="left"):
        return self.text(xy, text, inter(14, 600), fill, tracking=.16, align=align)

    # Brand -----------------------------------------------------------------

    def rings(self, cx, cy, radii, start=46, step=7, floor=10):
        layer = Image.new("RGBA", self.image.size, (0, 0, 0, 0))
        pen = ImageDraw.Draw(layer)
        for i, r in enumerate(radii):
            a = max(floor, start - i * step)
            pen.ellipse((px(cx - r), px(cy - r), px(cx + r), px(cy + r)),
                        outline=PAPER + (a,), width=px(1.5))
        self.image.paste(layer, (0, 0), layer)

    def mark(self, cx, cy, ring_radius, fg=PAPER, bg=INK):
        k = ring_radius / 176
        outer, inner = (176 + 40) * k, (176 - 40) * k
        p = self.pen
        p.ellipse((px(cx - outer), px(cy - outer), px(cx + outer), px(cy + outer)), fill=fg)
        p.ellipse((px(cx - inner), px(cy - inner), px(cx + inner), px(cy + inner)), fill=bg)
        l, t, r, b = [(v - 512) * k for v in STEM]
        p.rounded_rectangle((px(cx + l), px(cy + t), px(cx + r), px(cy + b)),
                            radius=px((r - l) / 2), fill=fg)

    def lockup(self, x, y, size=30):
        """Small mark + wordmark, top-left signature. [y] is the baseline."""
        rr = size * .42
        self.mark(x + rr * 1.25, y - size * .36, rr)
        self.text((x + rr * 3.2, y), "ARIA", grotesk(size), tracking=.14)

    def chips(self, y, items, x=None, center=None, size=15):
        f = inter(size, 500)
        widths = [self.width(t, f) / U + 30 for t in items]
        total = sum(widths) + 10 * (len(items) - 1)
        cx = center - total / 2 if center is not None else x
        for t, w in zip(items, widths):
            self.pen.rounded_rectangle((px(cx), px(y), px(cx + w), px(y + 36)), radius=px(18),
                                       fill=INK, outline=(58, 58, 58), width=px(1))
            self.pen.text((px(cx + 15), px(y + 18)), t, font=f, fill=PAPER, anchor="lm")
            cx += w + 10

    # Screens ---------------------------------------------------------------

    def place(self, shot, box, radius, frame=0, frame_color=BEZEL, outline=LINE):
        """Pastes [shot] scaled to fill [box] with rounded corners and an
        optional bezel; anything outside the canvas is cropped."""
        x0, y0, x1, y1 = box
        if frame:
            self.pen.rounded_rectangle((px(x0 - frame), px(y0 - frame), px(x1 + frame), px(y1 + frame)),
                                       radius=px(radius + frame), fill=frame_color,
                                       outline=outline, width=px(1.5))
        w, h = px(x1 - x0), px(y1 - y0)
        img = ImageOps.fit(shot, (w, h), Image.LANCZOS, centering=(.5, 0))
        mask = Image.new("L", (w, h), 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, w - 1, h - 1), radius=px(radius), fill=255)
        self.image.paste(img, (px(x0), px(y0)), mask)

    def overlay(self, img, x, y, width):
        """Pastes an RGBA image [width] wide at (x, y), alpha kept."""
        h = width * img.height / img.width
        scaled = img.resize((px(width), px(h)), Image.LANCZOS)
        self.image.paste(scaled, (px(x), px(y)), scaled)
        return h

    def tv(self, shot, x, y, width, stand=True):
        """A flat-panel TV: thin bezel, 16:9 picture, a small foot."""
        height = width * 9 / 16
        self.place(shot, (x, y, x + width, y + height), radius=width * .008,
                   frame=width * .012)
        if stand:
            cx, foot = x + width / 2, y + height + width * .012
            self.pen.rounded_rectangle((px(cx - width * .03), px(foot), px(cx + width * .03),
                                        px(foot + width * .035)), radius=0, fill=BEZEL)
            self.pen.rounded_rectangle((px(cx - width * .16), px(foot + width * .035),
                                        px(cx + width * .16), px(foot + width * .045)),
                                       radius=px(width * .005), fill=BEZEL, outline=LINE, width=px(1))
        return height

    def phone(self, shot, x, y, width):
        height = width * 2000 / 920 * (1850 / 2000)
        self.place(shot, (x, y, x + width, y + height), radius=width * .1, frame=width * .028)

    def save(self, name):
        OUT.mkdir(parents=True, exist_ok=True)
        out = self.image.resize((W * 2, H * 2), Image.LANCZOS)
        write(out, OUT / name, optimize=True)
        print("wrote", OUT / name)


def gray(img):
    g = ImageOps.grayscale(img.convert("RGB"))
    return ImageOps.autocontrast(g, cutoff=.5).convert("RGB")


def ios(name):
    """An iPhone screenshot without the status bar, in grayscale. Home still
    carries the old name in its header; paint ARIA over it."""
    img = Image.open(SHOTS / "ios" / f"{name}.jpg").convert("RGB")
    if name == "home":
        pen = ImageDraw.Draw(img)
        pen.rectangle((700, 180, 920, 240), fill=INK)
        f = ImageFont.truetype(str(ROOT / "assets/fonts/SpaceGrotesk-Variable.ttf"), 34)
        f.set_variation_by_axes([600])
        x = 882
        for ch in reversed("ARIA"):
            x -= pen.textlength(ch, font=f)
            pen.text((x, 222), ch, font=f, fill=PAPER, anchor="ls")
            x -= 34 * .14
    return gray(img.crop((0, 150, 920, 2000)))


def desktop(platform, name):
    return gray(Image.open(SHOTS / platform / f"{name}.png"))


def android(name):
    """An Android phone screenshot without the status bar, in grayscale."""
    img = Image.open(SHOTS / "android" / f"{name}.png").convert("RGB")
    w, h = img.size
    top = round(h * .05)
    return gray(img.crop((0, top, w, h)))


def notch(name):
    """A notch render (transparent PNG from ARIA_NOTCH_SNAPSHOT) in grayscale,
    alpha kept."""
    img = Image.open(SHOTS / "macos" / f"notch-{name}.png").convert("RGBA")
    out = gray(img)
    out.putalpha(img.split()[-1])
    return out


# Posts ----------------------------------------------------------------------


def meet():
    p = Post()
    cx, cy = W / 2, 520
    p.rings(cx, cy, (230, 300, 380, 470, 570, 680, 800), start=52, step=6)
    p.mark(cx, cy, 150)
    p.label((W / 2, 112), "OPEN-SOURCE MUSIC PLAYER", align="center")
    p.text((W / 2 + 10, 1000), "ARIA", grotesk(150), tracking=.14, align="center")
    p.text((W / 2, 1082), "Music that settles in.", inter(34, 500), align="center")
    p.text((W / 2, 1128), "Free. No account, no ads, no tracking.", inter(22), MUTED, align="center")
    p.chips(1196, ["Android", "Windows", "macOS", "iOS"], center=W / 2)
    p.save("aria-01-meet.png")


def any_song():
    p = Post()
    p.lockup(80, 108)
    p.label((W - 80, 104), "STREAM", align="right")
    p.text((80, 236), "Almost any song.", manrope(74, 700))
    p.text((80, 322), "No account.", manrope(74, 700), FAINT)
    p.text((80, 384), "Open it, pick a few artists you love and press play.", inter(24), MUTED)
    p.rings(W / 2, 1050, (360, 460, 570, 690), start=30, step=6)
    side, mid = 330, 380
    p.phone(ios("home"), 40, 610, side)
    p.phone(ios("explore"), W - 40 - side, 610, side)
    p.phone(ios("player"), (W - mid) / 2, 500, mid)
    p.save("aria-02-any-song.png")


def learns():
    p = Post()
    p.lockup(80, 108)
    p.label((W - 80, 104), "TASTE ENGINE", align="right")
    p.text((80, 236), "It learns you.", manrope(74, 700))
    p.text((80, 322), "On your device.", manrope(74, 700), FAINT)
    p.rings(820, 900, (300, 390, 490, 600), start=30, step=6)
    p.phone(ios("explore"), 590, 470, 450)
    rows = [
        ("Learns as you listen", "Plays, skips and likes shape\nyour Home, mixes and radio."),
        ("Endless autoplay", "When the queue ends, the\nmusic keeps going your way."),
        ("Swipe to discover", "Explore new songs in a\nfeed of short previews."),
        ("Stays yours", "Your taste never leaves\nyour device. No server."),
    ]
    y = 500
    for title, body in rows:
        p.pen.line((px(80), px(y - 44), px(520), px(y - 44)), fill=LINE, width=px(1.5))
        p.text((80, y), title, manrope(28, 700))
        for i, line in enumerate(body.split("\n")):
            p.text((80, y + 38 + i * 30), line, inter(20), MUTED)
        y += 190
    p.save("aria-03-learns.png")


def everywhere():
    p = Post()
    p.lockup(80, 108)
    p.label((W - 80, 104), "EVERY PLATFORM", align="right")
    p.text((80, 236), "Everywhere", manrope(74, 700))
    p.text((80, 322), "you listen.", manrope(74, 700), FAINT)
    p.chips(372, ["Android", "Windows", "macOS", "iOS"], x=80)
    mac = desktop("macos", "home")
    p.place(mac, (200, 480, 200 + 1040, 480 + 650), radius=16, frame=1, frame_color=LINE, outline=LINE)
    p.phone(ios("library"), 64, 590, 262)
    p.text((80, 1262), "Free and open source.", manrope(30, 700))
    p.text((W - 80, 1262), "github.com/WorkWithAfridi/ARIA", inter(20, 500), MUTED, align="right")
    p.save("aria-04-everywhere.png")


def television():
    p = Post()
    p.lockup(80, 108)
    p.label((W - 80, 104), "ANDROID TV", align="right")
    p.text((80, 236), "Now on your TV.", manrope(74, 700))
    p.text((80, 322), "Built for the remote.", manrope(74, 700), FAINT)
    p.text((80, 384), "Google TV and Android TV, one TV APK. Every screen moves with the D-pad.",
           inter(22), MUTED)
    p.rings(W / 2, 720, (420, 520, 630), start=26, step=6)
    p.tv(desktop("tv", "home"), 90, 450, W - 180, stand=False)
    small, gap = 290, 28
    x = (W - 3 * small - 2 * gap) / 2
    for name, caption in (("onboarding", "Pick what you love"), ("player", "Synced lyrics"),
                          ("explore", "Swipe with arrows")):
        p.tv(desktop("tv", name), x, 990, small, stand=False)
        p.text((x + small / 2, 990 + small * 9 / 16 + 38), caption, inter(18, 500), MUTED,
               align="center")
        x += small + gap
    p.text((80, 1290), "Free and open source.", manrope(30, 700))
    p.text((W - 80, 1290), "github.com/WorkWithAfridi/ARIA", inter(20, 500), MUTED, align="right")
    p.save("aria-05-tv.png")


def in_the_notch():
    p = Post()
    p.lockup(80, 108)
    p.label((W - 80, 104), "MACOS", align="right")
    p.text((80, 236), "Lives in", manrope(74, 700))
    p.text((80, 322), "your notch.", manrope(74, 700), FAINT)
    p.text((80, 384), "A player in the MacBook notch. Native, and it stays out of the way.",
           inter(22), MUTED)
    # The screen: ARIA's window, dimmed, under the notch.
    x0, y0, x1, y1 = 40, 470, W - 40, 1070
    p.place(desktop("macos", "home"), (x0, y0, x1, y1), radius=22, frame=10)
    p.pen.rectangle((px(x0), px(y0), px(x1), px(y1)), fill=INK + (185,))
    p.pen.rectangle((px(x0), px(y0), px(x1), px(y0 + 26)), fill=INK + (220,))
    p.overlay(notch("expanded"), (W - 860) / 2, y0, 860)
    # At rest: the compact notch.
    p.pen.line((px(80), px(1124), px(W - 80), px(1124)), fill=LINE, width=px(1.5))
    p.text((80, 1176), "At rest", manrope(26, 700))
    p.text((80, 1210), "Artwork and live level bars.", inter(19), MUTED)
    p.overlay(notch("compact"), 520, 1150, 480)
    p.text((80, 1290), "Click it for the full player.", manrope(30, 700))
    p.text((W - 80, 1290), "github.com/WorkWithAfridi/ARIA", inter(20, 500), MUTED, align="right")
    p.save("aria-06-notch.png")


def pocket():
    p = Post()
    p.lockup(80, 108)
    p.label((W - 80, 104), "ANDROID · IOS", align="right")
    p.text((80, 236), "In your pocket.", manrope(74, 700))
    p.text((80, 322), "Made for one hand.", manrope(74, 700), FAINT)
    p.text((80, 384), "Home, search, lyrics and a swipe feed. No account, no ads.", inter(24), MUTED)
    p.rings(W / 2, 1050, (360, 460, 570, 690), start=30, step=6)
    side, mid = 330, 380
    p.phone(android("home"), 40, 610, side)
    p.phone(android("explore"), W - 40 - side, 610, side)
    p.phone(android("player"), (W - mid) / 2, 500, mid)
    p.save("aria-07-mobile.png")


if __name__ == "__main__":
    meet()
    any_song()
    learns()
    everywhere()
    television()
    in_the_notch()
    pocket()
