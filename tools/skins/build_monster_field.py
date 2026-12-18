"""Bake Field Service 27 through Monster Car 2's original UVs. Run in the visual venv."""
import argparse
import hashlib

import numpy as np
from PIL import Image

from build_vehicle_paints import APP, bake_scene, dilate, encode

MODEL = APP / "assets/vehicles/monster-car-2/monster_truck_nitro_1.glb"
OUTPUT = APP / "assets/vehicle-paints/monster-car-2/field_service_27.jpg"
SIZE = 2048
CHALK = (219, 215, 184)
OCHRE = (216, 162, 60)
# Original five-column stencil alphabet, high bit at the left.
LETTERS = {
    "0": (14, 17, 17, 17, 17, 17, 14), "2": (30, 1, 1, 14, 16, 16, 31),
    "4": (2, 6, 10, 18, 31, 2, 2), "7": (31, 1, 2, 4, 8, 8, 8),
    "R": (30, 17, 17, 30, 20, 18, 17), "C": (15, 16, 16, 16, 16, 16, 15),
    "-": (0, 0, 0, 31, 0, 0, 0),
}


def stencil(a, b, text, height):
    """Centred coordinates in metres, b points up."""
    u = a * 7 / height + (6 * len(text) - 1) / 2
    v = 3.5 - b * 7 / height
    inside = (u >= 0) & (u < 6 * len(text)) & (v >= 0) & (v < 7)
    rows = np.array([LETTERS[c] for c in text])
    x = u[inside].astype(int)
    mask = inside.copy()
    mask[inside] = (rows[x // 6, v[inside].astype(int)] << (x % 6)) & 16 != 0
    return mask


def insignia(a, b, radius):
    # Five straight-sided points and a broken spray-mask ring.
    theta = np.arctan2(a, b)
    sector = (theta + np.pi/5) % (2*np.pi/5) - np.pi/5
    r = np.hypot(a, b) / radius
    star = r * np.cos(1.22 - abs(sector)) < 0.29
    return star | ((r > 0.91) & (r < 1) & (abs(a) > radius*.045) & (abs(b) > radius*.045))


def paint(points, v):
    # glTF +X nose, +Y up. Evaluate one continuous field across UV cuts.
    x, y, z = points.astype(np.float32).T
    rng = np.random.default_rng(2704)
    grain = rng.standard_normal(len(x)).astype(np.float32)
    a = x*39 + z*17 - y*24
    b = y*46 + z*38 + x*9
    ripple = .38*np.sin(2.7*b + a) + .13*np.cos(6*a - 3*b) + .045*np.sin(15*b)
    field = np.sin(a + 1.2*np.sin(b) + ripple) + .63*np.cos(b - .9*np.sin(2*a)) + .29*np.sin(2*a+b)
    rgb = np.empty((len(x), 3), np.float32)
    rgb[:] = (103, 112, 69)
    rgb[field > .69] = (101, 75, 54)
    rgb[field < -.81] = (45, 49, 43)
    rgb[(field >= -.81) & (field < -.49)] = (68, 81, 52)

    # Side islands point in opposite directions. The rear wing has its own end plates.
    side = v < .537
    direction = np.where(v < .268, 1, -1)
    roof = (v > .537) & (v < .805)
    wing = side & (x < -.235) & (y > .30)
    rgb[wing] = (53, 62, 43)
    rgb[wing & (abs(x + .318) < .005)] = OCHRE
    rgb[side & (abs(x + .004) < .054) & (y > .186) & (y < .25)] *= .86
    # Door shuts, double identification bars and hood serial.
    shut = np.minimum(abs(x + .058), abs(x - .050))
    rgb[side & (shut < .0007) & (y > .186) & (y < .25)] *= .48
    stripe = abs(x + .131 + .38*(y-.222))
    rgb[side & (abs(stripe-.009) < .004) & (y < .253)] = OCHRE
    white = side & insignia(x, y-.221, .030)
    white |= roof & insignia(z, x+.026, .038)
    white |= side & stencil(direction*(x+.234), y-.237, "27", .019)
    white |= wing & stencil(direction*(x+.282), y-.347, "27", .023)
    white |= side & stencil(direction*(x-.117), y-.240, "RC-0427", .013) & (x > 0)
    tail = (v > .90) & (x < -.25)
    rgb[tail & (abs(z) < .070) & (abs(y-.234) < .016)] *= .69
    white |= tail & stencil(z, y-.234, "RC-0427", .019)
    rgb[tail & (abs(abs(z)-.097) < .007) & (y < .211)] = OCHRE
    # A recognition chevron on the hood ahead of the intake.
    white |= roof & (abs(x-.266+.34*abs(z)) < .005) & (abs(z) < .102)
    rgb[white & (grain > -2.05)] = CHALK

    # Sun-faded paint, fine overspray, windblown dirt and dried wheel splash.
    rgb += (3.7*grain + 3*np.cos(4*a + 6*b) + 2*np.sin(11*b) + 5*np.sin(1.4*a-b))[:, None]
    chips = ((abs(y-.255) < .0016) | (shut < .0011)) & side & (grain > 1.32)
    rgb[chips] = (166, 154, 127)
    dust = np.clip((.221-y)*12 + .06*ripple, 0, .57)
    spray = (grain > 2.55 - dust*2) & (y < .235) & (abs(x) > .06)
    dust[spray] = .78
    return rgb + ((166, 139, 96) - rgb)*dust[:, None]


def build():
    pos, _, _, covered = bake_scene(MODEL, ["Pintura_Livery"], (SIZE, SIZE))
    row = np.nonzero(covered)[0]
    image = np.full((SIZE, SIZE, 3), (74, 82, 54), dtype=np.float32)
    image[covered] = paint(pos[covered], row/SIZE)
    image = dilate(image, covered)
    return encode(Image.fromarray(image.clip(0, 255).astype(np.uint8)), ".jpg")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    data = build()
    if args.check:
        if not OUTPUT.exists() or OUTPUT.read_bytes() != data:
            raise SystemExit(f"Stale paint: {OUTPUT}")
    else:
        OUTPUT.write_bytes(data)
    print(hashlib.sha256(data).hexdigest(), OUTPUT.name)
