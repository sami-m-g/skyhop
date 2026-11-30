"""Skyhop UI art: wood-and-parchment skin, HUD icons, the pixel font and the title logo.

Writes (all deterministic, re-runnable via `make assets`):
  assets/art/ui/ui.png              24x24 9-slice panels, insets and tabs
  assets/art/ui/ui_buttons.png      24x16 button plates (normal/hover/pressed/focus/disabled)
  assets/art/ui/ui_small.png        12x12 HUD icons, checkboxes, slider grabbers, focus frame
  assets/art/ui/ui_slider.png       24x8 slider track and fill
  assets/art/ui/ui_switch.png       20x12 toggle switch (on/off, enabled/disabled)
  assets/art/ui/logo.png            the "SKYHOP" title logo
  assets/art/ui/font_skyhop.png/.fnt          8 px bitmap font (BMFont text), ASCII 32-126
  assets/art/ui/font_skyhop_outline.png/.fnt  the same glyphs with a baked 1 px ink outline
  assets/art/manifest/ui.json
"""

from __future__ import annotations

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import numpy as np  # noqa: E402
import pixel as px  # noqa: E402
from PIL import Image  # noqa: E402

UI_DIR = "ui"

# =========================================================================== font
# Each glyph: 7 rows above the baseline (row 6 sits on the baseline), plus up to 2
# descender rows. '#' = ink. Width is the width of the rows.
GLYPHS: dict[str, str] = {
    " ": "... ... ... ... ... ... ...",
    "!": "# # # # # . #",
    '"': "#.# #.# ... ... ... ... ...",
    "#": "..... .#.#. ##### .#.#. ##### .#.#. .....",
    "$": "..#.. .#### #.#.. .###. ..#.# ####. ..#..",
    "%": "##..# ##.#. ...#. ..#.. .#... .#.## #..##",
    "&": ".##.. #..#. .##.. #.#.# #..#. #..#. .##.#",
    "'": "# # . . . . .",
    "(": ".# #. #. #. #. #. .#",
    ")": "#. .# .# .# .# .# #.",
    "*": "... #.# .#. #.# ... ... ...",
    "+": "... ... .#. ### .#. ... ...",
    ",": ".. .. .. .. .. .# .# #.",
    "-": "... ... ... ### ... ... ...",
    ".": ". . . . . . #",
    "/": "..# ..# .#. .#. .#. #.. #..",
    "0": ".##. #..# #..# #.## ##.# #..# .##.",
    "1": ".#. ##. .#. .#. .#. .#. ###",
    "2": ".##. #..# ...# ..#. .#.. #... ####",
    "3": "###. ...# ...# .##. ...# ...# ###.",
    "4": "#..# #..# #..# #### ...# ...# ...#",
    "5": "#### #... ###. ...# ...# #..# .##.",
    "6": ".##. #... #... ###. #..# #..# .##.",
    "7": "#### ...# ...# ..#. .#.. .#.. .#..",
    "8": ".##. #..# #..# .##. #..# #..# .##.",
    "9": ".##. #..# #..# .### ...# ...# .##.",
    ":": ". . # . . # .",
    ";": ".. .. .# .. .. .# .# #.",
    "<": "... ..# .#. #.. .#. ..# ...",
    "=": "... ... ### ... ### ... ...",
    ">": "... #.. .#. ..# .#. #.. ...",
    "?": ".##. #..# ...# ..#. .#.. .... .#..",
    "@": ".###. #...# #.### #.#.# #.### #.... .###.",
    "A": ".##. #..# #..# #### #..# #..# #..#",
    "B": "###. #..# #..# ###. #..# #..# ###.",
    "C": ".##. #..# #... #... #... #..# .##.",
    "D": "###. #..# #..# #..# #..# #..# ###.",
    "E": "#### #... #... ###. #... #... ####",
    "F": "#### #... #... ###. #... #... #...",
    "G": ".##. #..# #... #.## #..# #..# .###",
    "H": "#..# #..# #..# #### #..# #..# #..#",
    "I": "### .#. .#. .#. .#. .#. ###",
    "J": "..## ...# ...# ...# #..# #..# .##.",
    "K": "#..# #..# #.#. ##.. #.#. #..# #..#",
    "L": "#... #... #... #... #... #... ####",
    "M": "#...# ##.## #.#.# #.#.# #...# #...# #...#",
    "N": "#..# ##.# ##.# #.## #.## #..# #..#",
    "O": ".##. #..# #..# #..# #..# #..# .##.",
    "P": "###. #..# #..# ###. #... #... #...",
    "Q": ".##. #..# #..# #..# #..# #.#. .#.#",
    "R": "###. #..# #..# ###. #.#. #..# #..#",
    "S": ".##. #..# #... .##. ...# #..# .##.",
    "T": "##### ..#.. ..#.. ..#.. ..#.. ..#.. ..#..",
    "U": "#..# #..# #..# #..# #..# #..# .##.",
    "V": "#...# #...# #...# .#.#. .#.#. ..#.. ..#..",
    "W": "#...# #...# #...# #.#.# #.#.# ##.## #...#",
    "X": "#..# #..# #..# .##. #..# #..# #..#",
    "Y": "#...# #...# .#.#. ..#.. ..#.. ..#.. ..#..",
    "Z": "#### ...# ...# ..#. .#.. #... ####",
    "[": "## #. #. #. #. #. ##",
    "\\": "#.. #.. .#. .#. .#. ..# ..#",
    "]": "## .# .# .# .# .# ##",
    "^": ".#. #.# ... ... ... ... ...",
    "_": ".... .... .... .... .... .... .... ####",
    "`": "#. .# .. .. .. .. ..",
    "a": ".... .... .##. ...# .### #..# .###",
    "b": "#... #... ###. #..# #..# #..# ###.",
    "c": ".... .... .### #... #... #... .###",
    "d": "...# ...# .### #..# #..# #..# .###",
    "e": ".... .... .##. #..# #### #... .###",
    "f": ".## #.. ### #.. #.. #.. #..",
    "g": ".... .... .### #..# #..# #..# .### ...# ###.",
    "h": "#... #... ###. #..# #..# #..# #..#",
    "i": "# . # # # # #",
    "j": ".# .. .# .# .# .# .# .# #.",
    "k": "#... #... #..# #.#. ##.. #.#. #..#",
    "l": "#. #. #. #. #. #. .#",
    "m": "..... ..... ####. #.#.# #.#.# #.#.# #.#.#",
    "n": ".... .... ###. #..# #..# #..# #..#",
    "o": ".... .... .##. #..# #..# #..# .##.",
    "p": ".... .... ###. #..# #..# #..# ###. #... #...",
    "q": ".... .... .### #..# #..# #..# .### ...# ...#",
    "r": ".... .... #.## ##.. #... #... #...",
    "s": ".... .... .### #... .##. ...# ###.",
    "t": "... .#. ### .#. .#. .#. ..#",
    "u": ".... .... #..# #..# #..# #..# .###",
    "v": "..... ..... #...# #...# .#.#. .#.#. ..#..",
    "w": "..... ..... #...# #...# #.#.# #.#.# .#.#.",
    "x": ".... .... #..# #..# .##. #..# #..#",
    "y": ".... .... #..# #..# #..# #..# .### ...# .##.",
    "z": ".... .... #### ...# .##. #... ####",
    "{": "..# .#. .#. #.. .#. .#. ..#",
    "|": "# # # # # # # # #",
    "}": "#.. .#. .#. ..# .#. .#. #..",
    "~": ".... .... .#.# #.#. .... .... ....",
}

FONT_SIZE = 8  # nominal size (BMFont "size"); use 8 / 16 / 24 in the theme
LINE_HEIGHT = 10
BASE = 8  # baseline distance from the line top
GLYPH_TOP = 1  # cap rows start one pixel below the line top
GLYPH_ROWS = 9  # 7 cap rows + 2 descender rows


def glyph_mask(ch: str) -> np.ndarray:
    rows = GLYPHS[ch].split(" ")
    w = max(len(r) for r in rows)
    m = np.zeros((GLYPH_ROWS, w), dtype=bool)
    for y, row in enumerate(rows):
        for x, c in enumerate(row):
            if c == "#":
                m[y, x] = True
    return m


def _dilate(mask: np.ndarray) -> np.ndarray:
    h, w = mask.shape
    pad = np.pad(mask, 1)
    out = np.zeros_like(mask)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            out |= pad[1 + dy : 1 + dy + h, 1 + dx : 1 + dx + w]
    return out


WHITE = (255, 255, 255, 255)
WHITE_LOW = (214, 214, 226, 255)  # lower rows of the outlined font: a soft vertical gradient


def build_font(outlined: bool) -> tuple[Image.Image, list[dict]]:
    """Glyph atlas + BMFont char records. The plain font is pure white (tinted by
    font_color); the outlined one has a white-to-lavender fill and an ink outline plus
    a 1 px drop shadow, so it reads on any background."""
    pad = 2 if outlined else 1
    chars = [chr(c) for c in range(32, 127)]
    cells: list[tuple[str, Image.Image, int]] = []
    for ch in chars:
        m = glyph_mask(ch)
        w = m.shape[1]
        if outlined:
            big = np.pad(m, 1)
            ring = _dilate(big) & ~big
            solid = np.zeros((big.shape[0] + 1, big.shape[1]), dtype=bool)
            solid[:-1] = big | ring
            shadow = np.zeros_like(solid)
            shadow[1:] = solid[:-1]
            shadow &= ~solid
            arr = np.zeros((solid.shape[0], solid.shape[1], 4), dtype=np.uint8)
            arr[shadow] = px.color("k")
            arr[:-1][ring] = px.color("K")
            for y, x in zip(*np.nonzero(big)):
                arr[y, x] = WHITE if y <= 4 else WHITE_LOW
            img = Image.fromarray(arr, "RGBA")
        else:
            arr = np.zeros((m.shape[0], w, 4), dtype=np.uint8)
            arr[m] = WHITE
            img = Image.fromarray(arr, "RGBA")
        cells.append((ch, img, w))
    # pack in rows of 16
    cols = 16
    cw = max(c[1].width for c in cells) + pad
    ch_h = max(c[1].height for c in cells) + pad
    rows = (len(cells) + cols - 1) // cols
    atlas = px.new(cols * cw, rows * ch_h)
    records: list[dict] = []
    for i, (ch, img, w) in enumerate(cells):
        x, y = (i % cols) * cw, (i // cols) * ch_h
        atlas.paste(img, (x, y), img)
        records.append(
            {
                "id": ord(ch),
                "x": x,
                "y": y,
                "width": img.width,
                "height": img.height,
                "xoffset": -1 if outlined else 0,
                "yoffset": GLYPH_TOP - (1 if outlined else 0),
                "xadvance": (w + (2 if outlined else 1)) if ch != " " else 3,
            }
        )
    return atlas, records


def write_fnt(name: str, png_name: str, atlas: Image.Image, records: list[dict]) -> None:
    lines = [
        f'info face="Skyhop{name}" size={FONT_SIZE} bold=0 italic=0 charset="" unicode=1 '
        "stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=1,1 outline=0",
        f"common lineHeight={LINE_HEIGHT} base={BASE} scaleW={atlas.width} "
        f"scaleH={atlas.height} pages=1 packed=0 alphaChnl=0 redChnl=0 greenChnl=0 blueChnl=0",
        f'page id=0 file="{png_name}"',
        f"chars count={len(records)}",
    ]
    for r in records:
        lines.append(
            "char id={id} x={x} y={y} width={width} height={height} xoffset={xoffset} "
            "yoffset={yoffset} xadvance={xadvance} page=0 chnl=15".format(**r)
        )
    lines.append("kernings count=0")
    path = px.ASSETS / UI_DIR / f"{png_name.rsplit('.', 1)[0]}.fnt"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(lines) + "\n")


def render_text(text: str, records: list[dict], atlas: Image.Image, scale: int = 1) -> Image.Image:
    """Preview helper: lay out text with the generated metrics."""
    by_id = {r["id"]: r for r in records}
    width = sum(by_id[ord(c)]["xadvance"] for c in text) + 4
    out = px.new(width, LINE_HEIGHT + 2)
    x = 1
    for c in text:
        r = by_id[ord(c)]
        g = atlas.crop((r["x"], r["y"], r["x"] + r["width"], r["y"] + r["height"]))
        out.paste(g, (x + r["xoffset"], 1 + r["yoffset"]), g)
        x += r["xadvance"]
    if scale > 1:
        out = out.resize((out.width * scale, out.height * scale), Image.NEAREST)
    return out


def gen_fonts() -> None:
    for outlined, suffix in ((False, ""), (True, "_outline")):
        atlas, records = build_font(outlined)
        png = f"font_skyhop{suffix}.png"
        px.save_png(atlas, f"{UI_DIR}/{png}")
        write_fnt(suffix, png, atlas, records)
        sample = render_text(
            "SKYHOP Sun Coins x12  0123456789 The quick brown fox jumps! (Wq?)", records, atlas
        )
        px.preview(sample, f"font{suffix}", scale=4, bg="b")


# =========================================================================== logo
LOGO_TEXT = "SKYHOP"
# Hand-drawn chunky letters (14 rows, 4 px strokes). '#' = letter body.
LOGO_LETTERS: dict[str, list[str]] = {
    "S": [
        "...#########..",
        ".############.",
        "#####.....####",
        "####.......##.",
        "####..........",
        "#####.........",
        ".###########..",
        "..###########.",
        ".........#####",
        "..........####",
        ".##.......####",
        "####.....#####",
        ".############.",
        "..#########...",
    ],
    "K": [
        "####.....####",
        "####....####.",
        "####...####..",
        "####..####...",
        "####.####....",
        "########.....",
        "#######......",
        "########.....",
        "####.####....",
        "####..####...",
        "####...####..",
        "####....####.",
        "####.....####",
        "####.....####",
    ],
    "Y": [
        "####......####",
        "####......####",
        ".####....####.",
        "..####..####..",
        "...########...",
        "....######....",
        ".....####.....",
        ".....####.....",
        ".....####.....",
        ".....####.....",
        ".....####.....",
        ".....####.....",
        ".....####.....",
        ".....####.....",
    ],
    "H": [
        "####.....####",
        "####.....####",
        "####.....####",
        "####.....####",
        "####.....####",
        "#############",
        "#############",
        "#############",
        "####.....####",
        "####.....####",
        "####.....####",
        "####.....####",
        "####.....####",
        "####.....####",
    ],
    "O": [
        "....######....",
        "..##########..",
        ".####....####.",
        "####......####",
        "####......####",
        "####......####",
        "####......####",
        "####......####",
        "####......####",
        "####......####",
        "####......####",
        ".####....####.",
        "..##########..",
        "....######....",
    ],
    "P": [
        "##########...",
        "############.",
        "####.....####",
        "####......###",
        "####......###",
        "####.....####",
        "############.",
        "##########...",
        "####.........",
        "####.........",
        "####.........",
        "####.........",
        "####.........",
        "####.........",
    ],
}
# sun gradient, top -> bottom of each letter
LOGO_RAMP = ["Z", "z", "z", "z", "Y", "Y", "Y", "Y", "Y", "f", "f", "f", "u", "u"]
LOGO_BOB = [0, -2, -3, -2, 0, 1]  # each letter hops a little
LOGO_DEPTH = 3  # extrusion depth (px)


def _mask(rows: list[str]) -> np.ndarray:
    return np.array([[c == "#" for c in r] for r in rows], dtype=bool)


def gen_logo() -> Image.Image:
    letters = [_mask(LOGO_LETTERS[c]) for c in LOGO_TEXT]
    gap = 3
    margin = 5
    top_pad = 9  # room for the sprout and the hop
    lh = letters[0].shape[0]
    total_w = sum(m.shape[1] for m in letters) + gap * (len(letters) - 1)
    W = total_w + margin * 2
    H = lh + top_pad + margin + LOGO_DEPTH + 3
    fill = np.zeros((H, W), dtype=bool)
    row_of = np.full((H, W), -1, dtype=int)
    origins: list[tuple[int, int]] = []
    x = margin
    for i, m in enumerate(letters):
        y0 = top_pad + LOGO_BOB[i]
        ys, xs = np.nonzero(m)
        fill[ys + y0, xs + x] = True
        row_of[ys + y0, xs + x] = ys
        origins.append((x, y0))
        x += m.shape[1] + gap
    arr = np.zeros((H, W, 4), dtype=np.uint8)
    # extrusion: the letter pushed down, berry-dark, so the word reads as a chunky block
    extr = np.zeros_like(fill)
    for d in range(1, LOGO_DEPTH + 1):
        extr[d:] |= fill[:-d]
    extr &= ~fill
    for y, xx in zip(*np.nonzero(extr)):
        above = sum(1 for d in range(1, LOGO_DEPTH + 1) if y - d >= 0 and fill[y - d, xx])
        arr[y, xx] = px.color("R" if above and fill[y - 1, xx] else "q")
    # body gradient
    for y, xx in zip(*np.nonzero(fill)):
        arr[y, xx] = px.color(LOGO_RAMP[min(len(LOGO_RAMP) - 1, row_of[y, xx])])
    pad = np.pad(fill, 1)
    top_edge = fill & ~pad[0:-2, 1:-1]
    left_edge = fill & ~pad[1:-1, 0:-2]
    right_edge = fill & ~pad[1:-1, 2:]
    arr[top_edge] = px.color("Z")
    arr[left_edge & ~top_edge & (row_of < 8)] = px.color("Z")
    arr[right_edge & ~top_edge & (row_of >= 6)] = px.color("u")
    # glossy shine: a 2 px dash on the upper-left stroke of every letter
    for (ox, oy), m in zip(origins, letters):
        for yy in (2, 3, 4):
            for xx in (1,):
                if m[yy, xx] and m[yy, xx + 1]:
                    arr[oy + yy, ox + xx] = px.color("W")
    # ink outline around letters + extrusion, then a soft plum drop shadow
    solid = fill | extr
    ring = _dilate(solid) & ~solid
    arr[ring] = px.color("K")
    solid |= ring
    shadow = np.zeros_like(solid)
    shadow[2:, 2:] = solid[:-2, :-2]
    shadow &= ~solid
    arr[shadow] = px.color("x", 255)
    img = Image.fromarray(arr, "RGBA")
    # the sprout on the "O" (Pip's leaf), and two twinkles
    leaf = px.sprite(
        """
        .KK....KK.
        KhLK..KLhK
        KLlLKKLlLK
        .KllKKllK.
        ..KKllKK..
        ....lK....
        ....lK....
        """
    )
    oi = LOGO_TEXT.index("O")
    ox, oy = origins[oi]
    px.paste(img, leaf, (ox + letters[oi].shape[1] // 2 - 5, oy - 7))
    c = px.Canvas(W, H)
    c.blit(img, 0, 0)
    for sx, sy in ((W - 5, 4), (3, H - 10)):
        for dx, dy in ((0, -2), (0, -1), (0, 1), (0, 2), (-2, 0), (-1, 0), (1, 0), (2, 0)):
            c.put(sx + dx, sy + dy, "z" if abs(dx) + abs(dy) == 2 else "Z")
        c.put(sx, sy, "W")
    return c.image()


# =========================================================================== skin helpers
def grid(w: int, h: int) -> list[list[str | None]]:
    return [[None] * w for _ in range(h)]


def to_img(g: list[list[str | None]], alpha: dict[str, int] | None = None) -> Image.Image:
    h, w = len(g), len(g[0])
    img = px.new(w, h)
    pix = img.load()
    for y in range(h):
        for x in range(w):
            k = g[y][x]
            if k:
                a = alpha.get(k, 255) if alpha else 255
                pix[x, y] = px.color(k, a)
    return img


def edge_dist(x: int, y: int, w: int, h: int) -> tuple[int, bool]:
    """(distance to the nearest edge, lit side?) for frame rings. Lit = top/left."""
    d_top, d_left, d_bottom, d_right = y, x, h - 1 - y, w - 1 - x
    d = min(d_top, d_left, d_bottom, d_right)
    lit = d in (d_top, d_left) and not (d == d_bottom and d_bottom < d_top) and not (
        d == d_right and d_right < d_left
    )
    return d, lit


def is_corner(x: int, y: int, w: int, h: int, r: int = 1) -> bool:
    """True for the pixels cut off by a rounded corner of radius r (1 = single pixel)."""
    cx = min(x, w - 1 - x)
    cy = min(y, h - 1 - y)
    return cx + cy < r


# =========================================================================== panels 24x24
def panel(style: str = "wood") -> Image.Image:
    """Wood frame (5 px) around parchment. style: wood | gold (modal) | dark (HUD plate)."""
    W = H = 24
    g = grid(W, H)
    r = px.rng(7)
    for y in range(H):
        for x in range(W):
            if is_corner(x, y, W, H, 1):
                continue
            d, lit = edge_dist(x, y, W, H)
            if style == "dark":
                if d == 0:
                    k = "K"
                elif d == 1:
                    k = "x" if lit else "k"
                else:
                    k = "k"
                g[y][x] = k
                continue
            if d == 0:
                k = "K"
            elif d == 1:
                if style == "gold":
                    k = "z" if lit else "f"
                else:
                    k = "O" if lit else "r"
            elif d in (2, 3):
                # wood grain runs along the edge: 3-4 px streaks of lighter/darker wood
                along = x if (y < 6 or y > H - 7) else y
                if style == "gold":
                    k = "Y" if lit else "f"
                    if d == 2 and (along // 3) % 3 == 0:
                        k = "z" if lit else "Y"
                else:
                    k = "o"
                    if d == 2 and (along // 3) % 3 == 0:
                        k = "O" if lit else "o"
                    elif d == 3 and (along // 4) % 3 == 1:
                        k = "r"
            elif d == 4:
                k = "e" if style != "gold" else "u"
            elif d == 5:
                k = "O" if lit else "y"  # frame shadow falls on the paper (top/left)
            else:
                k = "y"
            g[y][x] = k
    if style != "dark":
        # parchment fibres and a few warm flecks (2 px clusters, never single noise)
        # (only in the corner cells: the 9-slice tiles the middle, flecks there would grid)
        for fx, fy, k in ((6, 7, "J"), (7, 7, "J"), (W - 8, H - 7, "O"), (W - 7, H - 7, "O")):
            g[fy][fx] = k
        # brass nails at the corners
        for nx, ny in ((2, 2), (W - 4, 2), (2, H - 4), (W - 4, H - 4)):
            g[ny][nx] = "W" if style != "gold" else "Z"
            g[ny][nx + 1] = "G"
            g[ny + 1][nx] = "g"
            g[ny + 1][nx + 1] = "n"
    del r
    alpha = {"k": 225, "x": 235} if style == "dark" else None
    return to_img(g, alpha)


def inset() -> Image.Image:
    """Recessed parchment page (tab container body, lists). 24x24, margin 4."""
    W = H = 24
    g = grid(W, H)
    for y in range(H):
        for x in range(W):
            if is_corner(x, y, W, H, 1):
                continue
            d, lit = edge_dist(x, y, W, H)
            if d == 0:
                k = "o" if lit else "O"
            elif d == 1:
                k = "O" if lit else "J"
            else:
                k = "y"
            g[y][x] = k
    return to_img(g)


def tab(selected: bool, hover: bool = False) -> Image.Image:
    """24x16 tab. Selected tabs are parchment and open at the bottom; others are wood."""
    W, H = 24, 16
    g = grid(W, H)
    top = 0 if selected else 2
    for y in range(top, H):
        for x in range(W):
            yy = y - top
            hh = H - top
            if (x in (0, W - 1)) and yy == 0:
                continue
            edge_l, edge_r, edge_t = x == 0, x == W - 1, yy == 0
            if edge_l or edge_r or edge_t:
                g[y][x] = "K"
                continue
            if selected:
                if yy == 1 or x == 1:
                    k = "J"
                elif x == W - 2:
                    k = "O"
                else:
                    k = "y"
            else:
                base = "O" if hover else "o"
                if yy == 1 or x == 1:
                    k = "y" if hover else "O"
                elif x == W - 2 or yy == hh - 1:
                    k = "r"
                else:
                    k = base
            g[y][x] = k
    if not selected:
        for x in range(W):
            g[H - 1][x] = "e"
    return to_img(g)


# =========================================================================== buttons 24x16
def button(state: str) -> Image.Image:
    """Parchment plate with a wooden lip. state: normal hover pressed focus disabled."""
    W, H = 24, 16
    g = grid(W, H)
    pressed = state == "pressed"
    top = 1 if pressed else 0
    lip = 1 if pressed else 3
    face_bottom = H - 1 - lip  # last face row
    pal = {
        "normal": dict(face="y", hi="J", sh="O", lip="o", lip2="r", line="e"),
        "hover": dict(face="J", hi="Z", sh="y", lip="O", lip2="o", line="e"),
        "focus": dict(face="J", hi="Z", sh="y", lip="f", lip2="u", line="K"),
        "pressed": dict(face="O", hi="y", sh="o", lip="r", lip2="r", line="e"),
        "disabled": dict(face="g", hi="G", sh="m", lip="m", lip2="n", line="n"),
    }[state]
    for y in range(top, H):
        for x in range(W):
            yy = y - top
            hh = H - top
            if is_corner(x, yy, W, hh, 1):
                continue
            if x in (0, W - 1) or yy == 0 or y == H - 1:
                g[y][x] = pal["line"]
                continue
            if y > face_bottom:
                g[y][x] = pal["lip"] if y < H - 2 or lip == 1 else pal["lip2"]
                continue
            if yy == 1 or x == 1:
                k = pal["hi"]
            elif x == W - 2 or y == face_bottom:
                k = pal["sh"]
            else:
                k = pal["face"]
            g[y][x] = k
    if state == "focus":
        # gold rim just inside the ink outline
        for y in range(top + 1, H - 1):
            for x in (1, W - 2):
                g[y][x] = "Y" if y <= face_bottom else "f"
        for x in range(1, W - 1):
            g[top + 1][x] = "z"
            g[face_bottom][x] = "Y"
    return to_img(g)


def card(state: str) -> Image.Image:
    """24x24 level-select card: a thick parchment card with a wooden lip."""
    W, H = 24, 24
    g = grid(W, H)
    pal = {
        "normal": dict(face="y", hi="J", sh="O", lip="o", line="e"),
        "hover": dict(face="J", hi="Z", sh="y", lip="O", line="e"),
        "disabled": dict(face="g", hi="G", sh="m", lip="m", line="n"),
    }[state]
    for y in range(H):
        for x in range(W):
            if is_corner(x, y, W, H, 2):
                continue
            d, lit = edge_dist(x, y, W, H)
            if d == 0 or is_corner(x, y, W, H, 3):
                g[y][x] = pal["line"]
            elif y >= H - 3:
                g[y][x] = pal["lip"]
            elif d == 1:
                g[y][x] = pal["hi"] if lit else pal["sh"]
            else:
                g[y][x] = pal["face"]
    return to_img(g)


def focus_ring() -> Image.Image:
    """30x22 overlay for a focused 24x16 button: a gold rim just inside the button's ink
    outline plus gold corner brackets 3 px outside it. 9-slice margin 7, expand 3."""
    W, H = 30, 22
    b = 3  # band outside the button
    g = grid(W, H)
    # rim inside the button outline (button spans b..W-1-b)
    x0, y0, x1, y1 = b + 1, b + 1, W - 2 - b, H - 2 - b
    for x in range(x0, x1 + 1):
        g[y0][x] = "Y"
        g[y0 + 1][x] = "z"
        g[y1][x] = "f"
    for y in range(y0, y1 + 1):
        g[y][x0] = "Y" if y < y1 else "f"
        g[y][x1] = "Y" if y < y1 else "f"
    g[y0][x0] = g[y0][x1] = g[y1][x0] = g[y1][x1] = None
    # brackets: ink outer edge, two gold rows, 6 px long arms
    arm = 6
    for qx in (0, 1):
        for qy in (0, 1):
            for i in range(arm):
                for t, k in ((0, "K"), (1, "z"), (2, "Y")):
                    for (x, y) in ((i, t), (t, i)):
                        xx = x if qx == 0 else W - 1 - x
                        yy = y if qy == 0 else H - 1 - y
                        if i < t:
                            continue
                        g[yy][xx] = k
            # ink cap at the arm ends
            for (x, y) in ((arm, 1), (arm, 2), (1, arm), (2, arm)):
                xx = x if qx == 0 else W - 1 - x
                yy = y if qy == 0 else H - 1 - y
                g[yy][xx] = "K"
            cx = 0 if qx == 0 else W - 1
            cy = 0 if qy == 0 else H - 1
            g[cy][cx] = None
    return to_img(g)


# =========================================================================== small 12x12
def focus_frame() -> Image.Image:
    """16x16 corner brackets (9-slice margin 7, the middle is empty so edges tile clean):
    gold arms with an ink outline."""
    W = H = 16
    c = px.Canvas(W, H)
    arm = [(1, 1), (2, 1), (3, 1), (4, 1), (1, 2), (1, 3), (1, 4), (2, 2)]
    for qx in (0, 1):
        for qy in (0, 1):
            for x, y in arm:
                xx = x if qx == 0 else W - 1 - x
                yy = y if qy == 0 else H - 1 - y
                c.put(xx, yy, "z" if qy == 0 else "Y")
    return px.outline(c.image(), "K", diagonal=False, selective=False)


ICONS: dict[str, str] = {
    "icon_heart": """
        ............
        ..KKK..KKK..
        .KpPPKKppRK.
        KpPZPppppRRK
        KpPPpppppRRK
        KpppppppRRqK
        .KpppppRRqK.
        ..KRpRRRqK..
        ...KRRRqK...
        ....KRqK....
        .....KK.....
        ............
    """,
    "icon_coin": """
        ....KKKK....
        ..KKfYYYKK..
        .KYzZZzzYfK.
        .KzZffffzYK.
        KYZfzzzzfYfK
        KYzfzZzzfYuK
        KYzfzzzYfYuK
        KYzfzzYYfYuK
        .KzYffffYfK.
        .KfYYYYYYuK.
        ..KKuffuKK..
        ....KKKK....
    """,
    "icon_seed": """
        ......KK....
        .....KhLK...
        ....KKLlK...
        ...KPpKK....
        ..KPZzpK....
        ..KpZzpRK...
        .KPzZzzpRK..
        .KpzzzYpRK..
        .KpzzYYpRK..
        .KRpppppqK..
        ..KRRRRqK...
        ...KKKKK....
    """,
    "icon_timer": """
        ....KKKK....
        ..KKGWWGKK..
        .KGWWWWWWgK.
        .KWWWKWWWgK.
        KGWWWKWWWWgK
        KWWWWKWWWWgK
        KWWWWKKKWWgK
        KGWWWWWWWWgK
        .KgWWWWWWgK.
        .KngWWWWgnK.
        ..KKnggnKK..
        ....KKKK....
    """,
    "icon_pip": """
        ......KK....
        ....KKLhK...
        ...KhLlK....
        ..KKKlKKK...
        .KJJJJJJjK..
        KJJJJJJJJjK.
        KJJKJJJKJjK.
        KJJKJJJKjjK.
        KjJJJpJJjiK.
        .KRRpppRRK..
        ..KjiiijK...
        ...KK.KK....
    """,
    "icon_check_off": """
        ............
        .KKKKKKKKKK.
        .KooooooOyK.
        .KoeeeeeeyK.
        .KoeyyyyyyK.
        .KoeyyyyyyK.
        .KoeyyyyyyK.
        .KoeyyyyyyK.
        .KoeyyyyyyK.
        .KyyyyyyyJK.
        .KKKKKKKKKK.
        ............
    """,
    "icon_check_on": """
        ............
        .KKKKKKKKKK.
        .KooooooOyKK
        .KoeeeeeKhLK
        .KoeyyyKhLK.
        .KKKyyKhLKK.
        .KhLKKhLKyK.
        .KKhLhLKyyK.
        .KoKhLKyyyK.
        .KyyKKyyyJK.
        .KKKKKKKKKK.
        ............
    """,
    "icon_grabber": """
        ...KKKK.....
        ..KyJJyK....
        .KyJyyyoK...
        .KJyOOyoK...
        .KyOYYOoK...
        .KyOYzOoK...
        .KyOYYOoK...
        .KyyOOyrK...
        .KoyyyorK...
        ..KoorrK....
        ...KKKK.....
        ............
    """,
    "icon_grabber_focus": """
        ...KKKK.....
        ..KzZZzK....
        .KzZzzzYK...
        .KZzffzYK...
        .KzfuufYK...
        .KzfuufYK...
        .KzfuufYK...
        .KzzffzfK...
        .KYzzzYfK...
        ..KYYffK....
        ...KKKK.....
        ............
    """,
    "icon_arrow_left": """
        ............
        ......KK....
        .....KzK....
        ....KzYK....
        ...KzYYKKKK.
        ..KzYYYYYfK.
        ..KfYYYYYuK.
        ...KfYYKKKK.
        ....KfuK....
        .....KuK....
        ......KK....
        ............
    """,
    "icon_arrow_right": """
        ............
        ....KK......
        ....KzK.....
        ....KYzK....
        .KKKKYYzK...
        .KzYYYYYzK..
        .KfYYYYYfK..
        .KKKKYYfK...
        ....KufK....
        ....KuK.....
        ....KK......
        ............
    """,
}


def switch(on: bool, enabled: bool = True) -> Image.Image:
    """20x12 toggle switch: a groove with a wooden knob (green lit groove when on)."""
    W, H = 20, 12
    g = grid(W, H)
    for y in range(1, H - 1):
        for x in range(W):
            if is_corner(x, y - 1, W, H - 2, 2):
                continue
            d, lit = edge_dist(x, y - 1, W, H - 2)
            if d == 0 or is_corner(x, y - 1, W, H - 2, 3):
                g[y][x] = "K"
            elif on and enabled:
                g[y][x] = "d" if lit and d == 1 else ("h" if d == 2 and y > 6 else "L")
            elif on:
                g[y][x] = "m" if lit and d == 1 else "g"
            else:
                g[y][x] = "k" if lit and d == 1 else "e"
    img = to_img(g)
    knob = ICONS["icon_grabber"] if enabled else ICONS["icon_grabber"]
    k_img = px.sprite(knob)
    if not enabled:
        k_img = px.remap(k_img, {"y": "G", "J": "W", "O": "g", "Y": "G", "z": "W", "o": "m",
                                 "r": "n"})
    kx = W - 10 if on else 0
    px.paste(img, k_img.crop((0, 0, 10, 12)), (kx, 0))
    return img


# =========================================================================== slider 24x8
def slider(kind: str) -> Image.Image:
    """24x8 track (groove) or fill (gold), 9-slice margins 4/3."""
    W, H = 24, 8
    g = grid(W, H)
    for y in range(1, H - 1):
        for x in range(W):
            yy = y - 1
            hh = H - 2
            if is_corner(x, yy, W, hh, 2):
                continue
            d, lit = edge_dist(x, yy, W, hh)
            if d == 0 or is_corner(x, yy, W, hh, 3):
                g[y][x] = "K"
            elif kind == "track":
                g[y][x] = "k" if yy == 1 else "e"
            elif kind == "fill":
                g[y][x] = "z" if yy == 1 else ("f" if yy == hh - 2 else "Y")
            else:  # fill_focus
                g[y][x] = "Z" if yy == 1 else ("Y" if yy == hh - 2 else "z")
    if kind == "track":
        # parchment lip under the groove (it is carved into the panel)
        for x in range(2, W - 2):
            g[H - 1][x] = "J"
    return to_img(g)


# =========================================================================== write all
def main() -> None:
    gen_fonts()

    logo = gen_logo()
    px.save_png(logo, f"{UI_DIR}/logo.png")
    px.preview(logo, "ui_logo", scale=4, bg="s")

    sheet24 = [
        panel("wood"), panel("gold"), panel("dark"), inset(),
        card("normal"), card("hover"), card("disabled"),
    ]
    px.save_png(px.pack_sheet(sheet24, (24, 24), columns=4), f"{UI_DIR}/ui.png")
    px.preview_frames(sheet24, "ui_panels", scale=4)

    tabs = [tab(True), tab(False), tab(False, hover=True)]
    px.save_png(px.pack_sheet(tabs, (24, 16), columns=3), f"{UI_DIR}/ui_tabs.png")
    px.preview_frames(tabs, "ui_tabs", scale=4)

    states = ["normal", "hover", "pressed", "focus", "disabled"]
    buttons = [button(s) for s in states]
    px.save_png(px.pack_sheet(buttons, (24, 16), columns=5), f"{UI_DIR}/ui_buttons.png")
    px.preview_frames(buttons, "ui_buttons", scale=4)

    small_ids = list(ICONS.keys())
    small = [px.sprite(ICONS[i]) for i in small_ids]
    px.save_png(focus_frame(), f"{UI_DIR}/ui_focus_frame.png")
    px.save_png(px.pack_sheet(small, (12, 12), columns=6, anchor="center"),
                f"{UI_DIR}/ui_small.png")
    px.preview_frames(small, "ui_small", scale=4)

    ring = focus_ring()
    px.save_png(ring, f"{UI_DIR}/ui_focus.png")
    px.preview(ring, "ui_focus_ring", scale=6)

    sliders = [slider("track"), slider("fill"), slider("fill_focus")]
    px.save_png(px.pack_sheet(sliders, (24, 8), columns=3), f"{UI_DIR}/ui_slider.png")
    px.preview_frames(sliders, "ui_slider", scale=4)

    switches = [switch(False), switch(True), switch(False, False), switch(True, False)]
    px.save_png(px.pack_sheet(switches, (20, 12), columns=4), f"{UI_DIR}/ui_switch.png")
    px.preview_frames(switches, "ui_switch", scale=4)

    def still(frame: int, **extra: object) -> dict:
        return px.anim([frame], fps=0, loop=False, **extra)

    def tex(name: str) -> str:
        return px.res_path(f"{UI_DIR}/{name}")

    anims: dict[str, dict] = {
        "ui_panel": still(0, patch_margin=[8, 8, 8, 8]),
        "ui_panel_gold": still(1, patch_margin=[8, 8, 8, 8]),
        "ui_hud_plate": still(2, patch_margin=[4, 4, 4, 4]),
        "ui_inset": still(3, patch_margin=[4, 4, 4, 4]),
        "ui_card": still(4, patch_margin=[6, 6, 6, 7]),
        "ui_card_hover": still(5, patch_margin=[6, 6, 6, 7]),
        "ui_card_disabled": still(6, patch_margin=[6, 6, 6, 7]),
    }
    for i, sid in enumerate(["ui_tab_selected", "ui_tab", "ui_tab_hover"]):
        anims[sid] = still(i, texture=tex("ui_tabs.png"), frame_size=[24, 16],
                           patch_margin=[6, 5, 6, 3])
    for i, s in enumerate(states):
        sid = "ui_button" if s == "normal" else f"ui_button_{s}"
        margin = [6, 5, 6, 6] if s == "pressed" else [6, 4, 6, 7]
        anims[sid] = still(i, texture=tex("ui_buttons.png"), frame_size=[24, 16],
                           patch_margin=margin)
    for i, sid in enumerate(small_ids):
        anims[sid] = still(i, texture=tex("ui_small.png"), frame_size=[12, 12])
    anims["ui_focus_frame"] = still(0, texture=tex("ui_focus_frame.png"),
                                    frame_size=[16, 16], patch_margin=[7, 7, 7, 7])
    for i, sid in enumerate(["ui_slider_track", "ui_slider_fill", "ui_slider_fill_focus"]):
        anims[sid] = still(i, texture=tex("ui_slider.png"), frame_size=[24, 8],
                           patch_margin=[4, 3, 4, 3])
    for i, sid in enumerate(["ui_switch_off", "ui_switch_on", "ui_switch_off_disabled",
                             "ui_switch_on_disabled"]):
        anims[sid] = still(i, texture=tex("ui_switch.png"), frame_size=[20, 12])
    anims["ui_button_focus_ring"] = still(0, texture=tex("ui_focus.png"), frame_size=[0, 0],
                                          patch_margin=[7, 7, 7, 7], expand_margin=3)
    anims["ui_logo"] = still(0, texture=tex("logo.png"), frame_size=[0, 0])
    px.write_manifest("ui", f"{UI_DIR}/ui.png", (24, 24), anims,
                      fonts={"regular": tex("font_skyhop.fnt"),
                             "outline": tex("font_skyhop_outline.fnt")})
    print(f"ui: {len(anims)} sprites, fonts, logo {logo.size}")


if __name__ == "__main__":
    main()
