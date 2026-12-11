"""Exercise the offline simplifier's protected components and input validation."""
from __future__ import annotations

import argparse
import math
from pathlib import Path
import struct
import subprocess
import tempfile


def pack_triangle(triangle):
    return tuple(struct.pack("<fff", *point) for point in triangle)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("simplifier", type=Path, help="built simplify_casters executable")
    exe = str(parser.parse_args().simplifier.resolve())

    # One connected ellipsoid, plus disconnected sheets, a rod and a tiny tetrahedron.
    # A reorder is fine: every triangle of each protected component must remain exact.
    triangles = []
    rings, segments = 16, 32
    points = []
    for j in range(rings + 1):
        phi = math.pi * j / rings
        points.append([
            (math.sin(phi) * math.cos(2 * math.pi * i / segments), math.cos(phi),
             0.8 * math.sin(phi) * math.sin(2 * math.pi * i / segments))
            for i in range(segments)
        ])
    for j in range(rings):
        for i in range(segments):
            k = (i + 1) % segments
            triangles.extend([(points[j][i], points[j + 1][i], points[j][k]),
                              (points[j][k], points[j + 1][i], points[j + 1][k])])
    protected = []
    for y in range(9):
        for x in range(9):
            a, b, c, d = (10 + x, y, 0), (11 + x, y, 0), (10 + x, 1 + y, 0), (11 + x, 1 + y, 0)
            protected.extend([(a, b, c), (c, b, d)])
    # This plane has substantial extent on every world axis, so an AABB-only
    # thinness test misses it entirely.
    def inclined(x, y):
        return (50 + x, y, 60 + x + y)

    for y in range(9):
        for x in range(9):
            a, b, c, d = inclined(x, y), inclined(x + 1, y), inclined(x, y + 1), inclined(x + 1, y + 1)
            protected.extend([(a, b, c), (c, b, d)])
    # A diagonal square-section rod similarly has a non-thin AABB.
    sections = []
    for i in range(33):
        center = 100 + 0.2 * i
        sections.append([(center + s * 0.002 + t * 0.002, center - s * 0.002 + t * 0.002,
                          center - t * 0.004) for s, t in [(1, 1), (1, -1), (-1, -1), (-1, 1)]])
    for i in range(len(sections) - 1):
        for side in range(4):
            other = (side + 1) % 4
            a, b, c, d = sections[i][side], sections[i][other], sections[i + 1][side], sections[i + 1][other]
            protected.extend([(a, b, c), (c, b, d)])
    a, b, c, d = (30, 0, 0), (30.001, 0, 0), (30, 0.001, 0), (30, 0, 0.001)
    protected.extend([(a, b, c), (a, d, b), (b, d, c), (c, d, a)])
    triangles.extend(protected)

    with tempfile.TemporaryDirectory(prefix="openrc-shadow-simplifier-") as folder:
        source, destination = Path(folder) / "in", Path(folder) / "out"
        source.write_bytes(struct.pack("<I", len(triangles) * 3)
                           + b"".join(b"".join(pack_triangle(triangle)) for triangle in triangles))
        subprocess.run([exe, str(source), str(destination)], check=True)
        blob = destination.read_bytes()
        vertex_count, index_count = struct.unpack_from("<II", blob)
        assert 0 < vertex_count <= len(triangles) * 3
        assert 0 < index_count < len(triangles) * 3 and index_count % 3 == 0
        assert len(blob) == 8 + vertex_count * 12 + index_count * 4
        positions = [blob[8 + 12 * i:8 + 12 * (i + 1)] for i in range(vertex_count)]
        indices = struct.unpack_from(f"<{index_count}I", blob, 8 + 12 * vertex_count)
        assert all(index < vertex_count for index in indices)
        output = {tuple(positions[k] for k in indices[j:j + 3]) for j in range(0, index_count, 3)}
        expected = {pack_triangle(triangle) for triangle in protected}
        assert expected <= output, f"lost {len(expected - output)} protected triangles"

        for contents in [b"", struct.pack("<I", 1), struct.pack("<I", 3) + bytes(8),
                         struct.pack("<I", 9_999_999),
                         struct.pack("<I", 3) + struct.pack("<fff", math.nan, 0, 0) * 3]:
            source.write_bytes(contents)
            assert subprocess.run([exe, str(source), str(destination)], capture_output=True).returncode != 0
    print("SHADOW SIMPLIFIER: protected geometry and invalid inputs passed")


if __name__ == "__main__":
    main()
