"""Bake Club field margins and understory in metres from the installed LU-28 layout."""
import argparse
import json
import math
import random

from bake_countryside import FIELD, OUTPUT as LAYOUT, SCENERY, nearest_on_path

OUTPUT = LAYOUT.with_name("club_margins.json")


def generate():
    layout = json.loads(LAYOUT.read_bytes())
    field = json.loads(FIELD.read_bytes())
    trees = field["objects"][0]["positions"]["value"]
    scenery = json.loads(SCENERY.read_bytes())
    obstacles = [(n, e) for g in scenery["groups"] for n, e, *_ in g.get("placements", {}).get("value", [])
                 if math.hypot(n, e) > 185]
    roads = []
    for road in layout["roads"]:
        path = road["centerline_ne_m"]
        ns, es = zip(*path)
        roads.append((path, road["width_m"] / 2 + 4, min(ns), max(ns), min(es), max(es)))
    for group in scenery["groups"]:
        if "points" not in group:
            continue
        path = group["points"]["value"]
        ns, es = zip(*path)
        # The sole parking patch is entirely inside the 235 m exclusion.
        if group["type"] == "patch":
            assert all(math.hypot(n, e) < 220 for n, e in path)
            continue
        margin = group.get("width", {}).get("value", 0) / 2 + 3
        roads.append((path, margin, min(ns), max(ns), min(es), max(es)))
    crops = [(p["bounds_ne_m"], p["shear"]) for p in layout["parcels"]]

    def clear(n, e, radius):
        if not 235 + radius < math.hypot(n, e) < 1450 - radius:
            return False
        if any((n - a)**2 + (e - b)**2 < (radius + 17)**2 for a, b in obstacles):
            return False
        for path, margin, n0, n1, e0, e1 in roads:
            r = margin + radius
            if n0 - r < n < n1 + r and e0 - r < e < e1 + r:
                if math.dist((n, e), nearest_on_path((n, e), path)) < r:
                    return False
        for (n0, e0, n1, e1), shear in crops:
            u = e - (n - (n0 + n1) / 2) * shear
            if n0 - radius < n < n1 + radius and e0 - radius * 1.01 < u < e1 + radius * 1.01:
                return False
        return True

    rng = random.Random(7283)
    plants = []

    def place(n, e, diameter, height, tone):
        plant = [round(n, 1), round(e, 1), round(diameter, 1), round(height, 1),
                 rng.randrange(256), max(0, min(255, tone + rng.randrange(-25, 26)))]
        if clear(*plant[:2], plant[2] / 2):
            plants.append(plant)

    # Protect the access side of each holding. Broken lengths, overlapping
    # stools and occasional uncut standards keep the boundaries permeable.
    for (n0, e0, n1, e1), shear in crops:
        if n1 - n0 < 60:
            continue
        for side in rng.sample(range(4), rng.choice([1, 2, 2, 3])):
            length = n1 - n0 if side < 2 else e1 - e0
            pos = rng.uniform(2, 27)
            while pos < length - 8:
                end = min(length - 4, pos + rng.uniform(18, 80))
                tone = rng.randrange(256)
                scale = rng.uniform(.7, 1.35)
                while pos < end:
                    size = scale * rng.uniform(2.8, 5.1)
                    offset = rng.uniform(2.8, 4.9)
                    n = n0 + pos if side < 2 else (n0 - offset if side == 2 else n1 + offset)
                    e = e0 + pos if side >= 2 else (e0 - offset if side == 0 else e1 + offset)
                    e += (n - (n0 + n1) / 2) * shear
                    height = size * rng.uniform(.50, .95)
                    if rng.random() < .078:
                        height *= 2.3
                        size *= 1.45
                    place(n, e, size, height, tone)
                    pos += rng.uniform(1.95, 3.2)
                pos += rng.uniform(7, 36)
    field_count = len(plants)
    # Colonies begin just outside a trunk and taper into the grass. Leave
    # gaps in the canopy floor. All authored Club positions use pilot (0,0).
    for n, e, _ in trees:
        if rng.random() < .48:
            continue
        angle = rng.uniform(0, math.tau)
        tone = rng.randrange(220)
        for index in range(rng.randint(2, 5)):
            angle += rng.uniform(-.9, .9)
            reach = 2.7 + 1.5 * index
            size = rng.uniform(3.6, 6.8) * (.88 ** index)
            place(n + reach * math.cos(angle), e + reach * math.sin(angle),
                  size, size * rng.uniform(.43, .91), tone)
    assert 1000 < field_count < len(plants) < 9000
    return {"format": "openrc-club-margins v1", "boundary_count": field_count, "plants": plants}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    result = generate()
    data = (json.dumps(result, separators=(",", ":")) + "\n").encode()
    if args.check:
        if OUTPUT.read_bytes() != data:
            raise SystemExit("Club margins are stale")
    else:
        OUTPUT.write_bytes(data)
    print(f"{result['boundary_count']} boundary plants, {len(result['plants'])} total")
