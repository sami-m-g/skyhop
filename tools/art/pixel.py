"""Shared pixel-art toolkit for Skyhop asset generators (tools/art/gen_*.py).

Everything here is deterministic: no global randomness, use `rng(seed)` for noise.

Typical generator:

    import sys, pathlib
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
    import pixel as px

    BODY = '''
    ..KKKK..
    .KjJJjK.
    .KjJKjK.
    ..KKKK..
    '''
    frame = px.sprite(BODY)                 # palette keys -> RGBA image
    frame = px.outline(frame)               # auto 1 px outline (if the grid has none)
    sheet = px.pack_sheet([frame, px.mirror(frame)], (24, 24))
    px.save_png(sheet, "characters/demo.png")
    px.write_manifest("demo", "characters/demo.png", (24, 24),
                      {"demo_idle": px.anim([0, 1], fps=6)})
    px.preview(sheet, "demo")               # /tmp/skyhop-preview/demo.png at 4x

Palette keys (one char each) are listed in PALETTE and docs/ART_DIRECTION.md.
'.' and ' ' are transparent in ASCII grids.
"""

from __future__ import annotations

import json
import math
import pathlib
from typing import Iterable, Mapping, Sequence

import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[2]
ASSETS = ROOT / "assets" / "art"
MANIFEST_DIR = ASSETS / "manifest"
PALETTE_PNG = ASSETS / "palette.png"
PREVIEW_DIR = pathlib.Path("/tmp/skyhop-preview")

TILE = 18
CHAR = 24
BIG_W, BIG_H = 24, 32

# --------------------------------------------------------------------------- palette
# (key, name, hex). Order is the order of palette.png (8 columns x 6 rows).
# Ramps run dark -> light; shadows lean cool/purple, highlights lean warm/yellow.
PALETTE: list[tuple[str, str, str]] = [
    # ink + cool stone ramp
    ("K", "ink", "#1a1423"),
    ("k", "plum_shadow", "#33223f"),
    ("n", "stone_0", "#3d3d5c"),
    ("m", "stone_1", "#5b6382"),
    ("g", "stone_2", "#8590ad"),
    ("G", "stone_3", "#b9c3d4"),
    ("W", "bone_white", "#f4f1e8"),
    ("e", "wood_0", "#4a2a33"),
    # wood / earth ramp
    ("r", "wood_1", "#74402f"),
    ("o", "wood_2", "#a7653a"),
    ("O", "wood_3", "#d39a55"),
    ("y", "sand", "#ecc58a"),
    # leaf / grass ramp
    ("v", "leaf_0", "#183a3a"),
    ("d", "leaf_1", "#1f5c45"),
    ("l", "leaf_2", "#2f8a46"),
    ("L", "leaf_3", "#69b844"),
    ("h", "leaf_4", "#b5dd5b"),
    ("H", "leaf_5", "#eef49a"),
    # day sky
    ("b", "sky_0", "#3a6fc4"),
    ("s", "sky_1", "#67a9ee"),
    ("S", "sky_2", "#a8dcfa"),
    ("c", "sky_3", "#e1f5fc"),
    # sun / gold ramp
    ("u", "sun_0", "#b2472a"),
    ("f", "sun_1", "#e5772e"),
    ("Y", "sun_2", "#ffb833"),
    ("z", "sun_3", "#ffe680"),
    ("Z", "sun_4", "#fffbd1"),
    # berry red ramp
    ("q", "berry_0", "#5c1a35"),
    ("R", "berry_1", "#a32a44"),
    ("p", "berry_2", "#e04f5f"),
    ("P", "berry_3", "#ff9a8a"),
    # cream (Pip's body)
    ("i", "cream_0", "#c79f8a"),
    ("j", "cream_1", "#f2d6b3"),
    ("J", "cream_2", "#fff3dc"),
    # violet
    ("x", "violet_0", "#4b2f6b"),
    ("X", "violet_1", "#7b4fa0"),
    ("V", "violet_2", "#b884d1"),
    # teal
    ("t", "teal_0", "#1e6f78"),
    ("T", "teal_1", "#3fb2a6"),
    ("a", "teal_2", "#9be8d0"),
    # dusk variant (level 2)
    ("D", "dusk_sky_0", "#1d1b45"),
    ("E", "dusk_sky_1", "#3a2f6e"),
    ("F", "dusk_sky_2", "#7a4a8f"),
    ("M", "dusk_rose", "#d4697a"),
    ("N", "dusk_peach", "#ffa57a"),
    ("A", "dusk_leaf_0", "#1b2b40"),
    ("B", "dusk_leaf_1", "#2c4a52"),
    ("Q", "firefly", "#d8ff8a"),
]

TRANSPARENT_KEYS = {".", " "}

# Named ramps, dark -> light. Use ramp_step() to move along them.
RAMPS: dict[str, list[str]] = {
    "ink": ["K", "k"],
    "stone": ["K", "n", "m", "g", "G", "W"],
    "wood": ["K", "e", "r", "o", "O", "y"],
    "leaf": ["v", "d", "l", "L", "h", "H"],
    "sky": ["b", "s", "S", "c"],
    "sun": ["u", "f", "Y", "z", "Z"],
    "berry": ["q", "R", "p", "P"],
    "cream": ["k", "i", "j", "J"],
    "violet": ["k", "x", "X", "V"],
    "teal": ["v", "t", "T", "a"],
    "dusk_sky": ["D", "E", "F", "M", "N"],
    "dusk_leaf": ["A", "B", "t", "T"],
}

# Meadow key -> dusk key, for re-coloring meadow tiles / backdrops into the dusk theme.
DUSK_REMAP: dict[str, str] = {
    "v": "A", "d": "A", "l": "B", "L": "t", "h": "T", "H": "a",
    "b": "D", "s": "E", "S": "F", "c": "M",
    "o": "r", "O": "o", "y": "O",
    "G": "g", "W": "G",
    "z": "N", "Z": "z",
}

_HEX = {k: h for k, _, h in PALETTE}
_NAMES = {n: k for k, n, _ in PALETTE}


def hex_to_rgba(value: str, alpha: int = 255) -> tuple[int, int, int, int]:
    value = value.lstrip("#")
    return (int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16), alpha)


def load_palette(path: pathlib.Path | str | None = None) -> dict[str, tuple[int, int, int, int]]:
    """Key -> RGBA. Reads palette.png (8x6 swatches, PALETTE order) when present, so a
    tweak to the PNG propagates; otherwise uses the hex values above."""
    out = {k: hex_to_rgba(h) for k, _, h in PALETTE}
    p = pathlib.Path(path) if path else PALETTE_PNG
    if p.exists():
        img = Image.open(p).convert("RGBA")
        cols = 8
        sw = img.width // cols
        for i, (k, _, _) in enumerate(PALETTE):
            x, y = (i % cols) * sw + sw // 2, (i // cols) * sw + sw // 2
            if y < img.height:
                out[k] = tuple(img.getpixel((x, y)))  # type: ignore[assignment]
    return out


_PAL_CACHE: dict[str, tuple[int, int, int, int]] | None = None


def pal() -> dict[str, tuple[int, int, int, int]]:
    global _PAL_CACHE
    if _PAL_CACHE is None:
        _PAL_CACHE = load_palette()
    return _PAL_CACHE


def color(key_or_name: str, alpha: int = 255) -> tuple[int, int, int, int]:
    """RGBA for a palette key ('L'), a name ('leaf_3') or a hex string ('#aabbcc')."""
    if key_or_name.startswith("#"):
        return hex_to_rgba(key_or_name, alpha)
    key = _NAMES.get(key_or_name, key_or_name)
    r, g, b, _ = pal()[key]
    return (r, g, b, alpha)


def key_of(rgba: Sequence[int]) -> str | None:
    """Palette key of an exact RGBA color (alpha ignored), or None."""
    for k, c in pal().items():
        if tuple(c[:3]) == tuple(rgba[:3]):
            return k
    return None


def render_palette_png(path: pathlib.Path | str = PALETTE_PNG, swatch: int = 8) -> Image.Image:
    cols = 8
    rows = math.ceil(len(PALETTE) / cols)
    img = Image.new("RGBA", (cols * swatch, rows * swatch), (0, 0, 0, 0))
    for i, (_, _, h) in enumerate(PALETTE):
        x, y = (i % cols) * swatch, (i // cols) * swatch
        img.paste(hex_to_rgba(h), (x, y, x + swatch, y + swatch))
    pathlib.Path(path).parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    return img


# --------------------------------------------------------------------------- ramps
def ramp(name: str) -> list[str]:
    return RAMPS[name]


def ramp_of(key: str) -> tuple[str, int] | None:
    """(ramp name, index) of the first ramp containing key (ink/cream ramps skipped)."""
    for name, keys in RAMPS.items():
        if name in ("ink",):
            continue
        if key in keys:
            return name, keys.index(key)
    return None


def ramp_step(key: str, steps: int, ramp_name: str | None = None) -> str:
    """Move a key `steps` tones along its ramp (negative = darker), clamped."""
    if ramp_name is None:
        found = ramp_of(key)
        if found is None:
            return key
        ramp_name = found[0]
    keys = RAMPS[ramp_name]
    if key not in keys:
        return key
    i = max(0, min(len(keys) - 1, keys.index(key) + steps))
    return keys[i]


def ramp_pick(ramp_name: str, t: float) -> str:
    """Key at position t in [0, 1] along a ramp (0 = darkest)."""
    keys = RAMPS[ramp_name]
    i = int(round(max(0.0, min(1.0, t)) * (len(keys) - 1)))
    return keys[i]


# --------------------------------------------------------------------------- images
def new(w: int, h: int) -> Image.Image:
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def to_array(img: Image.Image) -> np.ndarray:
    return np.array(img.convert("RGBA"), dtype=np.uint8)


def from_array(arr: np.ndarray) -> Image.Image:
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def _dedent_grid(grid: str) -> list[str]:
    lines = grid.split("\n")
    while lines and not lines[0].strip():
        lines.pop(0)
    while lines and not lines[-1].strip():
        lines.pop()
    indent = min((len(ln) - len(ln.lstrip()) for ln in lines if ln.strip()), default=0)
    return [ln[indent:].rstrip() for ln in lines]


def sprite(
    grid: str,
    legend: Mapping[str, str] | None = None,
    size: tuple[int, int] | None = None,
    anchor: str = "bottom",
) -> Image.Image:
    """Multi-line ASCII grid -> RGBA image.

    Each char is a palette key; `legend` can remap chars to keys, names or '#hex'
    (e.g. {'1': 'leaf_2', '2': 'L'}). '.' and ' ' are transparent.
    `size` pads the result into a frame (anchor 'bottom' = bottom-center, 'center',
    'topleft')."""
    rows = _dedent_grid(grid)
    h = len(rows)
    w = max((len(r) for r in rows), default=0)
    img = new(w, h)
    pix = img.load()
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch in TRANSPARENT_KEYS:
                continue
            ref = legend.get(ch, ch) if legend else ch
            pix[x, y] = color(ref)
    if size:
        img = fit(img, size, anchor)
    return img


def fit(img: Image.Image, size: tuple[int, int], anchor: str = "bottom") -> Image.Image:
    """Place img inside a transparent frame of `size` without scaling."""
    out = new(*size)
    w, h = img.size
    if anchor == "bottom":
        pos = ((size[0] - w) // 2, size[1] - h)
    elif anchor == "center":
        pos = ((size[0] - w) // 2, (size[1] - h) // 2)
    else:
        pos = (0, 0)
    out.paste(img, pos, img)  # larger than the frame: cropped around the anchor
    return out


def paste(dst: Image.Image, src: Image.Image, xy: tuple[int, int]) -> Image.Image:
    """Alpha-composite src onto dst at xy (may be partly outside). Returns dst."""
    layer = new(*dst.size)
    layer.paste(src, xy, src)
    dst.alpha_composite(layer)
    return dst


def mirror(img: Image.Image) -> Image.Image:
    return img.transpose(Image.Transpose.FLIP_LEFT_RIGHT)


def flip_v(img: Image.Image) -> Image.Image:
    return img.transpose(Image.Transpose.FLIP_TOP_BOTTOM)


def shift(img: Image.Image, dx: int, dy: int) -> Image.Image:
    """Offset the content inside the same frame (pixels pushed out are lost)."""
    out = new(*img.size)
    out.paste(img, (dx, dy), img)
    return out


def rotate90(img: Image.Image, turns: int = 1) -> Image.Image:
    return img.rotate(90 * turns, expand=True)


def remap(img: Image.Image, mapping: Mapping[str, str]) -> Image.Image:
    """Swap palette colors: mapping key -> key (e.g. DUSK_REMAP)."""
    arr = to_array(img)
    out = arr.copy()
    for src, dst in mapping.items():
        s = np.array(color(src)[:3], dtype=np.uint8)
        d = np.array(color(dst)[:3], dtype=np.uint8)
        hit = np.all(arr[:, :, :3] == s, axis=2) & (arr[:, :, 3] > 0)
        out[hit, :3] = d
    return from_array(out)


def quantize(img: Image.Image, keys: Iterable[str] | None = None, alpha_cut: int = 128) -> Image.Image:
    """Snap every pixel to the nearest palette color (optionally a subset of keys).
    Alpha becomes 0/255. Use after procedural drawing so output stays on-palette."""
    use = list(keys) if keys else [k for k, _, _ in PALETTE]
    cols = np.array([color(k)[:3] for k in use], dtype=np.int32)
    arr = to_array(img).astype(np.int32)
    flat = arr[:, :, :3].reshape(-1, 1, 3)
    # perceptual-ish weights
    wts = np.array([3, 4, 2], dtype=np.int32)
    dist = (((flat - cols[None, :, :]) ** 2) * wts).sum(axis=2)
    idx = dist.argmin(axis=1)
    out = np.zeros_like(arr)
    out[:, :, :3] = cols[idx].reshape(arr.shape[0], arr.shape[1], 3)
    out[:, :, 3] = np.where(arr[:, :, 3] >= alpha_cut, 255, 0)
    return from_array(out)


# --------------------------------------------------------------------------- outlines
_N4 = [(1, 0), (-1, 0), (0, 1), (0, -1)]
_N8 = _N4 + [(1, 1), (1, -1), (-1, 1), (-1, -1)]


def _alpha_mask(img: Image.Image) -> np.ndarray:
    return to_array(img)[:, :, 3] > 0


def _neighbor_any(mask: np.ndarray, offsets: list[tuple[int, int]]) -> np.ndarray:
    h, w = mask.shape
    pad = np.pad(mask, 1)
    out = np.zeros_like(mask)
    for dx, dy in offsets:
        out |= pad[1 + dy : 1 + dy + h, 1 + dx : 1 + dx + w]
    return out


def outline(
    img: Image.Image,
    key: str = "K",
    diagonal: bool = False,
    selective: bool = True,
) -> Image.Image:
    """Add a 1 px outline OUTSIDE the opaque shape (the canvas does not grow, so leave
    a 1 px margin). selective=True: on the lit (top/left) side the outline uses the
    darkest tone of the neighbouring pixel's ramp instead of ink, softening the shape the
    way hand-drawn selout does; bottom/right stay ink so silhouettes read."""
    arr = to_array(img)
    mask = arr[:, :, 3] > 0
    ring = _neighbor_any(mask, _N8 if diagonal else _N4) & ~mask
    out = arr.copy()
    ink = np.array(color(key), dtype=np.uint8)
    out[ring] = ink
    if selective:
        h, w = mask.shape
        ys, xs = np.nonzero(ring)
        for y, x in zip(ys, xs):
            # neighbour to the right/below means we're on the top/left (lit) edge
            for dx, dy in ((1, 0), (0, 1)):
                nx, ny = x + dx, y + dy
                if nx < w and ny < h and mask[ny, nx]:
                    k = key_of(arr[ny, nx])
                    found = ramp_of(k) if k else None
                    if found and found[0] not in ("stone", "ink", "wood") and found[1] > 0:
                        out[y, x] = color(RAMPS[found[0]][0])
                    break
    return from_array(out)


def inner_outline(img: Image.Image, key: str = "K") -> Image.Image:
    """Recolor the shape's own edge pixels (keeps the size; good for tiles)."""
    arr = to_array(img)
    mask = arr[:, :, 3] > 0
    edge = mask & _neighbor_any(~mask, _N4)
    arr[edge] = np.array(color(key), dtype=np.uint8)
    return from_array(arr)


# --------------------------------------------------------------------------- shading
BAYER2 = np.array([[0, 2], [3, 1]]) / 4.0
BAYER4 = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0
CHECKER = np.array([[0, 1], [1, 0]]) * 0.5 + 0.25


def dither_mask(w: int, h: int, level: float, pattern: np.ndarray = BAYER4,
                origin: tuple[int, int] = (0, 0)) -> np.ndarray:
    """Boolean mask where `level` (0..1) of the pixels are on, ordered-dither style.
    `origin` keeps patterns continuous across tiles (pass the tile's world pixel pos)."""
    ph, pw = pattern.shape
    ys = (np.arange(h)[:, None] + origin[1]) % ph
    xs = (np.arange(w)[None, :] + origin[0]) % pw
    return pattern[ys, xs] < level


def dither_gradient(w: int, h: int, keys: Sequence[str], vertical: bool = True,
                    pattern: np.ndarray = BAYER4) -> Image.Image:
    """Banded gradient through `keys` with ordered dithering between bands (skies)."""
    n = len(keys) - 1
    out = np.zeros((h, w, 4), dtype=np.uint8)
    length = h if vertical else w
    t = np.linspace(0, n, length, endpoint=False) if length > 1 else np.zeros(1)
    t = t[:, None] if vertical else t[None, :]
    t = np.broadcast_to(t, (h, w))
    base = np.floor(t).astype(int)
    frac = t - base
    ph, pw = pattern.shape
    thr = pattern[np.arange(h)[:, None] % ph, np.arange(w)[None, :] % pw]
    idx = np.clip(base + (frac > thr), 0, n)
    cols = np.array([color(k) for k in keys], dtype=np.uint8)
    out[:] = cols[idx]
    return from_array(out)


def fill_mask(img: Image.Image, mask: np.ndarray, key: str) -> Image.Image:
    arr = to_array(img)
    arr[mask] = np.array(color(key), dtype=np.uint8)
    return from_array(arr)


def shade_blob(
    mask: np.ndarray,
    ramp_name: str,
    light: tuple[float, float] = (-0.6, -0.8),
    ambient: float = 0.35,
    rim: bool = True,
    dither: bool = False,
    levels: Sequence[str] | None = None,
) -> Image.Image:
    """Shade a filled shape with a top-left directional light (not pillow shading: the
    gradient is offset toward the light, the bottom-right stays darkest).

    mask: bool HxW. The surface normal comes from the distance to the edge.
    Returns an RGBA image (transparent outside mask); add outline() afterwards."""
    from scipy import ndimage

    keys = list(levels) if levels else RAMPS[ramp_name]
    h, w = mask.shape
    dist = ndimage.distance_transform_edt(mask)
    dmax = max(float(dist.max()), 1.0)
    height = np.sqrt(np.clip(dist / dmax, 0, 1))
    gy, gx = np.gradient(height)
    nz = np.full_like(height, 0.6)
    norm = np.sqrt(gx**2 + gy**2 + nz**2)
    nx, ny, nz = -gx / norm, -gy / norm, nz / norm
    lx, ly = light
    lz = 0.7
    ll = math.sqrt(lx * lx + ly * ly + lz * lz)
    lum = (nx * lx + ny * ly + nz * lz) / ll
    lum = ambient + (1 - ambient) * np.clip(lum, 0, 1)
    n = len(keys)
    if dither:
        thr = BAYER4[np.arange(h)[:, None] % 4, np.arange(w)[None, :] % 4]
        idx = np.clip(np.floor(lum * (n - 1) + thr * 0.9), 0, n - 1).astype(int)
    else:
        idx = np.clip(np.round(lum * (n - 1)), 0, n - 1).astype(int)
    if rim:
        # 1 px darker rim on the shadow side keeps the silhouette crisp
        edge = mask & _neighbor_any(~mask, [(1, 0), (0, 1), (1, 1)])
        idx = np.where(edge, np.maximum(idx - 1, 0), idx)
    cols = np.array([color(k) for k in keys], dtype=np.uint8)
    out = np.zeros((h, w, 4), dtype=np.uint8)
    out[mask] = cols[idx[mask]]
    return from_array(out)


def ellipse_mask(w: int, h: int, cx: float, cy: float, rx: float, ry: float) -> np.ndarray:
    ys, xs = np.mgrid[0:h, 0:w]
    return ((xs + 0.5 - cx) / rx) ** 2 + ((ys + 0.5 - cy) / ry) ** 2 <= 1.0


def rect_mask(w: int, h: int, x0: int, y0: int, x1: int, y1: int) -> np.ndarray:
    m = np.zeros((h, w), dtype=bool)
    m[max(0, y0) : max(0, y1), max(0, x0) : max(0, x1)] = True
    return m


class Canvas:
    """Small immediate-mode drawing surface that writes palette keys.

    c = Canvas(24, 24); c.rect(2, 2, 6, 4, 'L'); c.disc(12, 12, 5, 'Y'); img = c.image()"""

    def __init__(self, w: int, h: int) -> None:
        self.w, self.h = w, h
        self.img = new(w, h)
        self.pix = self.img.load()

    def put(self, x: int, y: int, key: str | None) -> None:
        if 0 <= x < self.w and 0 <= y < self.h:
            self.pix[x, y] = (0, 0, 0, 0) if key is None or key in TRANSPARENT_KEYS else color(key)

    def get(self, x: int, y: int) -> str | None:
        if 0 <= x < self.w and 0 <= y < self.h:
            c = self.pix[x, y]
            return None if c[3] == 0 else key_of(c)
        return None

    def rect(self, x: int, y: int, w: int, h: int, key: str) -> None:
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                self.put(xx, yy, key)

    def hline(self, x0: int, x1: int, y: int, key: str) -> None:
        for x in range(min(x0, x1), max(x0, x1) + 1):
            self.put(x, y, key)

    def vline(self, x: int, y0: int, y1: int, key: str) -> None:
        for y in range(min(y0, y1), max(y0, y1) + 1):
            self.put(x, y, key)

    def line(self, x0: int, y0: int, x1: int, y1: int, key: str) -> None:
        """Bresenham line (pixel-perfect, no doubles)."""
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
        err = dx + dy
        while True:
            self.put(x0, y0, key)
            if x0 == x1 and y0 == y1:
                return
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                x0 += sx
            if e2 <= dx:
                err += dx
                y0 += sy

    def disc(self, cx: float, cy: float, r: float, key: str) -> None:
        self.mask(ellipse_mask(self.w, self.h, cx, cy, r, r), key)

    def ellipse(self, cx: float, cy: float, rx: float, ry: float, key: str) -> None:
        self.mask(ellipse_mask(self.w, self.h, cx, cy, rx, ry), key)

    def mask(self, mask: np.ndarray, key: str) -> None:
        ys, xs = np.nonzero(mask)
        for y, x in zip(ys, xs):
            self.put(int(x), int(y), key)

    def blit(self, src: Image.Image, x: int, y: int) -> None:
        paste(self.img, src, (x, y))
        self.pix = self.img.load()

    def image(self) -> Image.Image:
        return self.img.copy()


def rng(seed: int) -> np.random.Generator:
    """Deterministic RNG. Always pass a fixed seed per asset."""
    return np.random.default_rng(seed)


# --------------------------------------------------------------------------- sheets
def pack_sheet(
    frames: Sequence[Image.Image],
    frame_size: tuple[int, int],
    columns: int | None = None,
    anchor: str = "bottom",
) -> Image.Image:
    """Pack frames row-major into a grid of `frame_size` cells. Frame index i sits at
    (i % columns, i // columns): exactly how ArtRegistry reads manifest frame indices.
    Smaller frames are anchored (bottom-center by default: feet on the cell floor)."""
    fw, fh = frame_size
    n = max(1, len(frames))
    cols = columns or min(n, 16)
    rows = math.ceil(n / cols)
    sheet = new(cols * fw, rows * fh)
    for i, fr in enumerate(frames):
        if fr.size != (fw, fh):
            fr = fit(fr, (fw, fh), anchor)
        sheet.paste(fr, ((i % cols) * fw, (i // cols) * fh), fr)
    return sheet


def unpack_sheet(sheet: Image.Image, frame_size: tuple[int, int]) -> list[Image.Image]:
    fw, fh = frame_size
    return [
        sheet.crop((x, y, x + fw, y + fh))
        for y in range(0, sheet.height, fh)
        for x in range(0, sheet.width, fw)
    ]


def save_png(img: Image.Image, rel_path: str) -> pathlib.Path:
    """Save under assets/art/<rel_path>. Returns the absolute path."""
    path = ASSETS / rel_path
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, optimize=True)
    return path


def res_path(rel_path: str) -> str:
    return "res://assets/art/" + rel_path.lstrip("/")


# --------------------------------------------------------------------------- manifests
def anim(
    frames: Sequence[int],
    fps: float = 8.0,
    loop: bool = True,
    offset: tuple[int, int] = (0, 0),
    **extra: object,
) -> dict:
    """One manifest animation entry. Extra keys (e.g. motion_scale, texture, frame_size)
    are passed through."""
    d: dict = {"frames": list(frames), "fps": fps, "loop": loop, "offset": list(offset)}
    d.update(extra)
    return d


def write_manifest(
    name: str,
    texture_rel: str,
    frame_size: tuple[int, int],
    animations: Mapping[str, dict],
    **extra: object,
) -> pathlib.Path:
    """assets/art/manifest/<name>.json = {texture, frame_size, animations, ...extra}."""
    data: dict = {
        "texture": res_path(texture_rel) if texture_rel else "",
        "frame_size": list(frame_size),
        "animations": dict(animations),
    }
    data.update(extra)
    return write_json(MANIFEST_DIR / f"{name}.json", data)


def write_tiles_manifest(
    theme: str,
    texture_rel: str,
    tiles: Mapping[str, dict],
    terrains: Mapping[str, dict] | None = None,
) -> pathlib.Path:
    """assets/art/manifest/tiles_<theme>.json (see docs/ASSET_CONTRACT.md for keys).

    tiles:    {"ground_top": {"atlas": [x, y], "collision": "solid"|"one_way"|"none",
                              "terrain": "ground"}}
    terrains: {"ground": {"mode": "match_sides", "tiles": {"<mask>": [[x, y], ...]}}}
              mask bits: N=1, E=2, S=4, W=8 (bit set = same terrain on that side)."""
    data = {
        "kind": "tileset",
        "theme": theme,
        "texture": res_path(texture_rel),
        "frame_size": [TILE, TILE],
        "tiles": dict(tiles),
        "terrains": dict(terrains or {}),
    }
    return write_json(MANIFEST_DIR / f"tiles_{theme}.json", data)


def write_json(path: pathlib.Path, data: object) -> pathlib.Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(data, indent=1, sort_keys=False)
    path.write_text(text + "\n")
    return path


SIDE_N, SIDE_E, SIDE_S, SIDE_W = 1, 2, 4, 8


def side_mask(n: bool, e: bool, s: bool, w: bool) -> int:
    return (SIDE_N if n else 0) | (SIDE_E if e else 0) | (SIDE_S if s else 0) | (SIDE_W if w else 0)


# --------------------------------------------------------------------------- preview
def preview(img: Image.Image, name: str, scale: int = 4, bg: str | None = "checker") -> pathlib.Path:
    """Write /tmp/skyhop-preview/<name>.png at `scale`x on a checker (or palette key) bg
    so you can Read() it and judge the result."""
    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    w, h = img.size
    if bg == "checker":
        base = new(w, h)
        arr = np.zeros((h, w, 4), dtype=np.uint8)
        cm = ((np.arange(h)[:, None] // 4 + np.arange(w)[None, :] // 4) % 2).astype(bool)
        arr[:] = (120, 130, 150, 255)
        arr[cm] = (150, 160, 180, 255)
        base = from_array(arr)
    elif bg:
        base = Image.new("RGBA", (w, h), color(bg))
    else:
        base = new(w, h)
    base.alpha_composite(img)
    out = base.resize((w * scale, h * scale), Image.Resampling.NEAREST)
    path = PREVIEW_DIR / f"{name}.png"
    out.save(path)
    return path


def preview_frames(frames: Sequence[Image.Image], name: str, scale: int = 4, gap: int = 2,
                   bg: str | None = "checker") -> pathlib.Path:
    """Frames side by side with a gap, for reviewing an animation strip."""
    if not frames:
        return preview(new(1, 1), name, scale, bg)
    w = sum(f.width for f in frames) + gap * (len(frames) - 1)
    h = max(f.height for f in frames)
    strip = new(w, h)
    x = 0
    for f in frames:
        strip.paste(f, (x, h - f.height), f)
        x += f.width + gap
    return preview(strip, name, scale, bg)
