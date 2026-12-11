"""Build the Twin Porter "Jumper RC · Jump Run" decal atlas with the pinned visual venv.

    .tools/visual-venv/bin/python tools/skins/build_twin_porter_jumper.py [--check]

The Twin Porter's CAD UVs overlap and repeat, so this scheme is drawn by
app/assets/vehicle-paints/guaro3d-twin-porter/jump_run.gdshader in the model's
rest frame. The shader projects the cells below onto each flank, wing face and
the fin separately, so lettering reads correctly on both sides. Cell rectangles
here must match the RECT_* constants in that shader.

The Jumper RC logo is pasted pixel-for-pixel (no scaling, recolouring or
cropping). Every other cell is an original white coverage mask that the shader
tints: Black Ops One stencil lettering (SIL OFL 1.1) and a drawn ram-air canopy.
"""

import argparse
import hashlib
import io
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "app"
LOGO = APP / "assets/vehicle-paints/avanti-s-a200/sponsors/jumper_rc_logo.png"
STENCIL = ROOT / "tools/skins/sources/silver-ace/BlackOpsOne-Regular.ttf"
OUTPUT = APP / "assets/vehicle-paints/guaro3d-twin-porter/jump_run_decals.png"
SOURCES = {
    LOGO: "2a0acfe066285815e5d1a6fc722f886b61c7eec16a318e15494f89ad87a3f095",
    STENCIL: "282a825b5f294377387e3969f765408157dbea8da0f5d0aae68c6bc704b145b3",
}
SIZE = (2048, 1024)
# (x, y, width, height) in atlas pixels; at least 32 transparent pixels separate cells.
RECT_LOGO = (32, 32, 658, 256)
RECT_JUMP_RUN = (736, 32, 1280, 256)
RECT_EXIT = (32, 352, 960, 320)
RECT_TAIL = (1024, 352, 992, 256)
RECT_CANOPY = (32, 704, 288, 288)
WHITE = (255, 255, 255)


def fitted_text(rect, lines, spacing=0.22, fill=0.92):
    """White stencil lettering, centred and scaled to fill the cell without distortion."""
    x, y, w, h = rect
    font = ImageFont.truetype(str(STENCIL), 400)
    probe = ImageDraw.Draw(Image.new("L", (1, 1)))
    boxes = [probe.textbbox((0, 0), line, font=font) for line in lines]
    widths = [b[2] - b[0] for b in boxes]
    heights = [b[3] - b[1] for b in boxes]
    gap = int(max(heights) * spacing)
    block_w, block_h = max(widths), sum(heights) + gap * (len(lines) - 1)
    scale = min(w * fill / block_w, h * fill / block_h)
    size = max(8, int(400 * scale))
    font = ImageFont.truetype(str(STENCIL), size)
    boxes = [probe.textbbox((0, 0), line, font=font) for line in lines]
    widths = [b[2] - b[0] for b in boxes]
    heights = [b[3] - b[1] for b in boxes]
    gap = int(max(heights) * spacing)
    block_h = sum(heights) + gap * (len(lines) - 1)
    mask = Image.new("L", (w, h), 0)
    draw = ImageDraw.Draw(mask)
    top = (h - block_h) / 2
    for line, box, lw, lh in zip(lines, boxes, widths, heights):
        draw.text(((w - lw) / 2 - box[0], top - box[1]), line, fill=255, font=font)
        top += lh + gap
    return mask


def canopy(rect):
    """An original ram-air canopy: arched cells, converging lines and a jumper under it."""
    x, y, w, h = rect
    ss = 4  # supersample, then reduce, for smooth coverage edges
    mask = Image.new("L", (w * ss, h * ss), 0)
    draw = ImageDraw.Draw(mask)
    s = w * ss / 288.0
    cells = 7
    left, right, crown, sag, depth = 22 * s, 266 * s, 30 * s, 26 * s, 50 * s
    span = right - left

    def arch(t):
        return crown + sag * (2.0 * t - 1.0) ** 2

    for i in range(cells):
        t0, t1 = i / cells, (i + 1) / cells
        inset = 2.4 * s
        pts = []
        for k in range(9):
            t = t0 + (t1 - t0) * k / 8
            pts.append((left + span * t + (inset if k == 0 else -inset if k == 8 else 0), arch(t)))
        for k in range(8, -1, -1):
            t = t0 + (t1 - t0) * k / 8
            pts.append((left + span * t + (inset if k == 0 else -inset if k == 8 else 0), arch(t) + depth))
        draw.polygon(pts, fill=255)
    hand = (144 * s, 214 * s)
    for i in range(cells + 1):
        t = i / cells
        draw.line([(left + span * t, arch(t) + depth - 2 * s), hand], fill=255, width=max(1, int(3.2 * s)))
    # Toggles, harness and a jumper in a seated canopy-flight pose.
    draw.ellipse((132 * s, 208 * s, 156 * s, 232 * s), fill=255)
    draw.polygon([(130 * s, 230 * s), (158 * s, 230 * s), (154 * s, 262 * s), (134 * s, 262 * s)], fill=255)
    draw.polygon([(134 * s, 256 * s), (144 * s, 256 * s), (132 * s, 284 * s), (122 * s, 282 * s)], fill=255)
    draw.polygon([(144 * s, 256 * s), (154 * s, 256 * s), (166 * s, 282 * s), (156 * s, 284 * s)], fill=255)
    return mask.resize((w, h), Image.Resampling.LANCZOS)


def paste_mask(atlas, rect, mask):
    x, y, _w, _h = rect
    cell = Image.new("RGBA", mask.size, WHITE + (0,))
    cell.putalpha(mask)
    atlas.alpha_composite(cell, (x, y))


def decals():
    # Transparent texels stay white: the logo's own transparent pixels are white too, so filtering never darkens edges.
    atlas = Image.new("RGBA", SIZE, WHITE + (0,))
    with Image.open(LOGO) as source:
        logo = source.convert("RGBA")
    assert logo.size == RECT_LOGO[2:], logo.size
    atlas.paste(logo, RECT_LOGO[:2])  # unchanged pixels
    paste_mask(atlas, RECT_JUMP_RUN, fitted_text(RECT_JUMP_RUN, ["JUMP RUN"]))
    paste_mask(atlas, RECT_EXIT, fitted_text(RECT_EXIT, ["JUMPERS", "EXIT"], spacing=0.30))
    paste_mask(atlas, RECT_TAIL, fitted_text(RECT_TAIL, ["JR-15K"]))
    paste_mask(atlas, RECT_CANOPY, canopy(RECT_CANOPY))
    return atlas


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="verify the committed atlas byte for byte")
    args = parser.parse_args()
    for path, expected in SOURCES.items():
        if hashlib.sha256(path.read_bytes()).hexdigest() != expected:
            raise SystemExit(f"Unexpected decal source bytes: {path}")
    result = io.BytesIO()
    decals().save(result, format="PNG", optimize=True)
    if args.check:
        if not OUTPUT.exists() or OUTPUT.read_bytes() != result.getvalue():
            raise SystemExit(f"Stale decal atlas: {OUTPUT}")
    else:
        OUTPUT.parent.mkdir(parents=True, exist_ok=True)
        OUTPUT.write_bytes(result.getvalue())
    print(f"Twin Porter Jump Run decals: {OUTPUT.name} ({'verified' if args.check else 'built'})")


if __name__ == "__main__":
    main()
