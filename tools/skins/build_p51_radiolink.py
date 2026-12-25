"""Build the P-51D "Radiolink Red Arc" logo atlas with the pinned visual venv.

The official Radiolink logo is scaled (2x, aspect preserved) into a transparent
atlas. The official file has hard, stepped edges: a blur of one source pixel and
a new ramp smooth them. Its two colours stay, and nothing is redrawn. The livery itself is drawn
by app/assets/vehicle-paints/p51d-mustang-120/radiolink_red_arc.gdshader, whose
LOGO_RECT constant must match LOGO_BOX below.

    .tools/visual-venv/bin/python tools/skins/build_p51_radiolink.py [--check]
"""

import argparse
import hashlib
import io
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

APP = Path(__file__).resolve().parents[2] / "app"
FOLDER = APP / "assets/vehicle-paints/p51d-mustang-120"
LOGO = FOLDER / "sources/radiolink_logo.webp"
LOGO_SHA256 = "b6c11823396545adbe3717620858e204144350ae82265d11ef285c60c422c43d"
SHADER = FOLDER / "radiolink_red_arc.gdshader"
OUTPUT = FOLDER / "radiolink_red_arc_logo.png"
ATLAS_SIZE = (1024, 192)
# Left, top, width, height of the scaled logo in atlas pixels. The transparent
# margin keeps mipmaps and the clamped lookup from bleeding past the artwork.
LOGO_BOX = (12, 17, 1000, 158)
SHADER_RECT = "const vec4 LOGO_RECT = vec4(12.0, 17.0, 1000.0, 158.0);"


def atlas():
    with Image.open(LOGO) as source:
        logo = source.convert("RGBA")
    if logo.size != (500, 79):
        raise SystemExit(f"Unexpected logo size {logo.size}")
    left, top, width, height = LOGO_BOX
    if width * logo.height != height * logo.width:
        raise SystemExit("Logo box does not preserve the original aspect ratio")
    pixels = np.asarray(logo).astype(float)
    solid = pixels[..., 3] > 127
    arc = solid & (pixels[..., 0] - pixels[..., 1] > 90)
    red, dark = (np.median(pixels[mask][:, :3], axis=0) for mask in (arc, solid & ~arc))

    def field(mask):  # blurred at four times the source, then taken down to the atlas scale
        big = Image.fromarray((mask * 255).astype(np.uint8)).resize((width * 2, height * 2), Image.Resampling.BICUBIC)
        return np.asarray(big.filter(ImageFilter.GaussianBlur(4)).resize((width, height), Image.Resampling.BOX)).astype(float) / 255

    whole, letters = field(solid), field(solid & ~arc)
    side = np.clip((letters - 0.5 * whole) * 3 + 0.5, 0, 1)[..., None]
    alpha = np.clip((whole - 0.5) * 2 + 0.5, 0, 1)[..., None] * 255
    image = Image.new("RGBA", ATLAS_SIZE, (*np.round(dark).astype(int), 0))
    image.paste(Image.fromarray(np.round(np.concatenate([red + (dark - red) * side, alpha], axis=2)).astype(np.uint8)), (left, top))
    return image


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="verify the committed atlas byte for byte")
    args = parser.parse_args()
    if hashlib.sha256(LOGO.read_bytes()).hexdigest() != LOGO_SHA256:
        raise SystemExit(f"Unexpected logo source bytes: {LOGO}")
    if SHADER_RECT not in SHADER.read_text(encoding="utf-8"):
        raise SystemExit(f"{SHADER.name} LOGO_RECT does not match LOGO_BOX")
    result = io.BytesIO()
    atlas().save(result, format="PNG", optimize=True)
    if args.check:
        if not OUTPUT.exists() or OUTPUT.read_bytes() != result.getvalue():
            raise SystemExit(f"Stale logo atlas: {OUTPUT}")
    else:
        OUTPUT.write_bytes(result.getvalue())
    print(f"P-51D Radiolink Red Arc: {OUTPUT.name} ({'verified' if args.check else 'built'})")


if __name__ == "__main__":
    main()
