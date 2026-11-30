"""Writes the app icon from Pip's idle frame: assets/art/icon/icon.png (+ .ico / .icns).

32x32 pixel-art composition (rounded sky tile, sun, hill, grass, Pip) upscaled with nearest
neighbour so it stays crisp in the Dock, taskbar and browser tab. Deterministic.
"""

import pathlib
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import pixel as px  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
PIP_SHEET = ROOT / "assets/art/characters/pip.png"
OUT_DIR = ROOT / "assets/art/icon"
GRID = 32
SIZE = 1024
PIP_CELL = (0, 0, 24, 32)  # pip_idle frame 0 (see assets/art/manifest/characters.json)


def _rounded_mask(size: int, radius: int) -> Image.Image:
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size - 1, size - 1), radius, fill=255)
    return mask


def compose() -> Image.Image:
    c = px.color
    img = Image.new("RGBA", (GRID, GRID), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # Sky: banded vertical gradient (no blending -> stays on palette).
    bands = [("sky_0", 0, 8), ("sky_1", 8, 17), ("sky_2", 17, 23), ("sky_3", 23, 32)]
    for name, y0, y1 in bands:
        d.rectangle((0, y0, GRID - 1, y1 - 1), fill=c(name))
    # Sun, upper right.
    d.ellipse((21, 3, 28, 10), fill=c("sun_3"))
    d.ellipse((22, 4, 26, 8), fill=c("sun_4"))
    # Distant hill.
    d.ellipse((-6, 17, 18, 34), fill=c("teal_1"))
    d.ellipse((14, 19, 40, 36), fill=c("leaf_2"))
    # Ground: grass lip over soil.
    d.rectangle((0, 26, GRID - 1, GRID - 1), fill=c("wood_1"))
    d.rectangle((0, 25, GRID - 1, 26), fill=c("leaf_3"))
    d.line((0, 27, GRID - 1, 27), fill=c("leaf_1"))
    for x in range(1, GRID, 4):
        d.point((x, 24), fill=c("leaf_4"))
    # Pip, feet on the grass.
    pip = Image.open(PIP_SHEET).convert("RGBA").crop(PIP_CELL)
    pip = pip.crop(pip.getbbox())
    x = (GRID - pip.width) // 2
    img.alpha_composite(pip, (x, 26 - pip.height + 1))
    # Rounded-tile silhouette with a 1px ink border.
    big = img.resize((SIZE, SIZE), Image.NEAREST)
    radius = SIZE // 6
    border = Image.new("RGBA", (SIZE, SIZE), c("ink"))
    out = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    out.paste(border, (0, 0), _rounded_mask(SIZE, radius))
    inset = SIZE // GRID
    inner_mask = _rounded_mask(SIZE - 2 * inset, radius - inset)
    out.paste(big.crop((inset, inset, SIZE - inset, SIZE - inset)), (inset, inset), inner_mask)
    return out


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    icon = compose()
    icon.save(OUT_DIR / "icon.png")
    icon.save(OUT_DIR / "icon.ico", sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)])
    icon.save(OUT_DIR / "icon.icns")
    px.preview(icon.resize((256, 256), Image.NEAREST), "icon", scale=1, bg=None)
    print(f"icon -> {OUT_DIR}")


if __name__ == "__main__":
    main()
