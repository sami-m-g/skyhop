"""Writes assets/art/palette.png (8x6 swatches of 8 px, PALETTE order) from pixel.PALETTE."""

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import pixel as px  # noqa: E402


def main() -> None:
    img = px.render_palette_png()
    px.preview(img, "palette", scale=6, bg=None)
    print(f"palette: {len(px.PALETTE)} colors -> {px.PALETTE_PNG}")


if __name__ == "__main__":
    main()
