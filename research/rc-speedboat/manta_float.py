"""Still-water displacement screen for the unmodified Manta 720 Blender export."""
import argparse
import csv
import json
import sys
from pathlib import Path

import numpy as np
from scipy.optimize import root
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

RHO = 998.0  # Same water as Sprint. Geometry in metres, +X right, +Y up, +Z aft.


def geometry(path):
    data = path.read_bytes()
    size = int.from_bytes(data[12:16], "little")
    doc = json.loads(data[20:20 + size])
    nodes = {n["name"]: n for n in doc["nodes"]}
    for key in ("boat", "hull", "rudder_hinge", "propeller"):
        if {"matrix", "rotation", "scale"} & nodes[key].keys():
            raise ValueError("Expected untransformed Blender axes")
    if any("translation" in nodes[k] for k in ("boat", "hull")):
        raise ValueError("Expected hull in boat coordinates")
    prop = np.array(nodes["rudder_hinge"]["translation"]) + nodes["propeller"]["translation"]

    def unpack(index):
        acc = doc["accessors"][index]
        view = doc["bufferViews"][acc["bufferView"]]
        dtype = {5123: "<u2", 5125: "<u4", 5126: "<f4"}[acc["componentType"]]
        width = {"VEC3": 3, "SCALAR": 1}[acc["type"]]
        if "byteStride" in view or "sparse" in acc:
            raise ValueError("Expected tightly packed export")
        offset = 28 + size + view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        return np.frombuffer(data, dtype, width * acc["count"], offset).reshape(-1, 3)

    # Reconnect the material seams. Identify the two long closed floats and
    # the central bridge independently of material names and triangle order.
    mesh = doc["meshes"][nodes["hull"]["mesh"]]
    faces = np.concatenate([unpack(p["attributes"]["POSITION"])[unpack(p["indices"])]
                            for p in mesh["primitives"]])
    vertices, inverse = np.unique(faces.reshape(-1, 3), axis=0, return_inverse=True)
    ids = inverse.reshape(-1, 3)
    graph = coo_matrix((np.ones(ids.size), (ids.ravel(), np.roll(ids, 1, axis=1).ravel())),
                       shape=(len(vertices),) * 2)
    count, labels = connected_components(graph, directed=False)
    floats, bridges = [], []
    for i in range(count):
        points = vertices[labels == i]
        beam, _, length = np.ptp(points, axis=0)
        if 0.719 < length < 0.721:
            component = ids[labels[ids[:, 0]] == i]
            edges = np.stack([component.ravel(), np.roll(component, 1, axis=1).ravel()], axis=1)
            if not np.array_equal(np.unique(edges, axis=0), np.unique(edges[:, ::-1], axis=0)) or \
                    len(np.unique(edges, axis=0)) != len(edges):
                raise ValueError("Float is open or inconsistently wound")
            floats.append(vertices[component].astype(float))
        elif 0.239 < beam < 0.241 and 0.53 < length < 0.55:
            bridges.append(points.astype(float))
    if len(floats) != 2 or len(bridges) != 1:
        raise ValueError("Expected two Manta floats and one bridge")
    return sorted(floats, key=lambda t: t[:, :, 0].mean()), bridges[0], prop


def integrals(tri):
    """Signed volume and first moments under Y=0. The cap contributes zero."""
    y = tri[:, :, 1]
    wet = (y <= 0).sum(axis=1)
    partial = (wet == 1) | (wet == 2)
    # Add the wet corner of a mostly dry face or remove the dry corner
    # of a mostly wet one. Cyclic permutations preserve winding.
    one = wet[partial] == 1
    heights = y[partial]
    k = np.where(one, heights.argmin(axis=1), heights.argmax(axis=1))
    section = tri[partial]
    a, b, c = (section[np.arange(len(k)), (k + j) % 3] for j in range(3))

    def cut(point):
        return a - (point - a) * (a[:, 1] / (point[:, 1] - a[:, 1]))[:, None]

    corners = np.stack([a, cut(b), cut(c)], axis=1)
    pieces = np.concatenate([tri[wet >= 2], corners])
    v = np.einsum("ij,ij->i", pieces[:, 0], np.cross(pieces[:, 1], pieces[:, 2])) / 6
    v[(wet >= 2).sum():] *= np.where(one, 1, -1)
    return np.r_[v.sum(), v @ pieces.sum(axis=1) / 4]


def solve(geometry_data, mass, heel_deg, cg_aft_mm):
    floats, bridge, shaft = geometry_data
    r = np.radians(heel_deg)
    roll = np.array([[np.cos(r), np.sin(r), 0], [-np.sin(r), np.cos(r), 0], [0, 0, 1]])
    cg = np.array([0, 0, cg_aft_mm / 1000])

    def transform(h, p):
        pitch = np.array([[1, 0, 0], [0, np.cos(p), -np.sin(p)], [0, np.sin(p), np.cos(p)]])
        return lambda points: points @ (pitch @ roll).T - [0, h, 0]

    def residual(x):
        rotate = transform(*x)
        v, _, _, mz = sum(integrals(rotate(f)) for f in floats)
        return RHO * np.array([v, mz - v * rotate(cg)[2]]) - [mass, 0]

    result = root(residual, [-0.015, 0.0])
    if not result.success or max(abs(residual(result.x))) > 1e-8:
        raise ValueError("Heave and pitch failed to balance")
    h, p = result.x
    rotate = transform(h, p)
    left, right = [RHO * integrals(rotate(f))[0] for f in floats]
    center = bridge[np.abs(bridge[:, 0]) < 1e-6]
    return dict(mass_kg=mass, cg_aft_mm=cg_aft_mm, heel_deg=heel_deg,
                origin_height_mm=-1000*h, bow_up_deg=np.degrees(p),
                port_pct=100*left/mass, starboard_pct=100*right/mass,
                shaft_depth_mm=-1000*rotate(shaft)[1],
                bridge_center_gap_mm=1000*rotate(center)[:, 1].min(),
                bridge_inner_gap_mm=1000*rotate(bridge[np.abs(bridge[:, 0]) <= 0.085001])[:, 1].min())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("glb", type=Path)
    geo = geometry(parser.parse_args().glb)
    # Hypotheses only. Hold heel externally, balance trim and displacement.
    rows = [solve(geo, m, 0, 0) for m in (1.4, 1.8, 2.2)]
    rows += [solve(geo, 1.8, 0, aft) for aft in (-20, 20)]
    for angle in (2, 4, 6, 8, 10, 12):
        row = solve(geo, 1.8, angle, 0)
        mirrored = solve(geo, 1.8, -angle, 0)
        if abs(row["port_pct"] - mirrored["starboard_pct"]) > 0.01:
            raise ValueError("Port and starboard mismatch")
        rows.append(row)
    out = csv.DictWriter(sys.stdout, fieldnames=rows[0].keys())
    out.writeheader()
    for row in rows:
        out.writerow({key: round(val, 4) for key, val in row.items()})


if __name__ == "__main__":
    main()
