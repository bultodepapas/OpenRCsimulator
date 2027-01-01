#!/usr/bin/env python3
"""SC-26: lay out the club property: boundary hedges and fences, the lane and its entrance, near fields, trees.

Writes app/data/scenery/property.json. The game draws and collides with the same records
(app/scenery/club_property.gd). Everything is deterministic. Coordinates are [north, east] in metres from the pilot.

    python3 tools/scenery/property/place.py            # check that the committed file matches
    python3 tools/scenery/property/place.py --write    # regenerate it
    python3 tools/scenery/property/place.py --plan plan.png    # draw the plan from above

A change that moves a solid needs a new record version in club_property.gd: recorded flights rebuild their own world.
"""
from __future__ import annotations

import argparse
import json
import math
import random
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
if str(HERE.parent) not in sys.path:
    sys.path.insert(0, str(HERE.parent))
import valley_plan as vp

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "app/data/scenery/property_v2.json"
FIELD = ROOT / "app/data/fields/default.json"
LAKE = ROOT / "app/data/fields/lake.json"
RACE = ROOT / "app/data/race/venue.json"
SCENERY = ROOT / "app/data/scenery/default.json"
COUNTRYSIDE = ROOT / "app/data/scenery/countryside.json"
FORMAT = "openrc-club-property v1"

HEDGES = "https://www.gov.uk/guidance/how-to-do-the-sfi-actions-for-hedgerows"
FENCING = "https://webportal.ribblevalley.gov.uk/planx_downloads/24_0898_Stock_fencing_specification_101224.pdf"
ACCESS = "https://www.nottinghamshire.gov.uk/media/su5mrjsr/39-agricultural-access.pdf"
SETBACK = "https://www.milton-keynes.gov.uk/sites/default/files/2026-05/MKCC-1100-016%20-%20Agricultural%20Vehicle%20Crossing%20Detail.pdf"


def q(value, unit, kind, source):
    return {"value": value, "unit": unit, "kind": kind, "source": source}


# Dimensions the game reads. "borrowed" follows the named source; "estimated" is our own choice.
QUANTITIES = {
    "clipped_hedge_height": q(1.35, "m", "estimated", "Low field hedge that stays below the flight-box limit; hedge guidance asks for 1 m or more: " + HEDGES),
    "clipped_hedge_width": q(1.7, "m", "borrowed", "Hedge guidance, at least 1.5 m wide: " + HEDGES),
    "free_hedge_height": q(2.5, "m", "estimated", "Hedge cut every few years"),
    "free_hedge_width": q(2.3, "m", "estimated", "Hedge cut every few years"),
    "fence_post_spacing": q(3.5, "m", "borrowed", "Stock fence intermediate posts, 3-3.5 m: " + FENCING),
    "fence_height": q(1.15, "m", "borrowed", "Netting with a plain top wire: " + FENCING),
    "field_gate_width": q(3.6, "m", "borrowed", "Common field gate; councils ask for 3.6 m or more: " + ACCESS),
    "gate_setback": q(14.0, "m", "borrowed", "13-15 m from the carriageway: " + SETBACK),
    "lane_width": q(3.2, "m", "estimated", "Single-track farm lane"),
    "pole_height": q(7.9, "m", "estimated", "Low-voltage rural pole above ground"),
    "side_slope": q(0.10, "1", "estimated", "Obstacles beside the runway stay below 1:10, half the 1:5 that ICAO Annex 14 lists for code 1"),
}
CLIPPED, FREE = QUANTITIES["clipped_hedge_height"]["value"], QUANTITIES["free_hedge_height"]["value"]
CLIPPED_W, FREE_W = QUANTITIES["clipped_hedge_width"]["value"], QUANTITIES["free_hedge_width"]["value"]
LAYOUT_SOURCE = "Fictional layout for a single-runway club beside farmland; see docs/plans/club-property/README.md"

# Ids in data/scenery/default.json that this layout replaces. A circuit layout prefixes its hedges.
REPLACES = ["hedge-north-w", "hedge-north-e", "circuit-hedge-north-w", "circuit-hedge-north-e", "fence-north",
            "hedge-ash", "hedge-birch-small", "hedge-birch-tall", "hay-bales", "access-track", "paddock-fence"]

# The club's own ground, corner by corner, clockwise from the north-west.
# The north line steps back around the lake, which stays in the club's ground and in the pilot's view.
NW, NE, SE, SW = (108.0, -178.0), (143.0, 201.0), (-72.0, 188.0), (-88.0, -150.0)
NORTH = [NW, (103.5, -96.0), (105.0, -34.0), (103.5, 30.0), (108.0, 60.0), (129.0, 64.5),
         (149.5, 78.0), (151.5, 130.0), (149.5, 184.0), NE]
EAST = [NE, (62.0, 204.5), (-20.0, 200.0), SE]
SOUTH = [SE, (-79.0, 92.0), (-83.0, 14.0), (-82.0, -60.0), SW]
WEST = [SW, (-20.0, -171.0), (42.0, -181.0), NW]

VILLAGE_ROAD_N = -680.0
# The ground is flat, and the outlying fields and their contacts reliable, well inside this distance from the pilot.
OUTER_REACH_M = 1180.0
# Car park, club gate, open country, village road. Smoothed below.
LANE_KNOTS = [(-35.6, -31.5), (-36.2, -39.5), (-39.8, -47.5), (-47.5, -54.0), (-60.0, -59.5), (-81.8, -66.5),
              (-104.0, -73.5), (-140.0, -80.0), (-190.0, -101.0), (-243.0, -139.0), (-300.0, -178.0), (-362.0, -205.0),
              (-424.0, -236.0), (-486.0, -279.0), (-545.0, -319.0), (-592.0, -341.5), (-630.0, -349.0),
              (-655.0, -350.0), (-677.8, -350.0)]
CLUB_GATE = (-82.6, -66.8)
ROAD_GATE_N = VILLAGE_ROAD_N + 3.25 + QUANTITIES["gate_setback"]["value"]


def dist(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


def lerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def length(line):
    return sum(dist(a, b) for a, b in zip(line, line[1:]))


def at(line, s):
    """Point and unit direction at distance s along a polyline."""
    for a, b in zip(line, line[1:]):
        d = dist(a, b)
        if s <= d or b is line[-1]:
            return lerp(a, b, s / d), ((b[0] - a[0]) / d, (b[1] - a[1]) / d)
        s -= d


def cut(line, s0, s1):
    """The part of a polyline between two distances."""
    out, s = [at(line, s0)[0]], 0.0
    for a, b in zip(line, line[1:]):
        s += dist(a, b)
        if s0 + 0.01 < s < s1 - 0.01:
            out.append(b)
    return out + [at(line, s1)[0]]


def split(line, gaps):
    """Remove (centre distance, width) gaps from a polyline."""
    out, start, total = [], 0.0, length(line)
    for centre, width in sorted(gaps):
        if centre - width / 2 - start > 2.0:
            out.append(cut(line, start, centre - width / 2))
        start = centre + width / 2
    if total - start > 2.0:
        out.append(cut(line, start, total))
    return out


def nearest(line, p):
    """Distance to a polyline and how far along it that is."""
    best, at_s, s, (n, e) = math.inf, 0.0, 0.0, p
    for (n0, e0), (n1, e1) in zip(line, line[1:]):
        dn, de = n1 - n0, e1 - e0
        square = dn * dn + de * de
        t = max(0.0, min(1.0, ((n - n0) * dn + (e - e0) * de) / square))
        gap = (n0 + dn * t - n) ** 2 + (e0 + de * t - e) ** 2
        d = math.sqrt(square)
        if gap < best:
            best, at_s = gap, s + t * d
        s += d
    return math.sqrt(best), at_s


def offset(line, side):
    """Parallel polyline; positive is to the right of travel seen from above (north up, east right)."""
    out = []
    for i, p in enumerate(line):
        dirs = [((b[0] - a[0]) / dist(a, b), (b[1] - a[1]) / dist(a, b))
                for a, b in zip(line, line[1:]) if p in (a, b)]
        dn, de = sum(d[0] for d in dirs) / len(dirs), sum(d[1] for d in dirs) / len(dirs)
        k = max(0.35, dn * dn + de * de)
        out.append((p[0] - de * side / k, p[1] + dn * side / k))
    return out


def inside(p, poly):
    hit = False
    for a, b in zip(poly, poly[1:] + poly[:1]):
        if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0]:
            hit = not hit
    return hit


def smooth(knots, step):
    """Centripetal-free Catmull-Rom through the knots, resampled every `step` metres."""
    pts = [knots[0]] + list(knots) + [knots[-1]]
    fine = []
    for p0, p1, p2, p3 in zip(pts, pts[1:], pts[2:], pts[3:]):
        for i in range(24):
            t = i / 24
            fine.append(tuple(0.5 * (2 * p1[k] + (p2[k] - p0[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t * t
                                     + (3 * p1[k] - p0[k] - 3 * p2[k] + p3[k]) * t ** 3) for k in (0, 1)))
    fine.append(knots[-1])
    count = round(length(fine) / step)
    return [at(fine, length(fine) * i / count)[0] for i in range(count + 1)]


def field_trees():
    out = []
    for item in json.loads(FIELD.read_text())["objects"]:
        rows = item["positions"]
        out += [(p[0], p[1]) for p in (rows["value"] if isinstance(rows, dict) else rows)]
    return out


def outer_hedges(rng, near):
    """Low-detail hedges around the outlying countryside fields and beside the village road.

    Nobody stands near them, so each is a few long straight pieces. Every field gets its north and west side, and the
    other two only where no neighbour's hedge faces it. Some sides stay open, as on a real farm. `near`: lines that
    already stand, which these never double.
    """
    country, blocked = json.loads(COUNTRYSIDE.read_text()), []
    for group in json.loads(SCENERY.read_text())["groups"]:
        rows = group.get("placements", {}).get("value", [])
        if group["type"] == "instances" and not group["id"].startswith("maple"):
            blocked += [((p[0], p[1]), 16.0 if len(rows) < 30 else 6.0) for p in rows]
        rows = group.get("points", {}).get("value", [])
        if group["type"] == "fence":
            blocked += [(at([tuple(q[:2]) for q in rows], s)[0], 5.0) for s in range(0, int(length([tuple(q[:2]) for q in rows])), 5)]
    roads = [(r["id"], [tuple(p) for p in r["centerline_ne_m"]], r["width_m"]) for r in country["roads"]]
    river = vp.main_river_path(22.0)
    creek = vp.creek_path(14.0)
    bridges = vp.find_bridges()
    near_road = lambda p, but: min(nearest(line, p)[0] - width / 2 for name, line, width in roads if name != but)
    clear_water = lambda p: (vp.distance_to_path(p, river) > 20.0
                             and vp.distance_to_path(p, creek) > 8.5
                             and all(dist(p, (float(b["north_m"]), float(b["east_m"]))) > 26.0 for b in bridges))
    free = lambda p, but=None: math.hypot(*p) < OUTER_REACH_M and near_road(p, but) > 4.5 \
        and clear_water(p) \
        and all(dist(p, b) > gap for b, gap in blocked) and all(nearest(line, p)[0] > 9.0 for line in near)
    lines, boxes = [], [p for p in country["parcels"] if p["bounds_ne_m"][2] - p["bounds_ne_m"][0] > 60]

    def corner(p, n, e):
        n0, _, n1, _ = p["bounds_ne_m"]
        return (n, e + (n - (n0 + n1) / 2) * p["shear"])

    def faces(n, e):
        return any(b[0] - 1 < n < b[2] + 1 and b[1] - 1 < e < b[3] + 1 for b in (q["bounds_ne_m"] for q in boxes))
    for p in boxes:
        n0, e0, n1, e1 = p["bounds_ne_m"]
        middle_n, middle_e, gap = (n0 + n1) / 2, (e0 + e1) / 2, 1.5
        sides = [((n1 + gap, e0 - gap), (n1 + gap, e1 + gap), True), ((n0 - gap, e0 - gap), (n1 + gap, e0 - gap), True),
                 ((n0 - gap, e0 - gap), (n0 - gap, e1 + gap), not faces(n0 - 45, middle_e)),
                 ((n0 - gap, e1 + gap), (n1 + gap, e1 + gap), not faces(middle_n, e1 + 45))]
        for a, b, wanted in sides:
            if wanted and rng.random() > 0.34:
                lines.append(("field", [corner(p, *a), corner(p, *b)], None))
    road = next(line for name, line, _ in roads if name == "village-road")
    for side in (7.4, -7.4):
        s, total = 0.0, length(road)
        while s < total - 40:
            run = rng.uniform(60, 210)
            lines.append(("road", offset(cut(road, s, min(total, s + run)), side)[::6], "village-road"))
            s += run + (rng.uniform(5, 9) if rng.random() < 0.6 else rng.uniform(40, 110))
    hedges = []
    for kind, line, but in lines:
        if len(line) < 2:
            continue
        # Keep the clear stretches; a field side also gets one gateway.
        gate_s, start, total = rng.uniform(0.2, 0.8) * length(line), None, length(line)
        steps = int(total // 6)
        for i in range(steps + 2):
            s = min(total, i * 6.0)
            clear = i <= steps and free(at(line, s)[0], but) and not (kind == "field" and abs(s - gate_s) < 4.0)
            if clear and start is None:
                start = s
            elif not clear and start is not None:
                if s - 6.0 - start >= 24.0:
                    tall = round(rng.uniform(1.7, 2.9), 2)
                    hedges.append({"id": f"{kind}-{len(hedges):03d}", "height_m": tall, "width_m": round(tall * rng.uniform(0.95, 1.2), 2),
                                   "points": cut(line, start, s - 6.0)})
                start = None
    if len(hedges) > 190:
        step = len(hedges) / 190.0
        hedges = [hedges[int(i * step)] for i in range(190)]
        for idx, h in enumerate(hedges):
            prefix = h["id"].split("-", 1)[0]
            h["id"] = f"{prefix}-{idx:03d}"
    return hedges


def lake_bank():
    lake = json.loads(LAKE.read_text())
    origin = lake["origin"]
    pick = lambda v: v["value"] if isinstance(v, dict) else v
    if isinstance(origin, dict):
        n, e = (pick(origin[k]) for k in (("north", "east") if "north" in origin else ("north_m", "east_m")))
    else:
        n, e = origin[:2]
    return [(n + p[0], e + p[1]) for p in pick(lake["bank_offsets_ne_m"])]


def height_limit(n, e, radius):
    """Tallest obstacle allowed at a point. Behind the flight line and beyond the flight box there is no limit."""
    past = abs(e) - 50.0 - radius
    limit = math.inf
    if past > 0 and abs(n - 15.0) < 20.0 + radius:
        limit = 0.05 * past
    if 9.0 < n + radius and n - radius < 238.0 and abs(e) < 305.0:
        beside = math.hypot(max(0.0, abs(n - 15.0) - 6.0 - radius), max(0.0, abs(e) - 50.0 - radius))
        limit = min(limit, 1.5 if abs(e) < 88.0 else max(1.5, QUANTITIES["side_slope"]["value"] * beside))
    return limit


# What the club mows: [north from, to, east from, to, corner radius]. The runway with its overrun and the pits, the car
# circuit, the drone race ground beside the lake, and a path to each field gate. Everything else is hay meadow.
MOWN = [(-58.0, 45.0, -112.0, 112.0, 16.0), (10.0, 69.0, -34.0, 34.0, 12.0), (10.0, 90.0, 18.0, 102.0, 14.0),
        (30.0, 101.0, -46.2, -41.8, 2.0), (41.8, 46.2, 90.0, 196.5, 2.0)]
MEADOW_STEP_M = 6.0


def box_distance(p, box):
    """Signed distance to a rounded rectangle, negative inside."""
    n0, n1, e0, e1, r = box
    n, e = abs(p[0] - (n0 + n1) / 2) - (n1 - n0) / 2 + r, abs(p[1] - (e0 + e1) / 2) - (e1 - e0) / 2 + r
    return math.hypot(max(n, 0.0), max(e, 0.0)) + min(max(n, e), 0.0) - r


def mown_distance(p):
    """Metres outside the mown ground, negative on it."""
    return min(box_distance(p, box) for box in MOWN)


def club_meadow(lane):
    """Where the hay meadow stands on the club's ground, as distances in decimetres from its nearest edge (positive in
    the meadow), and the line where the mower turns."""
    ground, bank = NORTH[:-1] + EAST[:-1] + SOUTH[:-1] + WEST[:-1], lake_bank()
    ring = lambda poly, p: nearest(poly + poly[:1], p)[0] * (1 if inside(p, poly) else -1)

    def others(p):
        return min(ring(ground, p) + 0.6, -ring(bank, p) - 1.2, nearest(lane, p)[0] - 3.4)
    n0, e0, rows, columns = -100.0, -188.0, 44, 68 # the paths to the gates lie on grid lines
    cells = [[round(10 * max(-6.0, min(12.0, min(mown_distance(p), others(p)))))
              for p in ((n0 + i * MEADOW_STEP_M, e0 + j * MEADOW_STEP_M) for j in range(columns))] for i in range(rows)]
    # Walk around the mown ground two metres at a time and drop back onto its edge after every step.
    def slope(p):
        d = [(mown_distance((p[0] + dn, p[1] + de)) - mown_distance((p[0] - dn, p[1] - de))) / 0.02 for dn, de in ((0.01, 0), (0, 0.01))]
        size = math.hypot(*d) or 1.0
        return d[0] / size, d[1] / size
    p, walk = (-58.0, 0.0), []
    for _ in range(2000):
        walk.append(p)
        n, e = slope(p)
        p = (p[0] - e * 2.0, p[1] + n * 2.0)
        for _ in range(6):
            n, e = slope(p)
            d = mown_distance(p)
            p = (p[0] - n * d, p[1] - e * d)
        if len(walk) > 4 and dist(p, walk[0]) < 1.5:
            break
    edges, run = [], []
    for p in walk + walk[:1]:
        if others(p) > 0.6:
            run.append(p)
        elif run:
            edges.append(run)
            run = []
    edges = [cut(e, 0.0, length(e)) for e in edges + [run] if len(e) > 2]
    return {"north_m": n0, "east_m": e0, "step_m": MEADOW_STEP_M, "distance_dm": cells,
            "edge": [[(round(n, 2), round(e, 2)) for n, e in (at(line, length(line) * i / max(1, round(length(line) / 4)))[0]
                                                                for i in range(max(1, round(length(line) / 4)) + 1))] for line in edges]}


def road_verges(lane, hedges):
    """The grass beside the village road: a metre is cut for sight lines, the rest is left to flower
    (https://www.hants.gov.uk/transport/highways/grasscutting). `edge` is where grass and grit creep over the asphalt."""
    roads = json.loads(COUNTRYSIDE.read_text())["roads"]
    road = next(r for r in roads if r["id"] == "village-road")
    line, others = [tuple(p) for p in road["centerline_ne_m"]], [r for r in roads if r["id"] not in ("village-road", "divided-highway")]
    mouths = [([tuple(p) for p in r["centerline_ne_m"]], r["width_m"] / 2) for r in others if r["id"] != "club-link"] + [(lane, 3.0)]
    out = []
    for kind, reach, half, gap in (("edge", road["width_m"] / 2 + 0.05, 0.22, 1.6), ("tall", 5.35, 0.95, 3.5)):
        for side in (1, -1):
            beside, run = offset(line, side * reach), []
            points = [at(beside, s)[0] for s in range(0, int(length(beside)), 6)]
            for p in points + [None]:
                clear = p and math.hypot(*p) < OUTER_REACH_M and all(nearest(m, p)[0] > w + gap for m, w in mouths) \
                    and (kind == "edge" or not any(nearest(h["points"], p)[0] < h["width_m"] / 2 - 0.4 for h in hedges))
                if clear:
                    run.append(p)
                elif run:
                    if len(run) > 2:
                        out.append({"kind": kind, "half_m": half, "points": run})
                    run = []
    return out


# asset -> crown radius as a share of the height
CROWN = {"landscapelab_quercus": 0.44, "landscapelab_quercus2": 0.24, "landscapelab_fagus": 0.40,
         "landscapelab_fraxinus": 0.38, "landscapelab_betula": 0.25, "landscapelab_pine": 0.20, "maple_tree": 0.42}
OAK, YOUNG_OAK, BEECH, ASH, BIRCH, PINE, MAPLE = CROWN


def build():
    rng = random.Random(2612)
    rnd = lambda v: round(float(v), 3)
    lane = smooth(LANE_KNOTS, 4.0)
    hedges, fences, gates, trees, shrubs, gaps_worn = [], [], [], [], [], []

    def hedge(name, line, style="clipped", gaps=(), height=None, width=None):
        height = height or (CLIPPED if style == "clipped" else FREE)
        width = width or (CLIPPED_W if style == "clipped" else FREE_W)
        gaps_worn.extend((name, *at(line, s), wide) for s, wide in gaps if wide < 10.0)
        for i, part in enumerate(split(line, gaps)):
            hedges.append({"id": f"{name}-{i}", "style": style, "height_m": height, "width_m": width, "points": part})

    def fence(name, line, style="stock", gaps=()):
        for i, part in enumerate(split(line, gaps)):
            fences.append({"id": f"{name}-{i}", "style": style, "points": part})

    def gate(name, line, s, style="timber", width=3.6, open_deg=0.0):
        p, d = at(line, s)
        gates.append({"id": name, "north_m": p[0], "east_m": p[1], "heading_deg": math.degrees(math.atan2(d[1], d[0])),
                      "width_m": width, "style": style, "open_deg": open_deg})
        return (s, width + 0.36)

    # The boundary. Low where models fly over it, taller and rougher behind the pits.
    inner = lambda line: offset(line, 1.75)
    north_f, east_f, south_f, west_f = inner(NORTH), inner(EAST), inner(SOUTH), inner(WEST)
    corner = {"NW": inner([(42.0, -181.0), NW, (103.5, -96.0)])[1], "NE": inner([(149.5, 184.0), NE, (62.0, 204.5)])[1],
              "SE": inner([(-20.0, 200.0), SE, (-79.0, 92.0)])[1], "SW": inner([(-82.0, -60.0), SW, (-20.0, -171.0)])[1]}
    north_f[0] = west_f[-1] = corner["NW"]
    north_f[-1] = east_f[0] = corner["NE"]
    east_f[-1] = south_f[0] = corner["SE"]
    south_f[-1] = west_f[0] = corner["SW"]
    field_gate_s = nearest(north_f, (105.0, -44.0))[1]
    hedge("north", NORTH, gaps=[(nearest(NORTH, (105.0, -44.0))[1], 5.6)])
    fence("north", north_f, gaps=[gate("north", north_f, field_gate_s)])
    paddock_s = nearest(east_f, (44.0, 201.0))[1]
    hedge("east", EAST, gaps=[(nearest(EAST, (44.0, 201.0))[1], 5.8)])
    fence("east", east_f, gaps=[gate("east", east_f, paddock_s)])
    hedge("west", WEST)
    fence("west", west_f)
    club_s, club_f = nearest(SOUTH, CLUB_GATE)[1], nearest(south_f, CLUB_GATE)[1]
    hedge("south", SOUTH, "free", gaps=[(club_s, 21.0)])
    rails = 13.0
    fence("south", south_f, gaps=[(club_f, 2 * rails)])
    entry = gate("club", south_f, club_f, width=4.2, open_deg=96.0)
    fence("club-rails", cut(south_f, club_f - rails, club_f + rails), "rail", gaps=[(rails, entry[1])])

    # Older field boundaries around the club. They tie it to the lake, the creek, the paddock, the woods and the lane.
    hedge("far-north", [(247.0, -306.0), (243.5, -186.0), (250.0, -64.0), (246.0, 56.0), (251.0, 178.0), (247.5, 304.0)],
          "free", gaps=[(300.0, 9.0), (496.0, 14.0)], height=2.3)
    hedge("north-west", [(111.0, -179.5), (176.0, -187.0), (240.0, -187.5)], "free", height=2.0)
    hedge("north-east", [(145.5, 203.0), (192.0, 212.0), (247.0, 214.0)], "free", gaps=[(56.0, 7.0)], height=1.9)
    hedge("south-west", [(-90.5, -152.0), (-97.0, -232.0), (-103.0, -318.0)], "free", gaps=[(96.0, 7.0)])
    hedge("south-east", [(-75.0, 189.5), (-146.0, 203.0), (-236.0, 214.0), (-318.0, 212.0)], "free", gaps=[(150.0, 6.0)])
    hedge("middle", [(-86.0, 23.0), (-196.0, 27.0), (-318.0, 21.0)], "free", gaps=[(28.0, 6.0)], height=2.1)
    hedge("cross-east", [(-322.0, -176.0), (-326.0, -80.0), (-320.0, 60.0), (-322.0, 210.0)], "free", gaps=[(170.0, 7.0)], height=2.2)
    hedge("cross-west", [(-334.0, -204.0), (-336.0, -268.0), (-335.0, -336.0)], "free", height=2.2)
    hedge("lane-pasture-west", [(-106.0, -318.0), (-214.0, -331.0), (-334.0, -338.0)], "free", gaps=[(150.0, 6.0)], height=2.0)
    hedge("outer-west", [(-101.0, -264.0), (4.0, -287.5), (108.0, -289.5), (244.0, -323.0)], "free", gaps=[(60.0, 6.0), (252.0, 6.0)], height=1.9)
    hedge("west-cross", [(110.5, -183.0), (110.5, -236.0), (110.0, -286.0)], "clipped")
    hedge("outer-east", [(63.0, 331.0), (150.0, 335.5), (244.0, 331.5)], "free", gaps=[(90.0, 6.0)], height=1.9)
    hedge("plough-east", [(-341.0, -131.0), (-440.0, -146.0), (-548.0, -158.5), (-549.0, -232.0), (-549.0, -300.0)], "free", gaps=[(150.0, 7.0)], height=2.1)
    west_side, east_side = offset(lane, 5.4), offset(lane, -5.4)
    lane_from = lambda line, n: min(range(len(line)), key=lambda i: abs(line[i][0] - n))
    thin = lambda line: line[::4] + ([line[-1]] if (len(line) - 1) % 4 else [])
    hedge("lane-east", thin(east_side[lane_from(east_side, -96):lane_from(east_side, -314)]), "free", gaps=[(118.0, 6.0)], height=2.1)
    hedge("lane-west", thin(west_side[lane_from(west_side, -346):lane_from(west_side, -640)]), "free", gaps=[(64.0, 6.0), (196.0, 24.0)], height=2.0)
    fence("lane-pasture", thin(offset(lane, 8.8)[lane_from(lane, -92):lane_from(lane, -330)]))
    # The road frontage and the splayed entrance.
    road_s = [i for i, p in enumerate(lane) if p[0] <= ROAD_GATE_N][0]
    hedge("frontage-west", [(-655.0, -359.5), (-667.5, -368.0), (-670.5, -404.0), (-670.5, -452.0)], "clipped", height=1.6)
    hedge("frontage-east", [(-654.0, -340.5), (-665.5, -331.5), (-662.0, -296.0), (-654.5, -248.0)], "clipped", height=1.6)
    road_line = [(ROAD_GATE_N, -340.0), (ROAD_GATE_N, -360.0)]
    gate("road", road_line, 10.0, style="metal", width=4.8, open_deg=94.0)
    fence("entrance-west", [(ROAD_GATE_N, -352.6), (-665.6, -357.6), (-671.4, -366.0)], "rail")
    fence("entrance-east", [(ROAD_GATE_N, -347.4), (-664.6, -342.6), (-669.4, -334.0)], "rail")
    # The paddock keeps its place and gains a gate on the club side.
    paddock = [(-20.0, 330.0), (60.0, 330.0), (60.0, 440.0), (-20.0, 440.0), (-20.0, 330.0)]
    fence("paddock", paddock, "rail", gaps=[gate("paddock", paddock, 34.0)])
    fence("paddock-link-south", [(-20.0, 201.6), (-20.0, 328.5)])
    fence("paddock-link-north", [(60.0, 204.4), (60.0, 328.5)])

    # Trees: [asset, north, east, height]. Old ones stand alone, young ones in loose groups.
    for asset, n, e, h in [
        # Behind the car park and pits: the old trees that shelter the club.
        (OAK, -80.5, -104.0, 13.5), (ASH, -84.0, -131.0, 15.5), (BIRCH, -76.0, -88.0, 7.4), (YOUNG_OAK, -78.0, -44.0, 8.6),
        (BEECH, -82.0, -30.0, 14.0), (BIRCH, -76.5, -14.0, 6.1), (ASH, -84.0, 6.0, 12.0), (YOUNG_OAK, -80.0, 28.0, 6.8),
        (OAK, -81.0, 51.0, 15.0), (BIRCH, -77.5, 66.0, 9.4), (BIRCH, -79.0, 71.5, 6.6), (BEECH, -78.0, 98.0, 11.5),
        (YOUNG_OAK, -76.0, 118.0, 5.2), (ASH, -76.0, 146.0, 16.0), (OAK, -73.5, 172.0, 10.5), (BIRCH, -68.0, 180.0, 5.8),
        # A small planted group between the car park and the hedge.
        (BIRCH, -61.0, 33.0, 5.0), (YOUNG_OAK, -64.0, 40.0, 4.2), (BIRCH, -57.5, 43.0, 7.2), (PINE, -66.5, 52.0, 8.8),
        (PINE, -61.5, 58.0, 6.0), (BIRCH, -59.0, -76.0, 6.6), (YOUNG_OAK, -55.0, -82.5, 4.6), (PINE, -63.0, -88.0, 9.6),
        # West and east boundaries: nothing on the extended centreline.
        (YOUNG_OAK, -58.0, -160.0, 6.2), (ASH, -36.0, -166.5, 9.0), (BIRCH, 62.0, -181.0, 6.0), (YOUNG_OAK, 78.0, -180.0, 5.0),
        (YOUNG_OAK, -46.0, 195.0, 7.0), (BIRCH, -34.0, 198.0, 5.2), (BIRCH, 76.0, 204.0, 5.6), (YOUNG_OAK, 104.0, 203.0, 7.2),
        # North corners frame the view and leave the middle open.
        (OAK, 107.5, -164.0, 9.6), (BIRCH, 106.0, -150.0, 6.4), (YOUNG_OAK, 105.0, -131.0, 7.6), (BIRCH, 104.0, -112.0, 4.8),
        (YOUNG_OAK, 152.0, 104.0, 6.2), (ASH, 148.0, 192.0, 10.6), (BIRCH, 151.5, 170.0, 7.4),
        # The far hedge and its links.
        (OAK, 246.0, -278.0, 14.0), (ASH, 246.0, -236.0, 11.5), (YOUNG_OAK, 246.0, -168.0, 8.0), (BEECH, 249.0, -122.0, 13.0),
        (ASH, 252.0, -72.0, 15.5), (BIRCH, 249.5, -30.0, 9.0), (BIRCH, 249.0, -23.0, 6.6), (OAK, 249.0, 28.0, 12.0),
        (YOUNG_OAK, 249.0, 92.0, 7.5), (ASH, 252.0, 138.0, 13.5), (BIRCH, 250.5, 204.0, 10.5), (BIRCH, 252.0, 211.0, 7.5),
        (OAK, 250.0, 268.0, 14.5), (YOUNG_OAK, 158.0, -185.5, 8.4), (BIRCH, 206.0, -188.0, 11.0), (BIRCH, 211.0, -190.0, 7.8),
        (ASH, 178.0, 209.5, 11.0), (YOUNG_OAK, 214.0, 214.0, 8.8),
        # South fields and the lane.
        (ASH, -94.0, -196.0, 12.5), (OAK, -99.0, -262.0, 14.5), (YOUNG_OAK, -101.0, -300.0, 6.8), (OAK, -118.0, 198.0, 13.0),
        (BIRCH, -186.0, 208.0, 8.4), (ASH, -232.0, 213.0, 14.5), (YOUNG_OAK, -284.0, 213.0, 7.2), (YOUNG_OAK, -142.0, 25.0, 7.0),
        (ASH, -208.0, 27.0, 13.0), (BIRCH, -262.0, 24.0, 8.2), (OAK, -324.0, -30.0, 14.0), (BIRCH, -322.0, 88.0, 9.0),
        (ASH, -321.0, 150.0, 12.0), (OAK, -335.0, -240.0, 11.0), (BIRCH, -336.0, -300.0, 7.6),
        (ASH, -152.0, -76.5, 11.5), (YOUNG_OAK, -206.0, -105.0, 6.6), (OAK, -268.0, -149.0, 13.0), (BIRCH, -300.0, -170.5, 7.0),
        (BIRCH, -398.0, -230.0, 9.5), (OAK, -452.0, -262.0, 14.0), (YOUNG_OAK, -504.0, -299.5, 6.4), (ASH, -578.0, -344.0, 12.5),
        (OAK, -648.0, -365.5, 15.5), (MAPLE, -646.0, -331.0, 12.0), (BIRCH, -664.0, -300.0, 8.0), (YOUNG_OAK, -670.0, -420.0, 7.0),
    ]:
        trees.append({"asset": asset, "north_m": n, "east_m": e, "height_m": h, "heading_deg": round(rng.uniform(0, 360), 1)})

    # Shrubs: self-sown scrub where nobody mows, never inside the flying area.
    def scrub(n, e, count, spread, low=0.9, high=2.6):
        for _ in range(count):
            a, r = rng.uniform(0, math.tau), spread * math.sqrt(rng.random())
            h = low + (high - low) * rng.random() ** 1.6
            shrubs.append({"north_m": n + r * math.sin(a), "east_m": e + r * math.cos(a), "height_m": h,
                           "width_m": h * rng.uniform(0.95, 1.5), "heading_deg": rng.uniform(0, 360)})
    for spot in [(-66, -128, 5, 9), (-58, 168, 6, 10), (-70, 84, 4, 6), (-48, -152, 4, 7), (126, -196, 5, 9), (140, 190, 5, 7, 0.7, 1.4), (166, 214, 6, 8),
                 (206, 200, 5, 12), (254, -90, 5, 12), (254, 60, 5, 12), (256, 240, 5, 10), (-112, -166, 6, 9), (-110, 206, 5, 9),
                 (-250, 222, 5, 10), (-330, 20, 5, 9), (-350, -218, 6, 7), (-134, -108, 4, 5), (-242, -168, 4, 5), (-398, -246, 5, 6),
                 (-520, -322, 5, 6), (-618, -334, 5, 7), (-640, -372, 5, 7), (-650, -322, 4, 6), (30, 212, 4, 5, 0.7, 1.1), (-24, -160, 4, 6, 0.7, 1.4)]:
        scrub(*spot)

    # What grows through a hedge that is cut every few years: tall bushes, self-sown saplings and now and then a tree.
    wild = field_trees()
    stands = lambda p, gap: all(dist(p, (t["north_m"], t["east_m"])) > gap for t in trees) and min(dist(p, w) for w in wild) > 6.0
    for h in hedges:
        s, total, free = rng.uniform(4, 16), length(h["points"]), h["style"] == "free"
        while s < total - 3.0:
            p, tall = at(h["points"], s)[0], None
            pick = rng.random() if free else 0.7
            if pick < 0.60:
                tall = h["height_m"] * rng.uniform(1.15, 1.7)
                if tall < height_limit(*p, 1.6):
                    shrubs.append({"north_m": p[0] + rng.uniform(-0.4, 0.4), "east_m": p[1] + rng.uniform(-0.4, 0.4), "height_m": tall,
                                   "width_m": rng.uniform(1.9, 3.4), "heading_deg": rng.uniform(0, 360)})
            else:
                young = pick < 0.84
                asset = rng.choice([BIRCH, YOUNG_OAK, YOUNG_OAK] if young else [OAK, ASH, BEECH, YOUNG_OAK])
                tall = rng.uniform(3.2, 6.4) if young else rng.uniform(7.0, 14.5)
                if tall < height_limit(*p, 0.4) and stands(p, 5.5 if young else 19.0) and nearest(lane, p)[0] > 4.0:
                    trees.append({"asset": asset, "north_m": rnd(p[0]), "east_m": rnd(p[1]), "height_m": round(tall, 1),
                                  "heading_deg": round(rng.uniform(0, 360), 1)})
            s += rng.uniform(8, 25) if free else rng.uniform(26, 60)

    # The outlying fields: their own hedges, and now and then a tree that nobody cut.
    outer = outer_hedges(rng, [h["points"] for h in hedges] + [f["points"] for f in fences] + [lane])
    for h in outer:
        s = rng.uniform(20, 160)
        while s < length(h["points"]) - 8:
            p = at(h["points"], s)[0]
            if stands(p, 24.0) and nearest(lane, p)[0] > 9.0:
                asset = rng.choice([OAK, ASH, BEECH, YOUNG_OAK, BIRCH])
                trees.append({"asset": asset, "north_m": rnd(p[0]), "east_m": rnd(p[1]), "height_m": float(rng.choice([7, 9, 11, 13, 15])),
                              "heading_deg": round(rng.uniform(0, 360), 1), "outer": True})
            s += rng.uniform(130, 330)

    # Hay lies in windrows on the cut meadow beyond the boundary; bales wait along them.
    bales = []
    meadow = [(110.5, -176.0), (110.5, 56.0), (243.5, 54.0), (240.5, -184.0)]
    for row in range(5):
        a, b = lerp(meadow[0], meadow[3], (row + 0.75) / 5.4), lerp(meadow[1], meadow[2], (row + 0.75) / 5.4)
        s = rng.uniform(14, 34)
        while s < length([a, b]) - 10:
            p = lerp(a, b, s / length([a, b]))
            bales.append([p[0] + rng.uniform(-0.8, 0.8), p[1], rng.uniform(-14, 14) + 90 * (rng.random() < 0.15)])
            s += rng.uniform(27, 46)

    # Near fields: rows run along the left and right sides. The countryside shader draws them.
    lane_part = lambda side, n0, n1: thin(offset(lane, side)[lane_from(lane, n0):lane_from(lane, n1) + 1])
    parcels = [
        ("hay-meadow", "pasture", (0.55, 0.53, 0.31), meadow[:2], [meadow[3], meadow[2]]),
        ("west-barley", "wheat", (0.55, 0.53, 0.29), [(-90.0, -158.0), (-20.0, -174.5), (42.0, -184.5), (106.0, -183.0)],
         [(-98.0, -262.0), (4.0, -284.0), (107.0, -286.0)]),
        ("north-west-pasture", "pasture", (0.40, 0.46, 0.23), [(115.0, -183.5), (176.0, -191.5), (241.0, -191.5)],
         [(114.0, -287.0), (241.0, -319.0)]),
        ("north-east-pasture", "pasture", (0.44, 0.47, 0.25), [(66.0, 208.5), (140.0, 206.0), (192.0, 216.0), (244.0, 218.0)],
         [(64.0, 327.0), (150.0, 332.0), (244.0, 328.0)]),
        ("paddock-lane", "pasture", (0.42, 0.48, 0.24), [(-17.5, 203.5), (57.5, 207.5)], [(-17.5, 327.5), (57.5, 327.5)]),
        ("lane-pasture", "pasture", (0.42, 0.47, 0.26), lane_part(9.4, -97, -329), [(-101.0, -314.0), (-331.0, -334.0)]),
        ("lane-maize", "maize", (0.36, 0.43, 0.20), lane_part(-8.5, -95, -316), [(-87.0, 20.0), (-196.0, 24.5), (-317.0, 18.0)]),
        ("south-wheat", "wheat", (0.60, 0.51, 0.29), [(-86.0, 26.0), (-196.0, 30.0), (-318.0, 24.5)],
         [(-78.0, 186.0), (-146.0, 200.0), (-236.0, 210.5), (-318.0, 208.5)]),
        ("road-plough", "soil", (0.46, 0.39, 0.30), lane_part(-6.5, -340, -544), [(-338.0, -134.0), (-545.0, -162.0)]),
    ]
    poles = [at(lane, s)[0] for s in range(12, int(length(lane)) - 18, 46)]
    poles = [p for p in offset(poles, 7.2) if p[0] < -52.0 and not (-90 < p[0] < -74)]
    poles = [(-47.5, -43.0)] + poles

    line = lambda pts: [[rnd(n), rnd(e)] for n, e in pts]
    # Tractors and stock wear the ground in every gateway: [north, east, heading, half the opening].
    tracks = [[rnd(p[0]), rnd(p[1]), rnd(math.degrees(math.atan2(d[0], -d[1]))), rnd(wide / 2 - 1.0)]
              for _, p, d, wide in gaps_worn if nearest(lane, p)[0] > 4.0]
    tracks.append([-20.0 + 34.0, 330.0, 90.0, 1.6])
    stations = []
    for i, p in enumerate(lane):
        half, crown, apron = 1.6, 1.0, 0.0
        if p[0] > -96:
            crown = max(0.0, min(1.0, (-84.0 - p[0]) / 10.0))
            half = 1.6 + 0.5 * (1 - crown) + max(0.0, 1.6 - 0.25 * dist(p, LANE_KNOTS[0])) * 0.8
        to_road = p[0] - (VILLAGE_ROAD_N + 2.4)
        if to_road < 40:
            crown = max(0.0, min(1.0, (to_road - 22) / 14))
            half = 1.6 + 0.7 * (1 - crown)
        if to_road < 15:
            apron = max(0.0, min(1.0, (15 - to_road) / 5))
            half += 7.4 * (1 - math.sqrt(max(0.0, 1 - max(0.0, 1 - max(0.0, to_road) / 9.0) ** 2)))
        stations.append([rnd(p[0]), rnd(p[1]), rnd(half), rnd(crown), rnd(apron)])
    data = {
        "format": FORMAT, "id": "club-property", "generator": "tools/scenery/property/place.py",
        "units": "metres and degrees; north, east from the pilot", "kind": "estimated", "source": LAYOUT_SOURCE,
        "quantities": QUANTITIES, "replaces": REPLACES,
        "hedges": [{**h, "points": line(h["points"])} for h in hedges],
        "outer_hedges": [{**h, "points": line(h["points"])} for h in outer],
        "fences": [{**f, "points": line(f["points"])} for f in fences],
        "gates": [{k: rnd(v) if isinstance(v, float) else v for k, v in g.items()} for g in gates],
        "trees": trees,
        "shrubs": [{k: rnd(v) for k, v in s.items()} for s in shrubs],
        "bales": [[rnd(v) for v in b] for b in bales],
        "poles": line(poles),
        "sign": {"north_m": -666.2, "east_m": -340.8, "heading_deg": 168.0},
        "lane": stations, "tracks": tracks, "meadow": club_meadow(lane),
        "verges": [{**v, "points": line(v["points"])} for v in road_verges(lane, hedges + outer)],
        "parcels": [{"id": i, "cover": c, "color": list(t), "left": line(a), "right": line(b)} for i, c, t, a, b in parcels],
    }
    return data


def check(data):
    """Every rule that keeps the field flyable and the plan believable. Returns a list of problems."""
    errors, bank, wild = [], lake_bank(), field_trees()
    race = [(p["north_m"], p["east_m"]) for p in json.loads(RACE.read_text())["props"]]
    lane = [(p[0], p[1]) for p in data["lane"]]
    used = race + [(n, e) for n in (3, 9, 21, 27) for e in range(-80, 81, 10)] + [(-46, -36), (-46, 7), (-40, -34), (60, -22), (60, 22)]
    for p in used:
        if mown_distance(p) > -2.0:
            errors.append(f"nobody mows N {p[0]:.0f}, E {p[1]:.0f}, which models or people use")
    ids = [f"{key}/{x['id']}" for key in ("hedges", "outer_hedges", "fences", "gates", "parcels") for x in data[key]]
    if len(set(ids)) != len(ids):
        errors.append("repeated id")

    def point(name, n, e, height, radius, lane_gap=1.0):
        if height > height_limit(n, e, radius) + 1e-6:
            errors.append(f"{name}: {height:.1f} m tall at N {n:.0f}, E {e:.0f}, limit {height_limit(n, e, radius):.1f} m")
        if inside((n, e), bank) or min(dist((n, e), b) for b in bank) < radius:
            errors.append(f"{name}: in the lake bank at N {n:.0f}, E {e:.0f}")
        if min(dist((n, e), r) for r in race) < radius + 8.0:
            errors.append(f"{name}: too near the race ground")
        if abs(n - 40) < 24 + radius and abs(e) < 30 + radius:
            errors.append(f"{name}: on the car circuit")
        gap = nearest(lane, (n, e))[0]
        if gap < lane_gap:
            errors.append(f"{name}: {gap:.1f} m from the middle of the lane at N {n:.0f}, E {e:.0f}")
    for h in data["hedges"] + data["outer_hedges"]:
        total = length(h["points"])
        for i in range(int(total // 4) + 1):
            p = at(h["points"], min(total, i * 4.0))[0]
            point("hedge " + h["id"], *p, h["height_m"] * (1.1 if h.get("style") == "clipped" else 1.0), h["width_m"] / 2, 2.6)
    for f in data["fences"]:
        total = length(f["points"])
        for i in range(int(total // 3) + 1):
            point("fence " + f["id"], *at(f["points"], min(total, i * 3.0))[0], 1.2, 0.1, 1.9)
    for t in data["trees"]:
        n, e, h = t["north_m"], t["east_m"], t["height_m"]
        point("tree", n, e, h, 0.4, 3.0)
        crown = CROWN[t["asset"]] * h
        if min(dist((n, e), w) for w in wild) < 4.0:
            errors.append(f"tree at N {n:.0f}, E {e:.0f}: {min(dist((n, e), w) for w in wild):.1f} m from a field tree")
        if n > 9 and n - crown < 21 and abs(e) < 50 + crown:
            errors.append(f"tree at N {n:.0f}, E {e:.0f}: crown over the runway")
    for a in data["trees"]:
        for b in data["trees"]:
            if a is not b and dist((a["north_m"], a["east_m"]), (b["north_m"], b["east_m"])) < 4.0:
                errors.append(f"trees too close at N {a['north_m']:.0f}, E {a['east_m']:.0f}")
    for s in data["shrubs"]:
        point("shrub", s["north_m"], s["east_m"], s["height_m"], s["width_m"] / 2, 2.2)
    for b in data["bales"]:
        point("bale", b[0], b[1], 1.25, 1.0, 5.0)
    for i, p in enumerate(data["poles"]):
        point(f"pole {i}", *p, 7.9, 0.2, 3.0)
    for p in data["parcels"]:
        a, b = p["left"], p["right"]
        across = max(dist(at(a, length(a) * t / 10)[0], at(b, length(b) * t / 10)[0]) for t in range(11))
        c = a + b[::-1]
        if across > 255:
            errors.append(f"parcel {p['id']}: {across:.0f} m across the rows, the shader holds 255")
        grown = sum(inside(w, [tuple(x) for x in c]) for w in wild)
        # One old tree left standing in a crop is common.
        if grown > 1 and p["cover"] in ("wheat", "maize", "soil"):
            errors.append(f"parcel {p['id']}: {grown} field trees stand in the {p['cover']}")
        bushes = sum(inside((s["north_m"], s["east_m"]), [tuple(x) for x in c]) for s in data["shrubs"])
        if bushes and p["cover"] in ("wheat", "maize", "soil"):
            errors.append(f"parcel {p['id']}: {bushes} shrubs stand in the {p['cover']}")
        if any(inside(b, [tuple(x) for x in c]) for b in bank):
            errors.append(f"parcel {p['id']}: covers the lake bank")
    return errors


def plan(data, path, wide=False):
    from PIL import Image, ImageDraw
    k, n1, e0 = (0.8, 1200, -1200) if wide else (1.6, 470, -480)
    im = Image.new("RGB", (int((2400 if wide else 960) * k), int((2400 if wide else 1180) * k)), (116, 134, 78))
    dr = ImageDraw.Draw(im)
    xy = lambda p: ((p[1] - e0) * k, (n1 - p[0]) * k)
    dot = lambda p, r, c: dr.ellipse([xy(p)[0] - r * k, xy(p)[1] - r * k, xy(p)[0] + r * k, xy(p)[1] + r * k], fill=c)
    if wide:
        cover_colors = {
            "pasture": (106, 122, 66),
            "wheat": (168, 152, 86),
            "wheat_harvest": (158, 142, 78),
            "maize": (82, 106, 56),
            "stubble": (154, 138, 92),
            "soil": (112, 96, 72),
        }
        for p in json.loads(COUNTRYSIDE.read_text())["parcels"]:
            a, b, c, d = p["bounds_ne_m"]
            sheared = lambda n, e: (n, e + (n - (a + c) / 2) * p["shear"])
            col = cover_colors.get(p.get("cover", ""), (170, 160, 96))
            dr.polygon([xy(sheared(*q)) for q in ((a, b), (c, b), (c, d), (a, d))], fill=col)
        # Draw main river and lake drainage creek.
        dr.line([xy(q) for q in vp.main_river_path(18.0)], fill=(58, 108, 142), width=max(3, int(19 * k)))
        dr.line([xy(q) for q in vp.creek_path(12.0)], fill=(66, 118, 148), width=max(2, int(4 * k)))
        for r in json.loads(COUNTRYSIDE.read_text())["roads"]:
            col = (72, 74, 80) if r["kind"] in (2, 3) else (160, 146, 118)
            dr.line([xy(q) for q in r["centerline_ne_m"]], fill=col, width=max(1, int(r["width_m"] * k)))
        for b in vp.find_bridges():
            dot((float(b["north_m"]), float(b["east_m"])), max(8.0, float(b["width_m"]) * 0.6), (205, 200, 185))
        for n, e, *_ in vp.HAMLET_HOUSES:
            dr.rectangle([*xy((n + 6, e - 6)), *xy((n - 6, e + 6))], fill=(185, 85, 70))
        for farm in (vp.NNE_FARM, vp.EAST_FARM):
            y0, e0_b, y1, e1_b = farm["yard_bounds_ne"]
            dr.rectangle([*xy((y1, e0_b)), *xy((y0, e1_b))], outline=(195, 190, 175), width=1)
            bn, be, _ = farm["barn"]
            dr.rectangle([*xy((bn + 7, be - 6)), *xy((bn - 7, be + 6))], fill=(175, 55, 50))
            hn, he, _ = farm["farmhouse"]
            dr.rectangle([*xy((hn + 5, he - 5)), *xy((hn - 5, he + 5))], fill=(230, 225, 210))
    for p in data["parcels"]:
        dr.polygon([xy(c) for c in p["left"] + p["right"][::-1]], fill=tuple(int(255 * v) for v in p["color"]))
    hay, step = data["meadow"], data["meadow"]["step_m"]
    for y in range(int(xy((hay["north_m"] + step * (len(hay["distance_dm"]) - 1), 0))[1]), int(xy((hay["north_m"], 0))[1])):
        for x in range(int(xy((0, hay["east_m"]))[0]), int(xy((0, hay["east_m"] + step * (len(hay["distance_dm"][0]) - 1)))[0])):
            i, j = ((n1 - y / k) - hay["north_m"]) / step, (x / k + e0 - hay["east_m"]) / step
            a, b, u, v = int(i), int(j), i % 1, j % 1
            low, high = hay["distance_dm"][a], hay["distance_dm"][min(a + 1, len(hay["distance_dm"]) - 1)]
            next_b = min(b + 1, len(low) - 1)
            if (low[b] * (1 - v) + low[next_b] * v) * (1 - u) + (high[b] * (1 - v) + high[next_b] * v) * u > 0:
                im.putpixel((x, y), (164, 158, 86))
    for line in hay["edge"]:
        dr.line([xy(p) for p in line], fill=(226, 214, 130), width=2)
    dr.polygon([xy(p) for p in lake_bank()], fill=(60, 100, 130))
    for t in field_trees():
        dot(t, 3.5, (50, 80, 40))
    dr.rectangle([*xy((21, -50)), *xy((9, 50))], fill=(150, 175, 95))
    dr.rectangle([*xy((60, -22)), *xy((20, 22))], outline=(170, 110, 70))
    for r in json.loads(RACE.read_text())["props"]:
        dot((r["north_m"], r["east_m"]), 1, (200, 60, 140))
    dr.rectangle([*xy((-33.5, -36)), *xy((-45.5, 7))], fill=(190, 185, 170))
    for a, b in zip(data["lane"], data["lane"][1:]):
        dr.line([xy(a), xy(b)], fill=(205, 185, 140), width=max(2, int(2 * a[2] * k)))
    if not wide:
        dr.line([xy((-680, -480)), xy((-680, -350)), xy((-608, 110)), xy((-490, 520))], fill=(90, 90, 95), width=int(6.5 * k))
    for f in data["fences"]:
        dr.line([xy(p) for p in f["points"]], fill=(240, 235, 215) if f["style"] == "stock" else (150, 80, 30), width=2)
    for h in data["hedges"] + data["outer_hedges"]:
        dr.line([xy(p) for p in h["points"]], fill=(28, 58, 24), width=max(2, int(h["width_m"] * k * 1.2)))
    for s in data["shrubs"]:
        dot((s["north_m"], s["east_m"]), s["width_m"] / 2, (44, 78, 34))
    for t in data["trees"]:
        dot((t["north_m"], t["east_m"]), CROWN[t["asset"]] * t["height_m"], (34, 68, 28))
    for b in data["bales"]:
        dot(b, 1.2, (235, 215, 140))
    for p in data["poles"]:
        dot(p, 1.0, (20, 20, 20))
    for g in data["gates"]:
        dot((g["north_m"], g["east_m"]), 2.0, (250, 60, 40))
    im.save(path)


def dumps(data):
    text = json.dumps(data, indent=1)
    # One short row per line keeps the diff readable.
    import re
    return re.sub(r"\[\s+(-?[\d.]+(?:,\s+-?[\d.]+)*)\s+\]", lambda m: "[" + re.sub(r"\s+", " ", m[1]) + "]", text) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--write", action="store_true")
    parser.add_argument("--plan", type=Path)
    parser.add_argument("--wide", action="store_true", help="draw the outlying fields too")
    args = parser.parse_args()
    data = build()
    errors = check(data)
    if args.plan:
        plan(data, args.plan, args.wide)
    for e in errors:
        print("refused:", e)
    count = {k: len(data[k]) for k in ("hedges", "outer_hedges", "fences", "gates", "trees", "shrubs", "bales", "poles", "parcels")}
    print(count, "hedge m", round(sum(length(h["points"]) for h in data["hedges"])),
          "outer hedge m", round(sum(length(h["points"]) for h in data["outer_hedges"])),
          "fence m", round(sum(length(f["points"]) for f in data["fences"])), "lane m", round(length([tuple(p[:2]) for p in data["lane"]])))
    if errors:
        return 1
    if args.write:
        OUT.write_text(dumps(data), encoding="utf-8", newline="\n")
    elif not args.plan and (not OUT.exists() or OUT.read_text() != dumps(data)):
        print("property.json is not current: run with --write")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
