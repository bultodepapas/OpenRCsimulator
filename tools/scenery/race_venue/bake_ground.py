"""Bake the club race ground's textures from its course and layout data.

    python3 tools/scenery/race_venue/bake_ground.py [--out app/assets/scenery/race_venue]

Reads app/data/race/venue.json and the course it names, and writes:
  ground-mask.png    RGB = mown racing line, worn soil, chalk paint
  gate-light.png     light from the calm gates' LED edges on the ground (square-root encoded, sRGB-style colour)
  fixture-light.png  light from the masts, start arch and lit pylons (same encoding)
  course-map.png     the timing screen's course map
  arch-banner.png    the start arch's banner
  bake.json          region, source hashes; tests/test_race_venue.py fails when the data has moved on

Original OpenRC artwork (MIT); lettering uses the bundled Noto Sans CJK (OFL). Needs numpy, scipy and Pillow.
The racing line is the curve of RaceVenue.racing_line() in app/scenery/race_venue.gd.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import distance_transform_edt, gaussian_filter

ROOT = Path(__file__).resolve().parents[3]
VENUE = ROOT / "app/data/race/venue.json"
FONT = ROOT / "app/assets/fonts/NotoSansCJKsc-Regular.otf"
# North and east extent of the ground overlay (m).
REGION = (22.0, 84.0, 26.0, 92.0)
MASK_PX, LIGHT_PX = 1536, 512
MAGENTA, BLUE = (0.93, 0.16, 0.52), (0.16, 0.36, 0.98)
LED_WHITE = (0.75, 0.92, 1.0)


def normal(heading):
    return math.cos(math.radians(heading)), math.sin(math.radians(heading))


def racing_line(gates, steps):
    points = []
    for i, a in enumerate(gates):
        b = gates[(i + 1) % len(gates)]
        na, nb = normal(a["heading_deg"]), normal(b["heading_deg"])
        span = math.hypot(b["north_m"] - a["north_m"], b["east_m"] - a["east_m"]) * 0.9
        for k in range(steps):
            t = k / steps
            h0, h1, h2, h3 = 2 * t**3 - 3 * t**2 + 1, t**3 - 2 * t**2 + t, 3 * t**2 - 2 * t**3, t**3 - t**2
            points.append((h0 * a["north_m"] + h1 * na[0] * span + h2 * b["north_m"] + h3 * nb[0] * span,
                           h0 * a["east_m"] + h1 * na[1] * span + h2 * b["east_m"] + h3 * nb[1] * span))
    return points


class Plan:
    """A north-up raster of the region."""

    def __init__(self, size):
        self.size = size
        self.north, self.east = np.meshgrid(
            REGION[1] - (np.arange(size) + 0.5) / size * (REGION[1] - REGION[0]),
            REGION[2] + (np.arange(size) + 0.5) / size * (REGION[3] - REGION[2]), indexing="ij")
        self.per_m = size / (REGION[3] - REGION[2])

    def px(self, north, east):
        return ((east - REGION[2]) / (REGION[3] - REGION[2]) * self.size, (REGION[1] - north) / (REGION[1] - REGION[0]) * self.size)

    def distance(self, points, closed=False):
        """Distance in metres from every pixel to a polyline."""
        image = Image.new("L", (self.size, self.size))
        path = [self.px(*p) for p in points]
        ImageDraw.Draw(image).line(path + path[:1] if closed else path, fill=255, width=1)
        step = ((REGION[1] - REGION[0]) / self.size, (REGION[3] - REGION[2]) / self.size)
        return distance_transform_edt(np.asarray(image) == 0, sampling=step)


def noise(size, metres, per_m, seed):
    rng = np.random.default_rng(seed)
    field = gaussian_filter(rng.standard_normal((size, size)), metres * per_m, mode="wrap")
    return field / field.std()


def ramp(value, full, zero):
    return np.clip((zero - value) / (zero - full), 0, 1)


def bake_mask(gates, venue, pad):
    plan = Plan(MASK_PX)
    rough = 0.10 * noise(MASK_PX, 0.12, plan.per_m, 1) + 0.16 * noise(MASK_PX, 0.55, plan.per_m, 2)
    line = plan.distance(racing_line(gates, 24), True)
    mown = ramp(line + 0.6 * rough, 1.55, 1.85)
    dirt = 0.30 * ramp(line + 1.6 * rough, 0.10, 0.75)  # prop wash scours the middle of the line
    for g in gates:
        n = normal(g["heading_deg"])
        dn, de = plan.north - g["north_m"], plan.east - g["east_m"]
        along, across = n[0] * dn + n[1] * de, -n[1] * dn + n[0] * de
        low = g["center_height_m"] - g["height_m"] / 2
        wear = 0.95 if low < 0.9 else 0.45
        dirt = np.maximum(dirt, wear * ramp(np.hypot(along / 1.25, across / (0.5 * g["width_m"] + 0.5)) + 0.7 * rough, 0.35, 1.05))
        for side in (-1, 1):  # crews stand on the posts' feet
            foot = np.hypot(along, across - side * (g["width_m"] / 2 + 0.1))
            dirt = np.maximum(dirt, 0.7 * ramp(foot + 0.8 * rough, 0.25, 0.75))
    launch = np.maximum(np.abs(plan.north - pad["north_m"]) / 3.6, np.abs(plan.east - pad["east_m"] - 0.6) / 2.6)
    dirt = np.maximum(dirt, 0.85 * ramp(launch + 0.45 * rough, 0.65, 1.05))
    mown = np.maximum(mown, ramp(launch + 0.2 * rough, 1.25, 1.45))
    trail = plan.distance(venue["trail"])
    dirt = np.maximum(dirt, 0.8 * ramp(trail + 1.3 * rough, 0.30, 0.80))
    mown = np.maximum(mown, ramp(trail + 0.4 * rough, 0.9, 1.2))
    for p in venue["props"]:
        reach = {"race_tent": 2.0, "pilot_row": 2.0, "course_board": 1.7, "power_set": 1.3, "light_mast": 1.1,
                 "start_arch": 0.0, "turn_pylon_a": 0.9, "turn_pylon_b": 0.9, "launch_block": 0.7}.get(p["kind"], 0.35)
        if reach > 0:
            d = np.hypot(plan.north - p["north_m"], plan.east - p["east_m"])
            dirt = np.maximum(dirt, 0.75 * ramp(d + 0.9 * rough, reach * 0.6, reach * 1.15))
            mown = np.maximum(mown, ramp(d + 0.4 * rough, reach + 0.5, reach + 0.9))

    chalk = Image.new("L", (MASK_PX * 2, MASK_PX * 2))
    draw = ImageDraw.Draw(chalk)
    big = Plan(8)
    big.size = MASK_PX * 2

    def stroke(points, width):
        draw.line([big.px(*p) for p in points], fill=255, width=max(1, round(width * big.size / (REGION[3] - REGION[2]))))
    finish = gates[-1]
    for i, g in enumerate(gates):
        n = normal(g["heading_deg"])
        at = lambda a, c: (g["north_m"] + n[0] * a - n[1] * c, g["east_m"] + n[1] * a + n[0] * c)
        if g is finish:
            for row in range(3):
                for col in range(12):
                    if (row + col) % 2 == 0:
                        a, c = -0.6 + 0.4 * row, -2.4 + 0.4 * col
                        draw.polygon([big.px(*at(*v)) for v in ((a, c), (a + 0.4, c), (a + 0.4, c + 0.4), (a, c + 0.4))], fill=255)
            continue
        for apex in (-3.4, -2.6):  # two chevrons point into the gate
            stroke([at(apex - 0.55, -0.7), at(apex, 0), at(apex - 0.55, 0.7)], 0.13)
        # The gate number, read by a pilot approaching the gate.
        text = str(i + 1)
        tile = Image.new("L", (220, 160))
        ImageDraw.Draw(tile).text((110, 80), text, font=ImageFont.truetype(str(FONT), 130), fill=255, anchor="mm", stroke_width=5, stroke_fill=255)
        scale = 1.15 * big.size / (REGION[3] - REGION[2]) / 100
        tile = tile.resize((round(220 * scale), round(160 * scale))).rotate(-g["heading_deg"], expand=True, resample=Image.BICUBIC)
        x, y = big.px(*at(-4.9, 0))
        chalk.paste(Image.new("L", tile.size, 255), (round(x - tile.width / 2), round(y - tile.height / 2)), tile)
    n0, e0 = pad["north_m"], pad["east_m"]
    stroke([(n0 - 3.2, e0 - 1.6), (n0 + 3.2, e0 - 1.6), (n0 + 3.2, e0 + 1.6), (n0 - 3.2, e0 + 1.6), (n0 - 3.2, e0 - 1.6)], 0.09)
    for k in (-1.15, 1.15):
        stroke([(n0 + k, e0 - 1.6), (n0 + k, e0 + 1.6)], 0.09)
    paint = np.asarray(chalk.resize((MASK_PX, MASK_PX), Image.BOX), dtype=float) / 255
    paint *= np.clip(0.80 + 0.28 * noise(MASK_PX, 0.05, plan.per_m, 5) + 0.14 * noise(MASK_PX, 0.4, plan.per_m, 6) - 0.45 * dirt * (line < 1), 0.10, 1)
    # Everything ends inside the overlay's border.
    border = np.minimum.reduce([plan.north - REGION[0], REGION[1] - plan.north, plan.east - REGION[2], REGION[3] - plan.east])
    fade = np.clip(border / 1.5, 0, 1)
    return np.stack([mown * fade, np.clip(dirt, 0, 1) * fade, paint * fade], -1)


def bake_light(gates, venue):
    plan = Plan(LIGHT_PX)

    def points(samples, colour):
        """Small Lambertian emitters: irradiance on the ground from [north, east, height] samples."""
        total = np.zeros(plan.north.shape)
        for n, e, h in samples:
            r2 = (plan.north - n) ** 2 + (plan.east - e) ** 2 + h * h
            total += h / r2**1.5
        return (total / len(samples))[..., None] * np.array(colour)
    gate_light = np.zeros((LIGHT_PX, LIGHT_PX, 3))
    for i, g in enumerate(gates):
        n, w, h = normal(g["heading_deg"]), g["width_m"] / 2, g["height_m"] / 2
        samples = []
        for s in np.linspace(-1, 1, 9):
            for c, z in ((s * w, h), (s * w, -h), (-w, s * h), (w, s * h)):
                samples.append((g["north_m"] - n[1] * c, g["east_m"] + n[0] * c, max(0.3, g["center_height_m"] + z)))
        gate_light += points(samples, [0.65 * a + 0.35 * b for a, b in zip((MAGENTA, BLUE)[i % 2], LED_WHITE)]) * 1.0
    fixed = np.zeros_like(gate_light)
    for p in venue["props"]:
        n, north, east = normal(p["heading_deg"]), p["north_m"], p["east_m"]
        at = lambda right, fwd: (north + n[0] * fwd - n[1] * right, east + n[1] * fwd + n[0] * right)
        if p["kind"].startswith("turn_pylon"):
            fixed += points([(north, east, z) for z in np.linspace(0.3, 2.3, 6)], MAGENTA if p["kind"][-1] == "a" else BLUE) * 1.1
        elif p["kind"] == "start_arch":
            fixed += points([(*at(s * 3.2, 0), z) for s in (-1, 1) for z in np.linspace(0.5, 4.6, 7)], LED_WHITE) * 1.2
            for side in (-1.9, 1.9):
                for way in (-1, 1):
                    fixed += beam(plan, at(side, 0.33 * way), 5.1, (n[0] * way, n[1] * way), 52, 24, LED_WHITE, 26)
        elif p["kind"] == "race_tent":
            fixed += points([(*at(s, f), 2.0) for s in (-1.2, 0, 1.2) for f in (-1.2, 0, 1.2)], (1.0, 0.86, 0.66)) * 2.2
        elif p["kind"] == "course_board":
            fixed += points([(*at(s, 0.8), 1.9) for s in (-1, 0, 1)], (0.35, 0.65, 1.0)) * 1.0
        elif p["kind"] == "light_mast":
            for k in range(4):
                turn = math.radians(p["heading_deg"] + 9 * (k - 1.5) * 1.6)
                fixed += beam(plan, at(-0.66 + 0.44 * k, 0.1), 6.5, (math.cos(turn), math.sin(turn)), 36, 30, (1.0, 0.90, 0.74), 34)
    return gate_light, fixed


def beam(plan, at, height, direction, down_deg, half_deg, colour, power):
    """A flood head: a smooth lobe `down_deg` below the horizon, scaled by distance and incidence."""
    dn, de = plan.north - at[0], plan.east - at[1]
    r = np.sqrt(dn**2 + de**2 + height**2)
    c = (dn * direction[0] + de * direction[1]) / r * math.cos(math.radians(down_deg)) + height / r * math.sin(math.radians(down_deg))
    angle = np.degrees(np.arccos(np.clip(c, -1, 1)))
    lobe = np.exp(-((angle / half_deg) ** 2) * 1.4)
    return (power * lobe * height / r**3)[..., None] * np.array(colour)


def text(draw, at, value, size, fill, anchor="lm", weight=0):
    draw.text(at, value, font=ImageFont.truetype(str(FONT), size), fill=fill, anchor=anchor, stroke_width=weight, stroke_fill=fill)


def course_map(gates, track):
    w, h = 1024, 576
    image = Image.new("RGB", (w * 2, h * 2), (9, 13, 24))
    d = ImageDraw.Draw(image)
    line = racing_line(gates, 24)
    n0, n1 = min(p[0] for p in line), max(p[0] for p in line)
    e0, e1 = min(p[1] for p in line), max(p[1] for p in line)
    scale = min(1180 / (e1 - e0), 820 / (n1 - n0))
    px = lambda p: (120 + (p[1] - e0) * scale, 1040 - (p[0] - n0) * scale)
    for k in range(0, 2048, 64):
        d.line([(k, 180), (k, 1152)], fill=(15, 22, 38), width=2)
        d.line([(0, 180 + k), (2048, 180 + k)], fill=(15, 22, 38), width=2)
    path = [px(p) for p in line]
    for width, colour in ((34, (20, 48, 92)), (16, (60, 170, 255)), (5, (225, 245, 255))):
        d.line(path + path[:2], fill=colour, width=width, joint="curve")
    for i, g in enumerate(gates):
        c, n = px((g["north_m"], g["east_m"])), normal(g["heading_deg"])
        colour = (255, 214, 60) if i == len(gates) - 1 else ((240, 60, 140), (70, 120, 255))[i % 2]
        reach = g["width_m"] / 2 * scale
        d.line([(c[0] - n[0] * reach, c[1] - n[1] * reach), (c[0] + n[0] * reach, c[1] + n[1] * reach)], fill=colour, width=16)
        label = (c[0] - n[1] * 52, c[1] + n[0] * 52)
        text(d, label, "S/F" if i == len(gates) - 1 else str(i + 1), 44, (255, 255, 255), "mm", 2)
    d.rectangle([0, 0, 2048, 150], fill=(16, 24, 44))
    d.rectangle([0, 146, 2048, 154], fill=(240, 60, 140))
    text(d, (70, 74), "CLUB RACE CIRCUIT", 92, (255, 255, 255), weight=3)
    length = sum(math.dist((a["north_m"], a["east_m"], a["center_height_m"]), (b["north_m"], b["east_m"], b["center_height_m"]))
                 for a, b in zip(gates, gates[1:] + gates[:1]))
    for row, (label, value) in enumerate((("GATES", str(len(gates))), ("LAPS", str(track["laps"])), ("LAP LENGTH", "%.0f m" % length),
                                          ("HIGHEST GATE", "%.1f m" % max(g["center_height_m"] for g in gates)))):
        y = 260 + row * 210
        text(d, (1480, y), label, 46, (130, 160, 210), weight=1)
        text(d, (1480, y + 76), value, 92, (255, 255, 255), weight=3)
    return image.resize((w, h), Image.LANCZOS)


def arch_banner():
    w, h = 2048, 256
    image = Image.new("RGB", (w, h), (14, 16, 26))
    d = ImageDraw.Draw(image)
    cell = 32
    for y in range(h // cell):
        for x in range(8):
            for x0 in (0, w - 8 * cell):
                if (x + y) % 2 == 0:
                    d.rectangle([x0 + x * cell, y * cell, x0 + (x + 1) * cell - 1, (y + 1) * cell - 1], fill=(235, 235, 240))
    d.polygon([(256, 0), (330, 0), (290, h), (256, h)], fill=(214, 34, 118))
    d.polygon([(w - 256, 0), (w - 290, 0), (w - 330, h), (w - 256, h)], fill=(40, 92, 235))
    text(d, (w / 2, h / 2 - 6), "CLUB RACE CIRCUIT", 138, (250, 250, 252), "mm", 5)
    return image


def main():
    args = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    args.add_argument("--out", type=Path, default=ROOT / "app/assets/scenery/race_venue")
    out = args.parse_args().out
    out.mkdir(parents=True, exist_ok=True)
    venue = json.loads(VENUE.read_text())
    course = ROOT / "app" / venue["course"].removeprefix("res://")
    track = json.loads(course.read_text())
    gates = track["gates"]
    save = lambda name, value: Image.fromarray((np.clip(value, 0, 1) * 255 + 0.5).astype(np.uint8)).save(out / name, optimize=True)
    save("ground-mask.png", bake_mask(gates, venue, track["pad"]))
    gate_light, fixed = bake_light(gates, venue)
    save("gate-light.png", np.sqrt(gate_light))
    save("fixture-light.png", np.sqrt(fixed))
    print("peak light: gates %.2f, fixtures %.2f" % (gate_light.max(), fixed.max()))
    course_map(gates, track).save(out / "course-map.png", optimize=True)
    arch_banner().save(out / "arch-banner.png", optimize=True)
    sha = lambda path: hashlib.sha256(path.read_bytes()).hexdigest()
    (out / "bake.json").write_text(json.dumps({"region_ne_m": REGION, "course_sha256": sha(course), "venue_sha256": sha(VENUE)}, indent="\t") + "\n")


if __name__ == "__main__":
    main()
