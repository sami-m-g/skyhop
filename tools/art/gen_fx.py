"""Skyhop particle and glow textures.

Every effect is a horizontal strip `assets/art/fx/<id>.png` (one cell per frame), so
CPUParticles2D can play it with a CanvasItemMaterial (particles_animation, h_frames = n)
and Sprite2D/AnimatedSprite2D can use it through ArtRegistry. The manifest
`assets/art/manifest/fx.json` gives each id its own `texture` and `frame_size`.

Glows are white so they can be tinted; use them with an additive CanvasItemMaterial.
Run: tools/.venv/bin/python tools/art/gen_fx.py   (or `make assets`)
"""

from __future__ import annotations

import math
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import numpy as np  # noqa: E402
import pixel as px  # noqa: E402
from PIL import Image  # noqa: E402

FX_DIR = "fx"


def blob(c: px.Canvas, cx: float, cy: float, r: float, keys: tuple[str, str, str]) -> None:
    """Round cluster lit from the top-left: highlight, body, shadow."""
    hi, body, sh = keys
    m = px.ellipse_mask(c.w, c.h, cx, cy, r, r)
    ys, xs = np.nonzero(m)
    for y, x in zip(ys, xs):
        dx, dy = x + 0.5 - cx, y + 0.5 - cy
        lum = -(dx * 0.6 + dy * 0.8) / max(r, 0.5)
        k = hi if lum > 0.35 else (sh if lum < -0.45 else body)
        c.put(int(x), int(y), k)


# --------------------------------------------------------------------------- dust 8x8 x5
def dust_frames() -> list[Image.Image]:
    keys = ("J", "j", "i")
    specs = [
        [(4.0, 5.5, 1.6)],
        [(3.0, 5.0, 2.0), (5.5, 5.0, 1.7)],
        [(2.5, 4.5, 2.0), (5.8, 4.2, 2.1), (4.0, 6.0, 1.4)],
        [(2.0, 3.8, 1.5), (6.0, 3.5, 1.6), (4.2, 2.2, 1.1)],
        [(1.8, 2.8, 0.9), (6.2, 2.4, 1.0)],
    ]
    frames = []
    for i, spec in enumerate(specs):
        c = px.Canvas(8, 8)
        for cx, cy, r in spec:
            blob(c, cx, cy, r, keys if i < 3 else ("j", "j", "i"))
        frames.append(c.image())
    return frames


# --------------------------------------------------------------------------- sparkle 8x8 x4
def star(c: px.Canvas, cx: int, cy: int, arm: int, core: str, mid: str, tip: str,
         diag: int = 0) -> None:
    for i in range(1, arm + 1):
        k = mid if i < arm else tip
        for dx, dy in ((i, 0), (-i, 0), (0, i), (0, -i)):
            c.put(cx + dx, cy + dy, k)
    for i in range(1, diag + 1):
        for dx, dy in ((i, i), (-i, i), (i, -i), (-i, -i)):
            c.put(cx + dx, cy + dy, tip)
    c.put(cx, cy, core)


def sparkle_frames() -> list[Image.Image]:
    out = []
    for arm, diag, core in ((1, 0, "Z"), (3, 1, "W"), (2, 1, "Z"), (1, 0, "z")):
        c = px.Canvas(8, 8)
        star(c, 3, 3, arm, core, "z", "Y", diag)
        out.append(c.image())
    return out


# --------------------------------------------------------------------------- leaf 8x8 x4
LEAF_FRAMES = [
    """
    ........
    ........
    ...dd...
    .dLhhLd.
    ..dllld.
    ...dd...
    ........
    ........
    """,
    """
    ........
    .....dd.
    ...dLhd.
    ..dLhld.
    .dLlld..
    .dld....
    ..d.....
    ........
    """,
    """
    ........
    ...d....
    ..dhd...
    ..dLd...
    ..dLd...
    ..dld...
    ...d....
    ........
    """,
    """
    ........
    .dd.....
    .dhLd...
    .dlhLd..
    ..dllLd.
    ....dld.
    .....d..
    ........
    """,
]


# --------------------------------------------------------------------------- pollen 4x4 x2
POLLEN_FRAMES = [
    """
    .z..
    zZz.
    .z..
    ....
    """,
    """
    ....
    .Z..
    ....
    ....
    """,
]


# --------------------------------------------------------------------------- impact 16x16 x4
def impact_frames() -> list[Image.Image]:
    frames = []
    # 0: compact 8-point star
    c = px.Canvas(16, 16)
    star(c, 7, 7, 4, "W", "Z", "z", 2)
    c.rect(6, 6, 3, 3, "W")
    frames.append(c.image())
    # 1: big star with long cardinal rays
    c = px.Canvas(16, 16)
    star(c, 7, 7, 7, "W", "Z", "Y", 4)
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        c.put(7 + dx, 7 + dy, "W")
    frames.append(c.image())
    # 2: hollow burst: ray tips only + broken ring
    c = px.Canvas(16, 16)
    for a in range(16):
        ang = a / 16 * math.tau
        if a % 2 == 0:
            for rr in (5.5, 6.5):
                c.put(int(round(7 + math.cos(ang) * rr)), int(round(7 + math.sin(ang) * rr)),
                      "z" if rr < 6 else "Y")
    frames.append(c.image())
    # 3: a few fading dots
    c = px.Canvas(16, 16)
    for a in range(0, 8, 2):
        ang = a / 8 * math.tau + 0.4
        c.put(int(round(7 + math.cos(ang) * 7)), int(round(7 + math.sin(ang) * 7)), "Y")
    frames.append(c.image())
    return frames


# --------------------------------------------------------------------------- ring 16x8 x4
def ring_frames() -> list[Image.Image]:
    """Flat landing ring on the ground plane (an ellipse that widens and breaks up)."""
    frames = []
    for i, (rx, ry, k) in enumerate(((3.5, 1.2, "W"), (5.0, 1.8, "J"), (6.5, 2.3, "j"),
                                     (7.5, 2.8, "i"))):
        c = px.Canvas(16, 8)
        outer = px.ellipse_mask(16, 8, 8, 4, rx, ry)
        inner = px.ellipse_mask(16, 8, 8, 4, max(rx - 1.4, 0.1), max(ry - 1.0, 0.1))
        m = outer & ~inner
        ys, xs = np.nonzero(m)
        for y, x in zip(ys, xs):
            if i >= 2 and (x // 2 + i) % 3 == 0:
                continue  # break the ring up as it fades
            c.put(int(x), int(y), k)
        frames.append(c.image())
    return frames


# --------------------------------------------------------------------------- spark 8x8 x3
SPARK_FRAMES = [
    """
    ........
    ...Z....
    ..ZWz...
    ...zY...
    ....f...
    ........
    ........
    ........
    """,
    """
    ........
    ........
    ...Z....
    ..zWY...
    ...Y....
    ........
    ........
    ........
    """,
    """
    ........
    ........
    ........
    ...z....
    ........
    ........
    ........
    ........
    """,
]


# --------------------------------------------------------------------------- chunks 8x8 x4
CHUNK_FRAMES = [
    """
    ........
    .KKKK...
    KYffuK..
    KfffuK..
    KfuuqK..
    .KKKK...
    ........
    ........
    """,
    """
    ........
    ..KKK...
    .KYfuK..
    KYffuK..
    KfuuqK..
    .KqqK...
    ..KK....
    ........
    """,
    """
    ........
    ........
    .KKKKK..
    KYfffuK.
    KfuuuqK.
    .KKKKK..
    ........
    ........
    """,
    """
    ........
    ...KK...
    ..KYuK..
    .KYfuK..
    .KfuqK..
    ..KKK...
    ........
    ........
    """,
]


# --------------------------------------------------------------------------- glows
def glow(size: int, core: float = 0.18, levels: int = 4) -> Image.Image:
    """White radial halo with stepped alpha and Bayer dithering between steps."""
    h = w = size
    ys, xs = np.mgrid[0:h, 0:w]
    c = (size - 1) / 2.0
    r = np.sqrt((xs - c) ** 2 + (ys - c) ** 2) / (size / 2.0)
    t = np.clip(1.0 - r, 0.0, 1.0)
    inten = np.where(r < core, 1.0, np.clip(t / (1.0 - core), 0.0, 1.0) ** 0.75)
    thr = px.BAYER4[ys % 4, xs % 4]
    q = np.floor(inten * levels + thr * 0.999) / levels
    q = np.clip(q, 0.0, 1.0)
    arr = np.zeros((h, w, 4), dtype=np.uint8)
    arr[..., 0:3] = 255
    arr[..., 3] = (q * 255).astype(np.uint8)
    return Image.fromarray(arr, "RGBA")


def firefly_frames() -> list[Image.Image]:
    """Glow-bug: a bright core with a dithered lime halo (draw additively)."""
    frames = []
    for strength in (1.0, 0.6):
        arr = np.zeros((8, 8, 4), dtype=np.uint8)
        ys, xs = np.mgrid[0:8, 0:8]
        r = np.sqrt((xs - 3.5) ** 2 + (ys - 3.5) ** 2)
        thr = px.BAYER4[ys % 4, xs % 4]
        halo = (r < 3.9) & ((1.0 - r / 3.9) * strength * 1.6 > thr)
        q = px.color("Q")
        arr[halo] = (q[0], q[1], q[2], 170)
        arr[r < 1.6] = px.color("Q")
        arr[r < 0.8] = px.color("Z")
        frames.append(Image.fromarray(arr, "RGBA"))
    return frames


# --------------------------------------------------------------------------- write
def strip(frames: list[Image.Image], size: tuple[int, int]) -> Image.Image:
    return px.pack_sheet(frames, size, columns=len(frames), anchor="center")


def main() -> None:
    effects: list[tuple[str, list[Image.Image], tuple[int, int], float, bool]] = [
        ("fx_dust", dust_frames(), (8, 8), 18, False),
        ("fx_sparkle", sparkle_frames(), (8, 8), 12, True),
        ("fx_leaf", [px.sprite(g) for g in LEAF_FRAMES], (8, 8), 8, True),
        ("fx_pollen", [px.sprite(g) for g in POLLEN_FRAMES], (4, 4), 4, True),
        ("fx_impact", impact_frames(), (16, 16), 20, False),
        ("fx_ring", ring_frames(), (16, 8), 16, False),
        ("fx_spark", [px.sprite(g) for g in SPARK_FRAMES], (8, 8), 16, False),
        ("fx_chunk", [px.sprite(g) for g in CHUNK_FRAMES], (8, 8), 0, False),
        ("fx_firefly", firefly_frames(), (8, 8), 6, True),
        ("fx_glow", [glow(32)], (32, 32), 0, False),
        ("fx_glow_small", [glow(16, core=0.12, levels=3)], (16, 16), 0, False),
    ]
    anims: dict[str, dict] = {}
    for sid, frames, size, fps, loop in effects:
        rel = f"{FX_DIR}/{sid}.png"
        px.save_png(strip(frames, size), rel)
        px.preview_frames(frames, sid, scale=6, bg="d" if sid != "fx_firefly" else "D")
        anims[sid] = px.anim(list(range(len(frames))), fps=fps, loop=loop,
                             texture=px.res_path(rel), frame_size=list(size),
                             blend="add" if sid.startswith(("fx_glow", "fx_firefly")) else "mix")
    px.write_manifest("fx", f"{FX_DIR}/fx_dust.png", (8, 8), anims)
    print(f"fx: {len(anims)} effects")


if __name__ == "__main__":
    main()
