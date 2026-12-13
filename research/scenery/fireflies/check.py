"""Offline SC-FIREFLY screen. Never use this instead of the actual field masks."""
import json
import math
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
DATA = HERE.parents[2] / "app/data/fields"


def check(condition, message):
    if not condition:
        raise SystemExit(message)


def load(name):
    return json.loads((DATA / name).read_text(encoding="utf-8"))


def polygon_distance(p, vertices):
    """Positive inside, negative outside. Inputs in local field metres."""
    inside = False
    best = math.inf
    x, y = p
    for a, b in zip(vertices, vertices[1:] + vertices[:1]):
        dx, dy = b[0] - a[0], b[1] - a[1]
        if (a[1] > y) != (b[1] > y) and x < a[0] + dx * (y - a[1]) / dy:
            inside = not inside
        u = max(0., min(1., ((x - a[0]) * dx + (y - a[1]) * dy) / (dx*dx + dy*dy)))
        best = min(best, math.hypot(x - a[0] - u*dx, y - a[1] - u*dy))
    return best if inside else -best


def cone_clear(p, radius, lamp):
    # Enclose all points on the horizontal disc, 0..1.2 m above field datum,
    # in one bounding sphere. The runtime must repeat with actual terrain.
    r = math.hypot(radius, .6)
    start = [lamp[k]["value"] for k in ("north", "east", "height")]
    aim = [lamp["aim_" + k]["value"] for k in ("north", "east", "height")]
    look = [x - y for x, y in zip(aim, start)]
    v = [x - y for x, y in zip((*p, .6), start)]
    d = math.hypot(*v)
    if d - r > lamp["range"]["value"]:
        return True
    if d <= r:
        return False
    dot = sum(a*b for a, b in zip(look, v)) / (math.hypot(*look) * d)
    return math.acos(max(-1., min(1., dot))) > (
        math.radians(lamp["beam_half_angle"]["value"]) + math.asin(r/d))


def survey():
    lake = load("lake.json")
    field = load("default.json")
    spots = [f for f in load("lights.json")["emitters"] if f["type"] == "spot"]
    check(len(spots) == 5, "revisit light rig")
    origin = [lake["origin"][k] for k in ("north_m", "east_m")]
    pilot = [field["pilot"][k]["value"] for k in ("north", "east")]
    # These are candidate discs inclusive of motion, not gameplay coordinates.
    for n, e, r in [(-7.942, 21.965, 1.5), (-7.056, -22.787, 1.5),
                    (38.206, 41.731, 1.5), (36.340, -45.402, 1.5),
                    (136, 158, 1), (134, 89.5, 1), (82, 136, 1)]:
        local = n - origin[0], e - origin[1]
        water = polygon_distance(local, lake["shoreline_offsets_ne_m"])
        bank = polygon_distance(local, lake["bank_offsets_ne_m"])
        check(water < -r - .4 and (bank > r + .4 if r == 1 else bank < -r - .4),
              "bank or water")
        for rect in field["surfaces"]:
            if rect["type"] == "rough":
                continue
            dn = abs(n-rect["center_north"]["value"]) - rect["width_north_south"]["value"]/2
            de = abs(e-rect["center_east"]["value"]) - rect["length_east_west"]["value"]/2
            check(math.hypot(max(0., dn), max(0., de)) > r + .4, "mown surface")
        blocked = [s["id"] for s in spots if not cone_clear((n, e), r, s)]
        print(f"NE {n:8.3f} {e:8.3f} pilot {math.dist(pilot,(n,e)):6.2f} "
              f"water {water:7.2f} bank {bank:7.2f} possible spots {blocked}")
        check(not blocked, "cone or range overlap")


def playback(path):
    actual = (HERE / "Fireflies.html").read_text(encoding="utf-8")
    rows = json.loads(actual.split('id="signals">', 1)[1].split("</script>", 1)[0])
    check(rows == json.loads(Path(path).read_text(encoding="utf-8")), "preview drift")
    check(len(rows) == 1080, "expected an 18-second study")
    times = {}
    for j, row in enumerate(rows):
        check(len(row) % 5 == 0 and len(set(row[::5])) == len(row)//5, "duplicate or malformed")
        for i in range(0, len(row), 5):
            ident, x, y, z, flux = row[i:i+5]
            check(0 <= ident <= 26 and 0 <= flux <= 10000 and z > 0, "sample")
            check((320 == y if ident >= 24 else 415 <= y <= 895), "height")
            if flux > 0:
                times.setdefault(ident, []).append(j)
    # The HTML isolates one conversation in [150, 360) at 60 Hz.
    male = [j for j in times[8] if 150 <= j < 360]
    response = [j for j in times[25] if 150 <= j < 360]
    check(abs(response[0] - male[0] - 120) <= 1 and male[-1] < response[0], "exchange")
    print("Firefly frames match, isolated signal and reply at", male[0], response[0])


if __name__ == "__main__":
    survey()
    if len(sys.argv) > 1:
        playback(sys.argv[1])
