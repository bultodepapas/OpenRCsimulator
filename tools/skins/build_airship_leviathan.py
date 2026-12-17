"""BL-09: Lucid Leviathan. Original vector art for the Histórico blimp."""
from __future__ import annotations

import argparse
import hashlib
import io
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from build_airship_open_horizon import DETAIL_MAPS, GLB, OUT, bake_material

INK = "#100827"
PINK = "#ff237d"
SUN = "#ffbb31"
MINT = "#56ffce"
CREAM = "#fff6bb"
VIOLET = "#7925ed"
SEA = "#097896"
SKY = "#291261"
W, H = 5000, 1536


def disc(draw, x, y, r, color):
    draw.ellipse((x-r, y-r, x+r, y+r), fill=color)


def sparkle(draw, x, y, size, color):
    draw.polygon([(x + size * dx, y + size * dy) for dx, dy in
                  [(0, -1.5), (.16, -.2), (1, 0), (.16, .2), (0, 1.5), (-.16, .2), (-1, 0), (-.16, -.2)]], color)


def current(draw, top):
    # Two streams diverge around the eye and cross behind the liquid planet.
    def point(x, lane):
        phase = x / 351 + 0.26 * math.sin(x/189)
        y = 728 + 188 * math.sin(phase) + 83 * math.cos(x/151)
        gap = 430 * math.exp(-((x-1530)/850)**2) + 98
        y += (-gap if top else gap) + lane * (39 + 23 * math.cos(phase + 1.6))
        return x, y

    colors = [INK, VIOLET, PINK, "#ff6134", SUN, INK, MINT, SEA, SKY, INK]
    if top:
        colors.reverse()
    for i, color in enumerate(colors):
        path = [point(x, i-5) for x in range(0, W+1, 5)]
        path += [point(x, i-4) for x in range(W, -1, -5)]
        draw.polygon(path, color)
    # Checkerboard in perspective, dissolving into the distant horizon.
    for i in range(92):
        a, b = W*i/92, W*(i+1)/92
        for j in range(2):
            lane = 3 + j
            draw.polygon([point(a, lane), point(b, lane), point(b, lane+1), point(a, lane+1)],
                         CREAM if (i+j) % 2 else INK)


def planet(draw, x, y):
    # Half of each orbit goes behind the planet and the other half cuts across it.
    def rings(start):
        for scale, color, width in [(1, INK, 68), (1, MINT, 38), (1.12, SUN, 9), (.86, PINK, 13)]:
            points = []
            for radius in (scale + width/490, scale - width/490):
                arc = []
                for t in np.linspace(start, start+math.pi, 180):
                    dx = radius * 485 * math.cos(t)
                    arc.append((x + dx, y + radius*90*math.sin(t) - dx*.35))
                points = arc + points[::-1]
            draw.polygon(points, color)

    rings(math.pi)
    for dx, length, width, color in [(-153, 379, 34, PINK), (-70, 471, 23, SUN),
                                      (15, 328, 42, VIOLET), (111, 422, 15, MINT)]:
        draw.line((x+dx, y+90, x+dx, y+length), color, width)
        disc(draw, x+dx, y+length, width/2, color)
        disc(draw, x+dx, y+length+49, width*.38, color)
    for r, c in [(251, INK), (236, SUN), (225, PINK)]:
        disc(draw, x, y, r, c)
    palette = [SUN, "#ff6735", PINK, "#cd159c", VIOLET, SKY]
    for dy in range(-225, 226):
        span = math.sqrt(225**2 - dy**2)
        color = palette[min((dy+225)//75, 5)]
        draw.line((x-span, y+dy, x+span, y+dy), color)
    rings(0)
    sparkle(draw, x-96, y-102, 48, CREAM)


def portal(draw, x, y):
    # The lashes become gold-tipped solar rays.
    for i in range(48):
        a = math.tau * i / 48
        outer = 1.28 if i % 2 else 1.53
        def ray(angle, scale):
            return x + 541*math.cos(angle)*scale, y + 379*math.sin(angle)*scale
        draw.polygon([ray(a-.073, .83), ray(a, outer), ray(a+.073, .83)], SUN if i % 2 else PINK)
        disc(draw, *ray(a, outer), 10 if i % 2 else 16, CREAM)
    for width, height, color in [(808, 448, INK), (749, 419, PINK), (702, 390, INK), (650, 352, CREAM)]:
        draw.polygon([(x+width*t, y+sign*height*(1-t*t)) for sign in (-1, 1)
                      for t in np.linspace(-sign, sign, 161)], color)
    for r, color in [(349, INK), (324, MINT), (291, SEA)]:
        disc(draw, x, y, r, color)
    for i in range(96):
        a = math.tau*i/96
        def polar(angle, radius):
            return x+radius*math.cos(angle), y+radius*math.sin(angle)
        draw.polygon([polar(a, 211), polar(a+.21, 313), polar(a+.24, 299)],
                     [MINT, "#08b4c3", CREAM, SEA][i % 4])
    for r, color in [(230, INK), (213, SUN), (201, INK)]:
        disc(draw, x, y, r, color)
    # A tiny sunset behind the arch. The staircase spills out through the lower lid.
    for r, color in [(103, CREAM), (91, PINK)]:
        draw.rounded_rectangle((x-r, y-r-42, x+r, y+65), radius=r, fill=color)
        draw.rectangle((x-r, y-42, x+r, y+65), color)
    disc(draw, x, y-35, 54, SUN)
    for i in range(5):
        draw.rectangle((x-90, y+7+i*11, x+90, y+10+i*12), SKY)
    sparkle(draw, x+127, y-97, 30, CREAM)
    for i in range(12):
        yy = y+57+13*i+2*i*i
        left = x-72-i*9
        draw.rectangle((left-6, yy, 2*x-left+6, yy+18+4*i), INK)
        draw.rectangle((left, yy+4, 2*x-left, yy+10+i), MINT if i % 2 else CREAM)
        draw.line((left, yy+11+i, 2*x-left, yy+11+i), VIOLET, 4+i)


def envelope():
    side = Image.new("RGB", (W, H), INK)
    draw = ImageDraw.Draw(side)
    rng = random.Random(715)
    for _ in range(850):
        x, y = rng.randrange(W), rng.randrange(30, H-30)
        disc(draw, x, y, rng.choice([2, 3, 5, 7]), rng.choice([SEA, VIOLET, PINK, CREAM]))
    for top in [False, True]:
        current(draw, top)
    for x, y, r in [(495, 565, 76), (595, 969, 43), (2590, 475, 91),
                    (3740, 947, 102), (3970, 463, 51), (2840, 1082, 49)]:
        disc(draw, x, y, r+11, INK)
        disc(draw, x, y, r, MINT)
        disc(draw, x+r*.35, y-r*.18, r*.86, INK)
        sparkle(draw, x+r*.54, y-r*.26, .38*r, SUN)
    planet(draw, 3125, 606)
    portal(draw, 1380, 727)
    for x, y, size in [(350, 936, 37), (671, 439, 43), (2350, 699, 79),
                       (2790, 297, 44), (3615, 691, 48), (4160, 794, 86)]:
        sparkle(draw, x, y, size+24, INK)
        sparkle(draw, x, y, size, CREAM)
    # A lunar calendar straddles the top seam. A second eclipse looks down
    # from the belly, behind the gondola. Mirroring closes each half-disc.
    for phase in range(-3, 4):
        cx = 3010 + phase*258
        disc(draw, cx, 0, 104, VIOLET)
        disc(draw, cx, 0, 95, INK)
        disc(draw, cx, 0, 82, SUN if phase == 0 else MINT)
        if phase:
            offset = math.copysign(171 - abs(phase)*43, phase)
            disc(draw, cx+offset, 0, 82, INK)
    for r, color in [(291, INK), (268, PINK), (242, INK), (203, SUN),
                     (179, VIOLET), (151, INK), (116, MINT), (89, INK)]:
        draw.ellipse((3010-1.62*r, H-r, 3010+1.62*r, H+r), color)
    sparkle(draw, 3010, H, 53, CREAM)
    # Concentric collars hide the pinched polar tips and close the two flanks.
    for edge, sign in [(0, 1), (W, -1)]:
        for i, color in enumerate([INK, MINT, INK, SUN, PINK, VIOLET, INK]):
            points = [(edge + sign*(275-i*39 + 29*math.cos(y*math.tau*6/H)), y) for y in range(0, H+1, 2)]
            draw.polygon([(edge, 0)] + points + [(edge, H)], color)
    # Histórico UVs: U is longitudinal distance / 5 m. V covers one turn
    # from the crown at 0.047 to 1, with a small repeated strip above it.
    flank = side.resize((4096, 976), Image.Resampling.LANCZOS)
    atlas = Image.new("RGB", (4096, 2048))
    atlas.paste(flank, (0, 96))
    atlas.paste(flank.transpose(Image.Transpose.FLIP_TOP_BOTTOM), (0, 1072))
    atlas.paste(atlas.crop((0, 1952, 4096, 2048)), (0, 0))
    return atlas


def fin(pos, _normal, _labels):
    # Peacock eyespots. Use radial distance so all three planes share the design.
    z = pos[..., 2]
    h = np.hypot(pos[..., 0], pos[..., 1])
    r = np.hypot((z-1.82)*.81, h-.485)
    color = np.zeros_like(pos)
    for radius, rgb in [(5, (37, 12, 86)), (.29, (237, 26, 135)), (.251, (255, 179, 41)),
                        (.224, (20, 5, 50)), (.17, (11, 181, 198)), (.116, (55, 248, 192)),
                        (.093, (19, 6, 44)), (.058, (255, 180, 44))]:
        color[r < radius] = rgb
    color[abs(z-1.82)*.53 + abs(h-.485) < .032] = (18, 4, 45)
    return color


def maps():
    if hashlib.sha256(GLB.read_bytes()).hexdigest() != "525d17e8af1f311b49a065446b439fcc1bc1f475ae21f84cd453afa10f6de4e0":
        raise ValueError("Recheck the Histórico envelope seam and fin projection")
    yield "envelope", envelope()
    for name, (material, size) in DETAIL_MAPS.items():
        if name.startswith("fin_"):
            yield name, bake_material(material, size, fin, None)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, default=OUT)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for name, image in maps():
        path = args.output_dir / f"lucid_leviathan_{name}.png"
        buffer = io.BytesIO()
        image.save(buffer, format="PNG")
        data = buffer.getvalue()
        if args.check:
            if not path.is_file() or path.read_bytes() != data:
                raise SystemExit("Stale Lucid Leviathan texture: " + str(path))
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
        print(path.name, hashlib.sha256(data).hexdigest())


if __name__ == "__main__":
    main()
