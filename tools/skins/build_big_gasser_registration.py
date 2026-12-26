"""Build the HK-300E registration mask of the Big Gasser's Base and Transparent finishes.

Use the pinned visual venv, then repeat with --check. The red channel is the ink; sunburst.gdshaderinc colours it.
"""
import argparse
import io
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "app/assets/vehicle-paints/big-gasser-123/registration.png"
FONT = ROOT / "tools/trailer/assets/fonts/BarlowCondensed-SemiBold.ttf"
WIDTH, HEIGHT, SCALE = 1024, 192, 4


def artwork():
    font = ImageFont.truetype(str(FONT), 210 * SCALE)
    stroke = 5 * SCALE
    box = ImageDraw.Draw(Image.new("L", (1, 1))).textbbox((0, 0), "HK-300E", font=font, stroke_width=stroke)
    text = Image.new("L", (box[2] - box[0], box[3] - box[1]))
    ImageDraw.Draw(text).text((-box[0], -box[1]), "HK-300E", font=font, fill=255, stroke_width=stroke)
    mask = Image.new("L", (WIDTH * SCALE, HEIGHT * SCALE))
    mask.paste(text.resize((930 * SCALE, 150 * SCALE)), (60 * SCALE, 21 * SCALE))
    slant = (1, 0.2, -0.2 * HEIGHT / 2 * SCALE, 0, 1, 0)
    return mask.transform(mask.size, Image.AFFINE, slant, Image.BICUBIC).resize((WIDTH, HEIGHT), Image.LANCZOS)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    data = io.BytesIO()
    artwork().save(data, format="PNG", optimize=True)
    if args.check:
        if OUTPUT.read_bytes() != data.getvalue():
            raise SystemExit("Stale Big Gasser registration")
    else:
        OUTPUT.write_bytes(data.getvalue())
