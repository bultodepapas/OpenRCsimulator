"""Draw a review map from the retained Club definitions, never from the render.

Run at the repo root. Writes a UTF-8 SVG to stdout, or verifies the published
map with --check. The drawn treads are authoring guides, not built footprints.
"""
import json
from math import atan2, degrees
from pathlib import Path
import sys
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parents[3]
MAP = ROOT / "docs/research/ground-surface-rework/club-ground-map.svg"


def read(path):
    return json.loads((ROOT / "app/data" / path).read_text(encoding="utf-8"))


def require(value, message):
    if not value:
        raise ValueError(message)


def build():
    field = read("fields/default.json")
    groups = {g["id"]: g for g in read("scenery/default.json")["groups"]}
    plain = read("scenery/countryside.json")
    cue = {c["type"]: c for c in field["flight_cues"]}
    surfaces = {s["type"]: s for s in field["surfaces"]}
    barrier, station = cue["flightline_barrier"], cue["pilot_station"]
    roads = {r["id"]: r for r in plain["roads"]}
    access = groups["access-track"]

    def pts(name):
        return groups[name]["points"]["value"]

    def sites(name):
        return groups[name]["placements"]["value"]

    def val(obj, key):
        return obj[key]["value"]

    bays = [[val(station, "north"), val(station, "east"), 0]] + sites("pilots")
    gate_n, gate_e = val(barrier, "north"), val(barrier, "east")
    gap = val(barrier, "gap_width") / 2
    pad = surfaces["rotorpad"]
    require(len(bays) == 4 and groups["pilots"]["pilot_bays"], "Check bay ownership")
    require(abs(gate_n - val(pad, "center_north")) <= val(pad, "width_north_south")/2
            and gap == val(pad, "length_east_west")/2 and gate_e == val(pad, "center_east"),
            "Revisit the gate and pad comparison")
    door = pts("worn-parking-door")[-1]
    require(door == pts("worn-door-pits")[0], "Treads no longer share an endpoint")
    approach = pts("access-track")
    link = roads["club-link"]
    joint = approach[-1]
    require(joint == link["centerline_ne_m"][0], "Road endpoints diverged")
    dn, de = (joint[i] - approach[-2][i] for i in (0, 1))
    dn2, de2 = (link["centerline_ne_m"][1][i] - joint[i] for i in (0, 1))
    turn = abs(degrees(atan2(dn*de2 - de*dn2, dn*dn2 + de*de2)))
    west, east = pts("hedge-north-w")[-1], pts("hedge-north-e")[0]
    f1, f2 = pts("fence-north")
    require(f1[0] == f2[0] and f1[1] < west[1] < east[1] < f2[1], "Recheck northern opening")
    plots = {}
    for p in plain["parcels"]:
        n0, e0, n1, e1 = p["bounds_ne_m"]
        plots[((n0+n1)/2, (e0+e1)/2)] = p
    wheat, maize = (873.5, 227), (878, 443)
    require([(plots[k]["cover"], plots[k]["row_axis"]) for k in (wheat, maize)] ==
            [("wheat", 1), ("maize", 0)], "Choose new axis controls")

    svg = ['<svg xmlns="http://www.w3.org/2000/svg" width="1140" height="1110" viewBox="0 0 1140 1110">',
           '<title>Where to look for surface errors at the Club</title>',
           '<desc>North-up diagrams of authored positions. The upper panel shows pilot bays, runway, '
           'grass and treads. The lower panel shows parcels, roads and the fence crossing.</desc>',
           '<rect width="1140" height="1110" fill="#faf9f4"/>',
           '<g font-family="DejaVu Sans,sans-serif" fill="#163c36">']
    add = svg.append

    def text(x, y, line, size=16, weight=400):
        add(f'<text x="{x}" y="{y}" font-size="{size}" font-weight="{weight}">{escape(line)}</text>')

    def point(ne):
        n, e = ne[:2]
        return cx + e*scale, cy - n*scale

    def line(points, color, width, fill="none"):
        xy = ' '.join(f'{x:.2f},{y:.2f}' for x, y in map(point, points))
        add(f'<polyline points="{xy}" fill="{fill}" stroke="{color}" stroke-width="{width:.2f}"/>')

    def mark(ne, index, dx, dy):
        x, y = point(ne)
        add(f'<path d="M{x:.1f} {y:.1f}l{dx} {dy}" stroke="#743422" stroke-width="1.8"/>')
        add(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="3.8" fill="#963f27" stroke="white"/>')
        x, y = x + dx, y + dy
        add(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="14" fill="#963f27"/>')
        add(f'<text x="{x:.1f}" y="{y+5:.1f}" fill="white" text-anchor="middle" '
            f'font-size="15" font-weight="bold">{index}</text>')

    def note(y, title, *body):
        text(766, y, title, 18, 700)
        for i, row in enumerate(body):
            text(766, y + 24 + i*21, row, 15)

    def panel(y, height, metres, name):
        add(f'<defs><clipPath id="{name}"><rect x="30" y="{y}" width="710" height="{height}"/></clipPath></defs>')
        add(f'<g clip-path="url(#{name})"><rect x="30" y="{y}" width="710" height="{height}" fill="#e1e9dc"/>')
        x0 = 550 if name == "near" else 55
        y0 = y+height-31 if name == "near" else y+192
        add(f'<path d="M{x0} {y0}v7h{scale*metres:.1f}v-7" stroke="#163c36" fill="none" stroke-width="2"/>')
        text(x0, y0-6, f"{metres} m", 14, 700)

    text(30, 40, "Club ground review", 29, 700)
    text(30, 69, "North up   /   Source coordinates in metres   /   Numbered locations are inspection points.", 16)
    text(30, 107, "01    Runway and working area", 21, 700)
    cx, cy, scale = 385, 265, 6
    panel(125, 445, 10, "near")
    for kind, colour in [("runway", "#94b974"), ("rotorpad", "#ebdba1")]:
        r = surfaces[kind]
        w, h = val(r, "length_east_west") * scale, val(r, "width_north_south") * scale
        x, y = point([val(r, "center_north"), val(r, "center_east")])
        add(f'<rect x="{x-w/2}" y="{y-h/2}" width="{w}" height="{h}" fill="{colour}"/>')
        if kind == "runway":
            text(x-69, y+5, "GRASS RUNWAY", 15, 700)
    for sign in (-1, 1):
        line([(gate_n, gate_e + sign*gap), (gate_n, gate_e + sign*val(barrier,"width")/2)], "#344942", 4)
    for n, e, _ in bays:
        x, y = point([n, e])
        add(f'<rect x="{x-4.5}" y="{y-3.6}" width="9" height="7.2" fill="#283f42"/>')
    line(pts("car-park")+[pts("car-park")[0]], "#a5a599", 1, "#bfbcaf")
    for g in ("worn-parking-door", "worn-door-pits", "access-track"):
        line(pts(g), "#b48a60", val(groups[g], "width")*scale)
    for n, e, _ in sites("pit-shelters"):
        x, y = point([n, e])
        add(f'<rect x="{x-14.3*scale:.2f}" y="{y-2.8*scale:.2f}" width="{28.6*scale:.2f}" '
            f'height="{5.6*scale:.2f}" fill="#b7c5bd" stroke="#7e948c"/>')
        text(x-47, y+5, "EAST SLAB" if e > 0 else "WEST SLAB", 13, 700)
    for n, e, _ in sites("shade-trees"):
        x, y = point([n, e])
        add(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="7" fill="#467650"/>')
    text(243, 512, "Gravel", 14)
    mark((gate_n, gate_e), 1, 45, -23)
    mark(bays[2], 2, 40, 27)
    mark(pts("worn-parking-door")[-3], 3, -36, -31)
    mark(door, 4, 34, 32)
    mark(approach[0], 5, -37, -6)
    add('</g>')
    note(153, "1   Gate and rotor pad", "The opening spans the yellow pad.", "Keep the managed surface clear.")
    note(235, "2   Four pilot stations", "Check every rear edge for duplicate", "soil, clipping or a floating root.")
    note(317, "3   Path bend", "Count eligible roots. Only the east", "shelter has a mapped approach.")
    note(399, "4   Pavilion door", "Two walking paths meet. Combine", "wear once at their shared end.")
    note(481, "5   Parking exit", "Check gravel to dirt at ground level.", "Green dots locate shade trees.")
    text(30, 613, "02    Farms and outer routes", 21, 700)
    cx, cy, scale = 385, 842, .212
    panel(632, 423, 500, "far")
    for p in plain["parcels"]:
        n0, e0, n1, e1 = p["bounds_ne_m"]
        poly = [(n, e+(n-(n0+n1)/2)*p["shear"]) for n, e in [(n0,e0),(n1,e0),(n1,e1),(n0,e1),(n0,e0)]]
        colour = {"wheat":"#d3bc7b", "soil":"#bf916e", "pasture":"#99bd84", "maize":"#78a36b",
                  "stubble":"#e2d3a4","wheat_harvest":"#ccb56a"}[p["cover"]]
        line(poly,"#788968",.6,colour)
    for r in plain["roads"]:
        line(r["centerline_ne_m"], "#5a635f" if r["kind"] < 4 else "#996438", max(1.6,r["width_m"]*scale))
    line(approach, "#996438", 1.8)
    line([(-46,-58),(-46,58),(23,58),(23,-58),(-46,-58)], "#153f36", 2, "#faf9f4")
    for g in ("hedge-north-w","hedge-north-e","fence-north"):
        line(pts(g), "#315c3b", 2)
    mark(wheat,6,-45,8)
    mark(maize,7,38,14)
    mark((f1[0],(west[1]+east[1])/2),8,29,-37)
    mark(joint,9,-45,-30)
    add('</g>')
    note(664,"6   Wheat", "Test a changed planting axis at", "N 873.5, E 227 in the grouped bake.")
    note(750,"7   Maize","The next field keeps its axis.", "Confirm both plots are visible.")
    note(836,"8   Northern hedge",f"The {east[1]-west[1]:g} m gap still has a fence",f"{west[0]-f1[0]:g} m south of its ends.")
    note(922,"9   Access to country road",f"Source widths change from {val(access,'width'):g} to",f"{link['width_m']:g} m and turn by {turn:.1f}° here.", "Inspect the actual mesh join.")
    text(30,1088,"Paths follow source guides. Far roads are enlarged for legibility. The outer map is a crop. Neither panel defines collision.",14)
    add('</g></svg>')
    return ('\n'.join(svg)+'\n').encode()


if __name__ == "__main__":
    data = build()
    if sys.argv[1:] == ["--check"]:
        require(MAP.read_bytes().replace(b"\r\n",b"\n") == data, "Map differs from retained Club data")
        print("Club source checks passed. Diagram matches.")
    elif sys.argv[1:]:
        raise SystemExit("Expected --check or no arguments")
    else:
        sys.stdout.buffer.write(data)
