"""Build the P-51D "Radiolink Red Arc" logo atlas with the pinned visual venv.

The official Radiolink logo is scaled (2x, Lanczos, aspect preserved) into a
transparent atlas; it is not recoloured or redrawn. The livery itself is drawn
by app/assets/vehicle-paints/p51d-mustang-120/radiolink_red_arc.gdshader, whose
LOGO_RECT constant must match LOGO_BOX below.

    .tools/visual-venv/bin/python tools/skins/build_p51_radiolink.py [--check]
"""

import argparse
import hashlib
import io
from pathlib import Path

from PIL import Image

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
SHADER_RECT = "const vec4 LOGO_RECT = vec4(12.0, 17.0, 1000.0, 158.0) / vec4(1024.0, 192.0, 1024.0, 192.0);"


def atlas():
    with Image.open(LOGO) as source:
        logo = source.convert("RGBA")
    if logo.size != (500, 79):
        raise SystemExit(f"Unexpected logo size {logo.size}")
    left, top, width, height = LOGO_BOX
    if width * logo.height != height * logo.width:
        raise SystemExit("Logo box does not preserve the original aspect ratio")
    image = Image.new("RGBA", ATLAS_SIZE)
    image.alpha_composite(logo.resize((width, height), Image.Resampling.LANCZOS), (left, top))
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
