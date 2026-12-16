"""Build the Big Gasser's fictional Fauxrari sponsors with the pinned visual venv.

The F2004 overhead photo at https://x.com/ScarbsTech/status/1088773519343845376
informed the scarlet fields and white advertising panels. All characters, badges
and sponsor designs are original. No car photos or brand files are embedded.
Font licences and sources are in sources/steampunk and tools/trailer/assets/fonts.
"""
import argparse
import hashlib
import io
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
OUTPUT = HERE.parents[1] / "app/assets/vehicle-paints/big-gasser-123/fauxrari.png"
SANS = HERE.parent / "trailer/assets/fonts/BarlowCondensed-SemiBold.ttf"
SERIF = HERE / "sources/steampunk/IMFeENsc28P.ttf"
WHITE, BLACK, RED = "#fffdf6", "#13121a", "#e80519"
YELLOW, GREEN, GOLD = "#ffdb13", "#00794c", "#ffcf64"
S = 2


def artwork():
    for path, digest in (
        (SANS, "7b619d14bc2327509a9ef32b0890f709626f7ecc9ff61191c2a4314c5499d2d9"),
        (SERIF, "102324fb5434bb5da7963533426b0ad44c85bbc9e7755067535c9d11464a176b"),
    ):
        if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            raise ValueError(f"Unexpected font bytes in {path}")
    atlas = Image.new("RGBA", (2048*S, 1024*S))
    draw = ImageDraw.Draw(atlas)

    def poly(points, ink):
        draw.polygon([(round(x*S), round(y*S)) for x, y in points], fill=ink)

    def rect(x, y, w, h, ink, radius=0):
        draw.rounded_rectangle((x*S, y*S, (x+w)*S-1, (y+h)*S-1), radius*S, fill=ink)

    def oval(x, y, w, h, ink):
        draw.ellipse((x*S, y*S, (x+w)*S, (y+h)*S), fill=ink)

    def text(word, x, y, w, h, ink, font_path=SANS, weight=3, lean=0):
        font = ImageFont.truetype(str(font_path), 210)
        box = font.getbbox(word, stroke_width=weight)
        mask = Image.new("L", (box[2]-box[0], box[3]-box[1]))
        ImageDraw.Draw(mask).text((-box[0], -box[1]), word, font=font, fill=255, stroke_width=weight)
        mask = mask.crop(mask.getbbox()).resize(((w-lean)*S, h*S), Image.Resampling.LANCZOS)
        if lean:
            mask = mask.transform((w*S, h*S), Image.Transform.AFFINE,
                                  (1, lean/h, -lean*S, 0, 1, 0), Image.Resampling.BICUBIC)
        atlas.paste(ink, (x*S, y*S, (x+w)*S, (y+h)*S), mask)

    # Marlbroke. A pair of falling share-price chevrons over bespoke upright type.
    poly([(10, 302), (10, 90), (405, 13), (507, 57), (633, 13), (1014, 90), (1014, 302)], WHITE)
    poly([(117, 92), (404, 38), (506, 82), (635, 38), (912, 92), (635, 63),
          (506, 107), (404, 63)], RED)

    def stem(x, top=116):
        rect(x, top, 28, 242-top, BLACK)
        rect(x-12, 236, 52, 7, BLACK)
        poly([(x-12, top+4), (x+28, top-3), (x+28, top+7), (x-12, top+9)], BLACK)

    def bowl(x):
        oval(x, 145, 102, 100, BLACK)
        oval(x+31, 152, 40, 86, WHITE)

    def shoulder(x):
        stem(x, 149)
        oval(x+16, 145, 63, 62, BLACK)
        oval(x+26, 158, 59, 59, WHITE)
        oval(x+53, 146, 31, 31, BLACK)

    stem(81)
    stem(188)
    poly([(89, 116), (117, 116), (151, 199), (185, 116), (202, 116),
          (146, 244), (137, 244)], BLACK)
    bowl(236)
    rect(305, 162, 30, 81, BLACK)
    rect(299, 236, 47, 7, BLACK)
    shoulder(363)
    stem(465)
    bowl(529)
    stem(525)
    shoulder(656)
    bowl(747)
    stem(868)
    poly([(890, 204), (950, 148), (968, 148), (927, 184), (972, 242),
          (933, 242), (904, 199), (890, 211)], BLACK)
    rect(933, 146, 43, 7, BLACK)
    rect(924, 236, 57, 7, BLACK)
    # Fit the final e by tightening the hand-lettered run above.
    word = atlas.crop((52*S, 109*S, 990*S, 250*S)).resize((820*S, 141*S), Image.Resampling.LANCZOS)
    rect(52, 109, 941, 141, WHITE)
    atlas.paste(word, (52*S, 109*S))
    bowl(872)
    rect(873, 188, 94, 8, BLACK)
    rect(940, 196, 37, 14, WHITE)
    text("R A C I N G   O N   C R E D I T", 278, 258, 468, 29, BLACK, weight=1)
    for x in (52, 775):
        rect(x, 269, 196, 5, RED)

    # The extended F underlines the entire team name with an Italian flash.
    text("F", 1044, 17, 191, 218, WHITE, SERIF)
    rect(1110, 17, 906, 24, WHITE)
    text("auxrari", 1199, 57, 817, 142, WHITE, SERIF, weight=1)
    for i, ink in enumerate((GREEN, WHITE, RED)):
        rect(1199+i*272, 216, 272, 10, ink)

    # Shield with a rearing racing snail, raised visor and streaming scarf.
    for inset, ink in ((0, WHITE), (7, BLACK), (17, YELLOW)):
        poly([(40+inset, 335+inset), (376-inset, 335+inset), (362-inset, 612),
              (334-inset, 674), (208, 753-inset), (82+inset, 674), (54+inset, 612)], ink)
    for i, ink in enumerate((GREEN, WHITE, RED)):
        rect(60+i*99, 356, 99, 31, ink)
    rect(60, 387, 296, 8, BLACK)
    oval(153, 465, 162, 158, BLACK)
    spiral = []
    for i in range(135):
        angle = 0.108*i
        radius = 2 + 0.45*i
        spiral.append((round((233+radius*math.cos(angle))*S), round((544+radius*math.sin(angle))*S)))
    draw.line(spiral, fill=YELLOW, width=10*S)
    poly([(120, 474), (155, 477), (152, 556), (190, 607), (318, 627),
          (335, 639), (132, 636), (97, 617), (132, 599), (110, 539)], BLACK)
    oval(85, 439, 91, 75, BLACK)
    poly([(81, 466), (161, 459), (151, 478), (83, 482)], WHITE)
    oval(111, 464, 12, 12, BLACK)
    for x in (98, 150):
        poly([(x+12, 454), (x+3, 454), (x-7, 422), (x, 422)], BLACK)
        oval(x-13, 411, 21, 21, BLACK)
    poly([(132, 516), (185, 427), (265, 404), (241, 431), (309, 411),
          (268, 452), (202, 450), (157, 519)], RED)
    text("S   F", 149, 649, 116, 47, BLACK, SERIF)

    # Hand-cut race number. The dark offset and gold keyline stay visible on white.
    two = [(480, 441), (490, 388), (544, 347), (707, 347), (687, 469),
           (556, 565), (552, 591), (664, 591), (651, 664), (454, 664),
           (477, 529), (610, 429), (611, 417), (557, 417), (552, 441)]
    seven = [(735, 347), (906, 347), (895, 412), (749, 664), (669, 664),
             (816, 418), (722, 418)]
    for dx, dy, width, ink in ((6, 10, 22, BLACK), (0, 0, 15, YELLOW), (0, 0, 8, BLACK), (0, 0, 0, WHITE)):
        for digit in (two, seven):
            points = [(x+dx, y+dy) for x, y in digit]
            poly(points, ink)
            if width:
                draw.line([(x*S, y*S) for x, y in points+[points[0]]],
                          fill=ink, width=width*S, joint="curve")

    rect(938, 331, 524, 138, YELLOW, 9)
    text("P", 961, 348, 101, 105, RED, weight=4)
    rect(998, 348, 441, 20, RED)
    text("OORELLI", 1066, 378, 373, 75, RED, weight=4)
    rect(1484, 331, 552, 138, YELLOW, 8)
    for x in (1507, 1931):
        for y in (382, 401, 420):
            rect(x, y, 83, 10, RED)
    text("DNF", 1596, 351, 327, 98, RED, lean=38, weight=4)
    rect(938, 491, 524, 138, GREEN, 10)
    for i in range(5):
        x, y = 972+i*21, 533-8*(2-abs(i-2))
        poly([(x, y), (1000, 597), (1024, 597)], GOLD)
        oval(x-6, y-6, 12, 12, GOLD)
    rect(991, 592, 47, 8, GOLD)
    text("SLOWLEX", 1079, 523, 361, 77, WHITE, SERIF)
    rect(1484, 491, 552, 138, BLACK, 9)
    oval(1502, 510, 98, 98, "#ec2631")
    oval(1560, 510, 98, 98, "#ffae12")
    poly([(1580, 520), (1597, 557), (1580, 598), (1562, 557)], "#ff7115")
    text("MaxedCard", 1674, 519, 340, 79, WHITE, lean=12)
    text("PIT HAPPENS", 15, 793, 735, 112, WHITE, lean=26, weight=3)
    for i, ink in enumerate((GREEN, WHITE, RED)):
        rect(782+40*i, 792, 40, 98, ink)
    text("WILL BRAKE", 921, 795, 463, 95, WHITE, lean=19, weight=3)
    text("WE ARE CHECKING", 1427, 800, 599, 82, WHITE, lean=15, weight=4)
    return atlas.resize((2048, 1024), Image.Resampling.LANCZOS)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    data = io.BytesIO()
    artwork().save(data, format="PNG")
    payload = data.getvalue()
    if args.check:
        if OUTPUT.read_bytes() != payload:
            raise SystemExit("Stale Big Gasser Fauxrari markings")
    else:
        OUTPUT.write_bytes(payload)
    print(OUTPUT.name, hashlib.sha256(payload).hexdigest())
