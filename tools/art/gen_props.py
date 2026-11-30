"""Props: Sun Coin, loot block, brick (+ debris), Power Seed, seed shot, heart, spring,
checkpoint, goal flag + pole, spikes and the tutorial sign.

Writes
  assets/art/props/props.png    18x18 cells
  assets/art/props/debris.png   9x9 cells (brick_debris overrides texture + frame_size)
  assets/art/manifest/props.json
Run: tools/.venv/bin/python tools/art/gen_props.py
"""

from __future__ import annotations

import math
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

import pixel as px  # noqa: E402

T = 18


def _grid(c: px.Canvas, grid: str, x: int, y: int) -> None:
    for yy, row in enumerate(px._dedent_grid(grid)):
        for xx, ch in enumerate(row):
            if ch not in px.TRANSPARENT_KEYS:
                c.put(x + xx, y + yy, ch)


# ============================================================================ Sun Coin
COIN_R = 6.0


def _coin_face(back: bool, detail: bool = True) -> list[list[str | None]]:
    """12x12 design of the coin face as palette keys (None = outside)."""
    c = px.Canvas(12, 12)
    disc = px.ellipse_mask(12, 12, 6, 6, 6, 6)
    c.mask(disc, "Y")
    inner = px.ellipse_mask(12, 12, 6, 6, 4.3, 4.3)
    ring = disc & ~inner
    c.mask(ring, "f")
    c.mask(ring & px.ellipse_mask(12, 12, 5.2, 5.2, 6, 6), "z")
    c.mask(inner & ~px.ellipse_mask(12, 12, 6.4, 6.4, 3.4, 3.4), "Y")
    c.mask(inner & px.ellipse_mask(12, 12, 4.8, 4.8, 2.2, 2.2), "z")
    if detail and not back:  # tiny engraved sun face: two eyes and a smile
        c.put(4, 5, "f")
        c.put(7, 5, "f")
        c.put(4, 7, "f")
        c.hline(5, 6, 8, "f")
        c.put(7, 7, "f")
    elif detail:  # back: an engraved four-ray star
        c.vline(6, 3, 8, "f")
        c.hline(3, 8, 6, "f")
        c.put(6, 6, "z")
    out: list[list[str | None]] = []
    for y in range(12):
        out.append([c.get(x, y) for x in range(12)])
    return out


def draw_coin(angle_deg: float, glint: int = 0) -> Image.Image:
    """Coin turned `angle_deg` about its vertical axis. glint 0..2 = sparkle size."""
    c = px.Canvas(T, T)
    a = math.radians(angle_deg)
    cosv = math.cos(a)
    back = cosv < 0
    face = _coin_face(back, detail=abs(cosv) > 0.97)
    half_w = max(1.0, abs(cosv) * COIN_R)
    cx, cy = 9.0, 9.0
    # the light band moves across the face as the coin turns
    light_x = -0.55 + 0.9 * (((angle_deg % 180) / 180.0))
    for y in range(T):
        for x in range(T):
            dx = (x + 0.5 - cx) / half_w
            dy = (y + 0.5 - cy) / COIN_R
            if dx * dx + dy * dy > 1.0:
                continue
            fx = int(math.floor((dx * 6.0 * (1 if not back else -1)) + 6.0))
            fy = int(math.floor(dy * 6.0 + 6.0))
            k = face[min(11, max(0, fy))][min(11, max(0, fx))] or "Y"
            if abs(cosv) < 0.9 and abs(dx - light_x) < 0.22 and k in ("Y", "f"):
                k = "z"
            c.put(x, y, k)
    # coin thickness: a darker edge band on the trailing side when turned
    if abs(cosv) < 0.95:
        side = 1 if math.sin(a) >= 0 else -1
        for y in range(T):
            xs = [x for x in range(T) if c.get(x, y)]
            if not xs:
                continue
            edge_x = max(xs) + 1 if side > 0 else min(xs) - 1
            dy = (y + 0.5 - cy) / COIN_R
            if abs(dy) < 0.95:
                c.put(edge_x, y, "f" if abs(dy) < 0.6 else "u")
    if abs(cosv) < 0.2:  # edge-on: a 2 px bar with a lit top
        for y in range(3, 15):
            c.put(8, y, "Y")
            c.put(9, y, "f")
        c.put(8, 3, "z")
        c.put(8, 4, "z")
        c.put(9, 14, "u")
    img = px.outline(c.image(), selective=True)
    if glint:
        g = px.Canvas(T, T)
        gx, gy = 5, 4
        g.put(gx, gy, "Z")
        for d in range(1, glint + 1):
            k = "Z" if d == 1 else "z"
            g.put(gx + d, gy, k)
            g.put(gx - d, gy, k)
            g.put(gx, gy + d, k)
            g.put(gx, gy - d, k)
        px.paste(img, g.image(), (0, 0))
    return img


def coin_frames() -> list[Image.Image]:
    angles = [0, 40, 70, 90, 130, 180, 250, 310]
    glints = [2, 0, 0, 0, 0, 0, 0, 1]
    return [draw_coin(a, g) for a, g in zip(angles, glints)]


# ============================================================================ Loot block
def _stone_block(c: px.Canvas, chipped: bool = False) -> None:
    c.rect(0, 0, T, T, "m")
    # bevel: lit top/left, shadowed bottom/right
    c.hline(0, 17, 0, "G")
    c.vline(0, 0, 17, "G")
    c.hline(1, 16, 1, "g")
    c.vline(1, 1, 16, "g")
    c.hline(0, 17, 17, "K")
    c.vline(17, 0, 17, "K")
    c.hline(1, 16, 16, "n")
    c.vline(16, 1, 16, "n")
    c.put(0, 0, "W")
    c.put(1, 0, "W")
    c.put(0, 1, "W")
    # recessed carved panel
    c.rect(3, 3, 12, 12, "n")
    c.rect(4, 4, 11, 11, "m")
    c.hline(4, 14, 14, "g")
    c.vline(14, 4, 14, "g")
    # corner rivets
    for x, y in ((2, 2), (15, 2), (2, 15), (15, 15)):
        c.put(x, y, "G" if (x, y) == (2, 2) else "g")
    # stone texture clusters
    for x, y in ((6, 12), (7, 12), (12, 5), (12, 6), (10, 2), (11, 2)):
        c.put(x, y, "g")
    if chipped:
        for x, y in ((0, 0), (1, 0), (0, 1), (17, 17), (16, 17), (17, 16), (17, 0)):
            c.put(x, y, None)
        c.put(2, 0, "g")
        c.put(0, 2, "g")
        c.line(13, 0, 11, 3, "n")
        c.line(4, 17, 6, 14, "n")
        c.put(16, 16, "K")


SUN_RUNE = """
    .....rr....
    ...........
    ..r.....r..
    ....RRR....
    ...RCCCR...
    r..RCCCR..r
    r..RCCCR..r
    ....RRR....
    ..r.....r..
    ...........
    .....rr....
"""


def _sun_rune(c: px.Canvas, core: str, ring: str, rays: str, halo: str | None) -> None:
    """A circle with short rays, carved into the panel (never a question mark)."""
    rows = px._dedent_grid(SUN_RUNE)
    if halo:
        for x, y in ((6, 6), (12, 6), (6, 12), (12, 12), (9, 5), (9, 13), (5, 9), (13, 9)):
            c.put(x, y, halo)
    for yy, row in enumerate(rows):
        for xx, ch in enumerate(row):
            k = {"r": rays, "R": ring, "C": core}.get(ch)
            if k:
                c.put(4 + xx, 4 + yy, k)
    # the carving's shadow (bottom-right of every lit pixel) sells the engraving
    if core != "n":
        c.put(10, 11, "n")
        c.put(11, 10, "n")


def loot_block_frames() -> list[Image.Image]:
    out = []
    looks = [
        ("z", "Y", "f", None),  # rest
        ("Z", "z", "Y", None),  # warming
        ("Z", "Z", "z", "f"),  # full glow with a halo in the carving
        ("Z", "z", "Y", None),  # cooling (+ sheen sweep below)
    ]
    for i, (core, ring, rays, halo) in enumerate(looks):
        c = px.Canvas(T, T)
        _stone_block(c)
        _sun_rune(c, core, ring, rays, halo)
        if i == 3:  # a diagonal sheen crossing the bevel
            for d in range(T):
                for w in (0, 1):
                    x, y = d, 10 - d + w
                    if 0 <= y < T and c.get(x, y) in ("G", "g", "m"):
                        c.put(x, y, "W" if c.get(x, y) == "G" else "G")
        out.append(c.image())
    return out


def loot_block_used() -> Image.Image:
    c = px.Canvas(T, T)
    _stone_block(c, chipped=True)
    _sun_rune(c, "n", "k", "n", None)
    return c.image()


# ============================================================================ Brick
def brick() -> Image.Image:
    """Terracotta masonry: irregular, slightly rounded stones in an offset (not grid) bond,
    berry-plum mortar, top-left light, a chip and a hairline crack. Tiles horizontally:
    every course wraps around x = 0 / 18."""
    c = px.Canvas(T, T)
    c.rect(0, 0, T, T, "q")
    # (top y, height, [(start x, width), ...]); stones may wrap past x = 18
    # (top y, [(start x, width incl. its 1 px mortar joint), ...]); widths sum to 18
    courses = [
        (0, [(0, 7), (7, 6), (13, 5)]),
        (6, [(3, 5), (8, 7), (15, 6)]),
        (12, [(5, 6), (11, 4), (15, 8)]),
    ]
    h = 5  # stone rows per 6 px course (the 6th row is mortar)
    for y0, stones in courses:
        for sx, w in stones:
            sw = w - 1
            corner = {(0, 0), (sw - 1, 0), (0, h - 1), (sw - 1, h - 1)}
            for dy in range(h):
                for dx in range(sw):
                    if (dx, dy) in corner:
                        continue
                    key = "u"
                    if dy == 0 or (dx == 0 and dy < h - 1):
                        key = "f"  # lit top / left edge
                    elif dy == h - 1 and dx > 0:
                        key = "r"  # shadowed bottom edge
                    c.put((sx + dx) % T, y0 + dy, key)
            if sw >= 5:  # warm glint on the lit corner of the wider stones
                c.put((sx + 1) % T, y0 + 1, "z")
    # chip out of one stone's top edge, and a hairline crack in another
    c.put(9, 0, "q")
    c.put(10, 0, "q")
    c.put(9, 1, "r")
    for x, y in ((16, 13), (17, 14), (17, 15)):
        c.put(x, y, "q")
    return c.image()


# Debris chunks (drawn in the old orange keys, recoloured to the terracotta ramp below).
DEBRIS = [
    """
    .KKKK....
    KYYYfK...
    KYffffK..
    KYffffuK.
    KfffffuK.
    .KfffuuK.
    ..KuuuK..
    ...KKK...
    .........
    """,
    """
    ...KKKK..
    ..KYYffK.
    .KYfffuK.
    KYffffuK.
    KffquuK..
    KfuuuK...
    .KKKK....
    .........
    .........
    """,
    """
    .........
    .KKKKKK..
    KYYYYffK.
    KYffffuK.
    KfffqfuK.
    .KuuuuuK.
    ..KKKKK..
    .........
    .........
    """,
    """
    .........
    ...KKK...
    ..KYYfK..
    .KYfffK..
    .KffffuK.
    KYffuuuK.
    KffuuK...
    .KKKK....
    .........
    """,
]


# ============================================================================ Power Seed
def power_seed(frame: int) -> Image.Image:
    """Plump teardrop seed (berry husk) split open over a glowing core, one leaf on top."""
    c = px.Canvas(T, T)
    bob = [0, -1, -1, 0][frame]
    pulse = [0, 1, 2, 1][frame]
    top, bottom = 4 + bob, 16 + bob
    h = bottom - top + 1
    husk = np.zeros((T, T), dtype=bool)
    for row in range(h):
        t = row / (h - 1)
        half = 0.8 + 4.6 * math.sin(min(1.0, t / 0.62) * math.pi * 0.5)
        if t > 0.75:
            half -= ((t - 0.75) / 0.25) ** 2 * 2.6
        husk[top + row, int(round(9 - half)) : int(round(9 + half))] = True
    c.mask(husk, "R")
    lit = np.roll(np.roll(husk, 1, axis=0), 1, axis=1) & husk
    c.mask(lit, "p")
    c.mask(husk & px.ellipse_mask(T, T, 6.8, top + 5.5, 1.3, 2.6), "P")
    # split in the husk with the glowing core
    core = px.ellipse_mask(T, T, 9.6, top + 8.0, 1.3 + pulse * 0.35, 2.6 + pulse * 0.4)
    c.mask(core & husk, "q")
    c.mask(core & husk & px.ellipse_mask(T, T, 9.6, top + 8.0, 0.9 + pulse * 0.35,
                                         2.0 + pulse * 0.4), "Y" if pulse == 0 else "z")
    c.put(9, top + 7, "Z")
    if pulse == 2:
        c.put(9, top + 8, "Z")
        c.put(10, top + 7, "Z")
    # stem and a single leaf from the tip
    c.put(9, top - 1, "l")
    c.put(9, top, "d")
    _grid(c, """
        ..hL
        .LLl
        Lld.
    """, 10, top - 3)
    img = px.outline(c.image(), selective=True)
    if pulse >= 1:  # firefly glow motes around the seed
        g = px.Canvas(T, T)
        motes = [((3, 8), (15, 12)), ((2, 12), (15, 7), (4, 4))][pulse - 1]
        for x, y in motes:
            g.put(x, y + bob, "Q")
        px.paste(img, g.image(), (0, 0))
    return img


def seed_shot(frame: int) -> Image.Image:
    base = px.Canvas(10, 10)
    _grid(base, """
        ...hL...
        ..LhhL..
        .lLzLLd.
        .lLLLld.
        ..dlld..
        ...dd...
    """, 1, 2)
    img = px.outline(base.image(), selective=True).rotate(-90 * frame)
    out = px.new(T, T)
    out.paste(img, (4, 4), img)
    return out


def heart() -> Image.Image:
    c = px.Canvas(T, T)
    _grid(c, """
        .RpR.RpR.
        RpPpRppPR
        RpPpppppR
        RppppppqR
        .RpppppR.
        ..RpppR..
        ...RqR...
        ....R....
    """, 4, 5)
    c.put(6, 6, "P")
    c.put(5, 7, "Z")
    return px.outline(c.image(), selective=True)


# ============================================================================ Spring
def spring(pad_top: int) -> Image.Image:
    """pad_top = y of the pad's top row (rest = 8, compressed = 12, extended = 4)."""
    c = px.Canvas(T, T)
    # wooden base plate
    c.rect(2, 15, 14, 3, "o")
    c.hline(2, 15, 15, "O")
    c.hline(2, 15, 17, "r")
    c.put(3, 16, "r")
    c.put(14, 16, "r")
    # coil between the pad and the base
    coil_top, coil_bot = pad_top + 3, 14
    n = coil_bot - coil_top + 1
    for i in range(n):
        y = coil_top + i
        if n <= 2:
            c.hline(5, 12, y, "g" if i == 0 else "m")
            continue
        if i % 2 == 0:
            c.hline(5, 12, y, "G")
            c.put(12, y, "g")
            c.put(5, y, "W")
        else:
            c.hline(6, 11, y, "m")
    # cushioned pad: berry top with a gold trim
    c.rect(1, pad_top, 16, 3, "p")
    c.hline(2, 15, pad_top, "P")
    c.hline(1, 16, pad_top + 2, "R")
    c.put(1, pad_top, None)
    c.put(16, pad_top, None)
    c.hline(4, 13, pad_top + 1, "Y")
    c.put(4, pad_top + 1, "z")
    return px.outline(c.image(), selective=True)


# ============================================================================ Flags
def _wave_offsets(width: int, phase: int, amp: float, from_right: bool) -> list[int]:
    out = []
    for i in range(width):
        d = (width - 1 - i) if from_right else i  # distance from the pole
        out.append(int(round(math.sin(d * 0.75 - phase * math.pi / 2) * amp * (d / width))))
    return out


def goal_flag(phase: int) -> Image.Image:
    """Banner hanging LEFT of the pole (its right edge touches the pole)."""
    c = px.Canvas(T, T)
    w, h = 15, 10
    x0 = T - w - 1
    offs = _wave_offsets(w, phase, 1.6, from_right=True)
    for i in range(w):
        x = x0 + i
        top = 4 + offs[i]
        bot = top + h - 1
        if i < 3:  # swallowtail notch at the free end
            notch = 3 - i
            for y in range(top, bot + 1):
                if abs(y - (top + h // 2)) < notch:
                    continue
                c.put(x, y, "p")
        else:
            c.vline(x, top, bot, "p")
        c.put(x, bot, "R")
        c.put(x, top, "P")
        if offs[i] < 0 or (i > 0 and offs[i] < offs[i - 1]):
            c.put(x, top + 1, "P")
    # gold sun emblem in the middle
    mid = x0 + 8
    my = 4 + offs[8] + h // 2
    c.mask(px.ellipse_mask(T, T, mid + 0.5, my, 2.4, 2.4), "Y")
    c.put(mid, my - 1, "z")
    c.put(mid - 1, my - 1, "z")
    for dx, dy in ((0, -4), (0, 3), (-4, 0), (4, 0)):
        c.put(mid + dx + (1 if dx > 0 else 0), my + dy, "Y")
    # toggle loops tying it to the pole
    c.put(T - 1, 4 + offs[-1], "W")
    c.put(T - 1, 4 + offs[-1] + h - 1, "W")
    return px.outline(c.image(), selective=True)


def flag_pole(top: bool = False) -> Image.Image:
    c = px.Canvas(T, T)
    c.vline(8, 0, 17, "G")
    c.vline(9, 0, 17, "g")
    c.put(8, 9, "W")
    c.put(9, 17, "m")
    if top:  # golden sun finial
        c.rect(7, 0, 4, 18, None)  # clear, redraw below the finial
        c.vline(8, 7, 17, "G")
        c.vline(9, 7, 17, "g")
        fin = px.ellipse_mask(T, T, 9.0, 4.0, 3.2, 3.2)
        c.mask(fin, "f")
        c.mask(fin & px.ellipse_mask(T, T, 8.2, 3.2, 2.8, 2.8), "Y")
        c.put(7, 2, "Z")
        c.put(8, 2, "z")
        c.put(7, 3, "z")
    img = c.image()
    return px.outline(img, selective=True) if top else img


def checkpoint(state: str, phase: int = 0) -> Image.Image:
    """Wooden post with a pennant. state: down | raise1 | raise2 | up."""
    c = px.Canvas(T, T)
    # post + base stone
    c.vline(5, 2, 16, "O")
    c.vline(6, 2, 16, "o")
    c.put(6, 8, "r")
    c.put(5, 12, "y")
    c.rect(2, 16, 8, 2, "m")
    c.hline(2, 9, 16, "g")
    c.put(2, 16, "G")
    # knob
    knob_lit = state == "up"
    c.rect(4, 0, 4, 2, "Y" if knob_lit else "o")
    c.put(4, 0, "Z" if knob_lit else "O")
    if state == "down":  # pennant furled at the bottom, limp and grey-teal
        _grid(c, """
            gGG.
            ggGG
            mgg.
            mm..
        """, 7, 11)
        return px.outline(c.image(), selective=True)
    y_top = {"raise1": 8, "raise2": 4, "up": 2}[state]
    w, h = 10, 7
    offs = _wave_offsets(w, phase, 1.2 if state == "up" else 0.6, from_right=False)
    for i in range(w):
        x = 7 + i
        hh = h - (i * h) // (w + 2)  # tapers to a point
        top = y_top + offs[i] + (h - hh) // 2
        c.vline(x, top, top + hh - 1, "T")
        c.put(x, top, "a")
        c.put(x, top + hh - 1, "t")
    # small gold sun dot on the pennant
    c.put(9, y_top + 3 + offs[2], "Y")
    c.put(10, y_top + 3 + offs[3], "z")
    return px.outline(c.image(), selective=True)


# ============================================================================ Hazards
def spikes() -> Image.Image:
    c = px.Canvas(T, T)
    # stone base plate
    c.rect(1, 15, 16, 3, "m")
    c.hline(1, 16, 15, "g")
    c.hline(1, 16, 17, "n")
    c.put(1, 15, "G")
    # three tall thorn spikes: lit left face, shadowed right face, bright tip
    for bx in (1, 6, 11):
        for row in range(10):
            y = 14 - row
            half = 3.0 - row * 0.3
            x0 = int(round(bx + 3 - half))
            x1 = int(round(bx + 3 + half))
            for x in range(x0, x1):
                c.put(x, y, "G" if x < bx + 3 else "m")
            if x1 - x0 >= 2:
                c.put(x1 - 1, y, "n")
        c.put(bx + 2, 5, "W")
        c.put(bx + 2, 6, "W")
        c.put(bx + 3, 13, "g")
        c.put(bx + 3, 12, "g")
    return px.outline(c.image(), selective=True)


def tutorial_sign() -> Image.Image:
    c = px.Canvas(T, T)
    # post
    c.vline(8, 10, 17, "o")
    c.vline(9, 10, 17, "r")
    c.put(8, 13, "O")
    # board with plank seam
    c.rect(1, 1, 16, 10, "o")
    c.hline(1, 16, 1, "y")
    c.vline(1, 1, 10, "O")
    c.hline(1, 16, 10, "r")
    c.vline(16, 2, 10, "r")
    c.hline(2, 15, 5, "r")
    c.hline(2, 15, 6, "O")
    # nails
    c.put(2, 2, "g")
    c.put(15, 2, "m")
    c.put(2, 9, "m")
    c.put(15, 9, "m")
    # carved sun glyph
    c.mask(px.ellipse_mask(T, T, 9.0, 5.5, 2.0, 2.0), "e")
    c.put(8, 5, "Y")
    c.put(9, 5, "z")
    c.put(8, 6, "Y")
    for x, y in ((5, 5), (5, 6), (12, 5), (12, 6), (8, 2), (9, 2), (8, 9), (9, 9)):
        c.put(x, y, "e")
    c.put(8, 2, "e")
    return px.outline(c.image(), selective=True)


# ============================================================================ build
def build() -> None:
    frames: list[Image.Image] = []
    anims: dict = {}

    def add(sid: str, imgs: list[Image.Image], fps: float = 0, loop: bool = False,
            order: list[int] | None = None, **extra: object) -> list[int]:
        start = len(frames)
        frames.extend(imgs)
        idx = list(range(start, start + len(imgs)))
        if order is not None:
            idx = [start + i for i in order]
        anims[sid] = px.anim(idx, fps=fps, loop=loop, **extra)
        return idx

    add("coin", coin_frames(), 10, True)
    # long hold on frame 0, then the rune pulses and a sheen crosses the stone
    add("loot_block", loot_block_frames(), 8, True, order=[0, 0, 1, 2, 1, 3])
    add("loot_block_used", [loot_block_used()])
    add("brick", [brick()])
    add("power_seed", [power_seed(i) for i in range(4)], 6, True)
    add("seed_shot", [seed_shot(i) for i in range(4)], 16, True)
    add("heart", [heart()])
    rest, comp, ext = spring(8), spring(12), spring(4)
    base = len(frames)
    frames.extend([rest, comp, ext])
    anims["spring"] = px.anim([base, base + 1], fps=0, loop=False)
    anims["spring_idle"] = px.anim([base], fps=0, loop=False)
    anims["spring_compress"] = px.anim([base + 1, base + 2, base], fps=20, loop=False)
    add("checkpoint", [checkpoint("down")])
    add("checkpoint_raise", [checkpoint("raise1"), checkpoint("raise2", 1)], 16, False)
    add("checkpoint_active", [checkpoint("up", i) for i in range(4)], 8, True)
    add("flag", [goal_flag(i) for i in range(4)], 8, True)
    add("flag_pole", [flag_pole()])
    add("flag_pole_top", [flag_pole(top=True)])
    add("spike", [spikes()])
    add("tutorial_sign", [tutorial_sign()])

    sheet = px.pack_sheet(frames, (T, T), columns=8)
    px.save_png(sheet, "props/props.png")

    terracotta = {"Y": "f", "f": "u", "u": "r", "K": "q", "q": "q"}
    debris = [px.remap(px.sprite(g), terracotta) for g in DEBRIS]
    dsheet = px.pack_sheet(debris, (9, 9), columns=4)
    px.save_png(dsheet, "props/debris.png")
    anims["brick_debris"] = px.anim(
        [0, 1, 2, 3], fps=0, loop=False,
        texture=px.res_path("props/debris.png"), frame_size=[9, 9],
    )
    px.write_manifest("props", "props/props.png", (T, T), anims)
    px.preview(sheet, "props_sheet", scale=4)
    px.preview(dsheet, "debris_sheet", scale=8)
    px.preview(sheet, "props_sheet_sky", scale=2, bg="S")


if __name__ == "__main__":
    build()
