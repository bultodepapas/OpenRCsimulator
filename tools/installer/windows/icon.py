"""Regenerate the Setup and shortcut icon from the site mark with CairoSVG and Pillow."""
import io
from pathlib import Path

import cairosvg
from PIL import Image

here = Path(__file__).resolve().parent
png = cairosvg.svg2png(url=str(here.parents[2] / "site/favicon.svg"), output_width=512, output_height=512)
with Image.open(io.BytesIO(png)) as image:
    image.save(here / "openrc.ico", sizes=[(s, s) for s in (16, 20, 24, 32, 40, 48, 64, 128, 256)])
