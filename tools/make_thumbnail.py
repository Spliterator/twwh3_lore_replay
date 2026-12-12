"""Draw the launcher thumbnail (256x256 PNG) to assets/lore_replay.png: an open tome under a replay arrow.

usage: make_thumbnail.py
"""

import math
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
OUT = os.path.join(ROOT, "assets", "lore_replay.png")
S = 4  # supersample
W = 256 * S
GOLD = (222, 178, 92)
GOLD_DARK = (110, 76, 30)
PAGE = (236, 218, 176)
PAGE_SHADE = (198, 172, 122)
INK = (120, 88, 50)
BG = (12, 16, 26)

Point = tuple[float, float]


def font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for name in ("georgiab.ttf", "timesbd.ttf", "arialbd.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def bezier(p0: Point, p1: Point, p2: Point, n: int = 40) -> list[Point]:
    """Quadratic Bezier curve as a point list."""
    pts = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        pts.append(
            (
                u * u * p0[0] + 2 * u * t * p1[0] + t * t * p2[0],
                u * u * p0[1] + 2 * u * t * p1[1] + t * t * p2[1],
            )
        )
    return pts


def page(d: ImageDraw.ImageDraw, spine_x: float, side: int, top: float, bottom: float) -> None:
    """One page of the open book; side is -1 (left) or +1 (right)."""
    w = 74 * S
    sag = 14 * S
    outer = spine_x + side * w
    top_edge = bezier((spine_x, top + sag), (spine_x + side * w * 0.45, top - sag), (outer, top))
    bottom_edge = bezier(
        (outer, bottom), (spine_x + side * w * 0.45, bottom - sag * 1.6), (spine_x, bottom + sag)
    )
    poly = top_edge + bottom_edge
    # cover peeking out under the page
    cover = [(x + side * 5 * S, y + 6 * S) for x, y in poly]
    d.polygon(cover, fill=(92, 30, 24))
    d.polygon(poly, fill=PAGE)
    # shading near the spine
    shade = bezier(
        (spine_x, top + sag),
        (spine_x + side * 8 * S, top + sag * 0.6),
        (spine_x + side * 14 * S, top + sag * 0.3),
    )
    shade += bezier(
        (spine_x + side * 14 * S, bottom + sag * 0.3),
        (spine_x + side * 8 * S, bottom + sag * 0.6),
        (spine_x, bottom + sag),
    )
    d.polygon(shade, fill=PAGE_SHADE)
    # lines of text, following the page curve
    for i in range(6):
        f = (i + 1.3) / 7.6
        y0 = top + (bottom - top) * f
        line = bezier(
            (spine_x + side * 20 * S, y0 + sag * 0.7),
            (spine_x + side * w * 0.5, y0 - sag * 0.9),
            (outer - side * 12 * S, y0 - 1 * S),
            20,
        )
        if i == 5:  # short last line
            line = line[:12]
        d.line(line, fill=INK, width=3 * S)


def arrow_arc(
    d: ImageDraw.ImageDraw, cx: float, cy: float, r: float, start: float, end: float
) -> None:
    """Clockwise arc (PIL angles, y down) from start to end, with an arrowhead at end."""
    d.arc((cx - r, cy - r, cx + r, cy + r), start, end, fill=GOLD, width=13 * S)
    a = math.radians(end)
    tip = (cx + r * math.cos(a), cy + r * math.sin(a))
    fwd = (-math.sin(a), math.cos(a))  # clockwise direction of travel
    out = (math.cos(a), math.sin(a))
    length, half = 30 * S, 22 * S
    apex = (tip[0] + length * fwd[0], tip[1] + length * fwd[1])
    b1 = (tip[0] + half * out[0], tip[1] + half * out[1])
    b2 = (tip[0] - half * out[0], tip[1] - half * out[1])
    d.polygon([apex, b1, b2], fill=GOLD)


def main() -> None:
    img = Image.new("RGB", (W, W), BG)
    d = ImageDraw.Draw(img)
    # warm candle-light glow behind the book
    for i in range(60, 0, -1):
        r = W * 0.7 * i / 60
        c = 1 - i / 60
        d.ellipse(
            (W / 2 - r, W * 0.5 - r, W / 2 + r, W * 0.5 + r),
            fill=(int(12 + 70 * c), int(16 + 42 * c), int(26 + 6 * c)),
        )
    d.rounded_rectangle(
        (6 * S, 6 * S, W - 6 * S, W - 6 * S), radius=24 * S, outline=GOLD_DARK, width=6 * S
    )

    # replay arrow: a circle around the book with a gap at the top, head pointing into it
    cx, cy, r = W / 2, W * 0.465, 80 * S
    arrow_arc(d, cx, cy, r, 305, 590)

    spine = W / 2
    top, bottom = W * 0.37, W * 0.62
    page(d, spine, -1, top, bottom)
    page(d, spine, 1, top, bottom)
    d.line([(spine, top + 14 * S), (spine, bottom + 14 * S)], fill=GOLD_DARK, width=3 * S)

    d.text((cx, W * 0.885), "LORE", font=font(30 * S), fill=GOLD, anchor="mm")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.resize((256, 256), Image.Resampling.LANCZOS).save(OUT)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
