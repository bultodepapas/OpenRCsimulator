"""Build the Big Gasser's original Blackbird stencil sheet with the pinned visual venv.

Visual references only. The in-flight view informed the angled walkway outlines,
the museum close-up the red canopy trim, rescue stencil and subdued panel wear.
https://www.pinterest.com/pin/810718370399986663/
https://www.net-maquettes.com/fr/pictures/lockheed-sr-71-blackbird-walk/
Black Ops One (OFL 1.1) is bundled under sources/silver-ace with its licence
and provenance. No photographic pixels are included.
"""
import argparse
import hashlib
import io
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
FONT = HERE / "sources/silver-ace/BlackOpsOne-Regular.ttf"
OUTPUT = HERE.parents[1] / "app/assets/vehicle-paints/big-gasser-123/blackbird.png"
RED, DEEP, GREY, DARK = "#cf3d35", "#96322e", "#656970", "#12151a"
S = 3


def artwork():
    if hashlib.sha256(FONT.read_bytes()).hexdigest() != "282a825b5f294377387e3969f765408157dbea8da0f5d0aae68c6bc704b145b3":
        raise ValueError("Unexpected Black Ops One source")
    sheet = Image.new("RGBA", (1024*S, 512*S))
    draw = ImageDraw.Draw(sheet)

    def poly(points, ink):
        draw.polygon([(round(x*S), round(y*S)) for x, y in points], fill=ink)

    def label(word, rect, ink):
        x, y, w, h = rect
        font = ImageFont.truetype(str(FONT), 128)
        left, top, right, bottom = font.getbbox(word)
        mask = Image.new("L", (right-left, bottom-top))
        ImageDraw.Draw(mask).text((-left, -top), word, font=font, fill=255)
        mask = mask.resize((w*S, h*S), Image.Resampling.LANCZOS)
        sheet.paste(ink, (x*S, y*S, (x+w)*S, (y+h)*S), mask)

    # Top row. Low-visibility titles and the red tail serial.
    label("U.S. AIR FORCE", (12, 14, 616, 72), GREY)
    label("17971", (657, 11, 348, 78), RED)
    label("USAF", (15, 117, 354, 102), GREY)
    label("BLACKBIRD", (404, 125, 420, 49), GREY)
    label("SR-71", (552, 190, 125, 29), RED)
    poly([(411, 202), (536, 202), (536, 207)], DEEP)
    poly([(697, 202), (821, 202), (697, 207)], DEEP)
    # Open stencil triangle, small access arrow and segmented keep-off legend.
    poly([(852, 119), (1012, 119), (932, 228)], RED)
    poly([(872, 130), (992, 130), (932, 211)], DARK)
    label("DANGER", (891, 139, 82, 20), RED)
    poly([(930, 168), (936, 168), (933, 193)], RED)
    # The arrows point to the nose on both flanks while the type reads left to right.
    for direction, cy in ((1, 294), (-1, 398)):
        arrow = [(-105, -27), (174, -27), (174, 27), (-105, 27), (-105, 42), (-175, 0), (-105, -42)]
        poly([(636+direction*x, cy+y) for x, y in arrow], RED)
        label("RESCUE", (636+direction*35-123, cy-18, 246, 36), DARK)
    label("NO STEP", (469, 454, 336, 36), RED)
    for x in (475, 598, 721):
        draw.rectangle((x*S, 496*S, (x+78)*S, 501*S), fill=DEEP)

    # Low-contrast star and bars. The red bar is interrupted by the roundel.
    for half, length, ink in [(39, 208, GREY), (30, 198, DARK), (9, 198, DEEP)]:
        draw.rectangle(((224-length)*S, (376-half)*S, (224+length)*S, (376+half)*S), fill=ink)
    for radius, ink in [(112, GREY), (102, DARK)]:
        draw.ellipse(((224-radius)*S, (376-radius)*S, (224+radius)*S, (376+radius)*S), fill=ink)
    star = []
    for i in range(10):
        a = math.pi*i/5
        r = 93 if i % 2 == 0 else 36
        star.append((224+r*math.sin(a), 376-r*math.cos(a)))
    poly(star, GREY)

    # An original swept bird with two long engine silhouettes and a split tail.
    for sign in (-1, 1):
        def half(points, ink):
            poly([(928+sign*x, y) for x, y in points], ink)
        half([(0, 249), (11, 303), (18, 344), (86, 435), (88, 453),
              (12, 426), (0, 476)], RED)
        half([(19, 367), (38, 338), (47, 395), (52, 461), (31, 448)], DARK)
        half([(27, 367), (36, 321), (42, 370), (46, 451), (35, 445)], RED)
        half([(56, 412), (84, 446), (60, 435)], DEEP)
    return sheet.resize((1024, 512), Image.Resampling.LANCZOS)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    data = io.BytesIO()
    artwork().save(data, format="PNG")
    payload = data.getvalue()
    if args.check:
        if OUTPUT.read_bytes() != payload:
            raise SystemExit("Stale Big Gasser Blackbird markings")
    else:
        OUTPUT.write_bytes(payload)
    print(OUTPUT.name, hashlib.sha256(payload).hexdigest())
