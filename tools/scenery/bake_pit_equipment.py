#!/usr/bin/env python3
"""Bake original Club pit props, their three static render levels and scalar contact boxes.

Run with the project visual Python environment. Pass --check for byte verification.
Coordinates are metres, X along the bench, Y up. The chair and cart are club-built
props. Medium and High use the static HX-700 visual and installed factory finish.
"""

import argparse
from contextlib import contextmanager
import json
import math
import os
import struct
from pathlib import Path
import sys

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "app/assets/scenery/pit_equipment"
sys.path.insert(0, str(Path(__file__).resolve().parent / "balloon"))
from bake import Geometry
from parked.bench_helicopter import bake as bake_bench_helicopter

RUBBER = (51, 52, 52)
ALLOY = (156, 164, 158)
GRAPHITE = (63, 72, 70)
IVORY = (223, 219, 193)
TEAL = (32, 111, 112)
ORANGE = (222, 112, 51)
BLUE = (58, 86, 105)


class Prop(Geometry):
    def __init__(self, tier):
        super().__init__()
        self.tier = tier
        self.sides = (8, 16, 32)[tier]
        self.parts = []

    @contextmanager
    def part(self, name):
        first = len(self.pos)
        yield
        points = np.asarray(self.pos[first:])
        low, high = points.min(axis=0), points.max(axis=0)
        assert np.all(high > low), name
        self.parts.append(
            dict(part=name, center=((high + low) / 2).round(6).tolist(), size=(high - low).round(6).tolist())
        )

    def body(self, sections, top_color, belly_color, cap_start=True, cap_end=True, finish=None):
        """Closed loft along X. Each section gives x, center height, vertical/lateral radii."""
        rings = []
        for x, y, ry, rz in sections:
            angles = finish(x)[0] if finish else [math.tau * i / self.sides for i in range(self.sides)]
            rings.append(
                [
                    (
                        x,
                        y + ry * math.cos(angle),
                        rz * math.sin(angle),
                    )
                    for angle in angles
                ]
            )
        normals = []
        if self.tier:
            # Smooth each painted panel across its duplicated vertices. Keep flat end caps.
            points = np.asarray(rings)
            for row, ring in enumerate(points):
                along = points[min(row + 1, len(points) - 1)] - points[max(row - 1, 0)]
                around = np.roll(ring, -1, axis=0) - np.roll(ring, 1, axis=0)
                normal = np.cross(around, along)
                normals.append(normal / np.linalg.norm(normal, axis=1, keepdims=True))
        for row, (front, rear) in enumerate(zip(rings, rings[1:])):
            panel_colors = finish((front[0][0] + rear[0][0]) * 0.5)[1] if finish else None
            for i in range(self.sides):
                j = (i + 1) % self.sides
                col = top_color if math.cos(math.tau * (i + 0.5) / self.sides) > -0.35 else belly_color
                if panel_colors:
                    col = panel_colors[i]
                self.face([front[i], front[j], rear[j], rear[i]], col)
                if normals:
                    self.norm[-4:] = [normals[row][i], normals[row][j], normals[row + 1][j], normals[row + 1][i]]
        if cap_start:
            self.face(rings[0][::-1], belly_color)
        if cap_end:
            self.face(rings[-1], top_color)

    def fin(self, profile, angle, thickness, color):
        """A thin closed fin defined in longitudinal/radial coordinates."""
        c, s = math.cos(angle), math.sin(angle)
        faces = [
            [(x, y + r * c - t * s, r * s + t * c) for x, y, r in profile]
            for t in (-thickness / 2, thickness / 2)
        ]
        self.face(faces[0][::-1], color)
        self.face(faces[1], color)
        for i in range(len(profile)):
            j = (i + 1) % len(profile)
            self.face([faces[0][i], faces[0][j], faces[1][j], faces[1][i]], color)


def helicopter(m):
    # The measured radius of the stock HX-700 rotor is 0.791 m. Blades rest along the worktop.
    with m.part("bench_mat"):
        m.box([0, 0.005, 0], [0.83, 0.01, 0.37], GRAPHITE)
    for side in (-1, 1):
        z = side * 0.115
        with m.part(f"skid_{side}"):
            m.tube((-0.38, 0.024, z), (0.29, 0.024, z), 0.014, 0.014, GRAPHITE)
            m.tube((0.29, 0.024, z), (0.35, 0.075, z), 0.014, 0.010, GRAPHITE)
            for x in (-0.19, 0.17):
                m.tube((x, 0.027, z), (x, 0.131, z * 0.54), 0.01, 0.012, ALLOY)
    with m.part("canopy"):
        canopy = [
            (-0.28, 0.22, 0.064, 0.044),
            (-0.16, 0.23, 0.113, 0.095),
            (0.10, 0.235, 0.135, 0.106),
            (0.27, 0.215, 0.09, 0.077),
            (0.38, 0.19, 0.016, 0.018),
        ]
        m.body(canopy, ORANGE, IVORY)
        m.body(
            [(0.035, 0.317, 0.045, 0.071), (0.14, 0.319, 0.058, 0.078), (0.26, 0.28, 0.025, 0.058)],
            BLUE,
            BLUE,
        )
    with m.part("boom"):
        m.tube((-0.18, 0.237, 0), (-0.87, 0.281, 0), 0.026, 0.015, GRAPHITE, 8)
    with m.part("tail_fin"):
        m.fin(
            [(-0.88, 0.28, -0.095), (-0.78, 0.28, -0.06), (-0.80, 0.28, 0.06), (-0.89, 0.28, 0.135)],
            0,
            0.015,
            ORANGE,
        )
    with m.part("tail_blades"):
        m.box([-0.852, 0.276, 0.026], [0.035, 0.213, 0.012], IVORY)
    with m.part("mast"):
        m.tube((0, 0.35, 0), (0, 0.429, 0), 0.015, 0.013, ALLOY)
    with m.part("main_blades"):
        for sign in (-1, 1):
            for x0, x1, col in ((0.04, 0.665, GRAPHITE), (0.665, 0.72, ORANGE), (0.72, 0.791, IVORY)):
                m.box([sign * (x0 + x1) / 2, 0.434, sign * 0.011], [x1 - x0, 0.011, 0.055], col)
        m.box([0, 0.433, 0], [0.102, 0.022, 0.043], ALLOY)


def trolley(m):
    for x in (-0.47, 0.47):
        for z in (-0.215, 0.215):
            with m.part(f"caster_{x}_{z}"):
                m.tube((x, 0.076, z - 0.026), (x, 0.076, z + 0.026), 0.076, 0.076, RUBBER, m.sides)
                m.box([x, 0.145, z], [0.062, 0.093, 0.028], ALLOY)
                m.tube((x, 0.076, z - 0.028), (x, 0.076, z + 0.028), 0.035, 0.035, ALLOY, 8)
    with m.part("tray"):
        m.box([0, 0.205, 0], [1.15, 0.047, 0.485], TEAL)
        for sign in (-1, 1):
            m.box([0, 0.241, 0.23 * sign], [1.15, 0.029, 0.026], GRAPHITE)
    with m.part("drawbar"):
        m.tube((0.49, 0.228, 0), (0.61, 0.54, 0), 0.013, 0.013, ALLOY)
        m.tube((0.61, 0.54, -0.076), (0.61, 0.54, 0.076), 0.018, 0.018, RUBBER)
    with m.part("spare_wheel"):
        m.tube((0, 0.259, 0.248), (0, 0.259, 0.30), 0.076, 0.076, RUBBER, m.sides)
        m.tube((0, 0.259, 0.30), (0, 0.259, 0.309), 0.025, 0.025, ALLOY, 8)


def sling(m, x, profile):
    # A broad band hangs below the hull at this station. The gondola stays
    # free between the slings. Interpolate from the same loft as the shell.
    heights, radii_y, radii_z = zip(*(row[1:] for row in profile))
    stations = [row[0] for row in profile]
    y = np.interp(x, stations, heights)
    ry = np.interp(x, stations, radii_y)
    rz = np.interp(x, stations, radii_z)
    arc = []
    for t in np.linspace(-math.pi * 0.31, math.pi * 0.31, 9):
        arc.append((y - ry * math.cos(t) - 0.002, rz * math.sin(t)))
    arc = [(0.422, -0.177)] + arc + [(0.422, 0.177)]
    # Four-sided webbing with a dark bound edge that reads at close range.
    for a, b in zip(arc, arc[1:]):
        loops = [
            [(x + dx, yy + dy, zz) for dx, dy in ((-0.031, 0), (0.031, 0), (0.031, -0.003), (-0.031, -0.003))]
            for yy, zz in (a, b)
        ]
        for i in range(4):
            j = (i + 1) % 4
            m.face([loops[0][j], loops[0][i], loops[1][i], loops[1][j]], ORANGE if i in (0, 2) else GRAPHITE)


def smooth_loft(profile, subdivisions):
    # Hermite sections preserve the measured saddle stations and a continuous highlight.
    points = np.array(profile)
    steps = points[:, 0]
    slope = np.gradient(points[:, 1:], steps, axis=0)
    rings = []
    for i, width in enumerate(np.diff(steps)):
        for t in np.arange(subdivisions) / subdivisions:
            f = t*t*(3-2*t)
            radii = ((1-f)*points[i, 1:] + f*points[i+1, 1:]
                     + width*t*(1-t)*((1-t)*slope[i] - t*slope[i+1]))
            rings.append((steps[i] + width*t, *radii))
    return rings + [profile[-1]]


def hull_finish(m, x, blimp):
    # Port and starboard coach lines follow the sheer, including at the nose taper.
    belt = 1.58 + .25 * math.sin((x + .3) * 2.7)
    stops = (0, belt-.19, belt-.09, belt+.12, math.pi)
    ink = (IVORY, ORANGE, TEAL, (69, 100, 112)) if blimp else (IVORY, BLUE, ORANGE, GRAPHITE)
    counts = (m.sides//4-2, 1, 1, m.sides//4)
    angles, colors = [], []
    for j, count in enumerate(counts):
        angles.extend(np.linspace(stops[j], stops[j+1], count, endpoint=False))
        colors.extend([ink[j]] * count)
    return angles + [math.pi] + [math.tau-a for a in angles[:0:-1]], colors + colors[::-1]


def loaded_trolley(m, blimp):
    trolley(m)
    # Clear space for the gondola or fuselage keel between two padded supports.
    for x in (-0.29, 0.29):
        with m.part(f"saddle_{x}"):
            for sign in (-1, 1):
                m.tube((x, 0.227, sign * 0.045), (x, 0.41, sign * 0.172), 0.027, 0.027, GRAPHITE, 4)
                m.tube((x, 0.358, sign * 0.13), (x, 0.422, sign * 0.177), 0.034, 0.034, RUBBER, 6)
    if blimp:
        profile = [
            (-0.75, 0.53, 0.01, 0.012),
            (-0.58, 0.54, 0.105, 0.10),
            (-0.32, 0.545, 0.174, 0.164),
            (0.08, 0.555, 0.197, 0.19),
            (0.43, 0.555, 0.154, 0.154),
            (0.66, 0.55, 0.086, 0.082),
            (0.75, 0.55, 0.012, 0.012),
        ]
        if m.tier:
            profile = smooth_loft(profile, 3 if m.tier == 1 else 6)
            m.body(profile, IVORY, BLUE, finish=lambda x: hull_finish(m, x, True))
        else:
            for i in range(len(profile) - 1):
                with m.part(f"envelope_{i}"):
                    m.body(profile[i : i + 2], TEAL if i == 4 else IVORY, BLUE, i == 0, i == len(profile) - 2)
        for x in (-0.29, 0.29):
            with m.part(f"webbing_{x}"):
                sling(m, x, profile)
        for i in range(3):
            with m.part(f"fin_{i}"):
                m.fin(
                    [(-0.65, 0.54, 0.06), (-0.39, 0.54, 0.1), (-0.56, 0.54, 0.24), (-0.72, 0.54, 0.25)],
                    math.tau * i / 3,
                    0.014,
                    TEAL,
                )
        with m.part("gondola"):
            m.body(
                [(-0.095, 0.322, 0.029, 0.04), (0.08, 0.322, 0.039, 0.043), (0.15, 0.335, 0.018, 0.023)],
                BLUE,
                GRAPHITE,
            )
        if m.tier:
            for side in (-1, 1):
                for x in (-.035, .025, .080):
                    m.box([x,.329,side*.043], [.044,.031,.004], (42,65,78))
                if m.tier == 2:
                    m.tube((.02,.330,side*.045), (.02,.330,side*.102), .008,.006, ALLOY, 10)
                    m.tube((-.014,.330,side*.102), (.055,.330,side*.102), .013,.019, TEAL, 16)
                    for blade in (-1,1):
                        m.tube((.060,.330,side*.102), (.059,.330+blade*.031,side*.102+blade*.019),
                               .007,.004, GRAPHITE, 8)
    else:
        profile = [
            (-0.97, 0.49, 0.054, 0.052),
            (-0.72, 0.48, 0.095, 0.086),
            (-0.45, 0.484, 0.123, 0.119),
            (0.14, 0.511, 0.147, 0.144),
            (0.47, 0.507, 0.116, 0.113),
            (0.81, 0.478, 0.06, 0.063),
            (0.99, 0.464, 0.013, 0.014),
        ]
        if m.tier:
            profile = smooth_loft(profile, 3 if m.tier == 1 else 6)
            m.body(profile, IVORY, GRAPHITE, finish=lambda x: hull_finish(m, x, False))
        else:
            for i in range(len(profile) - 1):
                with m.part(f"fuselage_{i}"):
                    m.body(
                        profile[i : i + 2],
                        ORANGE if i in (1, 4) else IVORY,
                        GRAPHITE,
                        i == 0,
                        i == len(profile) - 2,
                    )
        with m.part("canopy"):
            m.body(
                [
                    (0.1, 0.617, 0.022, 0.044),
                    (0.22, 0.629, 0.068, 0.091),
                    (0.39, 0.613, 0.057, 0.083),
                    (0.53, 0.576, 0.018, 0.041),
                ],
                BLUE,
                BLUE,
            )
        with m.part("tail"):
            m.fin(
                [(-0.93, 0.49, 0.045), (-0.53, 0.49, 0.073), (-0.78, 0.49, 0.32), (-0.92, 0.49, 0.35)],
                0,
                0.016,
                ORANGE,
            )
        for x in (-0.29, 0.29):
            with m.part(f"foam_block_{x}"):
                # Broad foam bed under the fuselage keel, with the side arms above.
                y = np.interp(x, [r[0] for r in profile], [r[1] - r[2] for r in profile])
                m.box([x, (0.23 + y) / 2, 0], [0.115, y - 0.23, 0.17], RUBBER)
        # Wing roots and carry straps are visible in profile.
        for sign in (-1, 1):
            m.box([-0.09, 0.48, sign * 0.141], [0.39, 0.051, 0.021], GRAPHITE)
        for x in (-0.29, 0.29):
            m.box([x, 0.63, 0], [0.034, 0.014, 0.10], TEAL)


def wing_rack(m):
    source = ROOT / "assets/aircraft/ugly-stik-60"
    wing = json.loads((source / "geometry.json").read_text())["wing"]
    paint = json.loads((source / "appearance.json").read_text())
    palette = {key: tuple(bytes.fromhex(value[1:])) for key, value in paint["palette"].items()}
    semispan = wing["span"] / 2
    # Rest the covered leading edge on two padded feet. Map thickness and the
    # actual dihedral into depth, so the front face is visible from the aisle.
    floor = 0.153
    for x in (-0.48, 0.48):
        with m.part(f"rack_foot_{x}"):
            m.box([x, 0.026, 0.025], [0.075, 0.052, 0.30], GRAPHITE)
            m.box([x, 0.097, 0.025], [0.061, 0.09, 0.104], ALLOY)
            m.box([x, 0.142, 0.025], [0.091, 0.022, 0.125], RUBBER)
            for z in (-0.033, 0.084):
                m.box([x, 0.175, z], [0.075, 0.07, 0.025], RUBBER)
    with m.part("rack_beam"):
        m.box([0, 0.055, 0.023], [1.035, 0.044, 0.049], ALLOY)
    outline = wing["section"][::-1]
    span_marks = [0, 0.53, 0.60, 0.68, 0.75, 0.83, 0.9, wing["tip_start"] / semispan, 1]
    for side in (-1, 1):
        with m.part("wing_left" if side < 0 else "wing_right"):
            rings = []
            for frac in sorted(side * s for s in span_marks):
                span = frac * semispan
                ring = []
                for u, thickness in outline:
                    x = span
                    if abs(span) > wing["tip_start"]:
                        scale = (abs(span) - wing["tip_start"]) / (semispan - wing["tip_start"])
                        edge = (1 - u) * wing["tip_le_span"] + u * semispan
                        x = math.copysign(wing["tip_start"] + scale * (edge - wing["tip_start"]), span)
                    ring.append(
                        [
                            x,
                            floor + u * wing["chord"],
                            abs(x) * math.tan(math.radians(wing["dihedral_deg"])) + thickness * wing["chord"],
                        ]
                    )
                rings.append(ring)
            for near, far in zip(rings, rings[1:]):
                for i in range(len(outline)):
                    j = (i + 1) % len(outline)
                    frac = abs(near[i][0] + far[i][0]) / (2 * semispan)
                    chord = (outline[i][0] + outline[j][0]) / 2
                    col = palette["red"]
                    if 0.53 <= frac <= 0.90:
                        col = palette["white"]
                        if (0.68 <= frac <= 0.75 and 0.21 <= chord <= 0.81) or (
                            0.60 <= frac <= 0.83 and 0.4 <= chord <= 0.62
                        ):
                            col = palette["black"]
                    m.face([near[i], near[j], far[j], far[i]], col)
            tip = rings[0][::-1] if side < 0 else rings[-1]
            m.face(tip, palette["red"])


def chair(m):
    with m.part("folded_canvas"):
        m.box([0, 0.55, 0.0], [0.43, 0.62, 0.052], TEAL)
    for sign in (-1, 1):
        with m.part(f"chair_rail_{sign}"):
            for z in (-0.056, 0.074):
                m.box([sign * 0.226, 0.012, z], [0.031, 0.024, 0.036], RUBBER)
            m.tube((sign * 0.226, 0.013, -0.056), (sign * 0.226, 0.906, 0.018), 0.013, 0.013, ALLOY, 6)
            m.tube((sign * 0.226, 0.013, 0.074), (sign * 0.226, 0.55, -0.035), 0.013, 0.013, GRAPHITE, 6)
    with m.part("carry_grip"):
        m.tube((-0.226, 0.889, 0.016), (0.226, 0.889, 0.016), 0.013, 0.013, ALLOY, 6)


def exterior_fittings(m, name):
    """Small visible fittings inside the existing equipment footprint."""
    if name.endswith("_cart"):
        for x in (-.47, .47):
            for sign in (-1, 1):
                z = sign*.215
                # A spun hub with an axle nut, held by two wheel-fork cheeks.
                m.tube((x,.076,z+sign*.027), (x,.076,z+sign*.032), .033,.028, IVORY, m.sides)
                m.tube((x,.076,z+sign*.032), (x,.076,z+sign*.038), .012,.012, ALLOY, 6)
                if m.tier == 2:
                    for offset in (-.033, .033):
                        m.box([x, .122, z+offset], [.033,.088,.007], ALLOY)
        if m.tier == 2:
            for x in (-.29, .29):
                m.box([x,.382,.158], [.078,.046,.018], ALLOY)
                m.box([x,.382,.170], [.045,.023,.006], ORANGE)
            for z in (-.16, .16):
                m.tube((-.51,.181,z), (.51,.181,z), .012,.012, ALLOY, 12)
    elif name == "folded_chair":
        for sign in (-1, 1):
            m.tube((sign*.213,.39,0), (sign*.244,.39,0), .022,.019, ALLOY, m.sides)
            m.box([sign*.197,.55,-.029], [.012,.60,.008], BLUE)
        if m.tier == 2:
            for row in range(4):
                m.tube((-.19,.26+row*.009,-.031), (.19,.26+row*.009,-.031), .003,.003, TEAL, 8)
    elif name == "wing_rack":
        for x in (-.48, .48):
            for z in (-.062,.111):
                m.tube((x,.15,z), (x,.15,z+.010), .014,.014, ALLOY, m.sides)
            if m.tier == 2:
                for side in (-1, 1):
                    m.tube((x,.082,.025), (x+side*.079,.056,.025), .008,.008, ALLOY, 12)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--gltfpack", default=os.getenv("GLTFPACK", "gltfpack"), help="meshoptimizer v0.25 executable")
    args = parser.parse_args()
    check = args.check
    parts = {}
    outputs = {}
    builders = {
        "heli": helicopter,
        "blimp_cart": lambda m: loaded_trolley(m, True),
        "fuselage_cart": lambda m: loaded_trolley(m, False),
        "folded_chair": chair,
        "wing_rack": wing_rack,
    }
    for name, build in builders.items():
        for tier, suffix in enumerate(("", "_medium", "_detail")):
            mesh = Prop(tier)
            if tier and name == "heli":
                mesh.box([0, .005, 0], [.83, .01, .37], GRAPHITE)
                outputs[OUT / (name + suffix + ".glb")] = bake_bench_helicopter(ROOT, mesh.glb("mat"), tier, args.gltfpack)
                continue
            build(mesh)
            if tier:
                exterior_fittings(mesh, name)
            assert np.isfinite(mesh.pos).all() and np.isfinite(mesh.norm).all()
            assert abs(np.min(mesh.pos, axis=0)[1]) < 1e-6, f"{name} must rest on its support plane"
            assert len(mesh.indices) // 3 < (2000, 5000, 12000)[tier], name
            path = OUT / (name + suffix + ".glb")
            raw = mesh.glb(name)
            header_len = struct.unpack_from("<I", raw, 12)[0]
            doc = json.loads(raw[20 : 20 + header_len])
            doc["asset"]["generator"] = "OpenRC SC-09-R3 bake_pit_equipment.py"
            doc["materials"] = [
                dict(name="Pit equipment", pbrMetallicRoughness=dict(metallicFactor=0, roughnessFactor=0.78))
            ]
            doc["meshes"][0]["primitives"][0]["material"] = 0
            header = json.dumps(doc, separators=(",", ":")).encode()
            header += b" " * (-len(header) % 4)
            binary = raw[20 + header_len :]
            outputs[path] = (
                struct.pack("<4sIII4s", b"glTF", 2, 20 + len(header) + len(binary), len(header), b"JSON")
                + header
                + binary
            )
            if tier == 0:
                parts[name] = mesh.parts

    outputs[ROOT / "app/data/club_pit_contacts.json"] = (json.dumps(parts, indent=1) + "\n").encode()
    for path, data in outputs.items():
        if check:
            if not path.exists() or path.read_bytes() != data:
                raise SystemExit("Stale pit asset: " + str(path))
        else:
            path.write_bytes(data)
    print(f"Verified {len(outputs)} Club pit assets" if check else f"Wrote {len(outputs)} Club pit assets")


if __name__ == "__main__":
    main()
