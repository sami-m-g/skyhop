"""Tilesets for the meadow (level 1) and dusk-forest (level 2) themes.

Writes assets/art/tiles/<theme>.png (18x18 grid) and assets/art/manifest/tiles_<theme>.json.

Terrain tiles are not hand-drawn one by one: every blob mask (47 per terrain) is rendered
from its 3x3 neighbourhood with a pixel-level material renderer. All features that touch
a tile border depend only on world geometry plus textures with an 18 px period, so any
two tiles that are neighbours in a level meet without a seam. Variants only change the
tile interior (pebbles, roots, rocks, grass jag), never the border pixels.

Run: tools/.venv/bin/python tools/art/gen_tiles.py   (or `make assets`)
Previews: /tmp/skyhop-preview/tiles_<theme>*.png
"""

from __future__ import annotations

import pathlib
import sys

import numpy as np
from scipy import ndimage

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import pixel as px  # noqa: E402

T = px.TILE
COLS = 12
SEED = 4127

N, E, S, W = 1, 2, 4, 8
NE, SE, SW, NW = 16, 32, 64, 128
FULL = 255
TOP = E | S | W | SE | SW  # 110: grass top in a long floor

# --------------------------------------------------------------------------- themes
# Color roles per theme (palette keys). Dusk is the meadow shapes under a sunset.
THEMES: dict[str, dict] = {
    "meadow": {
        "clear": "#a8dcfa",
        "grass_edge": "d", "grass_spark": "H", "grass_hi": "h", "grass_mid": "L",
        "grass_lo": "l", "grass_drip": "d",
        "soil_ink": "K", "soil_shadow": "e", "soil_dark": "e", "soil_base": "r",
        "soil_light": "o", "soil_hi": "O",
        "pebble": ["n", "m", "g", "G"], "root": ["o", "O"],
        "stone": {"ink": "K", "mortar": "n", "dark": "m", "base": "g", "light": "G",
                  "hi": "W", "rim": "W", "moss": ["l", "L"]},
        "wood": {"ink": "K", "dark": "e", "base": "o", "mid": "r", "light": "O", "hi": "y"},
    },
    "dusk": {
        "clear": "#3a2f6e",
        "grass_edge": "A", "grass_spark": "N", "grass_hi": "a", "grass_mid": "T",
        "grass_lo": "t", "grass_drip": "B",
        "soil_ink": "K", "soil_shadow": "k", "soil_dark": "k", "soil_base": "e",
        "soil_light": "r", "soil_hi": "o",
        "pebble": ["K", "n", "m", "g"], "root": ["r", "o"],
        "stone": {"ink": "K", "mortar": "k", "dark": "E", "base": "m", "light": "g",
                  "hi": "M", "rim": "N", "rim2": "M", "moss": ["t", "T"]},
        "wood": {"ink": "K", "dark": "e", "base": "r", "mid": "e", "light": "o", "hi": "O"},
    },
}


# --------------------------------------------------------------------------- masks
def blob_masks() -> list[int]:
    """The 47 reduced masks (corner bits only where both adjacent sides connect)."""
    out = []
    for sides in range(16):
        corners = []
        if sides & N and sides & E:
            corners.append(NE)
        if sides & S and sides & E:
            corners.append(SE)
        if sides & S and sides & W:
            corners.append(SW)
        if sides & N and sides & W:
            corners.append(NW)
        for bits in range(1 << len(corners)):
            m = sides
            for i, c in enumerate(corners):
                if bits & (1 << i):
                    m |= c
            out.append(m)
    return sorted(out)


def neighbourhood(mask: int) -> np.ndarray:
    """3x3 cell grid (bool) for a mask, center = (1, 1)."""
    g = np.zeros((3, 3), dtype=bool)
    g[1, 1] = True
    g[0, 1] = bool(mask & N)
    g[1, 2] = bool(mask & E)
    g[2, 1] = bool(mask & S)
    g[1, 0] = bool(mask & W)
    g[0, 2] = bool(mask & NE)
    g[2, 2] = bool(mask & SE)
    g[2, 0] = bool(mask & SW)
    g[0, 0] = bool(mask & NW)
    return g


def world_solid(mask: int) -> np.ndarray:
    cells = neighbourhood(mask)
    return np.kron(cells, np.ones((T, T), dtype=bool))


# --------------------------------------------------------------------------- key grids
class Grid:
    """A WxH array of palette keys ('' = transparent)."""

    def __init__(self, w: int, h: int) -> None:
        self.k = np.full((h, w), "", dtype="<U1")

    def image(self):
        h, w = self.k.shape
        arr = np.zeros((h, w, 4), dtype=np.uint8)
        for key in np.unique(self.k):
            if key == "":
                continue
            arr[self.k == key] = px.color(str(key))
        return px.from_array(arr)


def periodic_noise(seed: int, size: int = T, octaves: tuple[int, ...] = (1, 2, 3)) -> np.ndarray:
    """Smooth noise in [0, 1] that tiles exactly every `size` pixels on both axes."""
    r = px.rng(seed)
    ys, xs = np.mgrid[0:size, 0:size] / size
    v = np.zeros((size, size))
    for o in octaves:
        for _ in range(3):
            fx, fy = int(r.integers(-o, o + 1)), int(r.integers(1, o + 1))
            ph = r.uniform(0, 2 * np.pi)
            v += np.sin(2 * np.pi * (fx * xs + fy * ys) + ph) / o
    v -= v.min()
    return v / max(v.max(), 1e-9)


# --------------------------------------------------------------------------- soil texture
# Hand-placed 18x18 soil body (tiles on both axes): '.' base, 'd' dark chunk, 'l' a light
# fleck on the lit top-left of a chunk.
SOIL = """
..................
..ldd.............
..dddd............
...dd.............
..................
..................
...........ldd....
...........ddd....
..................
..................
....ld............
....dd............
..................
...............ld.
..............ddd.
..................
.......ldd........
........d.........
"""


def soil_texture(theme: dict, seed: int) -> np.ndarray:
    """18x18 tileable soil body (keys)."""
    del seed
    rows = SOIL.strip("\n").split("\n")
    legend = {".": theme["soil_base"], "d": theme["soil_dark"], "l": theme["soil_light"]}
    return np.array([[legend[c] for c in row] for row in rows], dtype="<U1")


# --------------------------------------------------------------------------- features
def stamp(grid: np.ndarray, art: str, x: int, y: int, legend: dict[str, str]) -> None:
    rows = [ln for ln in art.strip("\n").split("\n")]
    indent = min(len(ln) - len(ln.lstrip()) for ln in rows if ln.strip())
    rows = [ln[indent:] for ln in rows]
    for dy, row in enumerate(rows):
        for dx, ch in enumerate(row):
            if ch in ". ":
                continue
            yy, xx = y + dy, x + dx
            if 0 <= yy < grid.shape[0] and 0 <= xx < grid.shape[1]:
                grid[yy, xx] = legend.get(ch, ch)


PEBBLE_SMALL = """
.12.
1233
.33.
"""
PEBBLE_FLAT = """
.122.
12223
.3333
"""
ROCK_BIG = """
..0000..
.012220.
01222330
02223330
.033330.
..0000..
"""
BURROW = """
.00.
0kk0
.00.
"""


def pebble_legend(theme: dict) -> dict[str, str]:
    p = theme["pebble"]
    return {"0": theme["soil_ink"], "1": p[3], "2": p[2], "3": p[1], "k": theme["soil_ink"]}


def root(grid: np.ndarray, theme: dict, x0: int, y0: int, length: int, seed: int,
         down: bool) -> None:
    """A 1 px wandering root with a shadow pixel under it."""
    r = px.rng(seed)
    x, y = x0, y0
    lite, base = theme["root"][1], theme["root"][0]
    for i in range(length):
        if not (2 <= x < T - 2 and 1 <= y < T - 2):
            break
        grid[y, x] = lite if i % 3 else base
        if y + 1 < T - 1 and grid[y + 1, x] not in (lite, base):
            grid[y + 1, x] = theme["soil_dark"]
        if down:
            y += 1
            x += int(r.choice([-1, 0, 0, 1]))
        else:
            x += 1
            if r.random() < 0.35:
                y += int(r.choice([-1, 1]))


def interior_features(theme: dict, kind: str, variant: int) -> np.ndarray:
    """18x18 overlay ('' = none). Stays 2 px away from the borders. Feature positions are
    drawn from a per-variant seed, so neighbouring variants never line up in a row."""
    g = np.full((T, T), "", dtype="<U1")
    leg = pebble_legend(theme)
    r = px.rng(SEED + 100 * (1 if kind == "fill" else 2) + variant)

    def at(lo_x: int, hi_x: int, lo_y: int, hi_y: int) -> tuple[int, int]:
        return int(r.integers(lo_x, hi_x + 1)), int(r.integers(lo_y, hi_y + 1))

    if kind == "fill":
        if variant == 1:
            stamp(g, PEBBLE_SMALL, *at(2, 6, 2, 6), leg)
            stamp(g, PEBBLE_FLAT, *at(9, 12, 10, 13), leg)
        elif variant == 2:
            root(g, theme, 2, int(r.integers(4, 10)), 13, SEED + 21, down=False)
            root(g, theme, int(r.integers(8, 12)), 8, 6, SEED + 22, down=True)
        elif variant == 3:
            stamp(g, ROCK_BIG, *at(3, 7, 4, 9), leg)
        elif variant == 4:
            stamp(g, BURROW, *at(9, 12, 3, 6), {"0": theme["soil_shadow"],
                                                "k": theme["soil_ink"]})
            stamp(g, PEBBLE_SMALL, *at(2, 5, 10, 13), leg)
        elif variant == 5:
            stamp(g, PEBBLE_FLAT, *at(2, 6, 7, 11), leg)
        elif variant == 6:
            stamp(g, PEBBLE_SMALL, *at(10, 13, 3, 7), leg)
            root(g, theme, 3, int(r.integers(10, 13)), 9, SEED + 23, down=False)
    elif kind == "top":
        if variant == 1:
            root(g, theme, int(r.integers(3, 7)), 7, 8, SEED + 31, down=True)
            root(g, theme, int(r.integers(11, 14)), 7, 5, SEED + 32, down=True)
        elif variant == 2:
            stamp(g, PEBBLE_SMALL, *at(8, 13, 9, 13), leg)
        elif variant == 3:
            stamp(g, PEBBLE_FLAT, *at(2, 5, 10, 13), leg)
            root(g, theme, int(r.integers(12, 15)), 7, 6, SEED + 33, down=True)
        elif variant == 4:
            stamp(g, PEBBLE_SMALL, *at(3, 7, 11, 13), leg)
        elif variant == 5:
            root(g, theme, int(r.integers(6, 10)), 7, 7, SEED + 34, down=True)
    return g


# Grass band depth per column (period 18) and the 1 px notches in the surface.
GRASS_JAG = np.array([1, 2, 2, 1, 1, 4, 2, 1, 0, 1, 2, 1, 1, 5, 2, 1, 3, 1])
# Row-0 notches between grass blades (2-4 px blades, 1-2 px gaps) so the top silhouette
# reads as a tufted fringe, not a ruler-straight line.
TOP_NOTCH = np.array([0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 0, 0, 1, 0, 0, 1, 0, 0], dtype=bool)
# Left (lit) pixel of each blade gets the brightest grass tone.
BLADE_LIT = np.array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 1, 0], dtype=bool)
SPARK = np.array([0, 1, 1, 0, 0, 0, 1, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0], dtype=bool)
BOTTOM_NOTCH = np.array([0, 1, 0, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0], dtype=bool)
VARIANT_JAG = [
    np.zeros(T, dtype=int),
    np.array([0, 0, 0, 0, 1, 2, 1, 0, 0, 0, -1, 0, 1, 1, 0, 0, 0, 0]),
    np.array([0, 0, 0, 1, 1, 0, -1, -1, 0, 1, 2, 2, 1, 0, 0, 0, 0, 0]),
    np.array([0, 0, 0, -1, 0, 1, 1, 0, 0, 0, 0, 1, 2, 3, 1, 0, 0, 0]),
]


def shift_air(air: np.ndarray, dx: int, dy: int) -> np.ndarray:
    """air at (x+dx, y+dy) for every pixel (outside = edge replicate)."""
    pad = np.pad(air, 3, mode="edge")
    h, w = air.shape
    return pad[3 + dy: 3 + dy + h, 3 + dx: 3 + dx + w]


def render_ground(theme: dict, mask: int, variant: int = 0, kind: str = "") -> np.ndarray:
    solid0 = world_solid(mask)
    H, Wd = solid0.shape
    xs = np.arange(Wd)[None, :].repeat(H, 0)
    ys = np.arange(H)[:, None].repeat(Wd, 1)
    xm, ym = xs % T, ys % T
    air0 = ~solid0
    # --- geometry tweaks (all functions of world geometry + 18 px periodic patterns)
    surface = solid0 & shift_air(air0, 0, -1)
    solid = solid0.copy()
    solid[surface & TOP_NOTCH[xm]] = False
    # round outer corners
    corner = solid0 & (
        (shift_air(air0, 0, -1) & (shift_air(air0, -1, 0) | shift_air(air0, 1, 0)))
        | (shift_air(air0, 0, 1) & (shift_air(air0, -1, 0) | shift_air(air0, 1, 0)))
    )
    solid[corner] = False
    bottom = solid0 & shift_air(air0, 0, 1)
    solid[bottom & BOTTOM_NOTCH[xm]] = False
    # grass band: distance to air pixels that rest on soil
    surface_air = air0 & ~shift_air(air0, 0, 1)
    dist = ndimage.distance_transform_edt(~surface_air)
    jag = GRASS_JAG[xm].copy()
    if kind == "top":
        cx = (xs >= T) & (xs < 2 * T)
        jag = np.where(cx, jag + VARIANT_JAG[variant % len(VARIANT_JAG)][xm], jag)
    side_air = shift_air(air0, -1, 0) | shift_air(air0, 1, 0)
    side2 = side_air | shift_air(air0, -2, 0) | shift_air(air0, 2, 0)
    depth = 5.2 + jag + np.where(side2, 2.0, 0.0)
    grass = solid0 & (dist <= depth)
    # lip: soil is inset 1 px under the grass on exposed sides
    solid[side_air & solid0 & ~grass] = False
    air = ~solid

    g = Grid(Wd, H)
    k = g.k
    soil = soil_texture(theme, SEED)
    k[solid] = soil[ym[solid], xm[solid]]
    # shading bands in the soil (light from the top left)
    a_r, a_b, a_l, a_t = (shift_air(air, 1, 0), shift_air(air, 0, 1), shift_air(air, -1, 0),
                          shift_air(air, 0, -1))
    near_rb = shift_air(air, 2, 0) | shift_air(air, 0, 2) | shift_air(air, 1, 1)
    near_l = shift_air(air, -2, 0)
    under_grass = solid & ~grass & (np.roll(grass, 1, axis=0) | np.roll(grass, 2, axis=0))
    k[solid & near_l & ~grass] = theme["soil_light"]
    k[solid & near_rb & ~grass] = theme["soil_dark"]
    k[under_grass] = theme["soil_shadow"]
    k[under_grass & ~np.roll(grass, 1, axis=0) & (xm % 5 == 2)] = theme["soil_base"]
    k[solid & ~grass & (a_l | a_t)] = theme["soil_dark"]
    k[solid & ~grass & (a_r | a_b)] = theme["soil_ink"]
    # grass colors by distance to the surface (lit top, darker hanging strands)
    gd = np.where(grass & solid, dist, 99)
    k[grass & solid] = theme["grass_lo"]
    k[(gd <= 4.0)] = theme["grass_mid"]
    k[(gd <= 2.0)] = theme["grass_hi"]
    k[(gd <= 1.0) & SPARK[xm]] = theme["grass_spark"]
    blade_top = grass & solid & shift_air(air, 0, -1)
    k[blade_top & BLADE_LIT[xm]] = theme["grass_spark"]
    band_bottom = grass & solid & ~np.roll(grass, -1, axis=0)
    k[band_bottom & (gd > 2.5)] = theme["grass_drip"]
    k[grass & solid & (a_l | a_r) & (gd > 1.5)] = theme["grass_drip"]
    k[grass & solid & (a_r | a_b) & ~a_t & (gd > 1.5)] = theme["soil_ink"]
    k[air] = ""
    # interior features of the center tile
    if kind:
        feat = interior_features(theme, kind, variant)
        center = k[T:2 * T, T:2 * T]
        ok = (feat != "") & (center != "")
        cg = grass[T:2 * T, T:2 * T]
        ok &= ~cg
        # keep features away from soil edges
        cs = solid[T:2 * T, T:2 * T]
        ok &= ndimage.binary_erosion(cs, iterations=2, border_value=1)
        center[ok] = feat[ok]
    return k[T:2 * T, T:2 * T].copy()


# --------------------------------------------------------------------------- stone
# Masonry courses (6 px tall) with joints at these x positions (period 18).
COURSES = [(0, 6, (0, 10)), (6, 12, (5, 14)), (12, 18, (2, 11))]


def render_stone(theme: dict, mask: int, variant: int = 0) -> np.ndarray:
    st = theme["stone"]
    solid0 = world_solid(mask)
    H, Wd = solid0.shape
    xs = np.arange(Wd)[None, :].repeat(H, 0)
    ys = np.arange(H)[:, None].repeat(Wd, 1)
    xm, ym = xs % T, ys % T
    air0 = ~solid0
    solid = solid0.copy()
    corner = solid0 & (
        (shift_air(air0, 0, -1) | shift_air(air0, 0, 1))
        & (shift_air(air0, -1, 0) | shift_air(air0, 1, 0))
    )
    solid[corner] = False
    air = ~solid
    g = Grid(Wd, H)
    k = g.k
    # bricks: face, bevel highlight on the top-left of each brick, shade bottom-right
    face = np.full((T, T), st["base"], dtype="<U1")
    r = px.rng(SEED + 7)
    for y0, y1, joints in COURSES:
        face[y1 - 1, :] = st["mortar"]
        for jx in joints:
            face[y0:y1, jx] = st["mortar"]
        face[y0, :] = st["light"]
        for jx in joints:
            face[y0:y1 - 1, (jx + 1) % T] = st["light"]
            face[y0 + 1:y1 - 1, (jx - 1) % T] = st["dark"]
            face[y0, jx] = st["mortar"]
        face[y1 - 2, :] = np.where(face[y1 - 2, :] == st["base"], st["dark"], face[y1 - 2, :])
    # chips and speckles (2 px clusters)
    for _ in range(6):
        x, y = int(r.integers(1, T - 1)), int(r.integers(0, T))
        if face[y, x] == st["base"] and face[y, x + 1] == st["base"]:
            face[y, x] = st["dark"]
            face[y, x + 1] = st["dark"] if r.random() < 0.5 else st["light"]
    k[solid] = face[ym[solid], xm[solid]]
    a_r, a_b, a_l, a_t = (shift_air(air, 1, 0), shift_air(air, 0, 1), shift_air(air, -1, 0),
                          shift_air(air, 0, -1))
    a_t2 = shift_air(air, 0, -2)
    a_l2 = shift_air(air, -2, 0)
    k[solid & (a_t2 | a_l2)] = np.where(
        k[solid & (a_t2 | a_l2)] == st["mortar"], st["mortar"], st["light"])
    k[solid & (shift_air(air, 2, 0) | shift_air(air, 0, 2))] = st["dark"]
    if "rim2" in st:
        # sunset rim light: a second warm row under the top rim and down the lit left side
        warm = solid & (a_t2 | a_l2) & (k != st["mortar"])
        k[warm] = st["rim2"]
    k[solid & a_t] = st["rim"]
    k[solid & a_l & ~a_t] = st["hi"] if st["rim"] != st["hi"] else st["light"]
    k[solid & (a_r | a_b)] = st["ink"]
    # moss on top surfaces (periodic, so tiles join)
    moss = solid & a_t & np.isin(xm, [3, 4, 5, 6, 12, 13])
    k[moss] = st["moss"][1]
    moss2 = solid & shift_air(air, 0, -2) & np.isin(xm, [4, 5, 13])
    k[moss2] = st["moss"][0]
    k[air] = ""
    out = k[T:2 * T, T:2 * T].copy()
    if variant == 1 and mask == FULL:
        stamp(out, "\n.11.\n1..2\n.22.\n", 6, 7, {"1": st["dark"], "2": st["light"]})
    elif variant == 2 and mask == FULL:
        stamp(out, "\n1.\n.1\n..1\n", 10, 2, {"1": st["mortar"]})
    return out


# --------------------------------------------------------------------------- platforms
def render_plank(theme: dict, mask: int, stone: bool = False) -> np.ndarray:
    """One-way platform (top 6 px collide). mask uses E/W only."""
    g = np.full((T, T), "", dtype="<U1")
    if stone:
        st = theme["stone"]
        ink, dark, base, light, hi = st["ink"], st["dark"], st["base"], st["light"], st["rim"]
        mid = st["mortar"]
    else:
        wd = theme["wood"]
        ink, dark, base, light, hi, mid = wd["ink"], wd["dark"], wd["base"], wd["light"], \
            wd["hi"], wd["mid"]
    left_open = not (mask & W)
    right_open = not (mask & E)
    x0 = 1 if left_open else 0
    x1 = T - 2 if right_open else T - 1
    top, bot = 0, 6
    for y in range(top, bot + 1):
        for x in range(x0, x1 + 1):
            g[y, x] = base
    g[top, x0:x1 + 1] = hi
    g[top + 1, x0:x1 + 1] = light
    g[bot - 1, x0:x1 + 1] = mid
    g[bot, x0:x1 + 1] = ink
    if stone:
        for jx in (8,):
            g[top + 1:bot, jx] = mid
            g[top + 1:bot - 1, jx + 1] = light
        g[3, 3:5] = dark
        g[2, 13:15] = dark
    else:
        # grain lines and nails; plank joints at x = 0 / 9
        g[3, 2:7] = mid
        g[4, 10:15] = mid
        g[2, 12:14] = mid
        for jx in (9,):
            g[top + 1:bot, jx] = dark
        for nx in (2, 11):
            g[2, nx] = ink
        if not left_open:
            g[top + 1:bot, 0] = dark
    if left_open:
        g[top, x0] = ""
        g[top + 1:bot, x0] = dark
        g[bot, x0] = ""
        g[top + 1, x0] = light
    if right_open:
        g[top, x1] = ""
        g[top + 1:bot, x1] = ink
        g[bot, x1] = ""
    # under-structure: brackets at the open ends / beam in the middle
    if not stone:
        wd = theme["wood"]
        for bx, sign in ((3, 1), (T - 4, -1)):
            if (sign == 1 and left_open) or (sign == -1 and right_open):
                for i in range(5):
                    xx = bx + sign * i
                    g[bot + 1 + i, bx] = wd["mid"] if i else ink
                    g[bot + 1 + i, bx + sign] = ink
                    g[bot + 1, xx] = wd["dark"]
        if not left_open and not right_open:
            g[bot + 1, 2:16] = ""
    else:
        st = theme["stone"]
        g[bot + 1, x0 + 1:x1] = st["mortar"]
    return g


# --------------------------------------------------------------------------- decor
def grid_from(art: str, legend: dict[str, str]) -> np.ndarray:
    g = np.full((T, T), "", dtype="<U1")
    rows = [ln for ln in art.strip("\n").split("\n")]
    indent = min(len(ln) - len(ln.lstrip()) for ln in rows if ln.strip())
    rows = [ln[indent:] for ln in rows]
    y0 = T - len(rows)
    for dy, row in enumerate(rows):
        for dx, ch in enumerate(row):
            if ch in ". ":
                continue
            g[y0 + dy, dx] = legend.get(ch, ch)
    return g


TUFT_A = """
..................
..................
..................
..................
..................
..................
..................
..................
..................
..................
......1...........
...1..21...1......
...21.2213.21.....
....2122332213....
..1.22232332331...
...22223333333....
..2223333333332...
.22233333333333...
"""
TUFT_B = """
..................
..................
..................
..................
..................
..................
..................
..................
..................
..................
..................
..........1.......
.....1....21......
.....21..1221.....
......2212233.....
....1.2223333.....
.....22233333.....
....2223333333....
"""
TUFT_C = """
..................
..................
..................
..................
..................
..................
..................
.......1..........
.......21....1....
...1...21...12....
...21..221..2.....
....2..2231.2.1...
....21.22332213...
.1..22122333233...
..2.22223333333...
..2222233333333.1.
.222223333333333..
22223333333333333.
"""
FLOWER_A = """
..................
..................
..................
..................
..................
..................
..........aa......
.........abba.....
....aa...bcb4.....
...abba...44......
...bcb4....5......
....44.....5......
.....5....65......
.....5....5.......
.....56...5.......
.....5...65.......
....656.6565......
...66556655566....
"""
FLOWER_B = """
..................
..................
..................
..................
..................
..................
..................
..................
.......1..........
......121.........
......2224........
......2244.....1..
.......44.....121.
.......5......224.
.......56......4..
.....6.5.......5..
.....655.6....65..
....66556556.6556.
"""
FLOWER_C = """
..................
..................
..................
..................
..................
..................
..................
..................
..................
...........5......
..........55......
....5....5..1.....
.....5..5..121....
......55...242....
......5.....4.....
.....121..........
.....242...6......
.....64.6.656.....
"""
MUSH_A = """
..................
..................
..................
..................
..................
..................
..................
..................
..................
.....0000.........
....012230........
...01222330.......
...03333330.......
....00440..000....
.....0440.01230...
.....0450.03330...
....604550.0450...
...66605556045566.
"""
MUSH_B = """
..................
..................
..................
..................
..................
..................
..................
..................
..................
..................
..................
........000.......
.......01230......
.......03330......
........040.......
...000..040.......
..01230.0450......
..6045066045566...
"""
ROCK_A = """
..................
..................
..................
..................
..................
..................
..................
..................
..................
..................
..................
.....0000.........
....0m1122........
...012222330......
..01222233330.....
..02222333330.....
.6623333333306....
6666000000006666..
"""
ROCK_B = """
..................
..................
..................
..................
..................
..................
..................
..................
..................
..................
..................
..................
..................
.........000......
...000..01220.....
..0122001233306...
.6022330333330666.
6600000600000666..
"""
FENCE_L = """
..................
..................
..................
..................
..................
..................
..................
....00............
...0110...........
...0120...........
...01200000000000000
...01223333333333333
...0124444444444444
...01200000000000000
...01200000000000000
...01223333333333333
...0124444444444444
..6012066.6.6.66.666
"""
FENCE_M = """
..................
..................
..................
..................
..................
..................
..................
........00........
.......0110.......
.......0120.......
00000000120000000000
33333330122333333333
44444440124444444444
00000000120000000000
00000000120000000000
33333330122333333333
44444440124444444444
6.6.66.0120666.66.6.
"""
FENCE_R = """
..................
..................
..................
..................
..................
..................
..................
............00....
...........0110...
...........0120...
000000000000120...
333333333330122...
444444444440124...
000000000000120...
000000000000120...
333333333330122...
444444444440124...
6.66.6.66.6012066.
"""
LANTERN_TOP = """
..................
..................
..................
..................
..................
..................
..................
........00........
.......0aa0.......
......0aaaa0......
.....00000000.....
.....0yzZZz0......
.....0yzZZzy0.....
.....0yzzzzy0.....
.....0yyyyyy0.....
......000000......
........00........
........12........
"""
LANTERN_POST = """
........12........
........12........
........12........
........12........
........12........
........12........
........12........
........12........
........12........
........12........
........12........
........12........
........12........
........12........
........12........
.......0120.......
......001200......
....660122006.6...
"""


def make_decor(theme: dict, name: str) -> dict[str, np.ndarray]:
    dusk = name == "dusk"
    gl = {"1": theme["grass_spark"], "2": theme["grass_hi"], "3": theme["grass_mid"]}
    out: dict[str, np.ndarray] = {}
    out["deco_tuft_a"] = grid_from(TUFT_A, gl)
    out["deco_tuft_b"] = grid_from(TUFT_B, gl)
    out["deco_tuft_c"] = grid_from(TUFT_C, gl)
    stem = {"4": theme["grass_lo"], "5": theme["grass_lo"], "6": theme["grass_mid"]}
    out["deco_flower_a"] = grid_from(FLOWER_A, {**stem, "a": "W" if not dusk else "G",
                                                "b": "z" if not dusk else "g", "c": "Y",
                                                "4": "G" if not dusk else "m"})
    out["deco_flower_a"][out["deco_flower_a"] == "5"] = theme["grass_lo"]
    out["deco_flower_b"] = grid_from(FLOWER_B, {**stem, "1": "P", "2": "p", "4": "R"})
    out["deco_flower_c"] = grid_from(FLOWER_C, {**stem, "1": "V", "2": "X", "4": "x"})
    if dusk:
        out["deco_flower_c"] = grid_from(FLOWER_C, {**stem, "1": "Q", "2": "a", "4": "T"})
    mush = {"0": "K", "1": "a", "2": "T", "3": "t", "4": "J", "5": "i", "6": theme["grass_mid"]}
    if not dusk:
        mush = {"0": "K", "1": "y", "2": "O", "3": "o", "4": "J", "5": "i",
                "6": theme["grass_mid"]}
    out["deco_mushroom_a"] = grid_from(MUSH_A, mush)
    glow = {**mush, "1": "Q", "2": "a", "3": "T"} if dusk else {**mush, "1": "V", "2": "X",
                                                                 "3": "x"}
    out["deco_mushroom_b"] = grid_from(MUSH_B, glow)
    p = theme["pebble"]
    rock = {"0": "K", "1": p[3], "2": p[2], "3": p[1], "m": theme["grass_mid"],
            "6": theme["grass_mid"]}
    out["deco_rock_a"] = grid_from(ROCK_A, rock)
    out["deco_rock_b"] = grid_from(ROCK_B, rock)
    wd = theme["wood"]
    fence = {"0": "K", "1": wd["hi"], "2": wd["base"], "3": wd["light"], "4": wd["mid"],
             "6": theme["grass_mid"]}
    for fid, art in (("deco_fence_l", FENCE_L), ("deco_fence_m", FENCE_M),
                     ("deco_fence_r", FENCE_R)):
        g = grid_from("\n".join(r[:T] for r in art.strip("\n").split("\n")), fence)
        out[fid] = g
    lamp = {"0": "K", "a": wd["base"], "1": wd["light"], "2": wd["mid"],
            "6": theme["grass_mid"]}
    out["deco_lantern_top"] = grid_from(LANTERN_TOP, lamp)
    out["deco_lantern"] = grid_from(LANTERN_POST, lamp)
    return out


# Legend decor (level text): soft, low-contrast shapes that never read as solid.
def _lobe_centers(mask: int, lobes: list[tuple[float, float, float]]) -> list[tuple]:
    centers = [T + 9]
    if mask & W:
        centers.append(9)
    if mask & E:
        centers.append(2 * T + 9)
    return [(c + ox, oy, rr) for c in centers for ox, oy, rr in lobes]


def _lobed(mask: int, lobes: list[tuple[float, float, float]], keys: list[str],
           floor: int) -> tuple[np.ndarray, np.ndarray]:
    """Clustered shape across a 3-tile strip (E/W neighbours add their lobes so joined
    pieces read as one). Each lobe is lit on its top-left and darker on its bottom-right,
    which gives the soft 'cluster' look of foliage and clouds. Returns (mask, keys)."""
    ys, xs = np.mgrid[0:T, 0:3 * T]
    m = np.zeros((T, 3 * T), dtype=bool)
    tone = np.full((T, 3 * T), 1, dtype=int)
    owner = np.full((T, 3 * T), np.inf)
    for cx, cy, rr in sorted(_lobe_centers(mask, lobes), key=lambda c: c[1] - c[2]):
        dx, dy = xs + 0.5 - cx, ys + 0.5 - cy
        d = np.sqrt(dx * dx + dy * dy)
        inside = d <= rr
        m |= inside
        # lobes lower on screen are drawn over higher ones
        t = np.where((dx + dy) / rr < -0.55, 2, np.where((dx + dy) / rr > 0.75, 0, 1))
        tone = np.where(inside, t, tone)
        owner = np.where(inside, d, owner)
    m[floor:, :] = False
    tone = np.clip(tone + np.where(ys < 7, 1, 0) - np.where(ys > 13, 1, 0), 0, len(keys) - 1)
    g = np.full((T, 3 * T), "", dtype="<U1")
    g[m] = np.array(keys)[tone[m]]
    return m, g


def render_cloud(theme: dict, name: str, mask: int) -> np.ndarray:
    keys = ["F", "M", "N", "N"] if name == "dusk" else ["S", "c", "W", "W"]
    lobes = [(-5, 11, 4.5), (0, 8, 5.5), (6, 10, 4.5), (9, 12.5, 3.0), (-9, 13, 2.5)]
    m, g = _lobed(mask, lobes, keys, 16)
    base = np.zeros_like(m)
    for c in ([T + 9] + ([9] if mask & W else []) + ([2 * T + 9] if mask & E else [])):
        base[13:16, max(0, c - 10):c + 11] = True
    g[base & ~m] = keys[1]
    m |= base
    bottom = m & ~np.roll(m, -1, axis=0)
    g[bottom] = keys[0]
    return g[:, T:2 * T].copy()


def render_bush(theme: dict, name: str, mask: int) -> np.ndarray:
    """Rounded shrub of leaf clusters; masks 2/8/10 join neighbouring bushes."""
    # one ramp step below the grass (no h highlight): decoration never reads as solid
    keys = ["d", "l", "l", "L"] if name == "meadow" else ["A", "B", "t", "T"]
    lobes = [(0, 7, 4.5), (-5, 10, 4.0), (5, 9, 4.5), (-7, 14, 3.5), (2, 13, 4.5),
             (8, 14, 3.5), (-3, 15, 4.0)]
    m, g = _lobed(mask, lobes, keys, T)
    edge = m & ~np.roll(np.roll(m, -1, axis=0), -1, axis=1)
    g[edge] = keys[0]
    return g[:, T:2 * T].copy()


def render_hill(theme: dict, name: str) -> np.ndarray:
    """Small grassy mound (legend 'h'), softer than the terrain, with two tiny flowers."""
    keys = ["l", "L", "h"] if name == "meadow" else ["B", "t", "T"]
    m, g = _lobed(0, [(0, 19, 9.5), (-4, 18, 6.0), (4, 17.5, 6.5)], keys, T)
    g = g[:, T:2 * T].copy()
    dots = "Y" if name == "meadow" else "Q"
    g[13, 6] = dots
    g[11, 11] = "W" if name == "meadow" else "a"
    return g


# --------------------------------------------------------------------------- atlas
class Atlas:
    def __init__(self) -> None:
        self.cells: list[np.ndarray] = []

    def add(self, grid: np.ndarray) -> list[int]:
        self.cells.append(grid)
        i = len(self.cells) - 1
        return [i % COLS, i // COLS]

    def skip_to_row(self) -> None:
        while len(self.cells) % COLS:
            self.cells.append(np.full((T, T), "", dtype="<U1"))

    def image(self):
        rows = (len(self.cells) + COLS - 1) // COLS
        g = Grid(COLS * T, rows * T)
        for i, c in enumerate(self.cells):
            x, y = (i % COLS) * T, (i // COLS) * T
            g.k[y:y + T, x:x + T] = c
        return g.image()


def build_theme(name: str) -> dict:
    theme = THEMES[name]
    atlas = Atlas()
    masks = blob_masks()
    ground: dict[str, list] = {}
    for m in masks:
        kind = "fill" if m == FULL else ("top" if m == TOP else "")
        ground[str(m)] = [atlas.add(render_ground(theme, m, 0, kind))]
    # Variant lists repeat the plain tile so features stay occasional, not wallpaper.
    top0, fill0 = ground[str(TOP)][0], ground[str(FULL)][0]
    tops = [atlas.add(render_ground(theme, TOP, v, "top")) for v in (1, 2, 3, 4, 5)]
    fills = [atlas.add(render_ground(theme, FULL, v, "fill")) for v in (1, 2, 3, 4, 5, 6)]
    ground[str(TOP)] = [top0, tops[0], top0, tops[1], tops[3], top0, tops[2], top0, tops[4]]
    ground[str(FULL)] = [fill0, fills[0], fill0, fills[1], fills[4], fill0, fills[2], fill0,
                         fills[3], fill0, fills[5], fill0]
    atlas.skip_to_row()
    stone: dict[str, list] = {}
    for m in masks:
        stone[str(m)] = [atlas.add(render_stone(theme, m, 0))]
    for v in (1, 2):
        stone[str(FULL)].append(atlas.add(render_stone(theme, FULL, v)))
    atlas.skip_to_row()
    wood: dict[str, list] = {}
    slab: dict[str, list] = {}
    for m in (0, E, W, E | W):
        wood[str(m)] = [atlas.add(render_plank(theme, m))]
    for m in (0, E, W, E | W):
        slab[str(m)] = [atlas.add(render_plank(theme, m, stone=True))]
    atlas.skip_to_row()
    cloud: dict[str, list] = {}
    bush: dict[str, list] = {}
    for m in (0, E, W, E | W):
        cloud[str(m)] = [atlas.add(render_cloud(theme, name, m))]
    for m in (0, E, W, E | W):
        bush[str(m)] = [atlas.add(render_bush(theme, name, m))]
    hill = atlas.add(render_hill(theme, name))
    atlas.skip_to_row()
    decor_coords = {}
    for did, grid in make_decor(theme, name).items():
        decor_coords[did] = atlas.add(grid)
    img = atlas.image()
    tiles = {
        "ground_top": {"atlas": ground[str(TOP)][0], "collision": "solid", "terrain": "ground"},
        "ground": {"atlas": ground[str(FULL)][0], "collision": "solid", "terrain": "ground"},
        "block_solid": {"atlas": stone["0"][0], "collision": "solid", "terrain": "stone"},
        "platform": {"atlas": wood["0"][0], "collision": "one_way", "terrain": "wood"},
        "platform_stone": {"atlas": slab["0"][0], "collision": "one_way", "terrain": "slab"},
        "cloud": {"atlas": cloud["0"][0], "collision": "none", "terrain": "cloud"},
        "bush": {"atlas": bush["0"][0], "collision": "none", "terrain": "bush"},
        "hill": {"atlas": hill, "collision": "none"},
    }
    for did, c in decor_coords.items():
        tiles[did] = {"atlas": c, "collision": "none"}
    terrains = {
        "ground": {"mode": "match_corners_and_sides", "connects": ["stone"],
                   "edges_connect": True, "tiles": ground},
        "stone": {"mode": "match_corners_and_sides", "edges_connect": True, "tiles": stone},
        "wood": {"mode": "match_sides", "edges_connect": False, "tiles": wood},
        "slab": {"mode": "match_sides", "edges_connect": False, "tiles": slab},
        "cloud": {"mode": "match_sides", "edges_connect": False, "tiles": cloud},
        "bush": {"mode": "match_sides", "edges_connect": False, "tiles": bush},
    }
    return {"image": img, "tiles": tiles, "terrains": terrains, "clear": theme["clear"],
            "atlas": atlas}


def write(name: str, built: dict) -> None:
    rel = f"tiles/{name}.png"
    px.save_png(built["image"], rel)
    path = px.write_tiles_manifest(name, rel, built["tiles"], built["terrains"])
    data = __import__("json").loads(path.read_text())
    data["clear_color"] = built["clear"]
    data["_comment"] = ("Generated by tools/art/gen_tiles.py. Masks N=1 E=2 S=4 W=8 NE=16 "
                        "SE=32 SW=64 NW=128. deco_* tiles are scattered by LevelBuilder.")
    px.write_json(path, data)
    px.preview(built["image"], f"tiles_{name}", scale=3)


# --------------------------------------------------------------------------- map preview
def autotile_preview(name: str, built: dict, rows: list[str], bg: str) -> None:
    """Python mirror of ArtRegistry.paint_tiles for a quick look (no decor scatter)."""
    import json
    sheet = built["image"]
    data = json.loads((px.MANIFEST_DIR / f"tiles_{name}.json").read_text())
    h, w = len(rows), max(len(r) for r in rows)
    cells = {}
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            tid = {"#": "ground", "X": "block_solid", "=": "platform", "~": "cloud",
                   "*": "bush", "h": "hill", "_": "platform_stone"}.get(ch)
            if tid:
                cells[(x, y)] = tid
    out = px.new(w * T, h * T)
    base = px.dither_gradient(w * T, h * T, ["S", "c"]) if bg == "meadow" else \
        px.dither_gradient(w * T, h * T, ["E", "F", "M"])
    out.alpha_composite(base)

    def terr(tid: str) -> str:
        return data["tiles"][tid].get("terrain", "")

    for (x, y), tid in cells.items():
        t = terr(tid)
        if not t:
            ax, ay = data["tiles"][tid]["atlas"]
        else:
            tdef = data["terrains"][t]
            conn = set([t] + tdef.get("connects", []))
            corner = tdef["mode"] != "match_sides"

            def c(dx: int, dy: int) -> bool:
                nx, ny = x + dx, y + dy
                if (nx, ny) in cells:
                    return terr(cells[(nx, ny)]) in conn
                if ny < 0:
                    return False
                if nx < 0 or nx >= w or ny >= h:
                    return tdef.get("edges_connect", True)
                return False

            m = (N if c(0, -1) else 0) | (E if c(1, 0) else 0) | (S if c(0, 1) else 0) | \
                (W if c(-1, 0) else 0)
            if corner:
                if m & N and m & E and c(1, -1):
                    m |= NE
                if m & S and m & E and c(1, 1):
                    m |= SE
                if m & S and m & W and c(-1, 1):
                    m |= SW
                if m & N and m & W and c(-1, -1):
                    m |= NW
            else:
                m &= 15
            choices = tdef["tiles"].get(str(m)) or tdef["tiles"].get(str(m & 15)) or \
                list(tdef["tiles"].values())[0]
            hsh = ((x * 73856093) ^ (y * 19349663))
            ax, ay = choices[abs(hsh) % len(choices)]
        tile = sheet.crop((ax * T, ay * T, ax * T + T, ay * T + T))
        out.alpha_composite(tile, (x * T, y * T))
    px.preview(out, f"tiles_{name}_map", scale=3, bg=None)


SAMPLE_MAP = [
    "..............................",
    "..~~.........................",
    "...........====..............",
    "......................X......",
    "...####..............XX......",
    "...####.......___...XXX......",
    "......###....................",
    "..*..h.......**.....##.####..",
    "#####....######.##########...",
    "######..####################.",
    "##############################",
]


def main() -> None:
    for name in ("meadow", "dusk"):
        built = build_theme(name)
        write(name, built)
        autotile_preview(name, built, SAMPLE_MAP, name)
        print(f"tiles {name}: {len(built['atlas'].cells)} cells -> assets/art/tiles/{name}.png")


if __name__ == "__main__":
    main()
