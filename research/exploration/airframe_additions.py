"""Parts a stick-type airframe has that the Mega Stick masters leave out, generated from each master's own geometry
for the exploration pack (Blender 5.2.2; the master is never saved).

D-tube sheeting. The RHB Ultra Stick 120 plan the Mega Stick is drawn from sheets the leading edge back to the main
spar, top and bottom ("1/16 sheeting", "D Tube Sheeting Extends"): with the spar's shear webs it closes a torsion box
(the "D tube") that keeps the wing from twisting. The masters leave every bay open there and run the rib cap strips
to the leading edge. This adds one balsa sheet per wing panel and face, lofted through every rib's measured cap
profile from the leading-edge strip's rear face to the main spar's front face, as thick as the caps less 0.15 mm (the
covering lies on the caps), and trims each rib's cap strip back to the spar, as a builder does under sheeting.
"""

import re

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

GENERATOR = "research/exploration/airframe_additions.py"
SAMPLES = 16  # chordwise points per rib station
Z_RAYS = 60  # vertical probes that find the spar cap's front face at a station
FILM_CLEARANCE_M = 0.00015  # the sheet's outer face sits this far under the covering
FILM_FADE_M = 0.008  # aft of the spar the film returns to its drawn sag over this distance
FILMS = ("Ala_fija_%s", "P26_Film_superior_fijo_%s", "P26_Film_inferior_fijo_%s")  # main and tip-bay covering
SIDES = ("Der", "Izq")
FACES = (("Sup", 1.0), ("Inf", -1.0))


def _world_bvh(obj, depsgraph):
    mesh = bmesh.new()
    mesh.from_object(obj, depsgraph)
    mesh.transform(obj.matrix_world)
    tree = BVHTree.FromBMesh(mesh)
    points = [v.co.copy() for v in mesh.verts]
    mesh.free()
    lo = Vector([min(p[i] for p in points) for i in range(3)])
    hi = Vector([max(p[i] for p in points) for i in range(3)])
    return tree, lo, hi


def _ray(tree, origin, direction, distance=10.0):
    hit = tree.ray_cast(origin, direction, distance)
    return None if hit[0] is None else hit[0]


def _station(rib, cap, spar, rib_box, cap_box, sign, unit_m):
    """One rib station's sheet section: (y, [(x, z_outer)...], thickness) in master units, or a reason string."""
    rib_tree, rlo, rhi = rib_box
    cap_tree, clo, chi = cap_box
    y = (clo.y + chi.y) / 2
    x_a = clo.x  # the cap starts at the leading-edge strip's rear face
    hits = []
    for k in range(Z_RAYS + 1):
        z = rlo.z + (rhi.z - rlo.z) * k / Z_RAYS
        hit = _ray(spar, Vector((x_a, y, z)), Vector((1, 0, 0)))
        if hit is not None:
            hits.append(hit.x)
    if not hits:
        return "spar cap not found ahead of the cap"
    x_b = min(hits)
    if not x_a < x_b:
        return "spar cap ahead of the leading edge"
    start = Vector((0, 0, (chi.z + 1.0) if sign > 0 else (clo.z - 1.0)))
    down = Vector((0, 0, -sign))
    points, depths = [], []
    for i in range(SAMPLES + 1):
        x = x_a + (x_b - x_a) * i / SAMPLES
        x = min(max(x, x_a + 0.0005 / unit_m), x_b - 0.0005 / unit_m)
        outer = _ray(cap_tree, Vector((x, y, start.z)), down)
        under = _ray(rib_tree, Vector((x, y, start.z)), down)
        if outer is None:
            continue
        points.append((x, outer.z))
        if under is not None:
            depths.append(sign * (outer.z - under.z))
    if len(points) < SAMPLES // 2:
        return "cap profile not found"
    depths.sort()
    thickness = depths[len(depths) // 2] if depths else 0.0
    if not 0.0005 / unit_m < thickness < 0.006 / unit_m:
        return "cap thickness %.2f mm out of range" % (thickness * unit_m * 1000)
    # the ends at x_a and x_b exactly, so the sheet butts the strip and the spar
    points[0] = (x_a, points[0][1])
    points[-1] = (x_b, points[-1][1])
    return y, points, thickness, x_b


def _resample(points, count):
    """count+1 points evenly spaced in x along a station's (x, z) polyline."""
    x0, x1 = points[0][0], points[-1][0]
    out = []
    for i in range(count + 1):
        x = x0 + (x1 - x0) * i / count
        for (xa, za), (xb, zb) in zip(points, points[1:]):
            if xa <= x <= xb or (i == count and x == xb):
                t = 0.0 if xb == xa else (x - xa) / (xb - xa)
                out.append((x, za + (zb - za) * t))
                break
        else:
            out.append(points[-1] if x >= points[-1][0] else points[0])
    return out


def _sheet_mesh(name, sections, sign, inset):
    """A closed loft: each section is (y, [(x, z_outer)...], thickness) with the same point count."""
    verts, faces = [], []
    n = len(sections[0][1])
    for y, points, thickness in sections:
        for x, z in points:
            verts.append((x, y, z - sign * inset))
        for x, z in points:
            verts.append((x, y, z - sign * thickness))
    ring = 2 * n
    for s in range(len(sections) - 1):
        a, b = s * ring, (s + 1) * ring
        for i in range(n - 1):
            faces.append((a + i, a + i + 1, b + i + 1, b + i))  # outer
            faces.append((a + n + i, b + n + i, b + n + i + 1, a + n + i + 1))  # inner
        faces.append((a, b, b + n, a + n))  # front edge
        faces.append((a + n - 1, a + 2 * n - 1, b + 2 * n - 1, b + n - 1))  # rear edge
    last = (len(sections) - 1) * ring
    for base in (0, last):
        for i in range(n - 1):
            faces.append((base + i, base + n + i, base + n + i + 1, base + i + 1))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    fix = bmesh.new()
    fix.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(fix, faces=fix.faces)
    fix.to_mesh(mesh)
    fix.free()
    mesh.update()
    return mesh


def _trim(obj, x_cut, y=0, slope=0):
    """Cut a cap strip at the local spar face (master frame) and keep the part aft of it, closing the cut."""
    if obj.data.users > 1:
        obj.data = obj.data.copy()
    inverse = obj.matrix_world.inverted()
    co = inverse @ Vector((x_cut, y, 0))
    no = (inverse.to_3x3().transposed().inverted() @ Vector((1, -slope, 0))).normalized()
    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    geom = mesh.verts[:] + mesh.edges[:] + mesh.faces[:]
    result = bmesh.ops.bisect_plane(mesh, geom=geom, plane_co=co, plane_no=no, clear_inner=True)
    cut = [e for e in result["geom_cut"] if isinstance(e, bmesh.types.BMEdge) and e.is_boundary]
    if cut:
        bmesh.ops.holes_fill(mesh, edges=cut, sides=0)
    left = len(mesh.faces)
    mesh.to_mesh(obj.data)
    mesh.free()
    obj.data.update()
    return left


def _surface(sections, x, y, fade):
    """The sheet's outer z under (x, y), the weight to lay the film there (1 on the sheet, fading to 0 within fade
    aft of its rear edge) and the zone's front x; None outside the sheet's span or ahead of it."""
    ys = [s[0] for s in sections]
    lo, hi = min(ys), max(ys)
    if not lo <= y <= hi:
        return None
    order = sorted(range(len(sections)), key=lambda i: ys[i])
    for a, b in zip(order, order[1:]):
        ya, yb = ys[a], ys[b]
        if ya <= y <= yb:
            t = 0.0 if yb == ya else (y - ya) / (yb - ya)
            pa, pb = sections[a][1], sections[b][1]
            points = [(xa + (xb - xa) * t, za + (zb - za) * t) for (xa, za), (xb, zb) in zip(pa, pb)]
            break
    x_front, x_rear = points[0][0], points[-1][0]
    if x < x_front:
        return None
    if x > x_rear:
        weight = 1.0 - (x - x_rear) / fade
        return None if weight <= 0.0 else (points[-1][1], weight, x_front)
    for (xa, za), (xb, zb) in zip(points, points[1:]):
        if xa <= x <= xb:
            return (za + (zb - za) * (0.0 if xb == xa else (x - xa) / (xb - xa)), 1.0, x_front)
    return None


def _lay_film(obj, built, depsgraph, unit_m):
    """Bake the covering's modifiers and lay its film on the sheets: over the D-tube the film no longer sags between
    ribs. Returns the number of vertices moved."""
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph), depsgraph=depsgraph)
    obj.modifiers.clear()
    obj.data = mesh
    world = obj.matrix_world
    inverse = world.inverted()
    fade = FILM_FADE_M / unit_m
    moved = 0
    for vertex in mesh.vertices:
        p = world @ vertex.co
        top = _surface(built[1.0], p.x, p.y, fade)
        bottom = _surface(built[-1.0], p.x, p.y, fade)
        if top is None or bottom is None:
            continue
        middle = (top[0] + bottom[0]) / 2
        sign, (z, weight, _) = (1.0, top) if p.z > middle else (-1.0, bottom)
        target = z  # the sheet's outer face is the cap top less the clearance; the film goes back on the caps' line
        target += sign * FILM_CLEARANCE_M / unit_m
        if sign * (target - p.z) <= 0.0:
            continue
        p.z += (target - p.z) * weight
        vertex.co = inverse @ p
        moved += 1
    mesh.update()
    return moved


def d_tube(scene, root, unit_m, balsa_prefix="V56 | Lite · Balsa", *, prefix="", extended=False, swept=False):
    """Adds the D-tube sheets and trims the cap strips under them. Returns (log entries, notes)."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    balsa = next((m for m in bpy.data.materials if m.name.startswith(balsa_prefix)), None)
    log, notes = [], []
    for side in SIDES:
        built = {}
        ribs = []
        for obj in scene.objects:
            if not obj.name.startswith(prefix):
                continue
            base = obj.name.removeprefix(prefix)
            match = re.fullmatch(r"Costilla_fija_%s_(\d+)" % side, base)
            if extended and not match:
                match = re.fullmatch(r"V272 · Extensión \d+ · Costilla_fija_%s_(\d+)" % side, base)
            if match and obj.type == "MESH" and obj.visible_get():
                ribs.append((int(match[1]), obj))
        for face, sign in FACES:
            spar = bpy.data.objects.get(prefix + "Larguero1_cabeza_%s_%s" % ("superior" if sign > 0 else "inferior", side))
            if spar is None or not ribs:
                notes.append("%s %s: no ribs or main spar cap; no sheet" % (side, face))
                continue
            spar_tree = _world_bvh(spar, depsgraph)[0]
            sections, trims = [], []
            for number, rib in sorted(ribs, key=lambda entry: (entry[0], entry[1].name)):
                stem = rib.name.split("Costilla_fija_")[0]
                cap = bpy.data.objects.get(stem + "P24_Apoyo_C%02d_%s_%s" % (number, face, side)) \
                    or bpy.data.objects.get(stem + "P23_Tapeta_R%02d_%s_%s" % (number, face, side))  # the tip bay's rib cap
                if cap is None or not cap.visible_get():
                    notes.append("%s %s rib %d: no cap strip" % (side, face, number))
                    continue
                station = _station(rib, cap, spar_tree, _world_bvh(rib, depsgraph), _world_bvh(cap, depsgraph), sign, unit_m)
                if isinstance(station, str):
                    notes.append("%s %s rib %d: %s" % (side, face, number, station))
                    continue
                y, points, thickness, x_b = station
                sections.append((y, _resample(points, SAMPLES), thickness))
                trims.append((cap, x_b, y))
            if len(sections) < 2:
                notes.append("%s %s: fewer than two stations; no sheet" % (side, face))
                continue
            sections.sort(key=lambda s: abs(s[0]))
            # Run the sheet from the leading-edge strip's root end to its tip end, extending the end sections along
            # the panel's own sweep and dihedral.
            strip = bpy.data.objects.get(prefix + "Liston_borde_ataque_%s" % side)
            if strip is not None:
                _, lo, hi = _world_bvh(strip, depsgraph)
                ends = sorted((lo.y, hi.y), key=abs)
                for end, (near, far) in ((ends[0], (sections[0], sections[1])), (ends[1], (sections[-1], sections[-2]))):
                    if abs(end - near[0]) < 1e-6:
                        continue
                    t = (end - near[0]) / (near[0] - far[0])
                    points = [(xa + (xa - xb) * t, za + (za - zb) * t) for (xa, za), (xb, zb) in zip(near[1], far[1])]
                    extension = (end, points, near[2])
                    if abs(end) < abs(sections[0][0]):
                        sections.insert(0, extension)
                    else:
                        sections.append(extension)
            name = prefix + "Chapa_tubo_D_%s_%s" % (face, side)
            mesh = _sheet_mesh(name, sections, sign, FILM_CLEARANCE_M / unit_m)
            if balsa is not None:
                mesh.materials.append(balsa)
            sheet = bpy.data.objects.new(name, mesh)
            scene.collection.objects.link(sheet)
            sheet.parent = root
            log.append(("added", name))
            for cap, x_b, y in trims:
                # The sweep modifier acts after mesh edits. A world cut on the
                # original vertices would apply the spanwise offset twice.
                slope = 0.0
                if swept:
                    mesh = bpy.data.meshes.new_from_object(cap.evaluated_get(depsgraph), depsgraph=depsgraph)
                    cap.modifiers.clear()
                    cap.data = mesh
                    _, other_x, other_y = min((v for v in trims if v[0] != cap), key=lambda v: abs(v[2] - y))
                    slope = (other_x - x_b) / (other_y - y)
                _trim(cap, x_b, y, slope)
                log.append(("trimmed", cap.name))
            mean = sum(s[2] for s in sections) / len(sections) * unit_m * 1000
            notes.append("%s %s: %d stations, %.2f mm sheet" % (side, face, len(sections), mean - FILM_CLEARANCE_M * 1000))
            built[sign] = sections
        if len(built) == 2:
            for film in FILMS:
                obj = bpy.data.objects.get(prefix + film % side)
                if obj is not None and obj.visible_get():
                    moved = _lay_film(obj, built, depsgraph, unit_m)
                    log.append(("film", obj.name))
                    notes.append("%s: %d film vertices laid on the sheet" % (obj.name, moved))
    bpy.context.view_layer.update()
    return log, notes


# MGS-17: the RHB plan and the kit photos brace every built-up control surface with a Warren truss of diagonals
# (ailerons, flaps, elevator halves); the masters draw them as ladders of ribs only. The rudder is near-solid wood
# (front and tapered trailing pieces leave an 11 mm gap) and stays as drawn. One diagonal per bay,
# alternating, from the front strip at one rib to the trailing strip at the next; its ends lie on the rib faces,
# its depth follows the surface's taper (front strip to trailing strip), flush with the ribs under the caps.
CONTROL_PREFIXES = ("CTRL_Aleron_", "CTRL_Flap_", "CTRL_Elevador", "CTRL_Timon_direccion")
TRUSS_WIDTH_M = 0.0032  # 1/8 in balsa
TRUSS_MIN_BAY_M = 0.025  # the ailerons' 19 mm tip bay stays open
TRUSS_MERGE_M = 0.006  # cap strips stacked on a rib count as that rib
SURFACE_NAMES = {"CTRL_Aleron_": "Aleron", "CTRL_Flap_": "Flap", "CTRL_Elevador": "Elevador",
                 "CTRL_Timon_direccion": "Timon"}


def _box(obj):
    points = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    return (Vector([min(p[i] for p in points) for i in range(3)]), Vector([max(p[i] for p in points) for i in range(3)]))


def _truss_bay(name, a, b, front_x, back_x, span, thick, depth, width, material, parent):
    """One diagonal as a parallelogram prism: ends on the rib planes at span coordinates a and b."""
    run = back_x - front_x
    across = b - a
    length = (run * run + across * across) ** 0.5
    delta = width * length / abs(across)  # chordwise run of an end so the member is `width` wide
    corners = [(front_x, a), (front_x + delta, a), (back_x, b), (back_x - delta, b)]
    verts = []
    for sign in (-1.0, 1.0):
        for x, s in corners:
            mid, half = depth(x)
            v = [0.0, 0.0, 0.0]
            v[0], v[span], v[thick] = x, s, mid + sign * half
            verts.append(v)
    faces = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    mesh.update()
    if material is not None:
        mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    for collection in parent.users_collection:
        collection.objects.link(obj)
    world = obj.matrix_world.copy()
    obj.parent = parent
    obj.matrix_world = world
    return obj


def control_trusses(unit_m, *, elevator_only=False):
    """Add the truss diagonals to every built-up control surface. Returns (log, notes)."""
    log, notes = [], []
    controls = [o for o in bpy.data.objects if o.type == "EMPTY"
                and re.sub(r"^BIP · ", "", o.name).startswith(CONTROL_PREFIXES)]
    for control in controls:
        base = re.sub(r"^BIP · ", "", control.name)
        if elevator_only and base != "CTRL_Elevador":
            continue
        prefix = "BIP · " if control.name.startswith("BIP · ") else ""
        surface = next(SURFACE_NAMES[p] for p in CONTROL_PREFIXES if base.startswith(p))
        members = [o for o in control.children_recursive if o.type == "MESH" and o.visible_get()
                   and not re.search(r"rueda|alambre", o.name, re.IGNORECASE)]  # the rudder carries the tail wheel
        if not members:
            continue
        lo = Vector([min(_box(o)[0][i] for o in members) for i in range(3)])
        hi = Vector([max(_box(o)[1][i] for o in members) for i in range(3)])
        span = 1 if (hi.y - lo.y) >= (hi.z - lo.z) else 2
        thick = 2 if span == 1 else 1
        # The elevator's control drives both halves: one truss per side of the centre line.
        halves = [members] if span == 2 or base != "CTRL_Elevador" else [
            [o for o in members if (_box(o)[0].y + _box(o)[1].y) < 0], [o for o in members if (_box(o)[0].y + _box(o)[1].y) > 0]]
        for half in halves:
            if not half:
                continue
            boxes = {o: _box(o) for o in half}
            s_lo = min(b[0][span] for b in boxes.values())
            s_hi = max(b[1][span] for b in boxes.values())
            c_lo = min(b[0].x for b in boxes.values())
            c_hi = max(b[1].x for b in boxes.values())
            chord, length = c_hi - c_lo, s_hi - s_lo
            strips = [o for o, (l, h) in boxes.items() if h[span] - l[span] > 0.7 * length and h.x - l.x < 0.25 * chord]
            # Ribs and cross-members, and the wider root and tip blocks (up to 45 mm), run along the chord.
            ribs = [o for o, (l, h) in boxes.items() if h.x - l.x > 0.5 * chord and h[span] - l[span] < 0.045 / unit_m]
            if len(strips) < 2 or len(ribs) < 2:
                notes.append("truss %s: no strips or ribs found" % control.name)
                continue
            front = min(strips, key=lambda o: (boxes[o][0].x + boxes[o][1].x))
            back = max(strips, key=lambda o: (boxes[o][0].x + boxes[o][1].x))
            front_x, back_x = boxes[front][1].x, boxes[back][0].x
            if (back_x - front_x) < 0.35 * chord:  # a near-solid surface (the rudder): no open bays to brace
                notes.append("truss %s: solid surface, %.0f mm open chord" % (control.name, (back_x - front_x) * unit_m * 1000))
                continue
            (fl, fh), (bl, bh) = boxes[front], boxes[back]

            def depth(x, fl=fl, fh=fh, bl=bl, bh=bh, front_x=front_x, back_x=back_x):
                t = (x - front_x) / (back_x - front_x)
                low = fl[thick] + (bl[thick] - fl[thick]) * t
                high = fh[thick] + (bh[thick] - fh[thick]) * t
                return (low + high) / 2, (high - low) / 2
            stations = []  # rib faces along the span: [(low face, high face)], stacked caps merged
            for o in sorted(ribs, key=lambda o: boxes[o][0][span]):
                l, h = boxes[o][0][span], boxes[o][1][span]
                if stations and l - stations[-1][1] < TRUSS_MERGE_M / unit_m:
                    stations[-1] = (min(stations[-1][0], l), max(stations[-1][1], h))
                else:
                    stations.append((l, h))
            material = ribs[0].material_slots[0].material if ribs[0].material_slots else None
            side = "Der" if "_Der" in base else ("Izq" if "_Izq" in base else ("Der" if half is halves[0] and len(halves) > 1 else "Izq" if len(halves) > 1 else ""))
            count = 0
            for k in range(len(stations) - 1):
                a, b = stations[k][1], stations[k + 1][0]
                if (b - a) * unit_m < TRUSS_MIN_BAY_M:
                    continue
                count += 1
                if count % 2 == 0:
                    a, b = b, a
                name = "%sDiagonal_%s%s_%02d" % (prefix, surface, "_" + side if side else "", count)
                obj = _truss_bay(name, a, b, front_x, back_x, span, thick, depth, TRUSS_WIDTH_M / unit_m, material,
                                 ribs[0].parent)
                log.append(("added", obj.name))
            notes.append("truss %s%s: %d diagonals" % (control.name, (" " + side) if len(halves) > 1 else "", count))
    bpy.context.view_layer.update()
    return log, notes
