"""Original two-sided enamel artwork for the toy shells. Nose left, positive Y up."""
import math
from typing import Callable, NamedTuple


def oval(x, y, rx, ry, count=16):
    return [(x + rx * math.cos(i * math.tau / count), y + ry * math.sin(i * math.tau / count))
            for i in range(count)]


def box(x, y, w, h):
    return [(x, y), (x+w, y), (x+w, y+h), (x, y+h)]


def star(x, y, rx, ry, rays=5):
    return [(x + rx * r * math.sin(i * math.pi / rays), y + ry * r * math.cos(i * math.pi / rays))
            for i in range(rays * 2) for r in [0.43 if i % 2 else 1]]


# The artwork spans 103 mm on the bomb and 85 mm on the slimmer rocket.
# Keep the roundels round in side view, including the curvature of each flank.
def field(rocket):
    """Inspection stencil, panel line, service dots and a split 07."""
    ink, accent = ("273447", "bd391c") if rocket else ("eee7bc", "fdc335")
    for x in (11, 87):
        yield ink, box(x, -39, 1.2, 78)
        for y in (-29, -14, 0, 14, 29):
            yield ink, oval(x+4, y, 1.4, 1.8, 8)
    yield accent, [(21, 3), (27, 16), (33, 3)]
    yield accent, box(21, -4, 12, 3)
    yield ink, box(21, -10, 8, 2)
    for side in (-1, 1):
        yield ink, [(49 + side*x, y) for x, y in [(1, 16), (6, 16), (10, 11), (10, -11),
                    (6, -16), (1, -16), (1, -10), (4, -10), (4, 10), (1, 10)]]
    yield ink, box(62, 10, 19, 6)
    yield ink, [(74, 8), (81, 8), (71, -16), (64, -16)]
    yield ink, box(38, -24, 25, 2)
    yield accent, box(65, -24, 8, 2)


def classic(rocket):
    """Winged star and a chequered speed band on a cream ground."""
    red, navy, cream = "d02731", "14346b", "fff0c8"
    for side in (-1, 1):
        for y, length, color in [(7, 33, red), (-2, 30, navy), (-11, 27, red)]:
            yield color, [(41 + side*x, z) for x, z in [(0, y), (length-3, y), (length, y+6), (0, y+6)]]
    w, h = (15, 23) if rocket else (20, 25)
    for size, color in [(1.15, navy), (1, cream), (.89, red)]:
        yield color, oval(41, 0, size*w, size*h, 32)
    yield cream, star(41, -1, w*.84, h*.86)
    for i in range(3):
        for j in range(-4, 4):
            if (i+j) % 2:
                yield navy, box(77+i*7, j*10, 7, 10)


def sunset(rocket):
    """Striped setting sun behind a jagged mountain skyline."""
    dusk = "112238"
    for i, color in enumerate(["ff4746", "ff752a", "ffae3a", "ffe18c"]):
        yield color, box(5, -6 + i*4, 90, 2)
    w, h = (22, 32) if rocket else (30, 40)
    yield dusk, oval(45, 0, w+3, h+4, 36)
    yield "ffc143", oval(45, 0, w, h, 36)
    for y, color in [(.45, "ff9b23"), (.20, "ff6b2a"), (-.05, "f63540"), (-.30, "ca1b48")]:
        y1, y2 = y*h, (y+.24)*h
        yield color, [(45 + sign*w*math.sqrt(1-(v/h)**2), v)
                      for sign, v in [(-1, y1), (1, y1), (1, y2), (-1, y2)]]
    for y in (-.4, -.15, .10, .35):
        yield dusk, box(45-w-1, y*h, 2*w+2, 1.6)
    yield dusk, [(8, -24), (27, 1), (34, -7), (51, 17), (65, -3), (73, 6), (89, -22),
                 (83, -34), (61, -41), (33, -42), (11, -35)]
    yield "72e2de", [(15, -18), (27, 1), (34, -7), (51, 17), (65, -3), (73, 6), (81, -9),
                     (73, 0), (63, -9), (52, 7), (54, -3), (49, 2), (34, -14), (27, -5)]
    for x, y, r in [(18, 24, 4), (80, 30, 6), (90, 20, 3)]:
        yield "ffe9ba", star(x, y, r, r*1.4, 4)


def cat(rocket):
    """A mischievous black cat. Slit pupil, twin fangs and three whiskers."""
    gold, ivory, pink, black = "ffb718", "fff5df", "ff498a", "101123"
    yield "7843cc", [(19, 10), (22, 34), (33, 27), (59, 45), (53, 19), (44, 5), (29, 5)]
    yield gold, [(17, 18), (37, 23), (58, 37), (51, 19), (42, 8), (31, 6), (23, 9)]
    yield black, [(30, 22), (34, 26), (38, 16), (34, 6), (30, 13)]
    yield ivory, oval(28, 17, 3, 4, 12)
    yield pink, [(3, 5), (15, 2), (8, -5)]
    yield "ac285d", [(8, -10), (23, -6), (38, -12), (53, -11), (66, -4), (52, -28),
                     (38, -34), (24, -30), (17, -17)]
    yield ivory, [(7, -8), (23, -3), (39, -8), (54, -7), (67, -1), (54, -13),
                  (48, -24), (45, -15), (31, -13), (26, -25), (21, -10)]
    yield pink, oval(41, -26, 7, 4, 12)
    for y in (-17, 0, 17):
        yield ivory, [(68, 9 + y*.36), (94-abs(y)*.25, 10+y), (69, 13+y*.36)]
    yield pink, star(74, 33, 7, 10, 4)


def fallout(rocket):
    """Radiation trefoil between two banks of diagonal hazard stripes."""
    black, lime = "10192a", "ceff17"
    for start in (10, 78):
        for y in range(-36, 36, 18):
            yield black, [(start, y), (start+12, y+8), (start+12, y+17), (start, y+9)]
    w, h = (21, 32) if rocket else (26, 35)
    yield black, oval(50, 0, w, h, 36)
    yield lime, oval(50, 0, w*.89, h*.89, 36)
    yield black, oval(50, 0, w*.15, h*.15)
    for i in range(3):
        angles = [i*math.tau/3 + j*math.pi/30 for j in range(11)]
        yield black, [(50+w*r*math.cos(a), h*r*math.sin(a))
                      for r, arc in [(.78, angles), (.25, reversed(angles))] for a in arc]


def nova(rocket):
    """A folded lightning bolt and a wake of shooting stars."""
    cyan, pink, yellow, white = "22fff2", "ff227e", "ffed48", "ffffff"
    for y, length, color in [(24, 33, pink), (9, 22, cyan), (-16, 30, pink), (-31, 20, cyan)]:
        yield color, [(96, y+5), (96-length, y), (96, y-3)]
    for x, y, size, color in [(21, 22, 11, cyan), (12, -16, 6, pink), (70, -27, 9, white), (77, 11, 7, white)]:
        yield color, star(x, y, size, size*1.3, 4)
    bolt = [(48, 37), (79, 37), (51, 7), (67, 7), (21, -39), (38, -7), (21, -7)]
    yield pink, [(x+4, y-5) for x, y in bolt]
    yield yellow, bolt
    yield white, [(48, 37), (61, 37), (30, -3), (21, -7)]


class Finish(NamedTuple):
    art: Callable
    bomb: str
    rocket: str
    cap: str
    fins: str
    band: str
    trim: str
    edge: str
    roughness: float
    metallic: float
    lettering: bool = False


FINISHES = {
    "field": Finish(field, "5b6444", "d5d9cc", "414b51", "414b51", "efb732", "b9bcac", "252f30", .68, .16,
                    lettering=True),
    "classic": Finish(classic, "fff0c8", "fff0c8", "d02731", "d02731", "14346b", "fff0c8", "8d1c29", .30, .12),
    "sunset": Finish(sunset, "112238", "112238", "eb5420", "187887", "ff951c", "72e2de", "0b1421", .32, .35),
    "cat": Finish(cat, "101123", "101123", "16162a", "7941d2", "ff498a", "ffb718", "292241", .27, .05),
    "fallout": Finish(fallout, "ceff17", "ceff17", "10192a", "10192a", "29e86b", "ceff17", "192f38", .40, .10),
    "nova": Finish(nova, "6722c6", "4d1cb2", "ff227e", "ff227e", "22fff2", "ffed48", "2f166f", .29, .12),
}
