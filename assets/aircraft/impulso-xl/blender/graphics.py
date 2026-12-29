"""Draw original registration, bolt and check patterns in assembly coordinates."""
import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

RED = "#e20c32ee"
HOT = "#ff3b25fa"
INK = "#071633ff"
BLUE = "#12388bea"
ICE = "#00cfd8ff"
WHITE = "#fffaf0ff"
GOLD = "#ffbc25ff"
FONT = Path("/usr/share/fonts/opentype/inter")


class Sheet:
    def __init__(self, w, h, base, scale=3):
        self.s = scale
        self.art = Image.new("RGBA", (w*scale, h*scale), base)
        self.pen = ImageDraw.Draw(self.art)

    def path(self, c, *points):
        self.pen.polygon([(round(x*self.s), round(y*self.s)) for x, y in points], fill=c)

    def label(self, x, y, size, text, color, border=0, italic=True):
        face = "InterDisplay-BlackItalic.otf" if italic else "Inter-Bold.otf"
        self.pen.text((x*self.s, y*self.s), text, fill=color, anchor="mm",
                      font=ImageFont.truetype(str(FONT / face), round(size*self.s)),
                      stroke_width=round(border*self.s), stroke_fill=INK)

    def save(self, dest, name):
        self.art.save(dest / (name + ".png"))


def wing(dest):
    # Y range 270..830. Both sides read from behind the aircraft.
    sheet = Sheet(1520, 560, RED, 2)
    for side in (-1, 1):
        def bolt(c, *p):
            sheet.path(c, *((760+side*x, y) for x, y in p))
        bolt(INK, (80, 0), (770, 0), (770, 440), (527, 471), (559, 404), (0, 56))
        bolt(BLUE, (275, 0), (760, 0), (760, 284), (638, 231), (739, 317),
             (534, 213), (585, 272))
        bolt(ICE, (397, 0), (770, 0), (770, 45), (535, 45))
        bolt(WHITE, (80, 0), (341, 0), (480, 123), (449, 73), (730, 262),
             (501, 157), (553, 232), (302, 92), (352, 160))
        bolt(WHITE, (0, 0), (235, 43), (382, 219), (357, 148), (623, 414),
             (480, 348), (498, 392), (288, 218), (312, 292), (0, 41))
        bolt(ICE, (218, 100), (354, 221), (342, 188), (526, 349), (367, 248),
             (393, 302))
        bolt(HOT, (0, 76), (247, 262), (222, 228), (399, 399), (215, 293),
             (251, 349), (0, 147))
        bolt(WHITE, (0, 114), (185, 256), (164, 211), (384, 410), (217, 301),
             (251, 358))
        bolt(GOLD, (0, 181), (277, 425), (0, 206))
        bolt(INK, (0, 535), (507, 446), (531, 444), (749, 401), (766, 452), (0, 600))
        bolt(ICE, (82, 527), (740, 398), (745, 402), (82, 533))
        for j in range(3):
            t = 572 + j*21
            bolt(WHITE, (t, 46), (t+13, 46), (t+38, 76), (t+24, 76))
        x = 760 + 344*side
        sheet.label(x, 258, 75, "IMPULSO", WHITE, 5)
        sheet.label(x, 260, 75, "IMPULSO", WHITE, 2.2)
        sheet.label(x, 307, 15, "O P E N R C     /     X L     •     1 5 0 0", WHITE, 2, False)
        sheet.label(760+side*598, 285, 48, "03", WHITE, 2)
    sheet.save(dest, "upper")
    lower = Sheet(1520, 560, "#ff1331bd", 2)
    for i in range(-4, 4):
        for j in range(3):
            x, y = 760+186*i, j*172
            if (i + j + int(i < 0)) % 2:
                lower.path(WHITE, (x, y), (x+186, y), (x+186, y+172), (x, y+172))
        x = 760+186*i
        lower.path(INK, (x, 0), (x+186, 0), (x+186, 54), (x, 54))
    lower.save(dest, "checks")


def side_print(dest):
    # Y along sheet, Z = 260 - v. Readable lettering on both flanks.
    for sign, name in ((1, "port"), (-1, "starboard")):
        s = Sheet(1600, 400, RED)
        def p(c, *pts):
            s.path(c, *((x if sign > 0 else 1600-x, y) for x, y in pts))
        p(INK, (0, 400), (0, 287), (661, 260), (738, 225), (686, 269),
          (1174, 218), (1140, 196), (1600, 100), (1600, 400))
        p(BLUE, (0, 400), (0, 377), (927, 329), (917, 344), (1600, 280), (1600, 400))
        p(WHITE, (60, 298), (862, 226), (827, 190), (1315, 162), (1193, 121),
          (1600, 68), (1600, 105), (1335, 135), (1404, 165), (934, 218), (965, 244))
        p(ICE, (610, 304), (949, 256), (844, 258), (1440, 176), (1059, 254),
          (1118, 249), (895, 283))
        p(HOT, (620, 225), (901, 162), (884, 186), (1230, 133), (855, 209),
          (870, 189))
        # Translucent red window follows the aft lights below the lettering.
        p("#ff2133b8", (715, 335), (862, 299), (1002, 297), (1030, 318),
          (1073, 318), (1095, 292), (1297, 285), (1212, 312), (780, 336))
        p(HOT, (774, 323), (860, 297), (1002, 295), (1006, 299), (859, 301))
        p(GOLD, (420, 355), (905, 329), (815, 339), (1310, 322), (665, 362))
        p(ICE, (1260, 0), (1600, 0), (1600, 41), (1260, 41))
        p(INK, (1220, 54), (1600, 54), (1600, 21), (1220, 21))
        p(WHITE, (1175, 205), (1268, 147), (1204, 165), (1281, 80), (1311, 81),
          (1268, 127), (1317, 117))
        def at(x):
            return x if sign > 0 else 1600-x
        s.label(at(941), 276, 39, "IMPULSO", WHITE, 2)
        s.label(at(1056 if sign > 0 else 826), 276, 37, "XL", ICE, 2)
        s.label(at(1395), 94, 61, "03", WHITE, 3)
        s.label(at(1426), 245, 21, "OPENRC", WHITE)
        s.label(at(1426), 265, 10, "A E R O B A T I C S", WHITE, 0, False)
        s.label(at(466), 213, 14, "ELECTRIC   •   6S", WHITE)
        s.save(dest, name)


def tail(dest):
    s = Sheet(720, 360, RED)
    for sign in (-1, 1):
        def p(c, *pts):
            s.path(c, *((360+sign*x, y) for x, y in pts))
        p(INK, (20, 0), (370, 0), (370, 320), (194, 182))
        p(BLUE, (81, 0), (370, 0), (370, 195), (244, 114), (256, 152))
        p(WHITE, (0, 18), (115, 15), (231, 153), (211, 80), (370, 263),
          (284, 305), (252, 194), (257, 232))
        p(ICE, (118, 13), (323, 67), (335, 92))
        p(WHITE, (10, 99), (124, 214), (100, 163), (235, 291), (98, 230), (115, 258))
        p(HOT, (71, 315), (101, 315), (305, 276), (124, 345))
    s.save(dest, "tail")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", type=Path)
    out = parser.parse_args().directory
    out.mkdir(exist_ok=True, parents=True)
    wing(out)
    side_print(out)
    tail(out)
    import avionics
    avionics.artwork(Sheet, out)
