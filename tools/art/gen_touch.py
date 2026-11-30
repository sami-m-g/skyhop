"""Skyhop on-screen touch controls: round parchment buttons with a wooden lip, in the
same skin as the menu buttons (gen_ui.py), plus ink icons for each control.

Writes (deterministic, re-runnable via `make assets`):
  assets/art/touch/touch.png        40x40 cells, everything centered in its cell:
                                    row 0: plates (normal, pressed) for each size
                                    rows 1+: icons (left, right, jump, run, pause) per size
  assets/art/manifest/touch.json

Ids (size = the plate diameter in pixels; see TouchLayout.BUTTON_SIZES / PAUSE_SIZES):
  touch_plate_<size>, touch_plate_<size>_pressed     size in 18 20 24 30 38
  touch_icon_<kind>_<size>                           kind in left right jump run (24 30 38)
                                                     and pause (18 20 24)
Pressed plates sink by PRESS_DEPTH pixels; draw the icon PRESS_DEPTH lower too
(manifest meta "press_depth").
"""

from __future__ import annotations

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import numpy as np  # noqa: E402
import pixel as px  # noqa: E402
from PIL import Image  # noqa: E402

TOUCH_DIR = "touch"
CELL = 40
PAD_SIZES = [24, 30, 38]
PAUSE_SIZES = [18, 20, 24]
PLATE_SIZES = sorted(set(PAD_SIZES + PAUSE_SIZES))
LIP = 3
PRESS_DEPTH = 2
ICON_KINDS = ["left", "right", "jump", "run"]


def _disc(d: int, cy_off: float = 0.0, shrink: float = 0.0) -> np.ndarray:
    r = d / 2.0 - shrink
    return px.ellipse_mask(d, d + LIP, d / 2.0, d / 2.0 + cy_off, r, r)


def plate(d: int, pressed: bool) -> Image.Image:
    """A round parchment button, d px wide and d + LIP tall (the wooden lip below).
    Pressed: the face sinks PRESS_DEPTH px onto a thinner lip and darkens."""
    w, h = d, d + LIP
    sink = PRESS_DEPTH if pressed else 0
    lip_shape = _disc(d, LIP)  # the base the face sits on
    face_shape = _disc(d, sink)
    outer = lip_shape | face_shape
    pal = (
        dict(face="O", hi="y", sh="o", lip="r", lip2="e")
        if pressed
        else dict(face="y", hi="J", sh="O", lip="o", lip2="r")
    )
    c = px.Canvas(w, h)
    c.mask(outer, "K")
    # lip: the visible crescent of the base below the face
    c.mask(_disc(d, LIP, 1.0) & ~face_shape, pal["lip"])
    c.mask(_disc(d, LIP, 1.0) & ~_disc(d, sink + 1.0), pal["lip2"])
    # face with a rim light (top-left) and shade (bottom-right)
    inner = _disc(d, sink, 1.0)
    core = _disc(d, sink, 2.0)
    ys, xs = np.mgrid[0:h, 0:w]
    diag = (xs + 0.5 - d / 2.0) + (ys + 0.5 - d / 2.0 - sink)
    c.mask(inner & ~core & (diag < 0), pal["hi"])
    c.mask(inner & ~core & (diag >= 0), pal["sh"])
    c.mask(core, pal["face"])
    # a soft inner gloss arc on the upper-left of the face
    gloss = _disc(d, sink, max(2.0, d * 0.16)) & ~_disc(d, sink + 1.0, max(2.0, d * 0.16))
    c.mask(gloss & (diag < -d * 0.35), pal["hi"])
    return c.image()


def _tri(c: px.Canvas, cx: float, cy: float, half: int, direction: int, key: str) -> None:
    """Solid triangle pointing left (-1) or right (+1); half = half its height."""
    for dy in range(-half, half + 1):
        span = half - abs(dy)
        for dx in range(0, span + 1):
            x = int(cx + direction * (dx - half // 2))
            c.put(x, int(cy + dy), key)


def icon(kind: str, d: int) -> Image.Image:
    """Ink icon for a plate of diameter d, in a d x (d + LIP) box like the plate, centered
    on the plate's face so plate and icon line up in their cells."""
    c = px.Canvas(d, d + LIP)
    cx = cy = d // 2
    s = max(3, round(d * 0.2))  # icon half-height
    ink, shade = "e", "o"
    if kind in ("left", "right"):
        direction = -1 if kind == "left" else 1
        _tri(c, cx, cy + 1, s, direction, shade)
        _tri(c, cx, cy, s, direction, ink)
    elif kind == "jump":
        # an up arrow: chevron head plus a short stem
        for layer, key, dy in ((0, shade, 1), (1, ink, 0)):
            del layer
            for i in range(s + 1):
                c.hline(cx - i, cx + i, cy - s + i + dy - 1, key)
            stem = max(1, s // 2)
            c.rect(cx - stem // 2 - (1 if stem > 1 else 0), cy + dy, stem + (1 if stem > 1 else 0),
                   s, key)
    elif kind == "run":
        # double chevron ">>" (dash forward)
        gap = max(2, s // 2 + 1)
        for key, dy in ((shade, 1), (ink, 0)):
            for off in (-gap, gap - 1):
                for i in range(s + 1):
                    x = cx + off - s // 2 + i
                    c.put(x, cy - s + i + dy, key)
                    c.put(x, cy + s - i + dy, key)
                    c.put(x - 1, cy - s + i + dy, key)
                    c.put(x - 1, cy + s - i + dy, key)
    elif kind == "pause":
        bar_w = max(2, round(d * 0.14))
        bar_h = max(5, round(d * 0.42))
        gap = max(2, round(d * 0.12))
        x0 = cx - gap // 2 - bar_w
        y0 = cy - bar_h // 2
        for key, dy in ((shade, 1), (ink, 0)):
            c.rect(x0, y0 + dy, bar_w, bar_h, key)
            c.rect(cx + (gap + 1) // 2, y0 + dy, bar_w, bar_h, key)
    return c.image()


def main() -> None:
    frames: list[Image.Image] = []
    anims: dict[str, dict] = {}

    def still(frame: int, **extra: object) -> dict:
        return px.anim([frame], fps=0, loop=False, **extra)

    def add(sid: str, img: Image.Image, **extra: object) -> None:
        anims[sid] = still(len(frames), **extra)
        frames.append(img)

    for d in PLATE_SIZES:
        add(f"touch_plate_{d}", plate(d, False), press_depth=PRESS_DEPTH, lip=LIP)
        add(f"touch_plate_{d}_pressed", plate(d, True), press_depth=PRESS_DEPTH, lip=LIP)
    for d in PAD_SIZES:
        for kind in ICON_KINDS:
            add(f"touch_icon_{kind}_{d}", icon(kind, d))
    for d in PAUSE_SIZES:
        add(f"touch_icon_pause_{d}", icon("pause", d))

    sheet = px.pack_sheet(frames, (CELL, CELL), columns=8, anchor="center")
    px.save_png(sheet, f"{TOUCH_DIR}/touch.png")
    px.preview_frames(frames, "touch", scale=4)
    px.write_manifest("touch", f"{TOUCH_DIR}/touch.png", (CELL, CELL), anims)
    print(f"touch: {len(anims)} sprites")


if __name__ == "__main__":
    main()
