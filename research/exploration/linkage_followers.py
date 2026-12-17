"""MGS-17: pushrods that follow their linkage, derived from a pack's own mechanism tracks (pure Python).

The masters' rigs turn the elevator and rudder servo arms, horns and clevises, but leave the long continuous
pushrods where they are, so at full throw the horn-end clevis pulls 6 to 12 mm off the rod and the elevator horn
swings through it (research/exploration/assembly_audit.py). In a real linkage the rod is carried by both ends.

For each rod in RODS, at every sample of its mechanism: the servo-end anchor's pivot a and the horn-end anchor's
pivot b come from their recorded tracks; the rod turns by the smallest rotation taking (b0 - a0) to (b - a) and
keeps its servo end on a. Its track is written in the pack's own form, [dx, dy, dz, qx, qy, qz, qw] about its seat.

    python3 research/exploration/linkage_followers.py <pack.json> [--check]
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

# (mechanism, rod part id, servo-end anchor id, horn-end anchor id)
RODS = (
    ("elevator", "v40_varilla_continua_elevador_der", "v34_keeper_servo_elevador_der", "v34_clevis_cuerpo_elevador_der"),
    ("elevator", "v40_varilla_continua_elevador_izq", "v34_keeper_servo_elevador_izq", "v34_clevis_cuerpo_elevador_izq"),
    ("rudder", "v40_varilla_continua_timon", "v34_keeper_servo_timon", "v34_clevis_cuerpo_timon"),
)
SOURCE = "research/exploration/linkage_followers.py"


def _sub(a, b):
    return [x - y for x, y in zip(a, b)]


def _add(a, b):
    return [x + y for x, y in zip(a, b)]


def _cross(a, b):
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


def _dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def _norm(a):
    length = math.sqrt(_dot(a, a))
    return [x / length for x in a]


def between(u, v):
    """Unit quaternion (x, y, z, w) of the smallest rotation taking direction u to direction v."""
    u, v = _norm(u), _norm(v)
    axis = _cross(u, v)
    w = 1.0 + _dot(u, v)
    q = [axis[0], axis[1], axis[2], w]
    length = math.sqrt(_dot(q, q))
    return [x / length for x in q]


def rotate(q, v):
    x, y, z, w = q
    t = [2 * (y * v[2] - z * v[1]), 2 * (z * v[0] - x * v[2]), 2 * (x * v[1] - y * v[0])]
    return [v[0] + w * t[0] + (y * t[2] - z * t[1]), v[1] + w * t[1] + (z * t[0] - x * t[2]),
            v[2] + w * t[2] + (x * t[1] - y * t[0])]


def follow(pack):
    """Adds or replaces the rods' tracks in their mechanisms; returns the ids written."""
    seats = {p["id"]: p["seat"] for p in pack["parts"]}
    mechanisms = {m["id"]: m for m in pack.get("mechanisms", [])}
    written = []
    for mechanism_id, rod, servo_end, horn_end in RODS:
        mechanism = mechanisms.get(mechanism_id)
        if mechanism is None or rod not in seats or servo_end not in seats or horn_end not in seats:
            continue
        tracks = mechanism["parts"]
        if servo_end not in tracks or horn_end not in tracks:
            continue
        a0, b0, c = seats[servo_end], seats[horn_end], seats[rod]
        rest = _sub(b0, a0)
        samples = []
        for sa, sb in zip(tracks[servo_end], tracks[horn_end]):
            a, b = _add(a0, sa[:3]), _add(b0, sb[:3])
            q = between(rest, _sub(b, a))
            if q[3] < 0.0:
                q = [-x for x in q]
            centre = _add(a, rotate(q, _sub(c, a0)))
            samples.append([round(v, 6) + 0.0 for v in _sub(centre, c)] + [round(v, 7) + 0.0 for v in q])
        tracks[rod] = samples
        mechanism["parts"] = dict(sorted(tracks.items()))
        written.append(rod)
    return written


def main():
    args = sys.argv[1:]
    path = Path(args[0])
    pack = json.loads(path.read_text(encoding="utf-8"))
    before = json.dumps(pack, ensure_ascii=False, indent=1)
    written = follow(pack)
    after = json.dumps(pack, ensure_ascii=False, indent=1)
    print("LINKAGE_FOLLOWERS %s: %s" % (path.name, ", ".join(written) or "none"))
    if "--check" in args:
        sys.exit(0 if before == after else 1)
    path.write_text(after + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
