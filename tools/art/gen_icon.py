"""Writes the app icon from Pip's idle frame: assets/art/icon/icon.png (+ .ico / .icns).

32x32 pixel-art composition (rounded sky tile, sun, hill, grass, Pip) upscaled with nearest
neighbour so it stays crisp in the Dock, taskbar and browser tab. Deterministic.

Also writes the web/PWA assets:
  assets/art/icon/icon_144.png, icon_180.png, icon_512.png   PWA manifest / apple-touch icons
    (full-bleed square: iOS and Android apply their own corner mask)
  web/shell.html   refreshes the inline data-URI logo of the loading screen (gen_ui.gen_logo)
"""

import base64
import io
import pathlib
import re
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import gen_ui  # noqa: E402
import pixel as px  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
PIP_SHEET = ROOT / "assets/art/characters/pip.png"
OUT_DIR = ROOT / "assets/art/icon"
GRID = 32
SIZE = 1024
PIP_CELL = (0, 0, 24, 32)  # pip_idle frame 0 (see assets/art/manifest/characters.json)
PWA_SIZES = (144, 180, 512)
SHELL = ROOT / "web/shell.html"
SHELL_LOGO = re.compile(r'(id="sh-logo"[^>]*?src=")[^"]*(")')


def _rounded_mask(size: int, radius: int) -> Image.Image:
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size - 1, size - 1), radius, fill=255)
    return mask


def compose_square() -> Image.Image:
    """The 32x32 art as an opaque full-bleed square (platforms mask PWA icons themselves)."""
    return _art().convert("RGB").resize((SIZE, SIZE), Image.NEAREST)


def compose() -> Image.Image:
    c = px.color
    big = _art().resize((SIZE, SIZE), Image.NEAREST)
    # Rounded-tile silhouette with a 1px ink border.
    radius = SIZE // 6
    border = Image.new("RGBA", (SIZE, SIZE), c("ink"))
    out = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    out.paste(border, (0, 0), _rounded_mask(SIZE, radius))
    inset = SIZE // GRID
    inner_mask = _rounded_mask(SIZE - 2 * inset, radius - inset)
    out.paste(big.crop((inset, inset, SIZE - inset, SIZE - inset)), (inset, inset), inner_mask)
    return out


def _art() -> Image.Image:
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
    return img


def write_pwa_icons() -> None:
    square = compose_square()
    for size in PWA_SIZES:
        # NEAREST from 1024 keeps hard pixel edges at every size.
        square.resize((size, size), Image.NEAREST).save(OUT_DIR / f"icon_{size}.png")


def refresh_shell_logo() -> None:
    """Inlines the title logo into the web loading screen as a data URI (no extra request,
    and the shell needs no file next to it in the export)."""
    if not SHELL.exists():
        return
    buf = io.BytesIO()
    gen_ui.gen_logo().save(buf, format="PNG", optimize=True)
    uri = "data:image/png;base64," + base64.b64encode(buf.getvalue()).decode("ascii")
    html = SHELL.read_text(encoding="utf-8")
    new_html, count = SHELL_LOGO.subn(lambda m: m.group(1) + uri + m.group(2), html, count=1)
    if count == 0:
        print(f"warning: no sh-logo <img> in {SHELL}")
    elif new_html != html:
        SHELL.write_text(new_html, encoding="utf-8")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    icon = compose()
    icon.save(OUT_DIR / "icon.png")
    icon.save(OUT_DIR / "icon.ico", sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)])
    icon.save(OUT_DIR / "icon.icns")
    write_pwa_icons()
    refresh_shell_logo()
    px.preview(icon.resize((256, 256), Image.NEAREST), "icon", scale=1, bg=None)
    print(f"icon -> {OUT_DIR}")


if __name__ == "__main__":
    main()
