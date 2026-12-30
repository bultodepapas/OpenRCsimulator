"""Shared R3 datum, turbine outlet installation and estimated retraction paths."""

import json
from math import cos, pi, sin
from pathlib import Path

DIMENSIONS = json.loads(Path(__file__).with_name("dimensions.json").read_text())
DRAWING = DIMENSIONS["drawing"]
UNIT = DIMENSIONS["length"]["value"] / 1000 / DRAWING["length"]
STEPS = 16
ROLES = ("left", "right", "nose")
# Estimated RC hot pipe inclination, independent of the cosmetic TF34 shell.
EXHAUST_UP_DEG = 5.0


def model(x, station, height):
    """R3 drawing coordinates to metres right, up and aft of the root LE."""
    return [x * UNIT, height * UNIT, (station - DRAWING["wing_le"]) * UNIT]


def hot_outlet(x, station, height):
    """Burner tube rim in turbines.py, relative to its R3 intake reference."""
    return model(x, station + 230.25, height - 10.1)


def pivots():
    """The installed gear set folds forwards into the two fairings and nose.

    Trunnion positions and travel are estimates. The main tires remain partly
    exposed. The nose folds just past horizontal to clear the curved chin.
    Each tuple is (model origin, rotation axis, fully stowed angle in degrees).
    """
    out = {}
    for sign, role in ((-1, "left"), (1, "right")):
        out["retract_" + role] = (model(sign * DRAWING["leg_offset"], 547, -25), 0, 90)
        out["door_" + role] = (model(sign * 182, 579, -16), 0, 90)
    out["retract_nose"] = (model(22, 204, -16), 0, 105)
    out["door_nose"] = (model(22, 246, -20), 0, 90)
    out["door_cheek"] = (model(34, 105, -19), 2, -90)
    return out


def samples():
    rows = []
    for i in range(STEPS + 1):
        extension = i / STEPS
        nodes = {}
        for name, (origin, axis, degrees) in pivots().items():
            # Clear the doors first when lowering, and close them last on retraction.
            travel = min(1.0, extension * 2) if name.startswith("door_") else extension
            half_angle = degrees * (1 - travel) * pi / 360
            rotation = [cos(half_angle), 0.0, 0.0, 0.0]
            rotation[axis + 1] = sin(half_angle)
            nodes[name] = dict(translation=origin, rotation_wxyz=rotation)
        rows.append(dict(extension=extension, nodes=nodes))
    return rows


def wheel_paths():
    """World-down contacts in the upright model frame, from stowed to deployed."""
    rows = samples()
    paths = {}
    for role, (x, station, height, radius) in zip(ROLES, DRAWING["wheels"]):
        centers, contacts = [], []
        paths[role] = dict(center_model=centers, contact_model=contacts, radius_m=radius * UNIT)
        for row in rows:
            pose = row["nodes"]["retract_" + role]
            _, y, z = pose["translation"]
            w, q, _, _ = pose["rotation_wxyz"]
            arm = height * UNIT - y
            assert abs(z - model(x, station, height)[2]) < 1e-10
            cy, cz = y + (1 - 2 * q * q) * arm, z + 2 * q * w * arm
            centers.append([x * UNIT, cy, cz])
            contacts.append([x * UNIT, cy - radius * UNIT, cz])
    return paths
