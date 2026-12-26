"""Original Silver Mustang markings for the Big Gasser. No external artwork or fonts.

Use the pinned visual venv, then repeat with --check. Atlas coordinates are in
silver_mustang.gdshader. Reference photos (visual study only):
https://shortfinals.org/2009/01/22/invasion-stripes/
https://www.aerialvisuals.ca/AirframeDossier.php?Serial=33982
https://eickelit.com/es/pastas-de-pulir/juegos-de-pasta-de-pulir/juegos-pasta-para-pulir-aluminio.html
"""
import argparse
import hashlib
import io
import math
from pathlib import Path

from PIL import Image, ImageDraw

OUTPUT = Path(__file__).resolve().parents[2] / "app/assets/vehicle-paints/big-gasser-123/markings.png"
NAVY, WHITE, GOLD, INK = "#10264b", "#fffdf4", "#ffc33e", "#161d25"
SCALE = 4


def artwork():
    image = Image.new("RGBA", (1024 * SCALE, 640 * SCALE))
    draw = ImageDraw.Draw(image)

    def coords(points):
        return [(round(x * SCALE), round(y * SCALE)) for x, y in points]

    def circle(x, y, r, colour):
        draw.ellipse(coords([(x-r, y-r), (x+r, y+r)]), fill=colour)

    def stroke(points, colour, width):
        draw.line(coords(points), fill=colour, width=width * SCALE, joint="curve")

    def block(points, colour, width):
        """Square ends and mitred corners, as cut from a painter's stencil."""
        half = width / 2
        sides = []
        for (ax, ay), (bx, by) in zip(points, points[1:]):
            length = math.hypot(bx-ax, by-ay)
            sides.append(((bx-ax)/length, (by-ay)/length))
        for i, (dx, dy) in enumerate(sides):
            (ax, ay), (bx, by) = points[i], points[i+1]
            back, front = half * (i == 0), half * (i == len(sides)-1)
            ax, ay, bx, by = ax-dx*back, ay-dy*back, bx+dx*front, by+dy*front
            nx, ny = -dy*half, dx*half
            draw.polygon(coords([(ax+nx, ay+ny), (bx+nx, by+ny), (bx-nx, by-ny), (ax-nx, ay-ny)]), fill=colour)
        for (x, y), (ax, ay), (bx, by) in zip(points[1:], sides, sides[1:]):
            turn = ax*by - ay*bx
            if abs(turn) < 1e-6:
                continue
            out = -half if turn > 0 else half
            reach = out * math.tan(math.atan2(abs(turn), ax*bx + ay*by) / 2) * (1 if turn < 0 else -1)
            corner = (x - ay*out + ax*reach, y + ax*out + ay*reach)
            wedge = [(x, y), (x - ay*out, y + ax*out)]
            wedge += [corner] if abs(reach) < 1.3*half else []
            draw.polygon(coords(wedge + [(x - by*out, y + bx*out)]), fill=colour)

    # WWII star and bars. Leave a gutter for mip filtering around each mark.
    for half, extent, colour in [(40, 240, NAVY), (27, 227, WHITE)]:
        draw.rectangle(coords([(256-extent, 128-half), (256+extent, 128+half)]), fill=colour)
    circle(256, 128, 120, NAVY)
    angles = [i * 4 * math.pi / 5 for i in range(5)]
    star = [(256 + 106 * math.sin(a), 128 - 106 * math.cos(a)) for a in angles]
    for i in range(5):
        draw.polygon(coords([(256, 128), star[i-1], star[i]]), fill=WHITE)

    # Chamfered squadron letters and numerals, drawn on a 4 by 6 grid.
    glyphs = {
        "B": ["0006", "003041423303", "3344453606"],
        "G": ["41301001051636454323"],
        "1": ["112026", "0636"],
        "2": ["0110304142330646"],
        "3": ["003041423313", "3344453606"],
        "N": ["06004640"], "O": ["103041453616050110"],
        "S": ["413010010213334445361605"], "T": ["0040", "2026"],
        "E": ["40000646", "0333"], "P": ["06003041423303"],
        "4": ["300444", "3036"],
    }
    def stencil(word, x, y, unit, weight):
        for char in word:
            for path in glyphs.get(char, []):
                points = [(x + int(u)*unit, y + int(v)*unit) for u, v in zip(path[::2], path[1::2])]
                block(points, INK, weight)
            x += 6*unit

    stencil("BG", 540, 66, 20, 21)
    stencil("123", 666, 283, 20, 21)
    stencil("NO STEP", 666, 450, 8, 9)
    # Fin number in the Army style: contract year 1944, its first digit dropped.
    stencil("413123", 32, 536, 13, 13)

    # A wind-swept horse in profile, looking towards the propeller.
    circle(896, 128, 119, NAVY)
    circle(896, 128, 111, GOLD)
    circle(896, 128, 103, NAVY)
    horse = [(806,149),(842,101),(850,80),(863,74),(863,45),(879,63),
             (886,45),(893,65),(915,67),(971,96),(931,88),(986,125),
             (940,111),(985,160),(943,135),(968,182),(933,159),(947,200),
             (911,172),(916,200),(891,213),(863,214),(889,171),(891,132),
             (871,148),(849,149),(830,170),(817,169)]
    draw.polygon(coords(horse), fill=WHITE)
    draw.polygon(coords([(851,103),(869,96),(857,107)]), fill=NAVY)
    circle(820, 149, 4, NAVY)
    draw.polygon(coords([(899,89),(928,124),(937,157),(917,119)]), fill=NAVY)

    # Hand-lettered nose signature. Each run is a sequence of cubic Bezier curves.
    runs = [
        [(25,111),(67,73),(77,58),(92,43),(74,94),(51,153),(33,192),
         (74,134),(115,87),(146,43),(127,94),(107,140),(91,185),
         (131,129),(172,78),(203,46),(171,109),(104,239),(177,157)],
        [(199,108),(141,214),(194,174),(236,105),(185,211),(236,165),(263,135),
         (295,98),(282,90),(271,115),(264,136),(290,163),(255,177),
         (224,190),(290,158),(323,124)],
        [(350,56),(286,176),(286,205),(358,139)], [(299,102),(325,99),(360,93),(386,91)],
        [(404,116),(407,68),(316,147),(347,166),(369,178),(405,113),(413,101),
         (360,202),(418,148),(452,98),(444,116),(433,141),(421,161),
         (512,48),(481,114),(463,144),(442,190),(481,154),(503,119)],
        [(553,105),(544,65),(464,149),(503,154),(523,158),(559,97),(562,90),
         (539,140),(493,244),(462,222),(427,197),(568,157),(605,100)],
    ]
    for path in runs:
        curve = []
        for i in range(0, len(path)-1, 3):
            for j in range(25):
                t = j / 24
                weights = ((1-t)**3, 3*t*(1-t)**2, 3*t*t*(1-t), t**3)
                x, y = (sum(a*b for a, b in zip(axis, weights)) for axis in zip(*path[i:i+4]))
                curve.append((x, 256+y))
        stroke(curve, WHITE, 15)
    draw.polygon(coords([(33,479),(108,458),(468,433),(125,474)]), fill=GOLD)
    return image.resize((1024, 640), Image.Resampling.LANCZOS)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    data = io.BytesIO()
    artwork().save(data, format="PNG")
    payload = data.getvalue()
    if args.check:
        if OUTPUT.read_bytes() != payload:
            raise SystemExit("Stale Big Gasser markings")
    else:
        OUTPUT.write_bytes(payload)
    print(OUTPUT.name, hashlib.sha256(payload).hexdigest())
