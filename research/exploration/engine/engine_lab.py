"""XPL-06 / XPL-07: measure the GP123 engine file for the engine lab (runs inside Blender, called by export_engine_pack.py).

Everything here is read from the owner's engine file at its assembled rest pose (crank at the file's rest angle):
the crank's turning direction (its action), crank radius and rod length (the connecting-rod drivers), the spark
angle (the spark's visibility driver), the Hall-sensor trigger (the flywheel magnet's closest pass), each cylinder's
bore, piston crown at top dead centre, combustion-chamber volume and port windows (ray casts against the cylinder and
piston meshes), the carburettor bore profile, the lead centrelines and the muffler outlet. Port timings follow from
the window edges and the exact slider-crank law. Paths that join these measured points through passages the model
does not contain (transfer ducts, impulse channel, muffler baffles) are marked illustrative in the record.

Output is the pack's `labs[0].data` (model frame: metres, +X right, +Y up, nose -Z; angles in degrees).
"""
from __future__ import annotations

import math
import re

import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

LAB = {"id": "engine", "label": "Engine lab", "script": "res://explore/labs/engine_lab.gd"}
SOURCE = "research/exploration/engine/engine_lab.py: measured from the engine file at its rest pose"
CYLINDERS = (  # (side, cylinder, piston, spark, plug cap, HT lead, muffler, exhaust gasket)
    ("left", "Cilindro_D", "Piston_D", "Chispa_D", "Capuchon_Bujia_D", "Cable_AT_D", "Silenciador_D", "Junta_Escape_D"),
    ("right", "Cilindro_I", "Piston_I", "Chispa_I", "Capuchon_Bujia_I", "Cable_AT_I", "Silenciador_I", "Junta_Escape_I"),
)
NUMBER = r"([-+]?\d*\.\d+|[-+]?\d+)"


def to_model(v):
    """Blender world -> pack model frame (the exporter's root turn): (x, y, z) -> (-x, z, y)."""
    return Vector((-v.x, v.z, v.y))


def r6(v):
    return [round(c, 6) + 0.0 for c in v]


def world_mesh(name):
    obj = bpy.data.objects[name]
    depsgraph = bpy.context.evaluated_depsgraph_get()
    mesh = obj.evaluated_get(depsgraph).to_mesh()
    points = [obj.matrix_world @ v.co for v in mesh.vertices]
    faces = [p.vertices[:] for p in mesh.polygons]
    return points, BVHTree.FromPolygons(points, faces)


def driver_expression(obj_name, path, index=None):
    obj = bpy.data.objects[obj_name]
    for fcurve in obj.animation_data.drivers:
        if fcurve.data_path == path and (index is None or fcurve.array_index == index):
            return fcurve.driver.expression
    raise SystemExit("driver not found: %s %s" % (obj_name, path))


def crank_facts():
    """Direction from the crank action; radius and rod from the connecting-rod drivers."""
    crank = bpy.data.objects["Ciguenal"]
    action = crank.animation_data.action
    keys = []
    for layer in action.layers:
        for strip in layer.strips:
            for bag in strip.channelbags:
                for fcurve in bag.fcurves:
                    if fcurve.data_path == "rotation_euler" and fcurve.array_index == 1:
                        keys = [tuple(k.co) for k in fcurve.keyframe_points]
    if len(keys) < 2:
        raise SystemExit("crank action not found")
    turn = math.degrees(keys[-1][1] - keys[0][1])
    frames = keys[-1][0] - keys[0][0]
    radius = float(re.findall(NUMBER, driver_expression("Biela_D", "location", 0))[0])
    rod = float(re.findall(NUMBER, driver_expression("Biela_D", "rotation_euler", 1))[-1])
    spark = driver_expression("Chispa_D", "hide_viewport")
    centre, threshold = (float(x) for x in re.findall(NUMBER, spark)[-2:])
    return {
        "mechanism": "crank",
        "direction": -1 if turn < 0 else 1,
        "turn_per_cycle": round(turn, 3),
        "frames_per_turn": round(frames, 3),
        "radius": radius,
        "rod": rod,
        "stroke": round(2.0 * radius, 6),
        "spark_value": round(math.degrees(centre), 3),
        "spark_half_window": round(math.degrees(math.acos(threshold)), 3),
        "source": "the file's crank action (%.0f deg over %d frames), connecting-rod drivers and spark driver '%s'"
                  % (turn, frames, spark),
    }


def piston_travel(theta_deg, radius, rod):
    """Exact slider-crank: piston distance from top dead centre (m) at theta degrees after TDC."""
    t = math.radians(theta_deg)
    return radius * (1.0 - math.cos(t)) + rod - math.sqrt(rod * rod - (radius * math.sin(t)) ** 2)


def angle_for_travel(travel, radius, rod):
    """Crank angle after TDC (0..180) at which the piston has moved `travel` from TDC."""
    low, high = 0.0, 180.0
    for _ in range(60):
        mid = 0.5 * (low + high)
        if piston_travel(mid, radius, rod) < travel:
            low = mid
        else:
            high = mid
    return 0.5 * (low + high)


def cylinder_facts(side, cylinder, piston, spark, cap, lead, muffler, gasket, crank):
    """Bore, crown, chamber and port windows of one cylinder, in the cylinder's own axial frame."""
    cyl_points, cyl_tree = world_mesh(cylinder)
    pis_points, pis_tree = world_mesh(piston)
    # The bore axis: parallel to Blender X through the piston's centre (pistons slide along X in this file).
    low = Vector([min(p[i] for p in pis_points) for i in range(3)])
    high = Vector([max(p[i] for p in pis_points) for i in range(3)])
    centre = (low + high) / 2
    outward = 1.0 if centre.x > 0.0 else -1.0
    axis = Vector((outward, 0.0, 0.0))
    origin = Vector((0.0, centre.y, 0.0))  # on the crank axis (Blender Y through the origin), at the cylinder's offset

    def at(u, radius, phi):
        # phi = 0 toward Blender +Z (model up), 90 toward Blender +Y (model rear)
        return origin + axis * u + Vector((0.0, math.sin(phi) * radius, math.cos(phi) * radius))

    # Bore radius: the median wall distance at mid-stroke height.
    walls = []
    u_mid = abs(centre.x)
    for k in range(36):
        phi = math.radians(10 * k + 5)
        direction = Vector((0.0, math.sin(phi), math.cos(phi)))
        hit = cyl_tree.ray_cast(origin + axis * u_mid, direction, 0.05)
        if hit[0] is not None:
            walls.append(hit[3])
    walls.sort()
    bore_radius = walls[len(walls) // 2]
    # Piston crown: the edge (just inside the bore) and the centre, at TDC (the rest pose).
    def crown_at(radius, phi):
        start = at(0.2, radius, phi)
        hit = pis_tree.ray_cast(start, -axis, 0.3)
        return None if hit[0] is None else 0.2 - hit[3]
    edges = [crown_at(bore_radius - 0.0008, math.radians(15 * k)) for k in range(24)]
    edges = [e for e in edges if e is not None]
    crown_edge = min(edges)
    crown_centre = crown_at(0.0, 0.0)
    # Port windows: cells of the bore wall with no wall within 0.6 mm beyond the bore radius.
    du, dphi = 0.0002, 2.0
    u_values = [0.040 + du * k for k in range(int((crown_edge - 0.040) / du))]  # above the base gasket
    open_cells = []
    for j in range(int(360 / dphi)):
        phi = math.radians(j * dphi)
        direction = Vector((0.0, math.sin(phi), math.cos(phi)))
        for i, u in enumerate(u_values):
            hit = cyl_tree.ray_cast(origin + axis * u, direction, bore_radius + 0.0006)
            if hit[0] is None:
                open_cells.append((j, i))
    # Cluster open cells (4-connected, angle wraps); keep windows of a useful size.
    cells = set(open_cells)
    windows = []
    while cells:
        seed = cells.pop()
        group, stack = [seed], [seed]
        while stack:
            j, i = stack.pop()
            for nj, ni in (((j + 1) % 180, i), ((j - 1) % 180, i), (j, i + 1), (j, i - 1)):
                if (nj, ni) in cells:
                    cells.remove((nj, ni))
                    group.append((nj, ni))
                    stack.append((nj, ni))
        if len(group) < 20:
            continue
        us = [u_values[i] for _, i in group]
        # circular mean of the angles
        sx = sum(math.cos(math.radians(j * dphi)) for j, _ in group)
        sy = sum(math.sin(math.radians(j * dphi)) for j, _ in group)
        mean = math.degrees(math.atan2(sy, sx)) % 360.0
        span = sorted(((j * dphi - mean + 180.0) % 360.0) - 180.0 for j, _ in group)
        windows.append({"top": max(us) + du / 2, "bottom": min(us) - du / 2, "phi": mean,
                        "width": span[-1] - span[0] + dphi})
    gasket_points, _ = world_mesh(gasket)
    gasket_centre = sum(gasket_points, Vector()) / len(gasket_points)
    to_gasket = gasket_centre - origin
    to_gasket.x = 0.0
    exhaust_phi = math.degrees(math.atan2(to_gasket.y, to_gasket.z)) % 360.0
    ports = []
    for window in sorted(windows, key=lambda w: w["phi"]):
        off = abs((window["phi"] - exhaust_phi + 180.0) % 360.0 - 180.0)
        kind = "exhaust" if off < 30.0 else "transfer"
        travel = crown_edge - window["top"]
        opens = angle_for_travel(travel, crank["radius"], crank["rod"])
        phi = math.radians(window["phi"])
        mid_u = 0.5 * (window["top"] + window["bottom"])
        ports.append({
            "kind": kind,
            "top": round(window["top"], 5),
            "bottom": round(window["bottom"], 5),
            "angle": round(window["phi"], 1),
            "width_deg": round(window["width"], 1),
            "width": round(2.0 * bore_radius * math.sin(math.radians(window["width"]) / 2.0), 5),
            "opens_atdc": round(opens, 1),
            "closes_atdc": round(360.0 - opens, 1),
            "centre": r6(to_model(at(mid_u, bore_radius, phi))),
            "normal": r6(to_model(Vector((0.0, math.sin(phi), math.cos(phi))))),
        })
    # Combustion chamber volume at TDC: head surface minus crown, over the bore disc.
    step = 0.0005
    volume = 0.0
    n = int(bore_radius / step)
    for a in range(-n, n + 1):
        for b in range(-n, n + 1):
            y, z = a * step, b * step
            if y * y + z * z > (bore_radius - step / 2) ** 2:
                continue
            base = origin + Vector((0.0, y, z))
            crown = pis_tree.ray_cast(base + axis * 0.2, -axis, 0.3)
            if crown[0] is None:
                continue
            crown_u = 0.2 - crown[3]
            head = cyl_tree.ray_cast(base + axis * (crown_u + 1e-5), axis, 0.05)
            if head[0] is None:
                continue
            volume += head[3] * step * step
    swept = math.pi * bore_radius ** 2 * crank["stroke"]
    exhaust = next((p for p in ports if p["kind"] == "exhaust"), None)
    trapped = None
    if exhaust is not None:
        travel_ec = piston_travel(exhaust["closes_atdc"], crank["radius"], crank["rod"])
        trapped = round((math.pi * bore_radius ** 2 * travel_ec + volume) / volume, 2)
    spark_points, _ = world_mesh(spark)
    spark_centre = sum(spark_points, Vector()) / len(spark_points)
    # Muffler: body centre and the outlet (the stinger at the far end from the cylinder).
    muffler_points, _ = world_mesh(muffler)
    far = max(abs(p.x) for p in muffler_points)
    tail = [p for p in muffler_points if abs(p.x) > far - 0.004]
    outlet = sum(tail, Vector()) / len(tail)
    body = sum(muffler_points, Vector()) / len(muffler_points)
    return {
        "side": side,
        "cylinder": cylinder.lower(),
        "piston": piston.lower(),
        "spark": spark.lower(),
        "plug_cap": cap.lower(),
        "muffler": muffler.lower(),
        "axis_origin": r6(to_model(origin)),
        "axis": r6(to_model(axis)),
        "bore": round(2.0 * bore_radius, 5),
        "crown_edge_tdc": round(crown_edge, 5),
        "crown_centre_tdc": round(crown_centre, 5) if crown_centre is not None else None,
        "chamber_cc": round(volume * 1e6, 2),
        "swept_cc": round(swept * 1e6, 2),
        "geometric_compression_ratio": round((swept + volume) / volume, 2),
        "trapped_compression_ratio": trapped,
        "ports": ports,
        "spark_gap": r6(to_model(spark_centre)),
        "exhaust_gasket": r6(to_model(gasket_centre)),
        "muffler_body": r6(to_model(body)),
        "muffler_outlet": r6(to_model(outlet)),
        "lead": centreline(lead, toward=bpy.data.objects["Encendido_Modulo"].matrix_world.translation),
    }


def centreline(name, toward=None, keep=28):
    """A swept tube's centreline: ring centroids in vertex order, thinned to about `keep` points."""
    points, _ = world_mesh(name)
    best, ring = None, 0
    for k in range(4, 17):
        if len(points) % k:
            continue
        ref = points[k] - points[0]
        error = sum(((points[i + k] - points[i]) - ref).length for i in range(k))
        if best is None or error < best:
            best, ring = error, k
    centres = [sum(points[i:i + ring], Vector()) / ring for i in range(0, len(points), ring)]
    if toward is not None and (centres[-1] - toward).length < (centres[0] - toward).length:
        centres.reverse()
    stride = max(1, len(centres) // keep)
    thinned = centres[::stride]
    if thinned[-1] != centres[-1]:
        thinned.append(centres[-1])
    return [r6(to_model(c)) for c in thinned]


def trigger_facts(crank):
    """The crank value at which the flywheel magnet passes closest to the Hall sensor."""
    magnet_points, _ = world_mesh("Iman_Encendido")
    sensor_points, _ = world_mesh("Sensor_Encendido")
    magnet = sum(magnet_points, Vector()) / len(magnet_points)
    sensor = sum(sensor_points, Vector()) / len(sensor_points)
    # Crank axis: Blender Y through the origin; the file's crank value turns parts about it.
    m = Vector((magnet.x, magnet.z))
    s = Vector((sensor.x, sensor.z))
    a_m = math.degrees(math.atan2(m.y, m.x))
    a_s = math.degrees(math.atan2(s.y, s.x))
    # Blender rotation_euler[1] by +v turns (x, z) by -v in the x-z plane's atan2(z, x) sense.
    value = (a_m - a_s) % 360.0
    return {
        "magnet": r6(to_model(magnet)),
        "sensor": r6(to_model(sensor)),
        "magnet_radius": round(m.length, 5),
        "sensor_radius": round(s.length, 5),
        "value": round(value, 2),
        "source": "closest pass of the Iman_Encendido centroid to the Sensor_Encendido centroid about the crank axis",
    }


def carburettor_facts():
    """The air bore's diameter profile along its axis (model Y), from the body and the intake adapter."""
    body_points, body = world_mesh("Carburador_Cuerpo")
    _, adapter = world_mesh("Carburador_Admision")
    jet_points, _ = world_mesh("WJ71 · R7 inserto del surtidor principal")
    def box_centre(name):
        points, _ = world_mesh(name)
        return (Vector([min(p[i] for p in points) for i in range(3)]) + Vector([max(p[i] for p in points) for i in range(3)])) / 2
    choke = box_centre("Carburador_Estrangulador")
    throttle = box_centre("Carburador_Acelerador")
    plate_screw = box_centre("WJ71 · fijación central Acelerador")  # sits on the bore axis
    axis_x, axis_y = plate_screw.x, plate_screw.y
    profile = []
    for k in range(0, 64):
        z = -0.104 + 0.001 * k  # Blender z = model y
        radii = []
        for tree in (body, adapter):
            for j in range(12):
                phi = math.radians(30 * j + 15)
                hit = tree.ray_cast(Vector((axis_x, axis_y, z)), Vector((math.cos(phi), math.sin(phi), 0.0)), 0.03)
                if hit[0] is not None:
                    radii.append(hit[3])
        if len(radii) >= 6:
            radii.sort()
            profile.append([round(z, 4), round(2.0 * radii[len(radii) // 2], 5)])
    between = [p for p in profile if min(choke.z, throttle.z) < p[0] < max(choke.z, throttle.z)]
    throat = min(between, key=lambda p: p[1]) if between else None
    jet = sum(jet_points, Vector()) / len(jet_points)
    radial = Vector((jet.x - axis_x, jet.y - axis_y, 0.0)).normalized()
    nozzle_hit = body.ray_cast(Vector((axis_x, axis_y, jet.z)), radial, 0.03)
    nozzle = nozzle_hit[0] if nozzle_hit[0] is not None else Vector((axis_x, axis_y, jet.z))
    return {
        "axis_point": r6(to_model(Vector((axis_x, axis_y, 0.0)))),
        "axis": [0.0, 1.0, 0.0],
        "profile": [[round(p[0], 4), p[1]] for p in profile],  # [model y, diameter]
        "venturi": {"y": throat[0], "diameter": throat[1]} if throat else None,
        "choke_y": round(choke.z, 5),
        "throttle_y": round(throttle.z, 5),
        "main_nozzle": r6(to_model(nozzle)),
        "main_jet": r6(to_model(jet)),
        "source": "ray casts across Carburador_Cuerpo and Carburador_Admision about the throttle shaft's axis",
    }


def measure():
    crank = crank_facts()
    data = {
        "source": SOURCE,
        "crank": crank,
        "trigger": trigger_facts(crank),
        "cylinders": [cylinder_facts(*spec, crank) for spec in CYLINDERS],
        "sensor_lead": centreline("Cable_Sensor", toward=bpy.data.objects["Sensor_Encendido"].matrix_world.translation),
        "carburettor": carburettor_facts(),
        "module": r6(to_model(sum(world_mesh("Encendido_Modulo")[0], Vector()) / len(world_mesh("Encendido_Modulo")[0]))),
    }
    return data


def lab_entry():
    entry = dict(LAB)
    entry["data"] = measure()
    return entry
