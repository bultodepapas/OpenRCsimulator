"""Mesh toolkit for the P-51D Blender generator.

All coordinates are the app's model frame: metres, +X right, +Y up, -Z nose, origin at the centreline wing leading edge on
the thrust line. `C` converts to Blender (Z up) when an object is created; the glTF exporter converts back.
"""
import json
import math
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

ASSET = Path(__file__).resolve().parents[1]
D = json.loads((ASSET / "geometry.json").read_text(encoding="utf-8"))
S = float(D["scale"]["factor"])  # full-size metres -> model metres
C = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)
C4 = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
RAD = math.pi / 180.0


def v3(*a):
    return np.array(a, float)


def unit(a):
    a = np.asarray(a, float)
    return a / max(np.linalg.norm(a), 1e-12)


def lerp(a, b, t):
    return a + (b - a) * t


def smoothstep(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


class Curve:
    """Shape-preserving cubic through (x, y) points; linear continuation of the end slopes is not used: ends clamp."""

    def __init__(self, points):
        p = np.array(points, float)
        self.x, self.y = p[:, 0], p[:, 1]
        h, d = np.diff(self.x), np.diff(self.y) / np.diff(self.x)
        m = np.zeros(len(p))
        for i in range(1, len(p) - 1):
            if d[i - 1] * d[i] > 0:
                w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
                m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])
        m[0] = 1.5 * d[0] - 0.5 * m[1] if len(p) > 2 else d[0]
        m[-1] = 1.5 * d[-1] - 0.5 * m[-2] if len(p) > 2 else d[-1]
        self.m = m

    def __call__(self, x):
        x = np.clip(np.asarray(x, float), self.x[0], self.x[-1])
        i = np.clip(np.searchsorted(self.x, x, side="right") - 1, 0, len(self.x) - 2)
        h = self.x[i + 1] - self.x[i]
        t = (x - self.x[i]) / h
        return ((2 * t**3 - 3 * t**2 + 1) * self.y[i] + (t**3 - 2 * t**2 + t) * h * self.m[i]
                + (-2 * t**3 + 3 * t**2) * self.y[i + 1] + (t**3 - t**2) * h * self.m[i + 1])


def fair_matrix(x, weight, stiff, h=0.02):
    """Fairing of measured stations: X, M so that M @ values is a curve on the even grid X with continuous curvature.

    It is a spline in tension of the third derivative: least squares to the stations, `stiff` (a number or a function of X)
    against jerk. A draughtsman's batten does the same, and reflections stay smooth where a curve through every point ripples.
    """
    x, w = np.asarray(x, float), np.broadcast_to(np.asarray(weight, float), np.shape(x))
    n = int(round((x[-1] - x[0]) / h)) + 1
    X = np.linspace(x[0], x[-1], n)
    h = X[1] - X[0]
    A = np.zeros((len(x), n))
    i, c = cubic(X, x)
    for k in range(4):
        A[np.arange(len(x)), i + k] += c[k]
    J = np.diff(np.eye(n), 3, axis=0) / h ** 3
    s = np.broadcast_to(np.asarray(stiff(X[:-3] + 1.5 * h) if callable(stiff) else stiff, float), (n - 3,))
    return X, np.linalg.solve(A.T @ (w[:, None] * A) + h * J.T @ (s[:, None] * J), A.T * w)


def cubic(X, x):
    """First index and the four weights of a smooth cubic (Catmull-Rom) on the even grid X."""
    h = X[1] - X[0]
    i = np.clip(np.floor((np.asarray(x, float) - X[0]) / h).astype(int), 1, len(X) - 3)
    t = (x - X[i]) / h
    return i - 1, .5 * np.array([-t + 2 * t**2 - t**3, 2 - 5 * t**2 + 3 * t**3, t + 4 * t**2 - 3 * t**3, t**3 - t**2])


class Fair:
    """Fair curve near (x, y) points (see fair_matrix); the ends clamp. stiff is relative to the cube of the curve's length."""

    def __init__(self, points, stiff=1e-7, pin=1.0, n=241):
        p = np.array(points, float)
        L = p[-1, 0] - p[0, 0]
        w = np.gradient(p[:, 0]) / L
        w[[0, -1]] *= pin
        u = (p[:, 0] - p[0, 0]) / L
        self.X, M = fair_matrix(u, w, stiff, 1.0 / (n - 1))
        self.x0, self.L, self.Y = p[0, 0], L, M @ p[:, 1]
        self.error = float(np.abs(self(p[:, 0]) - p[:, 1]).max())

    def __call__(self, x):
        u = np.clip((np.asarray(x, float) - self.x0) / self.L, 0, 1)
        i, c = cubic(self.X, u)
        return sum(c[k] * self.Y[i + k] for k in range(4))


def godot_monotone(points, x):
    """p51d_model.gd monotone(): the curve the native surfaces and the physics data use (flat end tangents)."""
    n = len(points)
    if x <= points[0][0]:
        return points[0][1]
    if x >= points[-1][0]:
        return points[-1][1]
    i = 0
    while x > points[i + 1][0]:
        i += 1

    def sec(k):
        return (points[k + 1][1] - points[k][1]) / (points[k + 1][0] - points[k][0])

    def tan(k):
        if k in (0, n - 1):
            return 0.0
        a, b = sec(k - 1), sec(k)
        if a * b <= 0:
            return 0.0
        h0, h1 = points[k][0] - points[k - 1][0], points[k + 1][0] - points[k][0]
        return 3 * (h0 + h1) / ((2 * h1 + h0) / a + (h1 + 2 * h0) / b)
    h = points[i + 1][0] - points[i][0]
    t = (x - points[i][0]) / h
    return ((2 * t**3 - 3 * t**2 + 1) * points[i][1] + (t**3 - 2 * t**2 + t) * h * tan(i)
            + (-2 * t**3 + 3 * t**2) * points[i + 1][1] + (t**3 - t**2) * h * tan(i + 1))


def resample(poly, n, closed=False):
    """n points at equal arc length along an open polyline (ends kept)."""
    p = np.asarray(poly, float)
    if closed:
        p = np.vstack([p, p[:1]])
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
    t = np.linspace(0, s[-1], n + 1)[:-1] if closed else np.linspace(0, s[-1], n)
    return np.stack([np.interp(t, s, p[:, k]) for k in range(p.shape[1])], 1)


class Mesh:
    """Polygon accumulator with a material slot per face."""

    def __init__(self):
        self.v, self.f, self.m = [], [], []
        self.sharp = 38.0

    def add(self, verts, faces, mat):
        b = len(self.v)
        self.v.extend(np.asarray(verts, float).tolist())
        self.f.extend([tuple(b + i for i in f) for f in faces])
        self.m.extend([mat] * len(faces) if isinstance(mat, str) else mat)
        return self

    def grid(self, rows, mat, close_u=False, close_v=False, skip=None):
        """Quads between rows of points (rows x cols x 3). skip(i, j) drops a cell; mat may be a function of (i, j)."""
        g = np.asarray(rows, float)
        r, c = g.shape[:2]
        faces, mats = [], []
        for i in range(r if close_v else r - 1):
            for j in range(c if close_u else c - 1):
                if skip and skip(i, j):
                    continue
                a, b = i * c + j, i * c + (j + 1) % c
                d, e = ((i + 1) % r) * c + (j + 1) % c, ((i + 1) % r) * c + j
                faces.append((a, b, d, e))
                mats.append(mat if isinstance(mat, str) else mat(i, j))
        return self.add(g.reshape(-1, 3), faces, mats)

    def cap(self, ring, mat, centre=None):
        ring = np.asarray(ring, float)
        c = ring.mean(0) if centre is None else np.asarray(centre, float)
        n = len(ring)
        return self.add(np.vstack([ring, c]), [(i, (i + 1) % n, n) for i in range(n)], mat)

    def loft(self, rings, mat, caps=(True, True)):
        self.grid(rings, mat, close_u=True)
        for end, on in ((0, caps[0]), (-1, caps[1])):
            if on:
                self.cap(rings[end], mat if isinstance(mat, str) else mat(0 if end == 0 else len(rings) - 2, 0))
        return self

    def tube(self, path, radius, mat, n=12, caps=(True, True), squash=None, up=None):
        """Sweep of a circle (or ellipse: squash = (a, b) factors per point) along a path with parallel-transport frames."""
        p = np.asarray(path, float)
        k = len(p)
        r = np.full(k, radius, float) if np.isscalar(radius) else np.asarray(radius, float)
        t = np.array([unit(p[min(i + 1, k - 1)] - p[max(i - 1, 0)]) for i in range(k)])
        ref = np.asarray(up, float) if up is not None else (v3(0, 1, 0) if abs(t[0][1]) < 0.9 else v3(1, 0, 0))
        nrm = unit(ref - t[0] * np.dot(ref, t[0]))
        rings = []
        for i in range(k):
            nrm = unit(nrm - t[i] * np.dot(nrm, t[i]))
            bi = np.cross(t[i], nrm)
            sa, sb = (1, 1) if squash is None else (squash if np.isscalar(squash[0]) else squash[i])
            ang = np.arange(n) * 2 * math.pi / n
            rings.append(p[i] + r[i] * (np.outer(np.cos(ang) * sa, nrm) + np.outer(np.sin(ang) * sb, bi)))
        return self.loft(rings, mat, caps)

    def lathe(self, profile, mat, origin=(0, 0, 0), axis=(0, 0, 1), n=32, caps=(False, False)):
        """Revolves (axial, radius) points about axis through origin. mat may be a function of the profile segment."""
        ax = unit(axis)
        u = unit(np.cross(ax, v3(0, 1, 0) if abs(ax[1]) < 0.9 else v3(1, 0, 0)))
        w = np.cross(ax, u)
        ang = np.arange(n) * 2 * math.pi / n
        rings = [np.asarray(origin, float) + ax * a + max(r, 1e-6) * (np.outer(np.cos(ang), u) + np.outer(np.sin(ang), w)) for a, r in profile]
        return self.loft(rings, mat if isinstance(mat, str) else (lambda i, j: mat(i)), caps)

    def box(self, centre, size, mat, bevel=0.0, basis=None, seg=2):
        """Box with rounded edges (superellipse-free: a bevelled bmesh cube)."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for vert in bm.verts:
            vert.co = Vector([vert.co[i] * size[i] for i in range(3)])
        if bevel > 0:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel, min(size) * 0.49), segments=seg, affect="EDGES", profile=0.6)
        bm.verts.index_update()
        b = np.eye(3) if basis is None else np.asarray(basis, float)
        verts = np.array([vert.co[:] for vert in bm.verts]) @ b.T + np.asarray(centre, float)
        self.add(verts, [tuple(x.index for x in f.verts) for f in bm.faces], mat)
        bm.free()
        return self

    def merge(self, other, matrix=None):
        v = np.asarray(other.v, float)
        if matrix is not None:
            v = v @ np.asarray(matrix)[:3, :3].T + np.asarray(matrix)[:3, 3]
        return self.add(v, other.f, list(other.m))

    def mirrored(self):
        out = Mesh()
        out.sharp = self.sharp
        out.v = (np.asarray(self.v) * [-1, 1, 1]).tolist()
        out.f = [tuple(reversed(f)) for f in self.f]
        out.m = list(self.m)
        return out


def frame(origin=(0, 0, 0), basis=None):
    m = np.eye(4)
    m[:3, 3] = origin
    if basis is not None:
        m[:3, :3] = basis
    return m


def rot(axis, angle):
    a = unit(axis)
    k = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + math.sin(angle) * k + (1 - math.cos(angle)) * k @ k


# ---- frames of the app's node tree (p51d_model.gd) -----------------------------------------------------------------
W, T, G, P = D["wing"], D["tail"], D["gear"], D["propeller"]


def wing_frame(side):
    wing = frame((0, W["chord_plane_y"], W["le_z_root"]), rot((1, 0, 0), W["incidence_deg"] * RAD))
    return wing @ frame(basis=rot((0, 0, 1), side * W["dihedral_deg"] * RAD))


THRUST = frame((0, 0, D["spinner"]["back_z"]), rot((1, 0, 0), -P["down_thrust_deg"] * RAD))
PROP = THRUST @ frame((0, 0, P["z"] - D["spinner"]["back_z"]))


def apply(matrix, points):
    p = np.asarray(points, float)
    return p @ matrix[:3, :3].T + matrix[:3, 3]


# ---- native section laws, ported so the shells close on the native control surfaces ---------------------------------
def station_value(z, column):
    rows = D["fuselage_stations"]
    if z <= rows[0][0]:
        return rows[0][column]
    for a, b in zip(rows, rows[1:]):
        if z <= b[0]:
            return lerp(a[column], b[column], (z - a[0]) / (b[0] - a[0]))
    return rows[-1][column]


def native_profile(z, column):
    return godot_monotone([[s[0], s[column]] for s in D["fuselage_stations"]], z)


def half_thickness(x):
    pts = np.array(W["section"])
    return float(np.interp(x, pts[:, 0], pts[:, 1]))


_SMOOTH = Fair([(math.sqrt(q[0]), q[1]) for q in W["section"]], 1e-10, 10)


def smooth_thickness(x):
    """The same section without its corners: for shading only."""
    return float(_SMOOTH(math.sqrt(max(x, 0.0))))


def foil_ring(s, le, c, t_max, camber, x0, x1, bevel=False, shrink=1.0, swap=False, bevel_ratio=1.0, samples=22):
    tr = shrink * t_max / c
    start = x0 + bevel_ratio * half_thickness(x0) * tr if bevel else x0
    up, low = [], []
    for k in range(samples + 1):
        u = k / samples
        xc = lerp(start, x1, 0.5 - 0.5 * math.cos(math.pi * u)) if start <= 0 else lerp(start, x1, u)
        yc, h = 4 * camber * xc * (1 - xc) * c, half_thickness(xc) * tr * c
        up.append((s, yc + h, le + xc * c))
        low.append((s, yc - h, le + xc * c))
    ring = ([(s, 4 * camber * x0 * (1 - x0) * c, le + x0 * c)] if bevel else []) + up
    ring += [low[k] for k in range(samples, -1, -1) if not (k == 0 and x0 <= 0)]
    r = np.array(ring)
    return r[:, [1, 0, 2]] if swap else r


def round_factor(d, radius):
    if d >= radius:
        return 1.0
    u = 1 - d / radius
    return math.sqrt(max(1 - u * u, 0.0025))


def chord(span):
    return lerp(W["root_chord"], W["tip_chord"], span / (W["span"] / 2))


def le_z(span):
    return lerp(W["le_z_root"], W["le_z_tip"], span / (W["span"] / 2))


# Fair curve through the traced leading-edge extension (geometry.json root_extension); the trace itself steps by a pixel (2 mm).
_ROOT_EXT = Curve([(.1245, .0579), (.1310, .0462), (.1380, .0369), (.1488, .0279), (.1620, .0218), (.1800, .0170), (.2050, .0132), (.2350, .0096), (.2650, .0058), (.2900, .0024), (.3070, 0.0)])


def root_ext(span):
    return float(_ROOT_EXT(span)) if span < W["root_extension"][-1][0] else 0.0


def thickness_ratio(span):
    return lerp(W["root_thickness_ratio"], W["tip_thickness_ratio"], span / (W["span"] / 2))


def panel_x(x):
    return x / math.cos(W["dihedral_deg"] * RAD)


def wing_ring(x, x1=1.0, samples=22):
    """Fixed wing section with the root extension at signed projected station x (dihedral frame)."""
    span = abs(x)
    c_b, le_b, e = chord(span), le_z(span) - W["le_z_root"], root_ext(span)
    le, c = le_b - e, c_b + e
    f1 = (le_b + x1 * c_b - le) / c if x1 < 1 else 1.0
    return foil_ring(panel_x(x), le, c, c_b * thickness_ratio(span), W["camber_ratio"], 0.0, f1, samples=samples)


def wing_skin(x, z, upper, thickness=half_thickness):
    """Point on the wing skin above/below (x, z) of the dihedral frame."""
    span = abs(x)
    c_b, le_b, e = chord(span), le_z(span) - W["le_z_root"], root_ext(span)
    le, c = le_b - e, c_b + e
    f = min(max((z - le) / c, 0.0), 1.0)
    h = thickness(f) * thickness_ratio(span) * c_b
    return v3(panel_x(x), 4 * W["camber_ratio"] * f * (1 - f) * c + (h if upper else -h), z)


def upper_z_at(y, rising):
    pts = T["upper_outline"]
    i = max(range(len(pts)), key=lambda k: pts[k][1])
    lo, hi = (pts[0][0], pts[i][0]) if rising else (pts[i][0], pts[-1][0])
    for _ in range(40):
        mid = 0.5 * (lo + hi)
        if (godot_monotone(pts, mid) < y) == rising:
            lo = mid
        else:
            hi = mid
    return 0.5 * (lo + hi)


HINGE = T["rudder_hinge_z"]
CUT_GAP = 0.0025


def hinge_radius(y):
    a = native_profile(HINGE, 2) if y >= 0 else -native_profile(HINGE, 3)
    n = station_value(HINGE, 4 if y >= 0 else 5)
    v = abs(y) / a
    return 0.0 if v >= 1 else native_profile(HINGE, 1) * (1 - v**n) ** (1 / n)


def cone_top_y():
    return native_profile(HINGE, 2) - 0.0005


def cut_radius(y):
    top, base = cone_top_y(), godot_monotone(T["lower_outline"], HINGE) + 0.003
    if top < y <= native_profile(HINGE, 2) + 0.006:
        return hinge_radius(top)
    return hinge_radius(base) if y < base else hinge_radius(y)


def fixed_cut_z(x, y):
    r = cut_radius(y) + CUT_GAP
    return -math.sqrt(max(r * r - x * x, 0.0))


def fin_ring(y, samples=22):
    """Fixed fin section at height y in the fin frame (origin on the rudder hinge): the native law without the fairing."""
    g = T["hinge_gap"] / 2
    le = upper_z_at(y, True) - HINGE
    deck = native_profile(T["upper_outline"][0][0], 2) - 0.004
    top = T["fin_top_y"]
    c = -g - le
    ref = HINGE - g - upper_z_at(deck + 0.3 * (top - deck), True)
    return foil_ring(y, le, c, T["fin_thickness"] * min(1.0, c / ref), 0.0, 0.0, 1.0, shrink=round_factor(top - y, 0.02), swap=True, samples=samples)


# ---- Blender objects --------------------------------------------------------------------------------------------------
PALETTE = {}  # slot name -> (linear-ish sRGB hex, metallic, roughness, alpha): previews only, the app binds its own


def material(name):
    m = bpy.data.materials.get(name)
    if m is None:
        hexa, metal, rough, alpha = PALETTE.get(name, ("ff00ff", 0.0, 0.5, 1.0))
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        c = [int(hexa[i:i + 2], 16) / 255 for i in (0, 2, 4)]
        c = [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c]
        b.inputs["Base Color"].default_value = (*c, 1)
        b.inputs["Metallic"].default_value = metal
        b.inputs["Roughness"].default_value = rough
        b.inputs["Alpha"].default_value = alpha
        m.use_fake_user = True
    return m


def emit(name, mesh, matrix=None, sharp=None, weld=2e-6, flip=False, closed=True):
    """Mesh accumulator -> welded Blender object with outward normals and sharp edges above an angle."""
    me = bpy.data.meshes.new(name)
    slots = sorted(set(mesh.m), key=mesh.m.index)
    me.from_pydata((np.asarray(mesh.v) @ C.T).tolist(), [], mesh.f)
    for s in slots:
        me.materials.append(material(s))
    me.polygons.foreach_set("material_index", [slots.index(m) for m in mesh.m])
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=weld)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-7)
    if closed:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if flip:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.set_sharp_from_angle(angle=(sharp or mesh.sharp) * RAD)
    ob = bpy.data.objects.new(name, me)
    ob["sharp_deg"] = float(sharp or mesh.sharp)
    m4 = Matrix(np.eye(4) if matrix is None else matrix)
    ob.matrix_world = C4 @ m4 @ C4.inverted()
    bpy.context.scene.collection.objects.link(ob)
    return ob


def orient(ob, outward):
    """Open shells: flip faces whose normal disagrees with outward(centre) (both in the app frame)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bad = []
    inv = C.T
    for f in bm.faces:
        c = inv @ np.array(f.calc_center_median())
        if np.dot(inv @ np.array(f.normal), outward(c)) < 0:
            bad.append(f)
    bmesh.ops.reverse_faces(bm, faces=bad)
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def corner_normals(me):
    """Face, a key made of face and vertex, and normal of every corner."""
    n = np.zeros(len(me.loops) * 3, np.float32)
    me.corner_normals.foreach_get("vector", n)
    v, count = np.zeros(len(me.loops), np.int64), np.zeros(len(me.polygons), np.int64)
    me.loops.foreach_get("vertex_index", v)
    me.polygons.foreach_get("loop_total", count)
    face = np.repeat(np.arange(len(count)), count)
    return face, face * len(me.vertices) + v, n.reshape(-1, 3)


def face_outside(objects, rays=48, samples=30):
    """Turns every surface patch so its front is the side that can be seen from outside the finished aircraft.

    The game draws one side of each face. Open sheets (skirts, liners, glass) take their direction from the order in which
    their points were written, which is easy to get wrong on a mirrored half, so the finished assembly decides instead.
    """
    from mathutils.bvhtree import BVHTree
    points, solid = [], []
    for ob in objects:
        base = len(points)
        points += [ob.matrix_world @ v.co for v in ob.data.vertices]
        glass = {i for i, m in enumerate(ob.data.materials) if m.name == "glass"}
        solid += [[base + i for i in f.vertices] for f in ob.data.polygons if f.material_index not in glass]
    tree = BVHTree.FromPolygons(points, solid)
    k = np.arange(rays)
    y = 1 - 2 * (k + .5) / rays
    a = k * 2.399963
    dirs = [Vector(d) for d in np.column_stack([np.sqrt(1 - y * y) * np.cos(a), y, np.sqrt(1 - y * y) * np.sin(a)])]
    turned = 0
    for ob in objects:
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.faces.ensure_lookup_table()
        w, turn = ob.matrix_world, ob.matrix_world.to_3x3()
        seen, wrong = set(), []
        for first in bm.faces:
            if first.index in seen:
                continue
            seen.add(first.index)
            patch, stack = [first], [first]
            while stack:  # neighbours that agree on the direction of the shared edge
                for loop in stack.pop().loops:
                    for other in loop.edge.link_loops:
                        if other.face.index not in seen and other.vert != loop.vert and other.face.material_index == loop.face.material_index:
                            seen.add(other.face.index)
                            patch.append(other.face)
                            stack.append(other.face)
            front = back = 0.0
            for f in sorted(patch, key=lambda f: -f.calc_area())[:: max(1, len(patch) // samples)]:
                n, c, area = (turn @ f.normal).normalized(), w @ f.calc_center_median(), f.calc_area()
                for d in dirs:
                    s = d.dot(n)
                    if abs(s) > .1 and tree.ray_cast(c + n * (.0003 if s > 0 else -.0003), d)[0] is None:
                        if s > 0:
                            front += area
                        else:
                            back += area
            if back > front * 1.02:
                wrong += patch
        if wrong:
            turned += len(wrong)
            exact = corner_normals(ob.data) if ob.data.has_custom_normals else None
            back = np.zeros(len(bm.faces), bool)
            back[[f.index for f in wrong]] = True
            bmesh.ops.reverse_faces(bm, faces=wrong)
            bm.to_mesh(ob.data)
            if exact is None:
                ob.data.set_sharp_from_angle(angle=ob["sharp_deg"] * RAD)
            else:  # marking sharp edges again would move the exact normals, so write them back instead
                face, key, n = exact
                face2, key2, _n = corner_normals(ob.data)
                a, b2 = np.argsort(key), np.argsort(key2)
                out = np.zeros_like(n)
                out[b2] = n[a] * np.where(back[face[a]], -1, 1)[:, None]
                ob.data.normals_split_custom_set(out.tolist())
            print(f"P51 turned {len(wrong)} faces of {ob.name}")
        bm.free()
    return turned


def boolean(ob, cutter, operation="DIFFERENCE", keep=False):
    mod = ob.modifiers.new("cut", "BOOLEAN")
    mod.operation, mod.solver, mod.object = operation, "EXACT", cutter
    mod.material_mode = "TRANSFER"
    dg = bpy.context.evaluated_depsgraph_get()
    dg.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    ob.modifiers.clear()
    old = ob.data
    ob.data = me
    me.name = old.name
    if not keep:
        bpy.data.objects.remove(cutter)
    return ob
