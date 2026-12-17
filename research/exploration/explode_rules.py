"""XPL-09b: the airframe explode layout, as pure functions of each part's box (no Blender).

Used by export_airframe_pack.py when it writes a pack, and by relayout_pack.py to lay an existing pack out again
from its own GLB. Frame: the game frame in metres (+X right, +Y nose, +Z up), which is also the frame a glTF import
gives in Blender. Every offset is the part's full displacement at explode 1; the explorer ramps assemblies over
the first half of the slider and parts over the second (app/explore/explode_layout.gd).

Rules, in order:
1. Section repair: a fuselage-assembly part centred outside the fuselage (|x| > WING_OUT_M) joins the nearest of
   its side's wing, the tailplane or the fin (the Low-tier section rule leaves the high wing's full-span
   leading-edge strips, wing servo pushrods and some elevator hinges in the fuselage, and most of the low wings'
   wing structure).
2. Assemblies move apart by SECTION_OFFSETS.
3. Within an assembly: films lift off along their thinnest axis; control surfaces slide aft off their hinges;
   wing and tail structure fans out in height (spars, caps and sheeting apart from the ribs); the fuselage comes
   apart as a shell (sides out sideways along their thin axis, bottom down, top and hatch up, longerons out
   diagonally, formers stay in line) while its equipment (tank, radio, servos, pushrods) lifts out above it.
4. Sub-assemblies: a part under SMALL_M (screw, nut, grommet, servo cover, clevis, connector pin) joins the
   larger non-film part it touches in its assembly, transitively, and moves with that part's root, opened up by
   CLUSTER_SPREAD around it. A servo leaves as one unit with its screws; a hinge leaf stays with its surface.
"""

from __future__ import annotations

import statistics

NOTE = ("airframe: section offsets, films lifted, surfaces slid aft, wing layers fanned, the fuselage opened as a "
        "shell with its equipment lifted out, small parts kept with the part they touch "
        "(research/exploration/explode_rules.py)")
SECTION_OFFSETS = {  # full explode, metres
    "wing_left": (-0.55, 0.0, 0.30), "wing_right": (0.55, 0.0, 0.30),
    "horizontal_tail": (0.0, -0.45, 0.25), "vertical_tail": (0.0, -0.45, 0.45),
    "engine": (0.0, 0.45, 0.0), "propeller": (0.0, 0.80, 0.0), "gear": (0.0, 0.0, -0.30),
    "core": (0.0, 0.0, 0.0),
}
RADIAL = 0.45  # engine and propeller parts without measured offsets spread from their section centre; gear sideways
COVER_LIFT_M = 0.26  # films lift off their frame along their thickness axis
SURFACE_AFT_M = 0.14  # control surfaces slide aft off their hinges
LAYER_SPREAD = (0.22, 0.5, 2.6)  # wing and tail structure (span, chord, height): layers fan out vertically
CONTROL_GROUPS = ("aileron", "flap", "elevator", "rudder")
WING_OUT_M = 0.15
SHELL_OUT_M = 0.22  # fuselage sides, bottom and top move this far out along their thin axis
SHELL_BAND_M = 0.065  # half-height of the fuselage band about its axis; parts beyond it are above or below it
OUTSIDE_LIFT_M = 0.25  # parts above or below the fuselage (wing seat, hatch, wing-centre pieces) move further out
EQUIPMENT_LIFT_M = 0.34  # tank, radio, servos and pushrods rise out of the fuselage
EQUIPMENT = ("radio", "fuel", "controls")
STICK_RATIO = 1.3  # two smallest extents within this ratio: a longeron or stick, moved diagonally
SMALL_M = 0.03
TOUCH_M = 0.003
CLUSTER_SPREAD = 0.5


def _add(a, b):
    return tuple(x + y for x, y in zip(a, b))


def _sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def _scale(a, k):
    return tuple(x * k for x in a)


def _sign(v):
    return 1.0 if v >= 0.0 else -1.0


def _gap(a, b):
    """Distance between two axis-aligned boxes (0 when they touch or overlap)."""
    d = 0.0
    for i in range(3):
        lo = max(a["centre"][i] - a["extent"][i] / 2, b["centre"][i] - b["extent"][i] / 2)
        hi = min(a["centre"][i] + a["extent"][i] / 2, b["centre"][i] + b["extent"][i] / 2)
        if lo > hi:
            d = max(d, lo - hi)
    return d


def section_of(part, parts):
    """Rule 1: the part's assembly after the section repair. An outboard fuselage-assembly part joins the nearest of
    its own side's wing, the tailplane or the fin (elevator hinges go to the tailplane); never the gear, whose
    wing-mounted legs on the low wings touch the wing panels."""
    if part["section"] != "core" or abs(part["centre"][0]) <= WING_OUT_M:
        return part["section"]
    wing = "wing_right" if part["centre"][0] > 0 else "wing_left"
    others = [q for q in parts if q["section"] in (wing, "horizontal_tail", "vertical_tail")]
    if not others:
        return wing
    nearest = min(others, key=lambda q: (_gap(part, q), sum((a - b) ** 2 for a, b in zip(part["centre"], q["centre"]))))
    return nearest["section"]


def fuselage_axis(parts):
    """Height of the fuselage's axis: the median of its long structure (sides, longerons, bottom)."""
    long = [p["centre"][2] for p in parts if p["section"] == "core" and p["system"] == "structure" and p["extent"][1] > 0.3]
    return statistics.median(long) if long else 0.0


def core_offset(part, axis_z):
    """Rule 3 for the fuselage."""
    cx, _, cz = part["centre"]
    above = cz - axis_z
    if part["system"] in EQUIPMENT:
        return (cx * 0.6, 0.0, EQUIPMENT_LIFT_M + above * 0.5)
    outside = abs(above) > SHELL_BAND_M
    extent = part["extent"]
    order = sorted(range(3), key=lambda i: extent[i])
    thin = order[0]
    if outside:
        local = (0.0, 0.0, _sign(above) * OUTSIDE_LIFT_M)
    elif extent[order[1]] <= extent[order[0]] * STICK_RATIO and order[2] == 1:
        # A stick along the fuselage: out diagonally, away from the axis.
        local = (_sign(cx) * SHELL_OUT_M * 0.7, 0.0, _sign(above) * SHELL_OUT_M * 0.7)
    elif thin == 0:
        local = (_sign(cx) * SHELL_OUT_M, 0.0, 0.0)
    elif thin == 2:
        local = (0.0, 0.0, _sign(above) * SHELL_OUT_M)
    else:
        local = (0.0, 0.0, 0.0)  # formers and cross-members stay in line
    if part["system"] == "covering":
        local = _scale(local, 1.35)
    return local


def part_offset(part, section, section_centre, axis_z):
    """Rules 2 and 3 for one part."""
    base = SECTION_OFFSETS[section]
    centre, extent, system, group = part["centre"], part["extent"], part["system"], part.get("group", "")
    away = _sub(centre, section_centre)
    if system == "covering" and section != "core":
        axis = min(range(3), key=lambda i: extent[i])
        direction = [0.0, 0.0, 0.0]
        direction[axis] = _sign(away[axis])
        local = _add(_scale(tuple(direction), COVER_LIFT_M), _scale(away, 0.15))
    elif group.startswith(CONTROL_GROUPS):
        local = _add((0.0, -SURFACE_AFT_M, 0.0), _scale(away, 0.2))
    elif section in ("wing_left", "wing_right", "horizontal_tail", "vertical_tail"):
        spread = LAYER_SPREAD if section != "vertical_tail" else (LAYER_SPREAD[2], LAYER_SPREAD[1], LAYER_SPREAD[0])
        local = tuple(a * s for a, s in zip(away, spread))
    elif section == "core":
        local = core_offset(part, axis_z)
    elif section == "gear":
        local = (away[0] * RADIAL, 0.0, 0.0)  # legs and wheels spread sideways under the fuselage
    else:
        local = _scale(away, RADIAL)
    return _add(base, local)


def clusters(parts, sections):
    """Rule 4: id -> root id for every part that joins a larger part (roots map to themselves)."""
    size = {p["id"]: max(p["extent"]) for p in parts}
    hosts = [p for p in parts if p["system"] != "covering"]
    by_section = {}
    for p in hosts:
        by_section.setdefault(sections[p["id"]], []).append(p)
    parent = {}
    for p in hosts:
        if size[p["id"]] >= SMALL_M:
            continue
        best, best_key = None, None
        for q in by_section[sections[p["id"]]]:
            if size[q["id"]] <= size[p["id"]]:
                continue
            gap = _gap(p, q)
            if gap > TOUCH_M:
                continue
            same = q.get("group", "") == p.get("group", "")
            key = (not same, gap, -size[q["id"]])
            if best_key is None or key < best_key:
                best, best_key = q["id"], key
        if best is not None:
            parent[p["id"]] = best
    root = {}
    for p in parts:
        r = p["id"]
        while r in parent:
            r = parent[r]
        root[p["id"]] = r
    return root


def layout(parts, measured=None, given=None):
    """parts: [{id, section, system, group, centre, extent}] in the game frame. measured: id -> offset kept as
    measured and never clustered (the engine's despiece control). given: id -> own offset to use instead of rules 2
    and 3 (relayout_pack.py keeps a pack's exported wing and tail offsets); such parts still host and join
    sub-assemblies. Returns id -> (section, offset)."""
    measured, given = measured or {}, given or {}
    sections = {p["id"]: section_of(p, parts) for p in parts}
    grouped = {}
    for p in parts:
        grouped.setdefault(sections[p["id"]], []).append(p["centre"])
    section_centre = {s: tuple(sum(c[i] for c in cs) / len(cs) for i in range(3)) for s, cs in grouped.items()}
    axis_z = fuselage_axis(parts)
    own = {}
    for p in parts:
        s = sections[p["id"]]
        source = measured if p["id"] in measured else given
        own[p["id"]] = tuple(source[p["id"]]) if p["id"] in source else part_offset(p, s, section_centre[s], axis_z)
    root = clusters([p for p in parts if p["id"] not in measured], sections)
    by_id = {p["id"]: p for p in parts}
    result = {}
    for p in parts:
        r = root.get(p["id"], p["id"])
        if r == p["id"]:
            offset = own[p["id"]]
        else:
            offset = _add(own[r], _scale(_sub(p["centre"], by_id[r]["centre"]), CLUSTER_SPREAD))
        result[p["id"]] = (sections[p["id"]], offset)
    return result
