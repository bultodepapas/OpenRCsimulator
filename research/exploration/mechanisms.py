"""XPL-06 / XPL-07: measure a master's own rigs as exploration-pack mechanisms (runs inside Blender).

A mechanism is one control of the source file (the engine's throttle, choke or crank; the airframe's control
surfaces) sampled at fixed values. For every sample the master is settled and each part's rigid motion
relative to its rest pose is recorded in the pack's model frame:

    parts[part_id][k] = [dx, dy, dz, qx, qy, qz, qw]

where (dx, dy, dz) moves the part's pivot (its rest bounding-box centre, the pack's "seat") and q turns the part
about that pivot. Parts that never move are left out. Effect parts record visibility per sample instead.
Nothing is authored here: the motion is whatever the file's drivers and actions produce.
"""
from __future__ import annotations

import math

from mathutils import Matrix, Vector

POSITION_EPSILON = 2e-5  # m: smaller motions are numerical noise
ANGLE_EPSILON = 1e-4  # rad


def pivot(obj, rest):
    """The rest bounding-box centre in Blender world coordinates (the exporters' part pivot)."""
    corners = [rest @ Vector(c) for c in obj.bound_box]
    return sum(corners, Vector()) / 8


def sample(objects, rest, values, apply, to_model_vector, to_model_rotation, effects=(), centres=None):
    """Sample one control.

    objects: Blender objects to watch, keyed by part id {part_id: obj}; rest: {obj.name: rest world matrix};
    values: control values; apply(value): sets the control and settles the scene;
    to_model_vector(Vector) -> [x, y, z]: Blender world vector to the model frame (linear part, with scale);
    to_model_rotation: 3x3 rotation taking Blender world axes to model axes; effects: part ids that record
    visibility; centres: {part_id: pivot in Blender world} (default: each object's rest bounding-box centre).
    Returns (parts, visibility).
    """
    centres = centres or {pid: pivot(obj, rest[obj.name]) for pid, obj in objects.items()}
    tracks = {pid: [] for pid in objects}
    visibility = {pid: [] for pid in effects}
    conversion = to_model_rotation
    for value in values:
        apply(value)
        for pid, obj in objects.items():
            if pid in visibility:
                visibility[pid].append(0 if obj.hide_viewport or obj.hide_get() else 1)
                continue
            motion = obj.matrix_world @ rest[obj.name].inverted()
            centre = centres[pid]
            delta = motion @ centre - centre
            rotation = conversion @ motion.to_3x3().normalized() @ conversion.transposed()
            q = rotation.to_quaternion().normalized()
            if q.w < 0.0:
                q.negate()
            tracks[pid].append([*to_model_vector(delta), round(q.x, 7) + 0.0, round(q.y, 7) + 0.0,
                                round(q.z, 7) + 0.0, round(q.w, 7) + 0.0])
    moving = {}
    for pid, track in tracks.items():
        if not track:
            continue
        travel = max(math.sqrt(s[0] ** 2 + s[1] ** 2 + s[2] ** 2) for s in track)
        angle = max(2.0 * math.acos(min(1.0, abs(s[6]))) for s in track)
        if travel > POSITION_EPSILON or angle > ANGLE_EPSILON:
            moving[pid] = track
    shown = {pid: v for pid, v in visibility.items() if any(v) and not all(v)}
    return moving, shown


def rounded(v, digits=6):
    return [round(c, digits) + 0.0 for c in v]


__all__ = ["sample", "pivot", "rounded", "Matrix"]
