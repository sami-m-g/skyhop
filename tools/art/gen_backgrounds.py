"""Parallax backdrops for the meadow (level 1) and dusk (level 2) themes.

Writes assets/art/backgrounds/<theme>_<layer>.png (384 px wide, tile seamlessly on x) and
assets/art/manifest/backgrounds.json with the ids bg_<theme>_{sky,far,clouds,mid,near}.

Every layer is drawn in screen space: the canvas is 384 x 232 and canvas row 8 is screen
row 0 (8 px of slack above and below hide camera shake). The ground surface of both levels
sits at screen y 180 when the camera rests on the floor; ParallaxBackdrop aligns each layer
for that camera position (see src/levels/parallax_backdrop.gd).

Everything that crosses x = 0 / 384 is computed with wrapped coordinates or with
functions whose period divides 384, so the strips repeat without a seam.

Run: tools/.venv/bin/python tools/art/gen_backgrounds.py   (or `make assets`)
Previews: /tmp/skyhop-preview/bg_<theme>.png (all layers composited)
"""

from __future__ import annotations

import pathlib
import sys

import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import pixel as px  # noqa: E402

WIDTH = 384
HEIGHT = 232
TOP = 8  # canvas row of screen row 0
SEED = 9051

LAYERS = ["sky", "far", "clouds", "mid", "near"]
# (motion_scale, autoscroll) per layer; z = index in LAYERS.
MOTION = {
    "sky": ([0.0, 0.0], None),
    "far": ([0.1, 0.05], None),
    "clouds": ([0.2, 0.03], [-5.0, 0.0]),
    "mid": ([0.35, 0.1], None),
    "near": ([0.6, 0.25], None),
}


# --------------------------------------------------------------------------- helpers
def blank() -> np.ndarray:
    return np.full((HEIGHT, WIDTH), "", dtype="<U1")


def to_image(g: np.ndarray):
    arr = np.zeros(g.shape + (4,), dtype=np.uint8)
    for key in np.unique(g):
        if key:
            arr[g == key] = px.color(str(key))
    return px.from_array(arr)


def sy(screen_y: float) -> int:
    """Canvas row of a screen row."""
    return int(round(screen_y)) + TOP


def bayer(h: int, w: int) -> np.ndarray:
    return px.BAYER4[np.arange(h)[:, None] % 4, np.arange(w)[None, :] % 4]


def periodic_profile(seed: int, base: float, amp: float, roughness: float = 0.55,
                     start: int = 6) -> np.ndarray:
    """Wrapping midpoint-displacement ridge: WIDTH heights (screen y), period WIDTH."""
    r = px.rng(seed)
    pts = list(r.uniform(-1, 1, start))
    scale = 1.0
    while len(pts) < WIDTH:
        scale *= roughness
        new = []
        for i, p in enumerate(pts):
            q = pts[(i + 1) % len(pts)]
            new += [p, (p + q) / 2 + r.uniform(-1, 1) * scale]
        pts = new
    xs = np.linspace(0, len(pts), WIDTH, endpoint=False)
    arr = np.array(pts)
    i0 = np.floor(xs).astype(int) % len(pts)
    i1 = (i0 + 1) % len(pts)
    f = xs - np.floor(xs)
    prof = arr[i0] * (1 - f) + arr[i1] * f
    prof = (prof - prof.min()) / max(prof.max() - prof.min(), 1e-9)
    return base - prof * amp


def smooth_profile(prof: np.ndarray, sigma: float) -> np.ndarray:
    """Gaussian-smooth a periodic profile (wraps at the seam), keeping its range."""
    from scipy.ndimage import gaussian_filter1d
    return gaussian_filter1d(prof, sigma, mode="wrap")


def banded(stops: list[tuple[str, float]], band: float = 5.0) -> np.ndarray:
    """Vertical sky of flat tone steps. stops = [(key, screen_y where the NEXT key
    starts), ..., (last_key, inf)]. Only a thin Bayer band of `band` px straddles each
    boundary, so most of the sky is clean flat colour (no screen-door pattern)."""
    g = blank()
    rows = (np.arange(HEIGHT)[:, None] - TOP).repeat(WIDTH, 1).astype(float)
    thr = bayer(HEIGHT, WIDTH)
    g[:] = stops[0][0]
    for i in range(1, len(stops)):
        edge = stops[i - 1][1]
        t = np.clip((rows - (edge - band / 2)) / band, 0, 1)
        g[thr < t] = stops[i][0]
    return g


def sine_profile(base: float, terms: list[tuple[int, float, float]]) -> np.ndarray:
    """Smooth periodic profile: terms of (cycles per WIDTH, amplitude, phase)."""
    x = np.arange(WIDTH)
    y = np.full(WIDTH, base, dtype=float)
    for k, a, ph in terms:
        y -= a * np.sin(2 * np.pi * k * x / WIDTH + ph)
    return y


def fill_below(g: np.ndarray, prof: np.ndarray, key: str) -> np.ndarray:
    """Fill every column from the profile (screen y) to the bottom. Returns the mask."""
    rows = np.arange(HEIGHT)[:, None]
    m = rows >= (np.round(prof).astype(int)[None, :] + TOP)
    g[m] = key
    return m


def wrap_dx(xs: np.ndarray, cx: float) -> np.ndarray:
    d = (xs + 0.5 - cx) % WIDTH
    return np.where(d > WIDTH / 2, d - WIDTH, d)


def disc_mask(cx: float, cy: float, rx: float, ry: float | None = None) -> np.ndarray:
    ry = rx if ry is None else ry
    ys, xs = np.mgrid[0:HEIGHT, 0:WIDTH]
    dx = wrap_dx(xs, cx)
    dy = ys + 0.5 - (cy + TOP)
    return (dx / rx) ** 2 + (dy / ry) ** 2 <= 1.0


def slope_light(prof: np.ndarray, depth: np.ndarray, spread: float = 0.6) -> np.ndarray:
    """True where a terrain face points left (lit from the top left). Compares the ridge
    height left and right of each pixel at a distance that grows with depth, so the lit
    and shadow faces split along diagonal ridge lines."""
    h, w = depth.shape
    xs = np.arange(w)[None, :].repeat(h, 0)
    d = (2 + depth * spread).astype(int)
    left = prof[(xs - d) % w]
    right = prof[(xs + d) % w]
    return left > right


def pine(g: np.ndarray, x0: int, base: float, height: int, body: str, rim: str | None,
         dark: str | None = None, width: float = 0.42) -> None:
    """Layered pine silhouette with jagged tiers; rim pixels on the left (lit) edge."""
    top = base - height
    tiers = max(2, height // 6)
    for yy in range(int(top), int(base) + 1):
        t = (yy - top) / max(height, 1)
        tier_t = (t * tiers) % 1.0
        half = max(0.0, (t * height) * width * (0.55 + 0.45 * tier_t))
        if yy > base - 2:
            half = 1
        x_a, x_b = int(np.floor(x0 - half)), int(np.ceil(x0 + half))
        for xx in range(x_a, x_b + 1):
            cy = yy + TOP
            if 0 <= cy < HEIGHT:
                g[cy, xx % WIDTH] = body
        cy = yy + TOP
        if 0 <= cy < HEIGHT:
            if rim and half >= 1 and yy < base - 2:
                g[cy, x_a % WIDTH] = rim
            if dark and half >= 2 and yy < base - 2:
                g[cy, x_b % WIDTH] = dark


def round_tree(g: np.ndarray, x0: int, base: float, r: float, trunk_h: int, keys: dict) -> None:
    """Lollipop tree: trunk + clustered round canopy lit from the top left."""
    for yy in range(int(base) - trunk_h, int(base) + 1):
        g[yy + TOP, x0 % WIDTH] = keys["trunk"]
    cy = base - trunk_h - r + 1
    ys, xs = np.mgrid[0:HEIGHT, 0:WIDTH]
    dx = wrap_dx(xs, x0 + 0.5)
    dy = ys + 0.5 - (cy + TOP)
    m = dx * dx + dy * dy <= r * r
    g[m] = keys["body"]
    lit = m & ((dx + dy) < -r * 0.35)
    g[lit] = keys["lit"]
    shade = m & ((dx + dy) > r * 0.6)
    g[shade] = keys["shade"]


def foliage_band(g: np.ndarray, prof: np.ndarray, keys: tuple[str, str, str], seed: int,
                 spacing: int = 10, rmin: float = 4.0, rmax: float = 7.0) -> None:
    """A row of overlapping leaf clusters along a profile; each cluster is lit on its
    top-left and shaded bottom-right. keys = (shade, body, lit). Fills below the band."""
    r = px.rng(seed)
    ys, xs = np.mgrid[0:HEIGHT, 0:WIDTH]
    for cx in range(0, WIDTH, spacing):
        x = cx + float(r.uniform(-2, 2))
        rad = float(r.uniform(rmin, rmax))
        cy = prof[int(x) % WIDTH] + rad * 0.7
        dx = wrap_dx(xs, x)
        dy = ys + 0.5 - (cy + TOP)
        inside = dx * dx + dy * dy <= rad * rad
        tone = np.where((dx + dy) / rad < -0.45, 2, np.where((dx + dy) / rad > 0.7, 0, 1))
        g[inside] = np.array(keys)[tone[inside]]
    fill_below(g, prof + rmax, keys[1])


# --------------------------------------------------------------------------- clouds
def cumulus(g: np.ndarray, cx: float, cy: float, w: float, keys: tuple[str, str, str, str],
            seed: int, flat: bool = True) -> None:
    """Puffy cloud: overlapping lobes, flat base, lit top-left, shaded underside.
    keys = (shadow, body, light, highlight)."""
    r = px.rng(seed)
    n = max(3, int(w / 9))
    lobes = []
    for i in range(n):
        t = (i + 0.5) / n
        lx = cx - w / 2 + t * w + r.uniform(-2, 2)
        rad = (0.35 + 0.65 * np.sin(np.pi * t)) * w * 0.22 + r.uniform(0, 3)
        lobes.append((lx, cy - rad * 0.45, rad))
    ys, xs = np.mgrid[0:HEIGHT, 0:WIDTH]
    m = np.zeros((HEIGHT, WIDTH), dtype=bool)
    tone = np.zeros((HEIGHT, WIDTH), dtype=int)
    for lx, ly, rad in sorted(lobes, key=lambda lb: -lb[2]):
        dx = wrap_dx(xs, lx)
        dy = ys + 0.5 - (ly + TOP)
        inside = dx * dx + dy * dy <= rad * rad
        t = np.where((dx + dy) / rad < -0.5, 3, np.where((dx + 1.5 * dy) / rad > 0.55, 1, 2))
        m |= inside
        tone = np.where(inside, t, tone)
    if flat:
        m &= ys < cy + TOP + 2
    base = m & (ys >= cy + TOP - 1)
    tone = np.where(base, 0, tone)
    g[m] = np.array(keys)[tone[m]]


def streak(g: np.ndarray, cx: float, cy: float, w: float, keys: tuple[str, str],
           thick: int = 2) -> None:
    """Thin stratus band (two tones: underside lit, top darker)."""
    ys, xs = np.mgrid[0:HEIGHT, 0:WIDTH]
    dx = wrap_dx(xs, cx)
    yy = ys - (cy + TOP)
    half = w / 2 * np.sqrt(np.clip(1 - (yy / (thick + 1.0)) ** 2, 0, 1))
    m = (np.abs(dx) <= half) & (np.abs(yy) <= thick)
    g[m] = keys[0]
    g[m & (yy >= thick - 1)] = keys[1]


# --------------------------------------------------------------------------- meadow
def meadow() -> dict[str, np.ndarray]:
    L: dict[str, np.ndarray] = {}
    ys, xs = np.mgrid[0:HEIGHT, 0:WIDTH]
    thr = bayer(HEIGHT, WIDTH)
    # sky: flat tone steps with thin dither seams; sun upper right with a flat halo ring
    sky = banded([("s", 44), ("S", 150), ("c", np.inf)], band=6)
    sun_x, sun_y = 300, 36
    d = np.sqrt(wrap_dx(xs, sun_x) ** 2 + (ys + 0.5 - (sun_y + TOP)) ** 2)
    halo_out = (d < 24) & (thr < np.clip((24 - d) / 4.0, 0, 1))
    sky[halo_out & np.isin(sky, ["s"])] = "S"
    sky[(d < 19.5) & (thr < np.clip((19.5 - d) / 3.0, 0, 1))] = "c"
    sky[d < 11.5] = "z"
    sky[(d < 11.5) & (wrap_dx(xs, sun_x - 2) ** 2 + (ys + 0.5 - (sun_y - 2 + TOP)) ** 2
                      < 7.5 ** 2)] = "Z"
    rim = (d < 11.5) & (d >= 9.5) & (wrap_dx(xs, sun_x) + (ys + 0.5 - sun_y - TOP) > 5)
    sky[rim] = "Y"
    L["sky"] = sky

    # far: blue distant peaks with clean snow caps, a lower teal range in front.
    far = blank()
    rows = np.arange(HEIGHT)[:, None].repeat(WIDTH, 1)
    raw = periodic_profile(SEED + 1, 118, 52, 0.5)
    back = np.round(smooth_profile(raw, 2.2))
    m_back = fill_below(far, back, "s")
    depth_b = np.clip(rows - (back[None, :] + TOP), 0, None)
    lit_b = slope_light(back, depth_b, 1.2)
    # shadow faces one step darker (the lit faces keep the body tone, so the range never
    # dissolves into the pale sky behind it)
    far[m_back & ~lit_b & (depth_b > 1) & (depth_b < 24 + (back[None, :] - 70) * 0.3)] = "b"
    # snow: above a wavy snowline, at most 14 px down from the ridge
    cols = np.arange(WIDTH)
    snowline = 96 + 3.0 * np.sin(2 * np.pi * cols * 7 / WIDTH) + 2.0 * np.sin(
        2 * np.pi * cols * 17 / WIDTH + 1.3)
    snow = m_back & ((rows - TOP) < snowline[None, :]) & (depth_b < 14)
    far[snow & lit_b] = "W"
    far[snow & ~lit_b] = "c"
    front = np.round(smooth_profile(periodic_profile(SEED + 2, 142, 24, 0.45), 3.0))
    m_front = fill_below(far, front, "T")
    depth_f = np.clip(rows - (front[None, :] + TOP), 0, None)
    lit_f = slope_light(front, depth_f, 1.2)
    far[m_front & lit_f] = "a"
    # haze: the back range fades to the horizon tone in one thin seam, clipped to its shape
    seam_f = np.clip((rows - sy(160)) / 5.0, 0, 1)
    far[m_front & (thr < seam_f)] = "a"
    L["far"] = far

    # clouds: a few big cumulus + streaks, wrapped across the seam
    cl = blank()
    keys = ("S", "c", "W", "W")
    for i, (cx, cy, w) in enumerate([(40, 52, 70), (178, 30, 54), (262, 70, 44),
                                     (350, 22, 40), (110, 88, 30)]):
        cumulus(cl, cx, cy, w, keys, SEED + 10 + i)
    streak(cl, 230, 44, 60, ("c", "W"), 1)
    streak(cl, 80, 14, 44, ("c", "W"), 1)
    L["clouds"] = cl

    # mid: rolling hills with contour furrows, little round trees and a few poplars
    mid = blank()
    hills = sine_profile(146, [(2, 7, 0.3), (3, 5, 1.9), (7, 2, 0.7)])
    m_h = fill_below(mid, hills, "L")
    depth_h = np.clip(rows - (hills[None, :] + TOP), 0, None)
    lit_h = slope_light(hills, depth_h, 1.5)
    mid[m_h & lit_h] = "h"
    mid[m_h & (depth_h < 1)] = "h"
    # furrows follow the hill contour (curved lines, never blocky steps)
    furrow = m_h & (depth_h > 7) & (depth_h % 8 == 0)
    mid[furrow & ~lit_h] = "l"
    mid[furrow & lit_h] = "L"
    r = px.rng(SEED + 20)
    tree_keys = {"trunk": "r", "body": "l", "lit": "L", "shade": "d"}
    for x0 in range(8, WIDTH, 23):
        x = int(x0 + r.integers(-6, 7))
        base = hills[x % WIDTH] + 2
        if r.random() < 0.3:
            pine(mid, x, base, int(r.integers(12, 17)), "l", "L", "d", width=0.25)
        else:
            round_tree(mid, x, base, float(r.uniform(3.5, 5.5)), 3, tree_keys)
    L["mid"] = mid

    # near: a darker, cooler bush and tree line just behind the playfield, so the
    # playfield greens (L h H) own the bright, saturated range.
    near = blank()
    bushes = sine_profile(164, [(4, 4, 0.2), (9, 2.5, 1.1), (16, 1.5, 2.0)])
    for x in (52, 170, 300):
        round_tree(near, x, bushes[x] + 4, 10.0, 5, {"trunk": "e", "body": "d", "lit": "l",
                                                      "shade": "v"})
    foliage_band(near, bushes, ("v", "d", "l"), SEED + 25, spacing=9, rmin=4.5, rmax=7.5)
    foliage_band(near, bushes + 9, ("v", "v", "d"), SEED + 26, spacing=8, rmin=4, rmax=6)
    fill_below(near, bushes + 16, "v")
    L["near"] = near
    return L


# --------------------------------------------------------------------------- dusk
def dusk() -> dict[str, np.ndarray]:
    L: dict[str, np.ndarray] = {}
    sky = blank()
    grad = px.to_array(px.dither_gradient(WIDTH, HEIGHT, ["D", "E", "F", "M", "N", "N"]))
    for key in ("D", "E", "F", "M", "N"):
        hit = np.all(grad[:, :, :3] == np.array(px.color(key)[:3]), axis=2)
        sky[hit] = key
    ys, xs = np.mgrid[0:HEIGHT, 0:WIDTH]
    thr = bayer(HEIGHT, WIDTH)
    # stars in the dark top band
    r = px.rng(SEED + 30)
    for _ in range(38):
        x, y = int(r.integers(0, WIDTH)), int(r.integers(2, 70))
        if sky[y + TOP, x] in ("D", "E"):
            sky[y + TOP, x] = "c" if r.random() < 0.35 else "V"
    # crescent moon, upper left
    moon = disc_mask(70, 32, 9) & ~disc_mask(74, 29, 8)
    sky[moon] = "c"
    sky[moon & disc_mask(67, 36, 4)] = "G"
    # giant low sun with a dithered glow and horizontal cloud gaps
    sun_x, sun_y, rad = 250, 112, 30
    d = np.sqrt(wrap_dx(xs, sun_x) ** 2 + (ys + 0.5 - (sun_y + TOP)) ** 2)
    sky[(d < rad + 26) & (thr < np.clip((rad + 26 - d) / 30, 0, 1) * 0.7)] = "N"
    sun = d < rad
    sky[sun] = "z"
    sky[sun & (d < rad - 6) & ((ys - TOP) < sun_y - 8)] = "Z"
    sky[sun & ((ys - TOP) > sun_y - 4)] = "N"
    sky[sun & ((ys - TOP) > sun_y + 14)] = "M"
    L["sky"] = sky

    far = blank()
    rows = np.arange(HEIGHT)[:, None].repeat(WIDTH, 1)
    back = periodic_profile(SEED + 3, 146, 34, 0.45)
    m_back = fill_below(far, back, "F")
    depth_b = np.clip(rows - (back[None, :] + TOP), 0, None)
    lit_b = slope_light(back, depth_b, 0.7)
    far[m_back & lit_b & (depth_b < 3)] = "M"
    haze = np.clip((rows - sy(140)) / 36.0, 0, 1)
    far[m_back & (thr < haze * 0.6)] = "M"
    far[rows >= sy(184)] = "M"
    L["far"] = far

    cl = blank()
    for cx, cy, w in [(30, 60, 120), (210, 40, 90), (330, 84, 70), (120, 100, 60),
                      (280, 112, 50)]:
        streak(cl, cx, cy, w, ("F", "M"), 2)
        streak(cl, cx + w * 0.2, cy + 5, w * 0.6, ("M", "N"), 1)
    streak(cl, 150, 72, 70, ("F", "N"), 2)
    L["clouds"] = cl

    mid = blank()
    hills = sine_profile(156, [(2, 6, 1.0), (5, 4, 0.2), (11, 1.5, 0.5)])
    m_h = fill_below(mid, hills, "E")
    r = px.rng(SEED + 41)
    for x0 in range(4, WIDTH, 9):
        x = int(x0 + r.integers(-3, 4))
        h = int(r.integers(14, 30))
        pine(mid, x, hills[x % WIDTH] + 3, h, "E", "F", None, width=0.3)
    mid[m_h & (thr < np.clip((rows - sy(166)) / 30.0, 0, 1) * 0.4)] = "F"
    L["mid"] = mid

    near = blank()
    ground = sine_profile(172, [(3, 3, 0.4), (8, 2, 1.3)])
    m_n = fill_below(near, ground, "A")
    r = px.rng(SEED + 42)
    for x0 in range(0, WIDTH, 16):
        x = int(x0 + r.integers(-4, 5))
        h = int(r.integers(26, 52))
        pine(near, x, ground[x % WIDTH] + 4, h, "A", "B", "K", width=0.36)
    # low ferns along the foot
    for cx in range(0, WIDTH, 10):
        near[disc_mask(cx + 5, ground[cx] + 2, 6, 4)] = "A"
    del m_n
    L["near"] = near
    return L


# --------------------------------------------------------------------------- output
def write_all() -> None:
    animations = {}
    for theme, layers in (("meadow", meadow()), ("dusk", dusk())):
        comp = px.new(WIDTH, HEIGHT)
        for z, name in enumerate(LAYERS):
            img = to_image(layers[name])
            rel = f"backgrounds/{theme}_{name}.png"
            px.save_png(img, rel)
            comp.alpha_composite(img)
            motion, auto = MOTION[name]
            extra: dict = {"texture": px.res_path(rel), "motion_scale": motion, "z": z,
                           "repeat": True}
            if auto:
                extra["autoscroll"] = auto
            if theme == "dusk" and name == "near":
                extra["fireflies"] = 18
            animations[f"bg_{theme}_{name}"] = px.anim([0], fps=0, loop=False,
                                                       offset=(0, -TOP), **extra)
        px.preview(comp, f"bg_{theme}", scale=3, bg=None)
    px.write_manifest("backgrounds", "", (0, 0), animations,
                      _comment="Generated by tools/art/gen_backgrounds.py. offset = screen "
                               "position of the layer's top-left when the camera rests on "
                               "the level floor; ParallaxBackdrop applies it.")


if __name__ == "__main__":
    write_all()
    print("backgrounds: meadow + dusk -> assets/art/backgrounds/")
