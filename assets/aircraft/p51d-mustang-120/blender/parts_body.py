"""Fuselage, cowl, intakes, exhaust, radiator scoop, enclosure, fin and rudder. Lengths are full-size metres (shape.py); `put`
scales a finished part to the model."""
from functools import lru_cache

from p51lib import *
import shape as sh

BAND_Z = -1.770  # aft edge of the nose band: the cowl's first joint (S100)
GLARE_Z = 0.665  # aft edge of the anti-glare panel, under the armour glass
SPLIT_Z = (2.70, 4.44)  # where the radiator housing continues the fuselage sides
N1, N2, N3 = 11, 31, 19  # points per half ring: crown (anti-glare), side, belly


def put(name, mesh, matrix=None, **kw):
    """Emit a full-size mesh in the model frame; matrix: the node's frame in model metres."""
    m = Mesh()
    m.sharp = mesh.sharp
    v = np.asarray(mesh.v, float) * S
    if matrix is not None:
        v = apply(np.linalg.inv(np.asarray(matrix)), v)
    m.add(v, mesh.f, list(mesh.m))
    return emit(name, m, matrix, **kw)


def mirror_ring(h):
    """Closed ring from a half outline (x, y) running top to bottom: right side down, left side back up."""
    return np.vstack([h, (h * [-1, 1])[-2:0:-1]])


_GLARE = Fair([(-1.985, .236), (-1.6, .252), (-1.2, .285), (-.8, .312), (-.3, .331), (.2, .335), (.7, .335), (1.4, .335)], 1e-6)
_SEAM = Fair([(-1.985, .0), (-1.43, -.13), (-.68, -.31), (-.08, -.42), (.8, -.47), (2.0, -.475), (2.70, -.47), (3.3, -.44), (3.9, -.40), (4.44, -.335), (4.86, -.265), (5.3, -.205), (5.8, -.160), (6.56, -.080)], 1e-7)


def glare_x(z):
    return float(_GLARE(z))


def seam_y(z):
    """Height where the radiator housing takes over from the fuselage side; the mesh keeps a line of points there all the way."""
    return float(_SEAM(z))


def half_ring(z, scale=1.0):
    p = sh.profile(z)
    t, b = p[0, 1], p[-1, 1]
    # Landmarks: the anti-glare edge on the crown, easing into a fixed share of the height, and the housing seam on the side.
    crown = p[: len(p) // 2]
    ix = int(np.argmax(crown[:, 0] >= glare_x(z))) if z < 2.6 else 0
    ix = int(round(lerp(ix, int(np.argmax(p[:, 1] <= lerp(t, b, 0.13))), float(smoothstep(1.2, 2.6, z)))))
    if 4.6 < z < 5.8:  # the valley beside the dorsal fairing, as far as the foot of the fin
        ix = int(round(lerp(ix, int(np.argmax(p[:, 1] <= sh.corner_y(z))), float(smoothstep(4.6, 5.1, z) * (1 - smoothstep(5.45, 5.80, z))))))
    iy = int(np.argmax(p[:, 1] <= seam_y(z)))
    a = sh.spread(p[: ix + 1], N1)
    c = sh.spread(p[ix: iy + 1], N2)
    e = sh.spread(p[iy:], N3)
    r = np.vstack([a, c[1:], e[1:]])
    mid = (t + b) / 2
    return np.column_stack([r[:, 0] * scale, mid + (r[:, 1] - mid) * scale])


SEAM = N1 + N2 - 2  # index of the seam point in the half ring
HALF = N1 + N2 + N3 - 2


def ring3(h, z):
    r = mirror_ring(h)
    return np.column_stack([r, np.full(len(r), z)])


def body_stations():
    z = [-1.985, -1.978, -1.965, -1.94, -1.905, -1.865, -1.82, BAND_Z, -1.71, -1.655, -1.60]
    z += list(np.linspace(-1.60, GLARE_Z, 33)[1:]) + list(np.linspace(GLARE_Z, 2.66, 25)[1:])
    z += [2.698, 2.702] + list(np.linspace(2.702, 4.438, 24)[1:]) + [4.442] + list(np.linspace(4.442, 5.45, 24)[1:]) + list(np.linspace(5.45, 5.96, 27)[1:]) + list(np.linspace(5.96, 6.60, 12)[1:])
    return z


def chin_rake(p):
    """The chin lip stands 1.95 in behind the cowl's front edge (S100): move the lower front of the nose aft."""
    p = np.array(p, float)
    p[:, 2] += .0495 * smoothstep(-.345, -.380, p[:, 1]) * (1 - smoothstep(-1.985, -1.80, p[:, 2]))
    return p


def body():
    """The fixed airframe from the cowl ring to the rudder cut, before the openings are cut."""
    m = Mesh()
    m.sharp = 40
    rings = []
    scale = {0: 0.975, 1: 0.992, 2: 0.999}
    zs = body_stations()
    for i, z in enumerate(zs):
        h = half_ring(z, scale.get(i, 1.0))
        if SPLIT_Z[0] < z < SPLIT_Z[1]:
            # Below the seam the housing carries the skin: step the fuselage floor in and up behind it.
            k = np.arange(HALF) > SEAM
            t = np.clip((np.arange(HALF) - SEAM) / (HALF - 1 - SEAM), 0, 1)
            y0 = h[SEAM, 1]
            h = np.where(k[:, None], np.column_stack([(h[SEAM, 0] - 0.03) * np.minimum(1, (1 - t) * 3), np.full(HALF, y0 + 0.004)]), h)
        rings.append(chin_rake(ring3(h, z)))
    n = len(rings[0])

    def mat(i, j):
        j2 = min(j, n - 1 - j)
        if zs[i] < BAND_Z - 1e-6:
            return "skin_nose"
        if zs[i] < GLARE_Z - 1e-6 and j2 < N1 - 1:
            return "skin_glare"
        return "skin_fuselage"
    m.grid(rings, mat, close_u=True)
    m.cap(rings[0], "skin_nose")
    m.cap(rings[-1], "skin_fuselage")
    return m


# ---- cutters: solids whose faces are deleted after the cut --------------------------------------------------------------
def prism(rings, mat="cut"):
    m = Mesh()
    m.loft([np.asarray(r, float) for r in rings], mat)
    return m


def cutter(mesh):
    o = put("cutter", mesh)
    return o


def carve(ob, mesh, wall=None):
    """Subtract a solid. The faces it leaves behind are dropped, so the opening shows whatever is built behind it, or take the
    material slot `wall` and close the body there."""
    boolean(ob, cutter(mesh))
    names = [s.name if s else "" for s in ob.data.materials]
    if "cut" in names:
        k = names.index("cut")
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        cut = [f for f in bm.faces if f.material_index == k]
        if wall:
            for f in cut:
                f.material_index = names.index(wall)
        else:
            bmesh.ops.delete(bm, geom=cut, context="FACES")
        bm.to_mesh(ob.data)
        bm.free()
        ob.data.materials.pop(index=k)
    return ob


def smile(z, grow=0.0, n=15):
    """Chin intake opening at station z: concentric with the spinner above, a flatter lip below."""
    c = float(np.interp(z, [-2.1, -1.98, -1.75, -1.45, -1.1], [0, 0, -.028, -.085, -.16]))
    hw = float(np.interp(z, [-2.1, -1.98, -1.6, -1.1], [.212, .206, .188, .165])) + grow
    a = np.linspace(-1, 1, n)
    xt = a * hw
    yt = c - np.sqrt(np.maximum(.368 ** 2 - xt ** 2, 0)) + grow
    yb = c - .462 + .118 * np.abs(a) ** 2.6 - grow
    k = np.minimum(yt - .004, yb)
    up = np.column_stack([xt, yt])
    lo = np.column_stack([xt, k])[::-1]
    return np.column_stack([np.vstack([up, lo[1:-1]]), np.full(2 * n - 2, z)])


SLOT = (-1.708, -.652, .0673)  # exhaust slot on S100: ends and half height


def thrust_y(z):
    """Height of the thrust line; the cowl's fittings are drawn parallel to it."""
    return (z + 1.9959) * math.tan(1.75 * RAD)


def recess(grow=0.0, n=9):
    """The exhaust slot as a (z, y) outline: a stadium along the thrust line."""
    z0, z1, r = SLOT
    pts = [(z1 - r + (r + grow) * math.cos(a * RAD), (r + grow) * math.sin(a * RAD)) for a in np.linspace(-90, 90, n)]
    pts += [(z, r + grow) for z in np.linspace(z1 - r, z0 + r, 17)[1:-1]]
    pts += [(z0 + r - (r + grow) * math.cos(a * RAD), (r + grow) * math.sin(a * RAD)) for a in np.linspace(90, -90, n)]
    pts += [(z, -r - grow) for z in np.linspace(z0 + r, z1 - r, 17)[1:-1]]
    return np.array([(z, y + thrust_y(z) + .0713) for z, y in pts])


def slot_ring(sgn, out, grow=0.0):
    p = recess(grow)
    return np.array([(sgn * (float(sh.half(z, y)) + out), y, z) for z, y in p])


def canopy_cut():
    rings = []
    for z in [0.70] + list(np.linspace(0.74, 2.98, 31)) + [3.03]:
        y = sill_y(z)
        rings.append([(-.6, y, z), (.6, y, z), (.6, 1.3, z), (-.6, 1.3, z)])
    return prism(rings)


# ---- enclosure sill -----------------------------------------------------------------------------------------------------
def spine_slot():
    """Slot on the spine in which the hood's rear guide runs (R166: stations 188 to 212.5)."""
    y = lambda z: sh.top(z) - .045
    z = np.linspace(3.00, 3.53, 9)
    w = [.015] * 8 + [.011]
    return [[(-q, y(k), k), (q, y(k), k), (q, y(k) + .2, k), (-q, y(k) + .2, k)] for k, q in zip(z, w)]


def spine_lining():
    m = Mesh()
    m.sharp = 30
    rows = []
    for ring in spine_slot():
        (a, b, c, d) = [np.array(q, float) for q in ring]
        c[1] = d[1] = float(sh.top(a[2])) - .0010
        rows.append([d, a, b, c])
    m.grid(rows, "dark")
    m.cap(rows[-1], "dark")
    return m


def surface_y(z, x):
    """Height at which the crown reaches half-breadth x."""
    y = np.linspace(sh.params(z)[3], sh.params(z)[0], 1500)
    return float(y[np.argmax(sh.half(z, y) < x)])


def sill_y(z):
    """Height at which the canopy opening is cut: the hood's split line, and just inside the windscreen skirt's lower edge."""
    return sh.edge_y(z) + .010 * (1 - float(smoothstep(1.05, sh.BOW_Z, z)))


def sill(z):
    y = sill_y(z)
    return v3(float(sh.half(z, y)), y, z)


def tub_half(z):
    """Interior half-width at the sill."""
    return max(sill(z)[0] - 0.030, 0.01)


def tub_cut():
    rings = []
    for z in np.linspace(0.735, 2.70, 26):
        w = tub_half(z)
        fl = float(np.interp(z, [.70, 2.05, 2.25, 2.70], [-.34, -.34, .20, .33]))
        y = sill_y(z)
        lo = float(sh.half(z, max(fl, -.3))) - 0.045
        rings.append([(-lo, fl, z), (lo, fl, z), (w, y, z), (w, 1.35, z), (-w, 1.35, z), (-w, y, z)])
    return prism(rings)


def rudder_cut():
    """Concave clearance for the rudder's round nose: circles of the hinge half-breadth about the hinge line."""
    rings = []
    lip = .012  # the skin stops this far ahead of the hinge line
    for y in [-.30, -.20, *RUDDER_Y[:18], .62]:  # the rudder's own heights, so both follow its round foot alike
        r = nose_radius(max(y, RUDDER_Y[0])) + 0.0085
        a = np.linspace(-1, 1, 21) * math.acos(min(lip / r, .9))
        arc = np.column_stack([r * np.sin(a), np.full(21, y), sh.HZ - r * np.cos(a)])
        e = r + .15
        rings.append(np.vstack([arc, [(e, y, sh.HZ - lip), (e, y, 6.9), (-e, y, 6.9), (-e, y, sh.HZ - lip)]]))
    return prism(rings)


def tail_well():
    r = [(-.118, -.62), (.118, -.62), (.118, -.14), (.07, -.09), (-.07, -.09), (-.118, -.14)]
    return [[(x, y, z) for x, y in r] for z in np.linspace(4.47, 5.27, 9)]


def tail_well_lining():
    """Walls and roof of the tail-wheel well with two frames across the roof."""
    r = tail_well()[0]
    m = Mesh()
    m.sharp = 30
    rows = []
    for z in np.linspace(4.471, 5.269, 9):
        y = np.linspace(sh.bottom(z), -.15, 200)
        low = float(np.interp(.1175, sh.half(z, y), y))  # where the walls meet the skin
        rows.append([(.1175, low, z), *[(x * .996, h, z) for x, h, _z in r if h > -.5], (-.1175, low, z)])
    m.grid(rows, "chromate")
    m.cap(rows[0], "chromate")
    m.cap(rows[-1][::-1], "chromate")
    for z in (4.66, 5.06):
        m.box((0, -.097, z), (.20, .014, .020), "chromate", .002)
    return m


def fuselage():
    ob = put("fuselage", body())
    front = [smile(z) for z in (-2.10, -1.985, -1.90, -1.75, -1.60)]
    carve(ob, prism(front))
    for s in (1, -1):
        carve(ob, prism([slot_ring(s, .08), slot_ring(s, -.045)]))
    carve(ob, canopy_cut())
    carve(ob, tub_cut())
    carve(ob, prism(spine_slot()))
    carve(ob, prism(tail_well()))
    import parts_wing
    for s in (1, -1):
        carve(ob, parts_wing.well_cutter(s))
    carve(ob, rudder_cut(), "skin_fuselage")
    # Clean the cut's slivers, then split the painted regions the liveries address into their own nodes.
    names = {s.name: i for i, s in enumerate(ob.data.materials)}
    for node, slot in (("cowl_band", "skin_nose"), ("anti_glare", "skin_glare")):
        shade(extract(ob, node, names[slot]), where=skin_area)
    keep_only(ob, names["skin_fuselage"])
    shade(ob, where=skin_area)
    return ob


def shade(ob, exact=None, where=None, tol=.004):
    """Gives the outer skin the exact normals of the fair surface, so reflections do not depend on how the cuts split the faces.
    exact(points) -> normals, distances (full-size app frame); where(points) limits it."""
    me = ob.data
    n = np.zeros(len(me.loops) * 3, np.float32)
    me.corner_normals.foreach_get("vector", n)
    n = n.reshape(-1, 3) @ C  # rows: app frame
    co = np.zeros(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    vi = np.zeros(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", vi)
    face = np.zeros(len(me.polygons) * 3, np.float32)
    me.polygons.foreach_get("normal", face)
    count = np.zeros(len(me.polygons), np.int32)
    me.polygons.foreach_get("loop_total", count)
    face = np.repeat(face.reshape(-1, 3) @ C, count, axis=0)
    v = (co.reshape(-1, 3) @ C) / S
    q, off = (exact or sh.normals)(v)
    ok = off < tol
    if where is not None:
        ok &= where(v)
    q, ok = q[vi], ok[vi]
    along = (q * face).sum(1)
    if exact is not None:  # open sheets may face either way
        q = np.where(along[:, None] < 0, -q, q)
        along = np.abs(along)
    ok &= along > .80
    n[ok] = q[ok]
    me.normals_split_custom_set((n @ C.T).tolist())
    print(f"P51 {ob.name}: exact normals on {ok.mean():.0%} of corners")
    return ob


def skin_area(p):
    """Where the airframe skin follows shape.py: not the raked chin lip or the rounded cowl ring."""
    return (p[:, 2] > -1.93) & (p[:, 2] < 6.50) & ~((p[:, 2] < -1.75) & (p[:, 1] < -.30))


def nearest(points, norms):
    """Exact normals known at the mesh's own points."""
    from mathutils.kdtree import KDTree
    t = KDTree(len(points))
    for i, p in enumerate(points):
        t.insert(p, i)
    t.balance()

    def look(v):
        hit = [t.find(p) for p in v]
        return np.array([norms[h[1]] for h in hit]), np.array([h[2] for h in hit])
    return look


def extract(ob, name, slot):
    """Move the faces of one material slot into a new object with the same frame, keeping the shared normals."""
    me = ob.data
    new = ob.copy()
    new.data = me.copy()
    new.name = new.data.name = name
    bpy.context.scene.collection.objects.link(new)
    for o, keep in ((ob, False), (new, True)):
        o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons))
        o.data.set_sharp_from_angle(angle=35 * RAD)
        nor = np.zeros(len(o.data.loops) * 3, np.float32)
        o.data.corner_normals.foreach_get("vector", nor)
        nor = nor.reshape(-1, 3)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        layer = [bm.loops.layers.float.new(f"n{k}") for k in range(3)]
        i = 0
        for f in bm.faces:
            for lp in f.loops:
                for k in range(3):
                    lp[layer[k]] = float(nor[i, k])
                i += 1
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if (f.material_index == slot) != keep], context="FACES")
        bm.to_mesh(o.data)
        bm.free()
        n = np.zeros((len(o.data.loops), 3), np.float32)
        for k in range(3):
            buf = np.zeros(len(o.data.loops), np.float32)
            o.data.attributes[f"n{k}"].data.foreach_get("value", buf)
            n[:, k] = buf
            o.data.attributes.remove(o.data.attributes[f"n{k}"])
        o.data.normals_split_custom_set(n.tolist())
    keep_only(new, slot)
    return new


def keep_only(ob, slot):
    m = ob.data.materials[slot]
    ob.data.materials.clear()
    ob.data.materials.append(m)
    ob.data.polygons.foreach_set("material_index", [0] * len(ob.data.polygons))


# ---- chin intake and exhausts -------------------------------------------------------------------------------------------
def chin():
    duct = Mesh()
    zs = [-1.978, -1.96, -1.90, -1.80, -1.66, -1.50, -1.30, -1.10]
    duct.grid([chin_rake(smile(z, 0.0008)) for z in zs], "dark", close_u=True)
    duct.cap(smile(-1.10, 0.0008), "dark")
    # Rolled lip around the opening: the node the liveries know as the carburettor intake.
    lip = Mesh()
    ring = chin_rake(resample(smile(-1.979, 0.001), 64, closed=True))
    pts = np.vstack([ring, ring[:1]])
    rows = []
    c = ring.mean(0)
    for k in range(64):
        t = unit(ring[(k + 1) % 64] - ring[k - 1])
        out = unit(np.cross(t, (0, 0, 1)))
        if np.dot(out, ring[k] - c) < 0:
            out = -out
        r = 0.0085
        rows.append([ring[k] + out * (r * math.cos(a) + 0.002) + v3(0, 0, r * math.sin(a)) for a in np.linspace(math.pi, 2 * math.pi, 7) + 0] )
    lip.grid(rows, "skin_nose", close_v=True)
    return duct, lip


DISH = .036  # depth of the exhaust fairing's trough


def dish(sgn, z, y, lift=0.0):
    """Point of the exhaust fairing: a trough pressed into the cowl side (AN 01-60JE-2 figure 199)."""
    z0, z1, r = SLOT
    c = min(max(z, z0 + r), z1 - r)
    e = math.hypot(z - c, y - thrust_y(z) - .0713) / r  # 0 on the slot's axis, 1 at its edge
    return (sgn * (float(sh.half(z, y)) - .002 - DISH * float(smoothstep(1.0, .52, e)) + lift), y, z)


def exhaust_slot():
    """The polished trough in each cowl side with an oval opening round every stack."""
    m = Mesh()
    m.sharp = 35
    for s in (1, -1):
        ring = recess(-.004)
        z0, z1, r = SLOT
        axis = np.array([(min(max(z, z0 + r), z1 - r), 0) for z, _ in ring])
        axis[:, 1] = [thrust_y(z) + .0713 for z in axis[:, 0]]
        # Rolled edge, then the trough down to its axis.
        m.grid([slot_ring(s, -.006, .004), slot_ring(s, .0010, .005), slot_ring(s, .0014, .001), slot_ring(s, -.0010, -.003)], "steel", close_u=True)
        m.grid([[dish(s, *(axis[i] + (ring[i] - axis[i]) * k)) for i in range(len(ring))] for k in (1, .93, .85, .76, .67, .58, .50, .25, 0)], "steel", close_u=True)
        for k in range(6):
            zc = OUTLET_Z + k * STACK_PITCH - .064
            rows = []
            for q in (0, .6, 1):
                row = []
                for a in np.linspace(0, 2 * math.pi, 25)[:-1]:
                    u, v = q * .069 * math.cos(a), q * .040 * math.sin(a)
                    z = zc + u + .10 * v
                    row.append(dish(s, z, thrust_y(z) + .0735 - .30 * u + v, .0018 if q < 1 else .0004))
                rows.append(row)
            m.grid(rows, "dark", close_u=True)
    return m


def band_screws():
    """Dzus fasteners of the nose former and of the band's rear joint (S100); the finish shader draws the others."""
    m = Mesh()
    m.sharp = 20
    rng = np.random.default_rng(51)
    for z, ys in ((-1.955, (.345, .245, .150, .090, -.115, -.200)), (-1.792, (.375, .300, .215, .115, .062, -.065, -.165, -.255, -.305))):
        for y in ys:
            for s in (1, -1):
                p = lambda dz, dy: v3(s * float(sh.half(z + dz, y + dy)), y + dy, z + dz)
                n = unit(np.cross(p(0, .01) - p(0, -.01), p(.01, 0) - p(-.01, 0))) * s
                u = unit(p(.01, 0) - p(-.01, 0))
                w, a0, c = np.cross(n, u), rng.uniform(0, math.pi), p(0, 0)
                at = lambda r, a, h: c + r * (math.cos(a) * u + math.sin(a) * w) + h * n
                ang = a0 + np.linspace(0, 2 * math.pi, 13)[:-1]
                m.grid([[at(.0100, a, -.0004) for a in ang], [at(.0092, a, .0014) for a in ang]], "steel", close_u=True)
                m.cap([at(.0092, a, .0014) for a in ang], "chrome")
                e = [(.0085, a0 - .16), (.0085, a0 + .16), (.0085, a0 + math.pi - .16), (.0085, a0 + math.pi + .16)]
                m.add([at(r, a, .0019) for r, a in e], [(0, 1, 2, 3)], "dark")
    return m


OUTLET_Z, STACK_PITCH = -1.516, .1526  # first outlet and spacing on S100


def stack(k, sgn):
    """One ejector stack: leaves the trough low and aft and ends in an open, slightly flattened outlet (S100)."""
    z1 = OUTLET_Z + k * STACK_PITCH
    x, yt = float(sh.half(z1 - .06, thrust_y(z1) + .07)), thrust_y(z1)
    path = [v3(sgn * (x - .078), yt + .101, z1 - .130), v3(sgn * (x - .046), yt + .092, z1 - .104), v3(sgn * (x - .010), yt + .074, z1 - .070), v3(sgn * (x + .024), yt + .053, z1 - .034), v3(sgn * (x + .050), yt + .035, z1)]
    c = [Curve([(i, p[a]) for i, p in enumerate(path)]) for a in range(3)]
    t = np.append(np.linspace(0, 3.72, 12), [3.74, 3.78, 4.0])
    p = np.stack([q(t) for q in c], 1)
    rad = np.interp(t, [0, 1, 2, 3, 3.72, 3.78, 4], [.037, .036, .034, .0315, .0302, .0318, .0318])  # the outlet has a welded collar
    sq = [(float(np.interp(q, [0, 4], [.95, 1.06])), float(np.interp(q, [0, 4], [1.10, .86]))) for q in t]
    m = Mesh()
    m.sharp = 40
    m.tube(p, rad, "burnt", 20, caps=(False, False), squash=sq, up=(0, 1, 0))
    outer = np.array(m.v[-20:])
    d = unit(p[-1] - p[-3])
    cen = outer.mean(0)
    rows = [outer, cen + (outer - cen) * .92 + d * .0006, cen + (outer - cen) * .88 - d * .005, cen + (outer - cen) * .84 - d * .055]
    m.grid(rows, lambda i, j: "burnt" if i < 1 else "dark", close_u=True)
    m.cap(rows[-1], "dark")
    return m, p[4]


# ---- radiator housing -----------------------------------------------------------------------------------------------------
_SB = Fair([(1.385, -1.058), (1.45, -1.080), (1.52, -1.098), (1.62, -1.116), (1.74, -1.128), (1.90, -1.134), (2.14, -1.124), (2.44, -1.091), (2.74, -1.041), (3.04, -.976), (3.34, -.892), (3.49, -.832), (3.64, -.766), (3.79, -.698), (3.94, -.630), (4.09, -.567), (4.24, -.520), (4.44, -.490)], 1e-9, 20)
_SIDE = Fair([(1.385, .352), (1.41, .366), (1.45, .380), (1.52, .396), (1.62, .406), (1.80, .412), (2.10, .4180)], 1e-9, 10)
_ST = Fair([(1.385, -.905), (1.45, -.889), (1.60, -.862), (1.75, -.80), (1.95, -.70), (2.20, -.60), (2.45, -.52), (2.70, -.46)], 1e-8, 10)
_PW = Fair([(1.38, 2.6), (1.7, 2.9), (2.4, 3.3), (3.4, 3.2), (4.0, 2.5), (4.44, 2.2)], 1e-7)
_NW = Fair([(1.38, 2.6), (1.6, 5.0), (2.0, 6.9), (2.4, 8.0), (3.0, 7.9), (3.6, 7.0), (4.44, 3.6)], 1e-8)


def housing_side(z):
    """Half width of the housing: its own side in front, drawn into the fuselage side by the seam's front end."""
    k = float(sh.smoother(1.55, SPLIT_Z[0], z))
    return lerp(float(_SIDE(z)), float(sh.half(z, seam_y(z))), k) if k > 0 else float(_SIDE(z))


def housing_line(z, inset=0.0):
    """Dense half outline of the housing in two parts: above and below its widest height."""
    k = float(sh.smoother(4.05, 4.44, z))  # runs out into the round tail of the fuselage
    b = lerp(float(_SB(z)), sh.bottom(z), k) + inset
    if z <= SPLIT_Z[0] + 1e-6:
        w, t = housing_side(z) - inset, float(_ST(z)) - inset
        ym = max(t - .085, (t + b) / 2)
        ym = lerp(min(ym, t - .03), seam_y(z), float(sh.smoother(1.9, SPLIT_Z[0], z)))  # meets the aft section's shoulder
        t = max(t, ym + .004)
        a = np.linspace(0, math.pi / 2, 120)
        e = 2 / 3.6
        upper = np.column_stack([w * np.sin(a) ** e, ym + (t - ym) * np.cos(a) ** e])
    else:
        ym = seam_y(z)
        w = float(sh.half(z, ym)) - inset
        upper = np.array([(w - .03, ym), (w, ym)])
    y = lerp(ym, b, 1 - (1 - np.linspace(0, 1, 500)) ** 2.6)
    u = (ym - y) / (ym - b)
    x = w * (1 - .02 * u) * np.maximum(1 - u ** float(_NW(z)), 0) ** (1 / float(_PW(z)))
    if k > 0:
        x = lerp(x, np.maximum(sh.half(z, y) - inset, 0), k)
    x[-1] = 0
    return upper, np.column_stack([x, y])


def housing_ring(z, inset=0.0, n=25):
    """Half outline of the housing from its top (inside the wing or at the seam) to the bottom centre."""
    upper, lower = housing_line(z, inset)
    if z <= SPLIT_Z[0] + 1e-6:
        # Above the seam the housing dives under the fuselage side.
        over = np.clip((upper[:, 1] - (seam_y(z) - .03)) / .03, 0, 1) * float(smoothstep(2.0, 2.4, z))
        upper[:, 0] = np.where(over > 0, np.minimum(upper[:, 0], sh.half(z, upper[:, 1]) - .012 * over), upper[:, 0])
        up = np.column_stack([np.interp(_UP_A, np.linspace(0, 1, len(upper)), upper[:, k]) for k in (0, 1)])
    else:
        q = np.linspace(0, 1, 11)[:, None]
        up = np.vstack([upper[0] * (1 - q) * [1, 0] + upper[0] * [0, 1] + upper[0] * [1, 0] * q, upper[1:]])
    # The same shares of the height at every station, so the mesh lines run straight along the housing.
    v = _LOW_U if n == 25 else np.interp(np.linspace(0, 1, n), np.linspace(0, 1, 25), _LOW_U)
    ym, b = lower[0, 1], lower[-1, 1]
    y = lerp(ym, b, v)
    low = np.column_stack([np.interp(-y, -lower[:, 1], lower[:, 0]), y])
    low[-1, 0] = 0
    return np.vstack([up, low[1:]])


_UP_A = np.array([0, .035, .08, .14, .21, .30, .41, .53, .66, .78, .90, 1.0])
_LOW_U = np.array([0, .07, .15, .24, .33, .42, .51, .59, .66, .725, .78, .825, .863, .895, .921, .942, .958, .970, .979, .986, .9915, .9952, .9977, .9993, 1.0])


@lru_cache(maxsize=1)
def housing_shell():
    axis = lambda z: float(np.interp(z, [1.38, 1.95, 2.7, 4.44], [-.97, -.86, -.62, -.30]))

    def ring(z):
        if z <= SPLIT_Z[0]:
            return np.vstack(housing_line(z))
        y = np.linspace(sh.top(z), seam_y(z), 200, endpoint=False)  # the fuselage side above the seam
        return np.vstack([np.column_stack([sh.half(z, y), y]), housing_line(z)[1]])
    return sh.Shell(ring, axis, 1.40, 4.44, 520, warp=lambda p, z: rake(p[:, :2], z, p[:, 2]))


def housing_normals(v):
    """Exact normals of the housing at mesh points, undoing the mouth's lean first."""
    z = v[:, 2].copy()
    for _ in range(12):
        z = v[:, 2] - np.interp(z, [1.38, 1.95], [.70, 0]) * np.maximum(-.905 - v[:, 1], 0)
    return housing_shell()(v, z)


LIP_R = .015  # radius of the rolled intake lip


def inset_ring(h, d):
    """Half outline moved inwards by d along its own normals."""
    p = np.vstack([h[1] * [-1, 1], h, h[-2] * [-1, 1]])
    t = p[2:] - p[:-2]
    n = np.column_stack([t[:, 1], -t[:, 0]]) / np.maximum(np.linalg.norm(t, axis=1), 1e-9)[:, None]
    c = v3(0, h[:, 1].mean())[:2]
    n = np.where(((c - h) * n).sum(1)[:, None] < 0, -n, n)
    q = h + n * np.asarray(d, float).reshape(-1, 1) if np.ndim(d) else h + n * d
    q[:, 0] = np.maximum(q[:, 0], 0)
    q[0, 0] = q[-1, 0] = 0
    return q


def rake(r, z, z0=None):
    """The mouth leans: its lower lip sits aft of the upper one."""
    r = np.column_stack([r, z0]) if z0 is not None else r
    return r + np.column_stack([np.zeros((len(r), 2)), np.interp(z, [1.38, 1.95], [.70, 0]) * np.maximum(-.905 - r[:, 1], 0)])


def mouth_ring(z, d):
    return rake(ring3(inset_ring(housing_ring(min(max(z, 1.40), SPLIT_Z[0]), 0.0), d), z), z)


def scoop():
    m = Mesh()
    m.sharp = 40
    zs = [1.385, 1.392, 1.41, 1.45, 1.52, 1.62, 1.74, 1.88, 2.04, 2.20, 2.36, 2.48, 2.59, 2.7006]
    zs2 = [2.7002] + list(np.linspace(2.80, 4.438, 21))
    lip = [(1.385 + LIP_R * (1 - math.sin(a)), LIP_R * (1 - math.cos(a))) for a in np.linspace(math.pi / 2, 0, 6)]
    m.grid([mouth_ring(z, i) for z, i in lip + [(z, 0) for z in zs if z > 1.42]], "skin_fuselage", close_u=True)
    lap = [ring3(housing_ring(zs2[0], .001), z) for z in (2.690, 2.697)]  # laps under the front section and the fuselage side
    m.grid(lap + [ring3(housing_ring(z), z) for z in zs2], "skin_fuselage", close_u=True)
    ob = put("scoop", m, closed=False)
    orient_from_axis(ob, lambda z: v3(0, -.62, 0))
    # Outlet: the floor between the cheeks is cut away and closed by the hinged ramp door.
    ramp = [(3.40, -.80), (3.40, -1.2), (4.50, -1.2), (4.50, -.488), (4.08, -.488)]
    carve(ob, prism([[(x, y, z) for z, y in ramp] for x in (-.285, .285)]))
    return shade(ob, housing_normals, lambda p: (p[:, 2] > 1.47) & (p[:, 2] < 4.439) & (np.abs(p[:, 0]) > 1e-4), .003)


def orient_from_axis(ob, axis):
    def outward(c):
        p = c / S
        a = axis(p[2])
        return v3(p[0] - a[0], p[1] - a[1], 0)
    return orient(ob, outward)


def scoop_inside():
    """Intake throat with the oil-cooler splitter and matrix faces; ramp and side walls of the outlet; oil-cooler flap."""
    m = Mesh()
    lip = [(1.385 + LIP_R * (1 - math.sin(a)), LIP_R * (1 + math.cos(a))) for a in np.linspace(math.pi / 2, 0, 5)]
    zs, ins = [q[0] for q in lip] + [1.46, 1.60, 1.80, 2.05], [q[1] for q in lip] + [.032, .036, .046, .06]
    m.grid([mouth_ring(z, i) for z, i in zip(zs, ins)],
           lambda i, j: "skin_fuselage" if i < 4 else ("chromate" if i < 6 else "dark"), close_u=True)
    m.cap(mouth_ring(2.05, .06), "dark")
    r = mouth_ring(1.46, .030)  # vane that braces the lips
    top_, low = r[0], r[len(r) // 2]
    d = unit(low - top_)
    m.box((top_ + low) / 2, (.008, np.linalg.norm(low - top_) + .002, .060), "skin_plain", .002, np.column_stack([(1, 0, 0), d, np.cross((1, 0, 0), d)]))
    out = Mesh()
    out.sharp = 30
    ramp = [(3.41, -.86), (3.60, -.74), (3.80, -.61), (4.00, -.515), (4.12, -.490), (4.42, -.4865)]
    wide = lambda y, z: min(.285, float(np.interp(-y, -(q := housing_line(z)[1])[:, 1], q[:, 0])) - .008)  # stays inside the skin
    for s in (-1, 1):
        out.grid([[(s * wide(y, z), y, z), (s * wide(y, z), min(y, float(_SB(z)) + .01) if z < 4.1 else y - .001, z)] for z, y in ramp], "interior")
    out.grid([[(x * wide(y, z), y, z) for x in (-1, 0, 1)] for z, y in ramp], lambda i, j: "dark" if i < 2 else "skin_plain")
    return m, out


def exit_door():
    """Coolant outlet flap, trailing slightly open, hinged at its forward edge."""
    m = Mesh()
    a, b = v3(0, -.872, 3.395), v3(0, -.688, 4.035)
    n = unit(np.cross(v3(1, 0, 0), b - a))
    n = n if n[1] < 0 else -n
    rows_o, rows_i = [], []
    for t in np.linspace(0, 1, 9):
        c = lerp(a, b, t) + n * .020 * math.sin(math.pi * t)
        w = .281
        prof = [(-w, .028), (-w * .985, .008), (-w * .9, .001), (-w * .5, 0), (0, 0), (w * .5, 0), (w * .9, .001), (w * .985, .008), (w, .028)]
        rows_o.append([c + v3(x, 0, 0) - n * d for x, d in prof])
        rows_i.append([c + v3(x * .985, 0, 0) - n * (d + .012 * math.sin(math.pi * min(max(t, .08), .97))) for x, d in prof])
    m.sharp = 30
    m.grid(rows_o, "skin_plain")
    m.grid(rows_i, "interior")
    for e in (0, -1):
        m.grid([rows_o[e], rows_i[e]], "skin_plain")
    # Oil-cooler outlet flap on the belly.
    for s, mat in ((0, "skin_plain"), (1, "interior")):
        m.grid([[(x, float(_SB(z)) - .004 - .085 * t + s * .008, z) for x in np.linspace(-.185, .185, 7)] for t, z in zip(np.linspace(0, 1, 5), np.linspace(2.52, 2.80, 5))], mat)
    for x in (-.185, .185):
        m.grid([[(x, float(_SB(z)) - .004 - .085 * t, z), (x, float(_SB(z)) + .012, z)] for t, z in zip(np.linspace(0, 1, 5), np.linspace(2.52, 2.80, 5))], "skin_plain")
    return m


# ---- fin and rudder -------------------------------------------------------------------------------------------------------
Y_TOP, fin_le, rudder_te, foil_half = sh.Y_TOP, sh.fin_le, sh.rudder_te, sh.foil_half


def nose_radius(y):
    a = float(sh.half(sh.HZ, y)) if y < .52 else 0.0  # the tail cone, already faired into the fin
    b = float(foil_half(y, sh.HZ)) if y > .20 else 0.0
    return max(a, b, .004)


TIP_Y = [Y_TOP - d for d in (.085, .070, .057, .045, .035, .026, .018, .012, .007, .003, .0008)]  # close rows, so the rounded tip shows no facets
RUDDER_Y = [-.1705, -.166, -.155, -.135, -.11, -.08, -.045, -.01, .03, .075, .12, .16, .21] + list(np.linspace(.275, .75, 7)) + list(np.linspace(.75, Y_TOP - .10, 6)[1:]) + TIP_Y  # heights of the rudder's sections
BALANCE = (Y_TOP - .515, Y_TOP - .280, .22)  # rudder balance arm: bottom, top and reach ahead of the hinge (walkaround photographs)


def balance_cut():
    """Opening in the fin round the balance arm, open to the rear."""
    y0, y1, d = BALANCE
    z0, z1 = sh.HZ - d - .012, sh.HZ + .15
    return prism([[(x, y0 - .010, z0), (x, y1 + .010, z0), (x, y1 + .010, z1), (x, y0 - .010, z1)] for x in (-.3, .3)])


def fin():
    """Fixed fin above the fuselage crown; its root and trailing edge are hidden in the fairing and the rudder's groove."""
    m = Mesh()
    m.sharp = 40
    rings = []
    ys = list(np.linspace(.40, .95, 8)) + list(np.linspace(.95, Y_TOP - .10, 11)[1:]) + TIP_Y
    for y in ys:
        le, r = fin_le(y), nose_radius(y) + 0.0085
        a = 1 - np.cos(np.linspace(0, math.pi / 2, 20))
        x_end = float(foil_half(y, sh.HZ - .02))
        z_end = sh.HZ - math.sqrt(max(r * r - min(x_end, r * .98) ** 2, 0))
        z = lerp(le, z_end, a)
        side = np.column_stack([foil_half(y, z), np.full(20, y), z])
        side[0, 0] = 0
        groove = []
        for q in np.linspace(1, 0, 5)[1:]:
            x = side[-1, 0] * q
            groove.append((x, y, sh.HZ - math.sqrt(max(r * r - x * x, 0))))
        h = np.vstack([side, groove])
        rings.append(np.vstack([h, (h * [-1, 1, 1])[-2:0:-1]]))
    m.loft(rings, "skin_tail_v")
    return m


R_TAB = (.862, 1.420, .131)  # rudder tab: bottom, top and chord (NACA RM L6J25 figure 5)
SLIT = .0045  # gap round it


def rudder_face(y, z):
    """Half thickness of the rudder aft of its hinge line."""
    r, te = nose_radius(y), rudder_te(y)
    z = np.asarray(z, float)
    v = np.clip((z - sh.HZ) / (te - sh.HZ), 0, 1)
    cone = lerp(r, .0035, v ** 1.08)
    foil = foil_half(y, z) if y > .30 else np.zeros(np.shape(z))
    k = float(smoothstep(.45, .75, y))
    x = np.where(foil > 0, lerp(np.maximum(cone, foil), np.maximum(foil, .0035), k), cone)
    return np.minimum(x, r * 1.002)


def rudder_ring(y, cut=False, n=14, k=4):
    """Section at height y: round nose, then n points a side, the last k aft of the tab's opening. cut: it ends at the opening."""
    r, te = nose_radius(y), rudder_te(y)
    a = np.linspace(0, 90, 7) * RAD
    nose = np.column_stack([r * np.sin(a), np.full(7, y), sh.HZ - r * np.cos(a)])
    z0 = te - R_TAB[2] - SLIT if R_TAB[0] - 1e-9 <= y <= R_TAB[1] + 1e-9 else lerp(sh.HZ, te, .66)
    z = np.concatenate([np.linspace(sh.HZ, z0, n - k)[1:], np.linspace(z0, te, k + 1)[1:]])
    x = rudder_face(y, z)
    if cut:
        z[-k:], x[-k:] = z0, x[-k - 1] * np.linspace(1, 0, k + 1)[1:]
    side = np.column_stack([x, np.full(n - 1, y), z])
    h = np.vstack([nose, side])
    return np.vstack([h, (h * [-1, 1, 1])[-1:0:-1]])


def rudder():
    m = Mesh()
    m.sharp = 40
    rows = []
    for y in sorted([q for q in RUDDER_Y if min(abs(q - R_TAB[0]), abs(q - R_TAB[1])) > .02] + list(R_TAB[:2])):
        rows += [rudder_ring(y), rudder_ring(y, True)] if y == R_TAB[0] else [rudder_ring(y, True), rudder_ring(y)] if y == R_TAB[1] else [rudder_ring(y, R_TAB[0] < y < R_TAB[1])]
    m.loft(rows, "skin_rudder")
    # Balance arm ahead of the hinge, flush with the fin.
    y0, y1, d = BALANCE
    z = np.concatenate([[sh.HZ - d], sh.HZ - d + .008 * np.array([.4, 1]), np.linspace(sh.HZ - d + .04, sh.HZ - .012, 5)])
    rows = []
    for y, inset in ((y0, .003), (y0 + .003, 0), ((y0 + y1) / 2, 0), (y1 - .003, 0), (y1, .003)):
        x = np.maximum(foil_half(y, z) - inset - [.010, .004, .001, 0, 0, 0, 0, 0], .004)
        side = np.column_stack([x, np.full(len(z), y), z])
        rows.append(np.vstack([side, (side * [-1, 1, 1])[::-1]]))
    m.loft(rows, "skin_rudder")
    return m


def tab_front(y):
    return rudder_te(y) - R_TAB[2]


def rudder_tab():
    """Trim tab let into the trailing edge: flush faces and a round front."""
    m = Mesh()
    m.sharp = 30
    rows = []
    for y in np.linspace(R_TAB[0] + SLIT, R_TAB[1] - SLIT, 8):
        f, te = tab_front(y), rudder_te(y)
        z = np.array([f, f + .0012, f + .005, lerp(f, te, .35), lerp(f, te, .7), te])
        x = rudder_face(y, z) * [0, .66, 1, 1, 1, 1]
        h = np.column_stack([x, np.full(6, y), z])
        rows.append(np.vstack([h, (h * [-1, 1, 1])[:0:-1]]))
    m.loft(rows, "skin_rudder")
    return m


RUDDER_HINGES = (.08, .80, 1.235)
CABLE_Y = -.045  # height of the rudder cables: they leave the tail cone below the lower hinge (CARF manual page 17)


def rudder_fittings():
    """Metal and dark parts that turn with the rudder: the tab's slit, hinges and rod, the hinge openings and the cable posts."""
    m = Mesh()
    m.sharp = 35
    y0, y1, _c = R_TAB
    for e in (-.0016, .0016):  # behind the slit, one sheet for each side
        m.grid([[(e, y, tab_front(y) + k) for k in (-SLIT - .003, .004)] for y in np.linspace(y0 - .002, y1 + .002, 7)], "dark")
        for y in (y0, y1):
            m.grid([[(e, y + d, z) for d in (-.005, .005)] for z in np.linspace(tab_front(y) - SLIT, rudder_te(y) - .005, 4)], "dark")
    for s in (1, -1):
        def spot(y, z0, z1, h, lift):
            m.grid([[(s * (float(rudder_face(q, z)) + lift), q, z) for q in (y - h / 2, y + h / 2)] for z in (z0, z1)], "dark")
        for y in (y0 + .03, (y0 + y1) / 2, y1 - .03):
            f = tab_front(y)
            spot(y, f - SLIT - .007, f + .006, .016, .0006)
            m.tube([(s * float(rudder_face(y, f)), y - .007, f - .002), (s * float(rudder_face(y, f)), y + .007, f - .002)], .003, "steel", 6)
        for y in RUDDER_HINGES:
            spot(y, sh.HZ + .001, sh.HZ + .018, .020, .0006)
            m.box((s * (float(rudder_face(y, sh.HZ + .009)) - .0005), y, sh.HZ + .008), (.004, .007, .020), "steel", .001, seg=1)
        p = cable_post(s)
        m.box((p[0] - s * .012, p[1], p[2]), (.030, .009, .014), "steel", .002, seg=1)
        m.tube([p - v3(0, .009, 0), p + v3(0, .009, 0)], .0042, "steel", 8)
    # Control rod with its fairing and horn on the left face, at the tab's lower end.
    y = y0 + .045
    te = rudder_te(y)
    x = float(rudder_face(y, te - _c - .16))
    m.tube([(-x - .002, y, te - _c - .20), (-.050, y, te - _c - .02), (-.050, y, te - _c + .03)], .0055, "steel", 8)
    m.box((-x + .002, y, te - _c - .20), (.012, .030, .20), "steel", .004)
    m.box((-.036, y, te - _c + .025), (.034, .012, .030), "steel", .002)
    m.tube([(-.050, y - .011, te - _c + .028), (-.050, y + .011, te - _c + .028)], .0050, "steel", 8)
    return m


def cable_post(s):
    """Where a rudder cable takes hold of the rudder, beside the hinge line."""
    return v3(s * (nose_radius(CABLE_Y) + .024), CABLE_Y, sh.HZ + .012)


def cable_exit(s):
    """Where the cable leaves the tail cone."""
    z = sh.HZ - .205
    return v3(s * (float(sh.half(z, CABLE_Y)) - .004), CABLE_Y, z)


def rudder_cable(s):
    """Cable from its exit to the post, with its crimped sleeve."""
    a, b = cable_exit(s), cable_post(s)
    u = unit(b - a)
    m = Mesh()
    m.tube([a - u * .02, b], .0026, "steel", 6)
    m.tube([b - u * .062, b - u * .030], .0062, "steel", 8)
    m.tube([b - u * .030, b - u * .002], .0040, "steel", 6)
    return m


def tail_seals():
    """Dark strips in the rudder's groove and round its balance, and the cable slots in the tail cone."""
    m = Mesh()
    m.sharp = 35
    b0, b1, d = BALANCE
    for part in ([y for y in RUDDER_Y[2:] if y < b0 - .010] + [b0 - .010], [b1 + .010] + [y for y in RUDDER_Y if y > b1 + .010]):
        rows = []
        for y in part:
            r = nose_radius(y) + .0045
            lo, hi = 30 * RAD, 90 * RAD  # the strip ends 2 mm inside the skin
            for _ in range(9):
                a = (lo + hi) / 2
                lo, hi = (a, hi) if r * math.sin(a) < body_x(sh.HZ - r * math.cos(a), y) - .0020 else (lo, a)
            rows.append([(r * math.sin(q), y, sh.HZ - r * math.cos(q)) for q in np.linspace(20 * RAD, lo, 7)])
        for s in (1, -1):
            m.grid([[(s * q[0], q[1], q[2]) for q in row] for row in rows], "dark")
    for s in (1, -1):
        front, e = sh.HZ - d - .012, .0016 * s
        m.grid([[(e, y, z) for z in (front - .001, front + .016)] for y in (b0 - .010, b1 + .010)], "dark")
        for y, k in ((b0 - .010, 1), (b1 + .010, -1)):
            m.grid([[(e, y + q, z) for q in (-.001 * k, .013 * k)] for z in (front, sh.HZ - .05)], "dark")
        p = cable_exit(s)
        rows = []
        for t in np.linspace(0, 1, 9):
            w = .011 * math.sqrt(max(1 - (2 * t - 1) ** 4, .02))
            z = p[2] + lerp(-.030, .050, t)
            rows.append([(s * (float(sh.half(z, p[1] + q)) + .0008), p[1] + q, z) for q in (-w, 0, w)])
        m.grid(rows, "dark")
    return m


# ---- fillets --------------------------------------------------------------------------------------------------------------
def body_x(z, y):
    """Half-breadth of the airframe: the fuselage, or the root of the fin where that is wider."""
    return max(float(sh.half(z, y)), float(foil_half(y, z)) if y > .40 else 0.0)


@lru_cache(maxsize=None)
def _housing_side(z):
    r = housing_ring(z)
    return r[int(np.argmax(r[:, 0])):][::-1]  # from the bottom up to the shoulder


def side_x(z, y):
    """Half-breadth of the closed side: the fuselage or, where it stands further out, the radiator housing."""
    x = 0.0 if SPLIT_Z[0] < z < SPLIT_Z[1] and y < seam_y(z) else body_x(z, y)
    if 1.6 < z < SPLIT_Z[1]:
        r = _housing_side(round(z, 6))
        if r[0, 1] <= y <= r[-1, 1]:
            x = max(x, float(np.interp(y, r[:, 1], r[:, 0])))
    return x


LAP = .0018  # the fairing sheets lie this far proud of the body skin and end in a crisp lapped edge


# Upper wing-root fillet, right side (NAA fillet drawings Q491 and the fillet plan view): width on the wing and height on the
# fuselage against the station. It is about 0.11 m square over the front of the wing, widens to 0.26 m at the trailing edge and
# runs out to a point on the fuselage side.
FILLET_TE, FILLET_END = 2.49, 3.02
_FW = Fair([(-.225, .022), (-.15, .058), (-.05, .092), (.08, .108), (.30, .110), (.70, .112), (1.0, .118), (1.4, .150), (1.8, .200), (2.1, .235), (2.49, .260)], 1e-8, 5)
_FH = Fair([(-.225, .020), (-.15, .055), (-.05, .085), (.08, .102), (.30, .107), (.70, .107), (1.0, .110), (1.4, .130), (1.8, .165), (2.1, .192), (2.35, .204), (2.55, .192), (2.70, .160), (2.85, .100), (2.95, .046), (3.02, .010)], 3e-8, 5)
_FT = Fair([(0, 1), (.04, .90), (.15, .650), (.28, .455), (.43, .300), (.58, .175), (.73, .085), (.87, .030), (1.0, .004)], 1e-7, 6)


def wing_fillet():
    f = wing_frame(1)

    def upper(z, x):
        # Height of the wing's upper skin above (x, z): the frame tilts by incidence and dihedral, so iterate once.
        q = v3(x * S, 0, z * S)
        p = apply(f, [wing_skin(q[0], q[2], True)])[0]
        p = apply(f, [wing_skin(q[0], q[2] - (p[2] - q[2]), True)])[0]
        return p[1] / S
    turn = np.linspace(0, math.pi / 2, 15)
    g, low = [], []
    zs = np.concatenate([[-.225, -.215, -.195, -.165, -.125, -.08, -.02], np.linspace(.05, FILLET_TE, 20), FILLET_TE + (FILLET_END - FILLET_TE) * np.linspace(0, 1, 19)[1:] ** 1.1])
    x_te = side_x(FILLET_TE, -.6) + float(_FW(FILLET_TE))
    y_te, fall = upper(FILLET_TE, x_te), upper(FILLET_TE, x_te) - upper(FILLET_TE - .06, x_te)
    for z in zs:
        t = max(z - FILLET_TE, 0) / (FILLET_END - FILLET_TE)
        k = float(_FT(t))
        w, h = float(_FW(z)) * k, float(_FH(z))
        ground = upper(min(z, FILLET_TE), side_x(z, -.45) + .02)
        x = side_x(z, ground) + w
        y = (upper(z, x) if t == 0 else y_te + fall / .06 * .10 * (1 - math.exp(-(z - FILLET_TE) / .10)) + .055 * t ** 2) - .001
        rise = .0875 * w * (1 if t == 0 else max(0, 1 - 2 * t))  # the wing's dihedral under the arc
        row = []
        for a in turn:
            v = y + h * (1 - math.cos(a)) - rise * (1 - (1 - math.sin(a)) ** 1.0) * math.cos(a)
            row.append((side_x(z, v) + w * (1 - math.sin(a)) + (LAP if z < FILLET_END - .02 else -.004), v, z))
        top_ = row[-1][1] + LAP
        row.append((side_x(z, top_) - .006, top_, z))
        g.append(row)
        # Underside: a thin sheet over the wing and flap, a shallow keel behind the trailing edge.
        d = .010 if t == 0 else .010 + .075 * math.sin(math.pi * min(1, t * 1.15) ** .7) if t < .87 else .010
        under = []
        for q in np.linspace(0, 1, len(row)):
            v = y - .003 - (d - .003) * math.sin(q * math.pi / 2)
            under.append((max(side_x(z, v) + w * (1 - q) - .006 * q, .05), v, z))
        low.append(under)
    m = Mesh()
    m.sharp = 60
    g, low = np.array(g), np.array(low)
    m.grid(g, "skin_plain")
    m.grid(low, "skin_plain")
    m.grid([g[:, 0], low[:, 0]], "skin_plain")
    return m


def stab_fillet():
    """Fairings between the fixed stabiliser and the body, above and below (right side)."""
    t = frame((0, T["stab_y"], stab_hinge_z()), rot((1, 0, 0), T["stab_incidence_deg"] * RAD))
    m = Mesh()
    pf = T["stab_planform"]
    s = 0.0597
    le, te = pf["le"][0][1] + .021, stab_hinge_z() - .004
    c = pf["te"][0][1] - le
    for up in (1, -1):
        g = []
        for z in np.linspace(le - .012, te, 18):
            f = np.clip((z - le) / c, 0, 1)
            h = half_thickness(float(f)) * T["stab_thickness"]
            p = apply(t, [(0, up * h, z - stab_hinge_z())])[0] / S
            r = float(godot_monotone([(le - .012, .012), (le + .02, .042), (lerp(le, te, .45), .046), (lerp(le, te, .8), .030), (te, .012)], z)) * (1.0 if up > 0 else .75)
            row = []
            for a in np.linspace(0, math.pi / 2, 8):
                y = p[1] + up * r * (1 - math.cos(a)) - up * .001
                row.append((body_x(p[2], y) + r * (1 - math.sin(a)) + LAP, y, p[2]))
            y = p[1] + up * (r + LAP)
            row.append((body_x(p[2], y) - .006, y, p[2]))
            g.append(row)
        for e, dz in ((0, -.002), (-1, .002)):  # close the ends onto the body
            end = [(body_x(q[2] + dz, q[1]) - .006, q[1], q[2] + dz) for q in g[e]]
            g.insert(0, end) if e == 0 else g.append(end)
        m.grid(g, "skin_plain")
    return m


def stab_hinge_z():
    return 1.4903
