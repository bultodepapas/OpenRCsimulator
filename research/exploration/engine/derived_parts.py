"""XPL-06 follow-up: derived internal parts for the GP123 engine pack (runs inside Blender, from export_engine_pack.py).

The engine file models the cylinders' cast transfer channels as voids but not the gas in them, has no pulse line to
the WJ-71's pump, and its mufflers are empty 0.8 mm cans. These parts are generated here, fitted to measurements of
the file at its rest pose, and exported as ordinary pack parts marked `added` (labels end in "(added)"):

- Transfer passage (gas volume of each cast channel): fills the measured channel void from the crankcase mouth to
  its port window, inset from every wall. Four parts, `section_only`.
- Impulse line: a crankcase nipple, a 4 mm hose and a pump-cover nipple, from the crankcase's lower front face to the
  pump cover over the pump chamber. External, always shown.
- Muffler interior, per can: an inlet pipe under the inlet stub, a perforated baffle and an outlet pipe to the stinger,
  fitted inside the measured can. `section_only` (the lab ghosts them in its exhaust view).

Every part is checked numerically against every other mesh (triangle overlap and nearest distance) and against the
crank train over a full turn; the numbers go to the pack's lab data (`added`). The engine .blend is never saved.
Coordinates here are Blender world metres; the pack's model frame is (x, y, z) -> (-x, z, y).
"""
from __future__ import annotations

import math

import bpy
import bmesh
from mathutils import Matrix, Vector, geometry
from mathutils.bvhtree import BVHTree

GENERATOR = "research/exploration/engine/derived_parts.py"
INSET = 0.00035  # gas bodies stay this far inside the walls they fill
MOVING = ("Ciguenal", "Contrapeso", "Biela", "Piston")  # the crank train that sweeps the crankcase and bores


def to_model(v):
    return [round(-v.x, 6) + 0.0, round(v.z, 6) + 0.0, round(v.y, 6) + 0.0]


def _mesh_points(obj):
    depsgraph = bpy.context.evaluated_depsgraph_get()
    mesh = obj.evaluated_get(depsgraph).to_mesh()
    points = [obj.matrix_world @ v.co for v in mesh.vertices]
    faces = [p.vertices[:] for p in mesh.polygons]
    return points, faces


def _tree(obj):
    points, faces = _mesh_points(obj)
    return BVHTree.FromPolygons(points, faces), points


def _hits(tree, start, direction, count=8, reach=0.2):
    out, s = [], start.copy()
    for _ in range(count):
        hit = tree.ray_cast(s, direction, reach)
        if hit[0] is None:
            break
        out.append((hit[0] - start).length)
        s = hit[0] + direction * 1e-5
    return out


def _material(name, color, alpha=1.0, metallic=0.0, roughness=0.5):
    material = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    try:
        material.use_nodes = True
    except AttributeError:
        pass
    bsdf = material.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (*color, 1.0)
        bsdf.inputs["Alpha"].default_value = alpha
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
    if alpha < 1.0:
        for attribute, value in (("surface_render_method", "BLENDED"), ("blend_method", "BLEND")):
            try:
                setattr(material, attribute, value)
            except (AttributeError, TypeError):
                pass
    return material


def _object(name, bm, material):
    mesh = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


# --- Mesh builders -----------------------------------------------------------------------------------------------

def _prism(bm, outline, normal, depth):
    """Extrude a closed outline (list of Vectors, planar) by `depth` along `normal`, both caps closed."""
    bottom = [bm.verts.new(p) for p in outline]
    top = [bm.verts.new(p + normal * depth) for p in outline]
    bm.faces.new(bottom)
    bm.faces.new(list(reversed(top)))
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bottom[i], bottom[j], top[j], top[i]))


def _perforated_plate(bm, outline, holes, normal, depth):
    """A plate from a 2D outline with circular holes (all as 3D points in one plane), extruded along normal."""
    loops = [outline] + holes
    triangles = geometry.tessellate_polygon([[tuple(p) for p in loop] for loop in loops])
    flat = [p for loop in loops for p in loop]
    lower = [bm.verts.new(p) for p in flat]
    upper = [bm.verts.new(p + normal * depth) for p in flat]
    for a, b, c in triangles:
        bm.faces.new((lower[a], lower[b], lower[c]))
        bm.faces.new((upper[c], upper[b], upper[a]))
    start = 0
    for loop in loops:
        n = len(loop)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((lower[start + i], lower[start + j], upper[start + j], upper[start + i]))
        start += n


def _frames(path):
    """Parallel-transport frames along a polyline: [(point, tangent, normal, binormal)]."""
    tangents = []
    for i in range(len(path)):
        a = path[max(i - 1, 0)]
        b = path[min(i + 1, len(path) - 1)]
        tangents.append((b - a).normalized())
    reference = Vector((0.0, 0.0, 1.0)) if abs(tangents[0].z) < 0.9 else Vector((1.0, 0.0, 0.0))
    normal = tangents[0].cross(reference).normalized()
    frames = []
    for i, point in enumerate(path):
        if i > 0:
            axis = tangents[i - 1].cross(tangents[i])
            if axis.length > 1e-9:
                angle = tangents[i - 1].angle(tangents[i])
                normal = (Matrix.Rotation(angle, 3, axis.normalized()) @ normal).normalized()
        binormal = tangents[i].cross(normal).normalized()
        frames.append((point, tangents[i], normal, binormal))
    return frames


def _tube(bm, path, outer, inner=0.0, sides=16):
    """A tube along a polyline; hollow when inner > 0 (ends closed by annuli), else capped solid."""
    frames = _frames(path)

    def ring(radius):
        rings = []
        for point, _, normal, binormal in frames:
            rings.append([bm.verts.new(point + (normal * math.cos(a) + binormal * math.sin(a)) * radius)
                          for a in (2.0 * math.pi * k / sides for k in range(sides))])
        return rings

    outside = ring(outer)
    for r in range(len(outside) - 1):
        for k in range(sides):
            m = (k + 1) % sides
            bm.faces.new((outside[r][k], outside[r][m], outside[r + 1][m], outside[r + 1][k]))
    if inner > 0.0:
        inside = ring(inner)
        for r in range(len(inside) - 1):
            for k in range(sides):
                m = (k + 1) % sides
                bm.faces.new((inside[r][k], inside[r + 1][k], inside[r + 1][m], inside[r][m]))
        for end in (0, -1):
            for k in range(sides):
                m = (k + 1) % sides
                quad = (outside[end][k], inside[end][k], inside[end][m], outside[end][m])
                bm.faces.new(quad if end == 0 else tuple(reversed(quad)))
    else:
        bm.faces.new(list(reversed(outside[0])))
        bm.faces.new(outside[-1])


def _smooth(points, samples=12):
    """Catmull-Rom through the control points."""
    out = []
    padded = [points[0]] + list(points) + [points[-1]]
    for i in range(1, len(padded) - 2):
        p0, p1, p2, p3 = padded[i - 1], padded[i], padded[i + 1], padded[i + 2]
        for k in range(samples):
            t = k / samples
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
    out.append(points[-1])
    return out


# --- Parts -------------------------------------------------------------------------------------------------------

def transfer_passages(made):
    """Gas volume of each cylinder's two cast transfer channels, measured from the cylinder mesh."""
    material = _material("Derived transfer passage", (0.25, 0.72, 1.0), alpha=0.42, roughness=0.3)
    for side, cylinder_name, piston_name in (("D", "Cilindro_D", "Piston_D"), ("I", "Cilindro_I", "Piston_I")):
        tree, _ = _tree(bpy.data.objects[cylinder_name])
        piston, piston_points = _tree(bpy.data.objects[piston_name])
        low = Vector([min(p[i] for p in piston_points) for i in range(3)])
        high = Vector([max(p[i] for p in piston_points) for i in range(3)])
        centre = (low + high) / 2
        axis = Vector((1.0 if centre.x > 0 else -1.0, 0.0, 0.0))
        origin = Vector((0.0, centre.y, 0.0))
        for sign, place in ((1.0, "rear"), (-1.0, "front")):
            normal = Vector((0.0, sign, 0.0))  # Blender +Y is the model's +Z (rear)
            tangent = Vector((0.0, 0.0, 1.0))  # Blender +Z is up
            u_probe = 0.050
            walls = _hits(tree, origin + axis * u_probe, normal)
            bore_r, inner_r, outer_r = walls[0], walls[1], walls[2]
            mid_r = 0.5 * (inner_r + outer_r)
            mid = origin + axis * u_probe + normal * mid_r
            half = min(_hits(tree, mid, tangent, 1)[0], _hits(tree, mid, -tangent, 1)[0])
            top = u_probe + _hits(tree, mid, axis, 1)[0]
            # The window: where the liner between bore and channel is open (measured along the axis).
            liner = origin + normal * (0.5 * (bore_r + inner_r))
            window_bottom = _hits(tree, liner + axis * 0.040, axis, 1)[0] + 0.040
            window_top = top
            # The channel continues down through the gasket into the crankcase mouth; stop clear of the crank.
            bottom = 0.0315
            u0, u1 = bottom, top - INSET
            w0, w1 = window_bottom + INSET, window_top - INSET
            r_in, r_out, r_bore = inner_r + INSET, outer_r - INSET, bore_r + INSET
            halfwidth = half - INSET
            # The window through the liner is narrower than the channel behind it: measure its own sides.
            window_mid = origin + axis * (0.5 * (window_bottom + window_top)) + normal * (0.5 * (bore_r + inner_r))
            window_half = min(_hits(tree, window_mid, tangent, 1)[0], _hits(tree, window_mid, -tangent, 1)[0]) - INSET
            chamfer = 0.0013  # the channel roof is rounded where it meets the outer wall
            channel = [(u0, r_in), (u1, r_in), (u1, r_out - chamfer), (u1 - chamfer, r_out), (u0, r_out)]
            window = [(w0, r_bore), (u1, r_bore), (u1, r_in), (w0, r_in)]
            bm = bmesh.new()
            _prism(bm, [origin + axis * u + normal * r - tangent * halfwidth for u, r in channel], tangent, 2.0 * halfwidth)
            _prism(bm, [origin + axis * u + normal * r - tangent * window_half for u, r in window], tangent, 2.0 * window_half)
            name = "Derived_Transfer_%s_%s" % (side, place)
            obj = _object(name, bm, material)
            centreline = [origin + axis * u + normal * (0.5 * (r_in + r_out)) for u in (u0, 0.5 * (u0 + w0), w0)]
            centreline.append(origin + axis * (0.5 * (w0 + u1)) + normal * (0.5 * (r_bore + r_out)))
            centreline.append(origin + axis * (0.5 * (w0 + u1)) + normal * r_bore)
            made[name] = {
                "label": "Transfer passage, %s %s (added)" % ("left" if axis.x > 0 else "right", place),
                "assembly": "cylinders", "host": cylinder_name, "kind": "transfer_passage", "section_only": True,
                "material": "Gas volume of the cast transfer channel (drawn)",
                "side": "left" if axis.x > 0 else "right", "normal": to_model(normal),
                "path": [to_model(p) for p in centreline],
                "measured": {"channel_inner_mm": round(inner_r * 1000, 2), "channel_outer_mm": round(outer_r * 1000, 2),
                             "half_width_mm": round(half * 1000, 2), "window_half_width_mm": round((window_half + INSET) * 1000, 2),
                             "top_mm": round(top * 1000, 2),
                             "window_bottom_mm": round(window_bottom * 1000, 2)},
                "allowed": [],
            }
    return made


def impulse_line(made):
    """Crankcase nipple, hose and pump-cover nipple: the pump's pulse line."""
    crankcase, _ = _tree(bpy.data.objects["Carter_Delantero"])
    cover, cover_points = _tree(bpy.data.objects["Carburador_Tapa"])
    front = Vector((0.0, -1.0, 0.0))  # Blender -Y is the model's front (-Z)
    x = -0.004  # model x +0.004: over the pump chamber's centre line
    start_hit = crankcase.ray_cast(Vector((x, -0.12, -0.036)), -front, 0.2)
    start, start_normal = start_hit[0], start_hit[1].normalized()
    if start_normal.dot(front) < 0.0:
        start_normal = -start_normal
    end_hit = cover.ray_cast(Vector((x, -0.12, -0.0775)), -front, 0.2)
    end, end_normal = end_hit[0], end_hit[1].normalized()
    if end_normal.dot(front) < 0.0:
        end_normal = -end_normal
    brass = _material("Derived brass nipple", (0.78, 0.6, 0.25), metallic=1.0, roughness=0.35)
    hose_material = _material("Derived pulse hose", (0.95, 0.85, 0.45), alpha=0.8, roughness=0.25)
    nipples = {}
    for name, base, out, host, label in (
            ("Derived_Impulse_Nipple_Crankcase", start, start_normal, "Carter_Delantero", "Impulse nipple, crankcase (added)"),
            ("Derived_Impulse_Nipple_Pump", end, end_normal, "Carburador_Tapa", "Impulse nipple, pump cover (added)")):
        bm = bmesh.new()
        tip = base + out * 0.0055
        _tube(bm, [base - out * 0.0005, base + out * 0.003, tip], 0.0014, 0.0007, 14)
        _object(name, bm, brass)
        nipples[name] = tip
        made[name] = {"label": label, "assembly": "carburettor" if host == "Carburador_Tapa" else "crankcase",
                      "host": host, "kind": "impulse_nipple", "section_only": False,
                      "material": "Brass (drawn)", "allowed": [host, "Derived_Impulse_Hose"], "path": [to_model(base), to_model(tip)]}
    a = nipples["Derived_Impulse_Nipple_Crankcase"]
    b = nipples["Derived_Impulse_Nipple_Pump"]
    # Off each nipple along its face normal, then down in front of the carburettor's mounting face and ID plate.
    controls = [a - start_normal * 0.0025, a + start_normal * 0.003, a + start_normal * 0.007 + Vector((0, 0, -0.004)),
                Vector((x, -0.0435, -0.050)), Vector((x, -0.0425, -0.066)),
                b + end_normal * 0.004, b - end_normal * 0.0025]
    path = _smooth(controls, 10)
    bm = bmesh.new()
    _tube(bm, path, 0.002, 0.0012, 16)
    _object("Derived_Impulse_Hose", bm, hose_material)
    made["Derived_Impulse_Hose"] = {
        "label": "Impulse line to the fuel pump (added)", "assembly": "carburettor", "host": "Carburador_Tapa",
        "kind": "impulse_hose", "section_only": False, "material": "Fuel-proof tubing, 4 mm (drawn)",
        "allowed": ["Derived_Impulse_Nipple_Crankcase", "Derived_Impulse_Nipple_Pump"],
        "path": [to_model(p) for p in path[::4]] + [to_model(path[-1])],
    }
    return made


def muffler_interiors(made):
    steel = _material("Derived muffler steel", (0.55, 0.55, 0.57), metallic=0.8, roughness=0.45)
    for side, name, gasket_name in (("D", "Silenciador_D", "Junta_Escape_D"), ("I", "Silenciador_I", "Junta_Escape_I")):
        tree, points = _tree(bpy.data.objects[name])
        gasket_points, _ = _mesh_points(bpy.data.objects[gasket_name])
        gasket = sum(gasket_points, Vector()) / len(gasket_points)
        out = 1.0 if sum(p.x for p in points) > 0 else -1.0
        axis = Vector((out, 0.0, 0.0))
        far = max(abs(p.x) for p in points)
        tail = [p for p in points if abs(p.x) > far - 0.004]
        stinger = sum(tail, Vector()) / len(tail)
        # The can: probe from a point inside it, below the inlet stub.
        probe = Vector((gasket.x + out * 0.02, gasket.y, -0.066))
        up = _hits(tree, probe, Vector((0, 0, 1)), 1)[0]
        down = _hits(tree, probe, Vector((0, 0, -1)), 1)[0]
        top, bottom = probe.z + up, probe.z - down
        centre = Vector((probe.x, probe.y, 0.5 * (top + bottom)))
        off_axis = centre + Vector((0.0, 0.0, 0.008))  # clear of the stinger's hole in the end cap
        inner_end = abs(centre.x) - _hits(tree, off_axis, -axis, 1)[0]
        outer_end = abs(centre.x) + _hits(tree, off_axis, axis, 1)[0]
        length = outer_end - inner_end
        stinger_axis = Vector((0.0, stinger.y, stinger.z))
        stinger_r = _hits(tree, Vector((out * (outer_end + 0.004), stinger.y, stinger.z)), Vector((0, 0, 1)), 1)[0]
        # Inlet pipe: under the stub, into the first chamber.
        pipe_r = 0.0055
        inlet_top = top - 0.0004
        inlet_bottom = top - 0.013
        bm = bmesh.new()
        _tube(bm, [Vector((gasket.x, centre.y, inlet_top)), Vector((gasket.x, centre.y, inlet_bottom))], pipe_r, pipe_r - 0.0008, 20)
        _object("Derived_Muffler_Inlet_%s" % side, bm, steel)
        # Baffle: the can's measured cross-section, inset, with seven holes.
        baffle_x = out * (inner_end + 0.62 * length)
        outline = []
        for k in range(48):
            a = 2.0 * math.pi * k / 48
            direction = Vector((0.0, math.cos(a), math.sin(a)))
            reach = _hits(tree, Vector((baffle_x, centre.y, centre.z)), direction, 1)[0]
            outline.append(Vector((baffle_x, centre.y, centre.z)) + direction * (reach - 0.0005))
        if out < 0:
            outline.reverse()
        holes = []
        for cx, cz in [(0.0, 0.0)] + [(0.0075 * math.cos(b), 0.0075 * math.sin(b)) for b in (2 * math.pi * k / 6 for k in range(6))]:
            loop = [Vector((baffle_x, centre.y + cx + 0.0022 * math.cos(t), centre.z + cz + 0.0022 * math.sin(t)))
                    for t in (2 * math.pi * k / 12 for k in range(12))]
            holes.append(loop if out > 0 else list(reversed(loop)))
        bm = bmesh.new()
        _perforated_plate(bm, outline, holes, axis, 0.001)
        _object("Derived_Muffler_Baffle_%s" % side, bm, steel)
        # Outlet pipe: from the second chamber into the stinger.
        outlet_start = out * (abs(baffle_x) + 0.006)
        outlet_end = out * (outer_end - 0.0004)
        bm = bmesh.new()
        _tube(bm, [Vector((outlet_start, stinger_axis.y, stinger_axis.z)), Vector((outlet_end, stinger_axis.y, stinger_axis.z))],
              stinger_r - 0.0004, stinger_r - 0.0011, 20)
        _object("Derived_Muffler_Outlet_%s" % side, bm, steel)
        side_name = "left" if out > 0 else "right"
        path = [gasket, Vector((gasket.x, centre.y, top + 0.001)), Vector((gasket.x, centre.y, inlet_bottom)),
                Vector((out * (abs(baffle_x) - 0.012), centre.y, centre.z + 0.002)),
                Vector((baffle_x, centre.y + 0.0075, centre.z)),
                Vector((out * (abs(baffle_x) + 0.004), centre.y, 0.5 * (centre.z + stinger.z))),
                Vector((outlet_start, stinger_axis.y, stinger_axis.z)), Vector((out * far, stinger_axis.y, stinger_axis.z))]
        common = {"assembly": "exhaust", "host": name, "section_only": True, "side": side_name, "allowed": []}
        made["Derived_Muffler_Inlet_%s" % side] = dict(common, label="Muffler inlet pipe, %s (added)" % side_name,
                                                       kind="muffler_inlet", material="Steel tube (drawn)")
        made["Derived_Muffler_Baffle_%s" % side] = dict(common, label="Muffler baffle, %s (added)" % side_name,
                                                        kind="muffler_baffle", material="Perforated steel plate (drawn)")
        made["Derived_Muffler_Outlet_%s" % side] = dict(common, label="Muffler outlet pipe, %s (added)" % side_name,
                                                        kind="muffler_outlet", material="Steel tube (drawn)",
                                                        path=[to_model(p) for p in path],
                                                        measured={"can_inner_length_mm": round(length * 1000, 1),
                                                                  "can_inner_height_mm": round((top - bottom) * 1000, 1),
                                                                  "stinger_inner_radius_mm": round(stinger_r * 1000, 2)})
    return made


# --- Checks ------------------------------------------------------------------------------------------------------

def clearances(made, parts):
    """Overlaps and nearest distances of every derived part against every other mesh, and against the crank train
    (crank, webs, counterweights, rods, pistons) over a full turn in 10 degree steps."""
    derived = {name: _tree(bpy.data.objects[name]) for name in made}
    others = {}
    for obj in parts:
        if obj.name in made:
            continue
        others[obj.name] = _tree(obj)
    static = {n: t for n, t in others.items() if not n.startswith(MOVING)}
    report = {}
    for name, (tree, points) in derived.items():
        allowed = set(made[name].get("allowed", []))
        nearest, nearest_name, overlaps = 1.0, "", {}
        for other, (other_tree, _) in static.items():
            if other in allowed:
                continue
            pairs = tree.overlap(other_tree)
            if pairs:
                overlaps[other] = len(pairs)
            for p in points:
                hit = other_tree.find_nearest(p, nearest)
                if hit[0] is not None and hit[3] < nearest:
                    nearest, nearest_name = hit[3], other
        report[name] = {"clear_mm": round(nearest * 1000, 2), "nearest": nearest_name, "overlaps": overlaps}
    # The crank train over a turn (pistons and rods follow the crank's drivers).
    crank = bpy.data.objects["Ciguenal"]
    action = crank.animation_data.action if crank.animation_data else None
    if crank.animation_data:
        crank.animation_data.action = None
    start = crank.rotation_euler[1]
    moving = [o for o in parts if o.name.startswith(MOVING) and o.name not in made]
    least = {name: (1.0, "") for name in made}
    hits = {name: 0 for name in made}
    for step in range(36):
        crank.rotation_euler[1] = start + math.radians(10.0 * step)
        crank.update_tag()
        bpy.context.view_layer.update()
        for obj in moving:
            tree, _ = _tree(obj)
            for name, (dtree, points) in derived.items():
                if dtree.overlap(tree):
                    hits[name] += 1
                for p in points:
                    hit = tree.find_nearest(p, least[name][0])
                    if hit[0] is not None and hit[3] < least[name][0]:
                        least[name] = (hit[3], obj.name)
    crank.rotation_euler[1] = start
    if action is not None:
        crank.animation_data.action = action
    bpy.context.view_layer.update()
    for name in made:
        report[name]["moving_clear_mm"] = round(least[name][0] * 1000, 2)
        report[name]["moving_nearest"] = least[name][1]
        report[name]["moving_overlap_steps"] = hits[name]
    return report


def build():
    """Create the derived objects in the scene; returns {object name: metadata}."""
    made = {}
    transfer_passages(made)
    impulse_line(made)
    muffler_interiors(made)
    return made
