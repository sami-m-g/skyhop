"""Characters: Pip (small + powered) and the enemies (Bumbler, Shellback).

Writes
  assets/art/characters/pip.png       24x32 cells, every Pip id (small and powered)
  assets/art/characters/enemies.png   24x24 cells
  assets/art/manifest/characters.json (enemy animations override texture + frame_size)

Every frame is drawn procedurally from a small pose description, so animations stay
consistent (same face, same proportions) and the script is deterministic.
Run: tools/.venv/bin/python tools/art/gen_characters.py
"""

from __future__ import annotations

import math
import pathlib
import sys
from dataclasses import dataclass, replace

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

import pixel as px  # noqa: E402

PIP_W, PIP_H = 24, 32
EN = 24


# ============================================================================ Pip
@dataclass
class Pose:
    rx: float = 7.0  # body half-width
    ry: float = 6.0  # body half-height
    lift: int = 0  # body raised above its rest height (px)
    lean: int = 0  # body x shift relative to the feet (+ = forward / right)
    feet: tuple = ((-3, 0), (3, 0))  # (x offset from 12, height above ground)
    eyes: str = "open"  # open blink half wide hurt x squint happy
    mouth: str = ""  # "", o, smile, grit, flat
    look: int = 0  # eye x shift
    sprout: str = "rest"  # rest sway back droop up wilt
    sprout_dy: int = 0  # extra sprout bob (lag behind the body)
    tail: str = "rest"  # scarf tail shape: rest wave1 wave2 up stream forward
    big: bool = False
    glow: int = 1  # pod glow level 0..2 (powered)
    cape: str = "rest"  # rest flap1 flap2 up forward
    arm: str = ""  # "", throw1, throw2
    blush: bool = True


BODY_FLOOR = 30  # body bottom row for the small form (feet occupy 30..31)


def _body_geom(p: Pose) -> tuple[float, float, int, int]:
    """(cx, cy, top_row, bottom_row) of the body ellipse."""
    bottom = BODY_FLOOR - p.lift
    cy = bottom - p.ry + 0.5
    cx = 12.0 + p.lean
    top = int(math.floor(cy - p.ry + 0.5))
    return cx, cy, top, bottom


def _ellipse(cx: float, cy: float, rx: float, ry: float) -> np.ndarray:
    return px.ellipse_mask(PIP_W, PIP_H, cx, cy, rx, ry)


def _put_grid(c: px.Canvas, grid: str, x: int, y: int) -> None:
    rows = px._dedent_grid(grid)
    for yy, row in enumerate(rows):
        for xx, ch in enumerate(row):
            if ch not in px.TRANSPARENT_KEYS:
                c.put(x + xx, y + yy, ch)


# Sprouts: two leaves on a short stem. Anchor = bottom of the stem ('@' column 4).
SPROUTS = {
    "rest": """
        .hL...LL.
        hLLd.hLLd
        .Ldd.LLd.
        ...dld...
        ....l....
    """,
    "sway": """
        ..hL...LL
        .hLLd.hLL
        ..Ldd.Ldd
        ....dld..
        ....l....
    """,
    "back": """
        hLL......
        LLLdd.hL.
        .dddl.LLd
        ....lld..
        ....l....
    """,
    "up": """
        ...hL.L..
        ..hLLdLL.
        ..LLdLLd.
        ...ddLd..
        ....l....
    """,
    "droop": """
        .........
        ...dld...
        .hLLlLLL.
        hLLd.dLLd
        Ld..l..dd
    """,
    "wilt": """
        .........
        .........
        ..ddl....
        .dLd.ldd.
        dLd..l.dd
    """,
}

# Scarf tail, drawn from an anchor at the back of the scarf knot (grid right edge = anchor).
TAILS = {
    "rest": """
        ..Rp
        .Rpp
        .Rp.
        .R..
    """,
    "wave1": """
        ....Rp
        RRppRp
        .Rpp..
    """,
    "wave2": """
        .....Rp
        ...RppR
        .RRpp..
        Rp.....
    """,
    "up": """
        Rp....
        .RpR..
        ..RppR
        ....Rp
    """,
    "stream": """
        ......Rp
        RRRppppR
        ..Rp....
    """,
    "forward": """
        Rp
        pp
        .R
    """,
}

# Leaf cape for powered Pip (anchor = top-right of the grid sits at the shoulder).
CAPES = {
    "rest": """
        ..dlL
        .dlLL
        .dlLh
        dllLL
        dlLLl
        dlLl.
        dld..
        .d...
    """,
    "flap1": """
        ....dlL
        ..ddlLL
        .dlLLLh
        dlLLLl.
        dlLll..
        .dd....
    """,
    "flap2": """
        .....dlL
        dd.ddlLL
        dlLLLLLh
        .ddlLll.
        ..dd....
    """,
    "up": """
        dd.....
        dlLd...
        .dlLLlL
        ..dlLLh
        ...dlLL
        ....dlL
    """,
    "forward": """
        ..dlL
        ..dLL
        .dlLh
        .dlL.
        ..d..
    """,
}


def draw_pip(p: Pose) -> Image.Image:
    c = px.Canvas(PIP_W, PIP_H)
    cx, cy, top, bottom = _body_geom(p)
    left = int(round(cx - p.rx))

    # ---- behind the body: cape, pod -------------------------------------------------
    scarf_y = int(round(cy + p.ry * 0.3))
    if p.big:
        cape = CAPES[p.cape]
        rows = px._dedent_grid(cape)
        cw = max(len(r) for r in rows)
        _put_grid(c, cape, left + 3 - cw, scarf_y)
        # glowing seed-pod backpack on the upper back
        pod_cx, pod_cy = left + 1.0, cy - p.ry * 0.25
        pod = _ellipse(pod_cx, pod_cy, 3.0, 4.2)
        c.mask(pod, "f")
        c.mask(pod & ~_ellipse(pod_cx + 0.8, pod_cy + 0.9, 3.0, 4.2), "Y")
        c.mask(pod & _ellipse(pod_cx - 0.6, pod_cy - 1.2, 1.6, 2.2), "z")
        gx, gy = int(math.floor(pod_cx)), int(math.floor(pod_cy))
        if p.glow >= 1:
            c.put(gx - 1, gy - 1, "Z")
        if p.glow >= 2:
            c.put(gx - 1, gy, "Z")
            c.put(gx - 2, gy - 1, "Q")
        c.put(gx, gy + 2, "u")
        c.put(gx - 1, gy + 3, "u")
        # strap over the shoulder
        c.put(left + 3, int(round(cy - p.ry * 0.55)), "R")

    # ---- feet ---------------------------------------------------------------------------
    for fx, fy in p.feet:
        x0 = int(12 + fx) - 1
        y0 = 30 - fy
        c.rect(x0, y0, 3, 2, "k")
        c.put(x0 + 2, y0 + 1, "K")
        c.put(x0, y0, "x")

    # ---- body ---------------------------------------------------------------------------
    body = _ellipse(cx, cy, p.rx, p.ry)
    c.mask(body, "i")
    c.mask(body & _ellipse(cx - 0.9, cy - 1.1, p.rx, p.ry), "j")
    hi = _ellipse(cx - p.rx * 0.38, cy - p.ry * 0.45, p.rx * 0.38, p.ry * 0.3)
    c.mask(body & hi, "J")
    # a soft belly patch in the lit tone
    c.mask(body & _ellipse(cx + 0.5, cy + p.ry * 0.45, p.rx * 0.45, p.ry * 0.28), "J")

    # ---- scarf --------------------------------------------------------------------------
    band = body & px.rect_mask(PIP_W, PIP_H, 0, scarf_y, PIP_W, scarf_y + 2)
    c.mask(band, "p")
    c.mask(body & px.rect_mask(PIP_W, PIP_H, 0, scarf_y + 1, PIP_W, scarf_y + 2), "R")
    ys, xs = np.nonzero(band)
    if len(xs):
        bl = int(xs.min())
        c.put(bl + 1, scarf_y, "P")  # warm glint where light hits the knot
        tail = TAILS[p.tail]
        rows = px._dedent_grid(tail)
        tw = max(len(r) for r in rows)
        if p.tail == "forward":
            _put_grid(c, tail, int(xs.max()) - 1, scarf_y)
        else:
            _put_grid(c, tail, bl + 1 - tw, scarf_y)

    # ---- face ---------------------------------------------------------------------------
    ex = int(round(cx - 1)) + p.look  # left eye column
    ey = int(round(cy - p.ry * 0.45))  # eye top row
    _draw_eyes(c, p.eyes, ex, ey)
    mx, my = ex + 2, ey + 3
    if p.mouth == "o":
        c.put(mx, my, "q")
        c.put(mx + 1, my, "q")
        c.put(mx, my + 1, "q")
        c.put(mx + 1, my + 1, "q")
    elif p.mouth == "smile":
        c.put(mx, my, "q")
        c.put(mx + 1, my, "q")
    elif p.mouth == "grit":
        c.hline(mx - 1, mx + 1, my, "K")
    elif p.mouth == "flat":
        c.put(mx, my, "i")
        c.put(mx + 1, my, "i")
    if p.blush and p.eyes not in ("x",):
        c.put(ex - 1, ey + 3, "P")
        c.put(ex + 5, ey + 3, "P")

    # ---- throw arm ----------------------------------------------------------------------
    if p.arm:
        ax = int(round(cx + p.rx)) - (0 if p.arm == "throw2" else 2)
        ay = scarf_y - (2 if p.arm == "throw2" else 0)
        c.rect(ax, ay, 3, 2, "j")
        c.put(ax + 2, ay + 1, "i")
        c.put(ax + 1, ay + 1, "i")
        if p.arm == "throw2":
            c.put(ax + 4, ay - 1, "Z")
            c.put(ax + 5, ay, "z")
            c.put(ax + 4, ay + 1, "Y")

    # ---- sprout -------------------------------------------------------------------------
    grid = SPROUTS[p.sprout]
    stem_x = int(round(cx - 1))
    _put_grid(c, grid, stem_x - 4, top - 5 + p.sprout_dy + 1)

    img = px.outline(c.image(), selective=True)
    return img


def _draw_eyes(c: px.Canvas, kind: str, ex: int, ey: int) -> None:
    lx, rx_ = ex, ex + 4
    if kind in ("open", "wide"):
        for x in (lx, rx_):
            c.rect(x, ey, 2, 3, "K")
            c.put(x, ey, "W")
        if kind == "wide":
            for x in (lx, rx_):
                c.put(x + 1, ey - 1, "K")
                c.put(x, ey - 1, "K")
    elif kind == "half":
        for x in (lx, rx_):
            c.rect(x, ey + 1, 2, 2, "K")
            c.put(x, ey + 1, "W")
            c.hline(x, x + 1, ey, "i")
    elif kind == "blink":
        for x in (lx, rx_):
            c.hline(x - (1 if x == lx else 0), x + 1, ey + 2, "K")
    elif kind == "happy":
        for x in (lx, rx_):
            c.put(x, ey + 1, "K")
            c.put(x + 1, ey + 1, "K")
            c.put(x - 1, ey + 2, "K")
            c.put(x + 2, ey + 2, "K")
    elif kind == "squint":
        for x in (lx, rx_):
            c.hline(x, x + 1, ey + 1, "K")
            c.put(x + 1, ey + 2, "K")
    elif kind == "hurt":  # > <
        c.put(lx, ey, "K")
        c.put(lx + 1, ey + 1, "K")
        c.put(lx, ey + 2, "K")
        c.put(rx_ + 1, ey, "K")
        c.put(rx_, ey + 1, "K")
        c.put(rx_ + 1, ey + 2, "K")
    elif kind == "x":
        for x in (lx, rx_):
            c.put(x - 1, ey, "K")
            c.put(x + 1, ey, "K")
            c.put(x, ey + 1, "K")
            c.put(x - 1, ey + 2, "K")
            c.put(x + 1, ey + 2, "K")
    elif kind == "determined":
        for x in (lx, rx_):
            c.rect(x, ey + 1, 2, 2, "K")
            c.put(x, ey + 1, "W")
        c.put(lx, ey, "K")
        c.put(rx_ + 1, ey - 0, "i")
        c.put(rx_, ey, "K")


def pip_frames(big: bool) -> dict[str, list[Image.Image]]:
    b = Pose(big=big)
    if big:
        b = replace(b, rx=7.5, ry=9.0)
    rx, ry = b.rx, b.ry
    f: dict[str, list[Image.Image]] = {}

    # idle: breathe in (taller, narrower), hold, breathe out, blink; the sprout lags a frame
    f["idle"] = [
        draw_pip(replace(b, glow=1)),
        draw_pip(replace(b, ry=ry + 0.5, rx=rx - 0.3, sprout_dy=1, glow=2, tail="rest")),
        draw_pip(replace(b, ry=ry + 0.5, rx=rx - 0.3, sprout="sway", glow=2)),
        draw_pip(replace(b, eyes="blink", sprout="sway", glow=1)),
    ]

    # run: 6 frames; contact / down / pass-up / contact / down / pass-up
    # Feet stride well past the body outline (contact), tuck (down) and pass (up); the body
    # dips on the down frames and rises 2 px on the passing frames, so Pip visibly bounds.
    feet_cycle = [
        ((-7, 0), (6, 2)),
        ((-4, 0), (3, 3)),
        ((-1, 0), (1, 4)),
        ((6, 2), (-7, 0)),
        ((3, 3), (-4, 0)),
        ((1, 4), (-1, 0)),
    ]
    lifts = [0, 0, 2, 0, 0, 2]
    squashes = [0.0, -0.8, 0.5, 0.0, -0.8, 0.5]
    sprout_lag = [0, -1, 1, 0, -1, 1]
    tails = ["wave1", "wave2", "stream", "wave1", "wave2", "stream"]
    capes = ["flap1", "flap2", "flap1", "flap2", "flap1", "flap2"]
    sprouts = ["back", "back", "sway", "back", "back", "sway"]
    f["run"] = [
        draw_pip(
            replace(
                b,
                feet=feet_cycle[i],
                lift=lifts[i],
                lean=1,
                ry=ry + squashes[i],
                rx=rx - squashes[i] * 0.5,
                tail=tails[i],
                cape=capes[i],
                sprout=sprouts[i],
                sprout_dy=sprout_lag[i],
                mouth="smile",
                glow=1 + (i % 2),
            )
        )
        for i in range(6)
    ]

    # jump: anticipation squash, then a stretched rise with dangling feet
    f["jump"] = [
        draw_pip(
            replace(b, rx=rx + 1.2, ry=ry - 1.2, sprout="droop", eyes="squint", glow=2)
        ),
        draw_pip(
            replace(
                b,
                rx=rx - 1.0,
                ry=ry + 1.2,
                lift=3,
                feet=((-2, 2), (2, 3)),
                sprout="droop",
                sprout_dy=1,
                tail="up",
                cape="up",
                mouth="o",
                glow=2,
            )
        ),
    ]
    # fall: feet reach down, sprout and scarf blown upward, wide eyes
    f["fall"] = [
        draw_pip(
            replace(
                b,
                lift=2,
                feet=((-3, 1), (3, 0)),
                sprout="up",
                tail="up",
                cape="up",
                eyes="wide",
                mouth="o",
                glow=1,
            )
        ),
        draw_pip(
            replace(
                b,
                lift=2,
                ry=ry + 0.4,
                feet=((-3, 0), (3, 1)),
                sprout="up",
                sprout_dy=-1,
                tail="wave1",
                cape="flap1",
                eyes="wide",
                mouth="o",
                glow=2,
            )
        ),
    ]
    # skid: Pip already faces the new direction while still sliding backwards, so the
    # body leans into the turn and the back foot is braced out toward the slide
    f["skid"] = [
        draw_pip(
            replace(
                b,
                lean=1,
                rx=rx + 0.4,
                ry=ry - 0.4,
                feet=((-6, 0), (2, 0)),
                eyes="squint",
                mouth="grit",
                sprout="sway",
                tail="forward",
                cape="forward",
            )
        ),
        draw_pip(
            replace(
                b,
                lean=1,
                feet=((-5, 0), (2, 0)),
                eyes="squint",
                mouth="grit",
                sprout="rest",
                tail="forward",
                cape="forward",
            )
        ),
    ]
    # land: big squash, then a smaller one
    f["land"] = [
        draw_pip(
            replace(b, rx=rx + 2.0, ry=ry - 2.0, feet=((-5, 0), (5, 0)), sprout="droop",
                    eyes="squint", sprout_dy=1)
        ),
        draw_pip(replace(b, rx=rx + 0.8, ry=ry - 0.8, feet=((-4, 0), (4, 0)), sprout="rest")),
    ]
    # hurt: > < eyes, wilted sprout, body jolts
    f["hurt"] = [
        draw_pip(
            replace(b, eyes="hurt", mouth="o", sprout="wilt", rx=rx + 0.6, ry=ry - 0.6,
                    lean=-1, tail="up", cape="up", glow=0, blush=False)
        ),
        draw_pip(
            replace(b, eyes="hurt", mouth="grit", sprout="droop", rx=rx - 0.5, ry=ry + 0.5,
                    lean=1, lift=1, feet=((-3, 1), (3, 1)), tail="wave2", cape="flap2",
                    glow=0, blush=False)
        ),
    ]
    # die: surprised pop, then X eyes spinning (90-degree steps, no mixels)
    pop = draw_pip(
        replace(b, eyes="wide", mouth="o", sprout="up", rx=rx - 0.8, ry=ry + 1.0, lift=1,
                feet=((-3, 1), (3, 1)), tail="up", cape="up", glow=2, blush=False)
    )
    knocked = draw_pip(
        replace(b, eyes="x", mouth="o", sprout="wilt", feet=((-3, 1), (3, 1)), lift=1,
                tail="wave1", cape="rest", glow=0, blush=False)
    )
    if big:
        f["die"] = [pop, knocked, _rotate_big(knocked, 1), _rotate_big(knocked, 2)]
    else:
        f["die"] = [pop, knocked, _rotate_big(knocked, 1), _rotate_big(knocked, 2)]

    if big:
        f["throw"] = [
            draw_pip(replace(b, lean=-1, arm="throw1", eyes="determined", sprout="back",
                             cape="flap1", glow=2, tail="wave1")),
            draw_pip(replace(b, lean=1, arm="throw2", eyes="determined", mouth="smile",
                             sprout="sway", cape="flap2", glow=2, tail="stream",
                             feet=((-4, 0), (3, 0)))),
        ]
    return f


def _rotate_big(img: Image.Image, turns: int) -> Image.Image:
    """Rotate a powered frame about the body centre, keeping it inside the cell."""
    bbox = img.getbbox()
    if bbox is None:
        return img
    part = img.crop(bbox).rotate(90 * turns, expand=True)
    out = px.new(PIP_W, PIP_H)
    x = (PIP_W - part.width) // 2
    y = PIP_H - part.height - (2 if turns % 2 else 0)
    out.paste(part, (x, max(0, y)), part)
    return out


PIP_TIMING = {
    "idle": (6, True),
    "run": (12, True),
    "jump": (10, False),
    "fall": (10, True),
    "skid": (10, False),
    "land": (16, False),
    "hurt": (12, True),
    "die": (8, False),
    "throw": (14, False),
}


def build_pip() -> tuple[Image.Image, dict]:
    frames: list[Image.Image] = []
    anims: dict = {}
    for big in (False, True):
        for name, imgs in pip_frames(big).items():
            start = len(frames)
            frames.extend(imgs)
            fps, loop = PIP_TIMING[name]
            sid = ("pip_big_" if big else "pip_") + name
            anims[sid] = px.anim(list(range(start, start + len(imgs))), fps=fps, loop=loop)
    sheet = px.pack_sheet(frames, (PIP_W, PIP_H), columns=8)
    return sheet, anims


# ============================================================================ Bumbler
PETAL = [
    ".yO..",
    "yOoo.",
    "Ooooe",
    ".ree.",
]


def _bumbler_body_mask(top: int, bottom: int, widen: float) -> np.ndarray:
    """Tall pinecone: pointed top, widest about two thirds down, rounded base."""
    m = np.zeros((EN, EN), dtype=bool)
    h = bottom - top + 1
    for row in range(h):
        t = row / max(1, h - 1)  # 0 at the tip, 1 at the base
        half = 0.8 + 6.0 * math.sin(min(1.0, t / 0.72) * math.pi * 0.5) ** 0.85
        if t > 0.8:
            half -= ((t - 0.8) / 0.2) ** 2 * 2.2
        half += widen
        x0 = int(round(12 - half))
        x1 = int(round(12 + half))
        m[top + row, max(0, x0) : min(EN, x1)] = True
    return m


def draw_bumbler(
    legs: int = 0,
    bob: int = 0,
    eyes: str = "angry",
    squash: float = 0.0,
) -> Image.Image:
    """Pinecone-beetle facing LEFT (the game flips it when it walks right).
    legs = walk phase 0..3: the two leg pairs alternate."""
    c = px.Canvas(EN, EN)
    ground = 23
    top = 2 + bob + int(round(squash * 3))
    bottom = ground - 3 + bob
    # jointed beetle legs (behind the body): two pairs that alternate
    for i, (lx, out) in enumerate(((7, -1), (10, -1), (14, 1), (17, 1))):
        pair_a = i % 2 == 0
        lifted = (legs == 1 and pair_a) or (legs == 3 and not pair_a)
        swing = 0
        if legs in (1, 3):
            swing = -1 if lifted else 1
        hip_y = bottom - 1
        foot_y = ground - (1 if lifted else 0)
        knee = (lx + out, hip_y + 1)
        foot_x = lx + out + swing
        c.put(lx, hip_y, "x")
        c.put(knee[0], knee[1], "X")
        c.line(knee[0], knee[1] + 1, foot_x, foot_y, "x")
        c.put(foot_x + out, foot_y, "k")
    body = _bumbler_body_mask(top, bottom, squash * 2)
    c.mask(body, "r")
    # overlapping scale petals, top rows first so lower rows overlap them
    for j, py in enumerate(range(top - 1, bottom + 1, 3)):
        offx = 2 if j % 2 else 0
        for pxx in range(1 + offx - 4, EN, 4):
            for yy, row in enumerate(PETAL):
                for xx, ch in enumerate(row):
                    x, y = pxx + xx, py + yy
                    if ch == "." or not (0 <= x < EN and 0 <= y < EN) or not body[y, x]:
                        continue
                    k = ch
                    if x >= 15:
                        k = px.ramp_step(k, -1, "wood")
                    elif x <= 8 and k == "o":
                        k = "O"
                    c.put(x, y, k)
    # face window: a dark gap between the scales with eyes under the scale "brow"
    fy = top + int((bottom - top) * 0.52)
    if eyes != "none":
        c.rect(6, fy, 9, 3, "k")
        c.hline(7, 13, fy + 3, "K")
        c.put(6, fy + 2, "r")
        c.put(14, fy + 2, "r")
    if eyes == "angry":
        for ex in (7, 11):
            c.rect(ex, fy + 1, 3, 2, "W")
            c.put(ex, fy + 1, "K")  # pupils look left
            c.put(ex, fy + 2, "K")
        c.hline(7, 9, fy, "e")  # the brow scales overhang the eyes
        c.hline(11, 13, fy, "e")
        c.put(9, fy + 1, "k")
        c.put(11, fy + 1, "k")
    elif eyes == "surprised":
        c.rect(6, fy - 1, 9, 4, "k")
        for ex in (7, 11):
            c.rect(ex, fy - 1, 3, 3, "W")
            c.put(ex + 1, fy, "K")
    elif eyes == "x":
        for ex in (7, 11):
            c.put(ex, fy, "W")
            c.put(ex + 2, fy, "W")
            c.put(ex + 1, fy + 1, "W")
            c.put(ex, fy + 2, "W")
            c.put(ex + 2, fy + 2, "W")
    # little pincers at the front
    c.put(5, fy + 3, "k")
    c.put(4, fy + 3, "k")
    c.put(4, fy + 2, "K")
    # antennae curling forward from near the tip, with berry tips
    c.line(10, top + 3, 7, top, "k")
    c.put(6, top, "p")
    c.line(13, top + 3, 12, top - 1, "k")
    c.put(11, top - 1, "p")
    return px.outline(c.image(), selective=True)


def draw_bumbler_squashed() -> Image.Image:
    c = px.Canvas(EN, EN)
    g = """
        .....rOo..oOr.....
        ...roOoroOoroOor..
        .roOWKWoOoWKWoOor.
        roOoWWWoroWWWroOoe
        reoroeroeroerorore
        .kk.kk..kk..kk.kk.
    """
    _put_grid(c, g, 3, 18)
    # spiral (dizzy) eyes
    for ex in (6, 13):
        c.put(ex, 20, "K")
        c.put(ex + 1, 20, "W")
        c.put(ex + 2, 20, "K")
        c.put(ex + 1, 21, "K")
        c.put(ex + 2, 21, "W")
    return px.outline(c.image(), selective=True)


# ============================================================================ Shellback
def _spiral_shell(c: px.Canvas, cx: float, cy: float, r: float, phase: float,
                  notches: bool = False) -> None:
    """Round spiral shell (O y with an r spiral), lit from the top left.
    phase rotates the spiral (and the rim notches) only, never the outline."""
    w, h = c.w, c.h
    shell = px.ellipse_mask(w, h, cx, cy, r, r * 0.94)
    c.mask(shell, "o")
    c.mask(shell & px.ellipse_mask(w, h, cx - 1.0, cy - 1.1, r - 0.4, r - 0.4), "O")
    c.mask(shell & px.ellipse_mask(w, h, cx - r * 0.4, cy - r * 0.45, r * 0.38, r * 0.28), "y")
    # archimedean spiral groove
    for i in range(220):
        t = i / 220.0
        ang = phase + t * math.pi * 2 * 1.85
        rr = 0.4 + t * (r - 1.8)
        x = int(math.floor(cx + math.cos(ang) * rr))
        y = int(math.floor(cy + math.sin(ang) * rr * 0.94))
        if 0 <= x < w and 0 <= y < h and shell[y, x]:
            c.put(x, y, "r")
    if notches:  # three ridges on the rim make the roll readable
        for k in range(3):
            ang = phase + k * math.pi * 2 / 3
            for rr in (r - 1.2, r - 0.4):
                x = int(math.floor(cx + math.cos(ang) * rr))
                y = int(math.floor(cy + math.sin(ang) * rr * 0.94))
                if 0 <= x < w and 0 <= y < h and shell[y, x]:
                    c.put(x, y, "e" if math.sin(ang) > -0.3 else "r")
    # bottom-right shadow rim
    edge = shell & ~px.ellipse_mask(w, h, cx - 1.0, cy - 1.0, r, r * 0.94)
    for y, x in zip(*np.nonzero(edge)):
        c.put(int(x), int(y), "r")


SHELLBACK_HEAD = """
    ....XV..
    ...XVVX.
    ..aaTTTT
    .aaKWTTT
    kaaKKTTT
    kTaTTTtt
    .tTTTttt
    ..tttttt
"""


def draw_shellback(phase: int = 0) -> Image.Image:
    """Armadillo-snail walking LEFT (the game flips it). phase 0..3 = walk cycle."""
    c = px.Canvas(EN, EN)
    ground = 23
    bob = [0, 1, 0, 1][phase]
    stretch = [0, 1, 0, -1][phase]
    body_y = ground - 4
    x0, x1 = 5 - stretch, 20
    # banded armadillo foot: teal plates with violet joints
    for x in range(x0, x1 + 1):
        for y in range(body_y, ground + 1):
            c.put(x, y, "T")
    c.put(x1, body_y, None)
    c.put(x1, body_y + 1, None)
    c.put(x1 - 1, body_y, None)
    for x in range(x0, x1 + 1):
        band = (x - x0 + phase) % 4
        c.put(x, body_y, "a" if band != 3 else "T")
        if band == 3:
            c.vline(x, body_y + 1, ground - 1, "X")
        c.put(x, ground, "t")
    # tail tip
    c.put(x1 + 1, ground - 1, "t")
    c.put(x1 + 1, ground, "t")
    # ripple feet
    for i, fx_ in enumerate((6, 10, 14, 18)):
        if (i + phase) % 2 == 0:
            c.put(fx_, ground, "x")
            c.put(fx_ + 1, ground, "x")
    # head poking out the front (left)
    _put_grid(c, SHELLBACK_HEAD, x0 - 4, body_y - 5 + bob)
    # spiral shell on the back
    _spiral_shell(c, 13.5 + stretch * 0.3, 11.0 + bob, 7.2, 0.0)
    return px.outline(c.image(), selective=True)


def draw_shell(phase: float = 0.0, tilt: int = 0, eyes: bool = False,
               flipped: bool = False, notches: bool = False) -> Image.Image:
    c = px.Canvas(EN, EN)
    cx, cy, r = 12.0 + tilt, 15.0, 7.4
    _spiral_shell(c, cx, cy, r, phase, notches)
    # banded armour lip at the opening
    for x in range(int(cx - 5), int(cx + 6)):
        c.put(x, 22, "x")
        c.put(x, 21, "t" if x % 2 else "X")
    if eyes:  # peeking out of the opening, looking left
        ex = int(cx) - 4
        c.rect(ex, 20, 6, 2, "K")
        c.put(ex + 1, 20, "W")
        c.put(ex + 4, 20, "W")
    img = px.outline(c.image(), selective=True)
    if flipped:
        img = px.shift(px.flip_v(img), 0, -1)
    return img


def build_enemies() -> tuple[Image.Image, dict]:
    frames: list[Image.Image] = []
    anims: dict = {}

    def add(sid: str, imgs: list[Image.Image], fps: float, loop: bool) -> None:
        start = len(frames)
        frames.extend(imgs)
        anims[sid] = px.anim(list(range(start, start + len(imgs))), fps=fps, loop=loop,
                             texture=px.res_path("characters/enemies.png"),
                             frame_size=[EN, EN])

    walk = [draw_bumbler(legs=i, bob=[0, 1, 0, 1][i]) for i in range(4)]
    add("bumbler_walk", walk, 8, True)
    add("bumbler_squashed", [draw_bumbler_squashed()], 0, False)
    surprised = draw_bumbler(legs=0, eyes="surprised", squash=-0.3)
    upside = px.shift(px.flip_v(draw_bumbler(legs=1, eyes="x")), 0, -1)
    add("bumbler_defeated", [surprised, upside], 6, False)
    add("bumbler_surprised", [surprised], 0, False)

    sb_walk = [draw_shellback(i) for i in range(4)]
    add("shellback_walk", sb_walk, 7, True)
    add("shellback_shell", [draw_shell(0.0)], 0, False)
    add("shellback_spin", [draw_shell(-i * math.pi / 6, notches=True) for i in range(4)], 18, True)
    add("shellback_peek", [draw_shell(0.0, tilt=-1, eyes=True),
                           draw_shell(0.0, tilt=1, eyes=True)], 6, False)
    add("shellback_wobble", [draw_shell(0.0, tilt=-1), draw_shell(0.0, tilt=0),
                             draw_shell(0.0, tilt=1), draw_shell(0.0, tilt=0)], 10, True)
    add("shellback_defeated", [draw_shell(0.0, flipped=True)], 0, False)
    sheet = px.pack_sheet(frames, (EN, EN), columns=8)
    return sheet, anims


def main() -> None:
    pip_sheet, pip_anims = build_pip()
    en_sheet, en_anims = build_enemies()
    px.save_png(pip_sheet, "characters/pip.png")
    px.save_png(en_sheet, "characters/enemies.png")
    anims = dict(pip_anims)
    anims.update(en_anims)
    px.write_manifest("characters", "characters/pip.png", (PIP_W, PIP_H), anims)
    px.preview(pip_sheet, "pip_sheet", scale=4)
    px.preview(en_sheet, "enemies_sheet", scale=4)
    # 1x on a meadow-sky background to judge readability at game size
    px.preview(pip_sheet, "pip_sheet_1x_sky", scale=2, bg="S")
    px.preview(en_sheet, "enemies_sheet_1x_sky", scale=2, bg="S")


if __name__ == "__main__":
    main()
