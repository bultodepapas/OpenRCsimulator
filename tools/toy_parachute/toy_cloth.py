"""Cloth keys for the toy canopy. Blender cloth runs once here; the game only blends the saved shapes.

Everything is in canopy diameters (open projected diameter = 1), Z up, origin at the harness (or the surface below it).
Local +X is downwind. Each run returns every frame; pick() keeps the few that the game needs."""
import math

import bpy
import numpy as np

GORES = 8
FINE_U, FINE_V = 64, 24  # simulated grid; the game keeps every second row and column
SKIRT_Z = 0.60
HARNESS_Z = 0.075  # harness height above the surface once the figure sits (medium toy)
FPS = 60


def dome(t, u):
    """Open rest shape: t 0..1 crown to skirt, u 0..1 around. Gores bulge between the lines."""
    lobe = math.sin(math.pi * GORES * u) ** 2
    a = 0.5 * math.pi * 1.06 * t
    r = 0.5 * math.sin(a) * (0.955 + 0.045 * lobe)
    z = SKIRT_Z + 0.02 + 0.30 * math.cos(a) + 0.028 * lobe * t ** 3
    return r * math.cos(math.tau * u), r * math.sin(math.tau * u), z


def streamer(t, u, spread=0.055, stretch=1.0):
    """Shaped, not simulated: a pleated tail behind taut lines."""
    pleat = math.cos(math.tau * GORES * u) * 0.5 + 0.5
    r = spread * (0.35 + 0.65 * math.sin(math.pi * min(1.0, 0.12 + 0.62 * t))) * (0.45 + 0.55 * pleat) * min(1.0, t * 5)
    twist = 0.5 * (1 - t) * math.sin(4 * t)
    a = math.tau * u + twist
    z = 0.74 * stretch + 0.60 * stretch * (1 - t)
    return r * math.cos(a) + 0.012 * math.sin(7 * t), r * math.sin(a) + 0.010 * math.sin(5 * t + 1), z


def bundle(t, u):
    """Shaped: the packed roll, still held in its two straps, above the figure's head."""
    a = math.tau * u
    pleat = 0.9 + 0.1 * math.cos(math.tau * GORES * u)
    s = t * math.pi * 0.96
    r = 0.040 * math.sin(s) ** 0.55 * pleat if t > 0 else 0.0
    return r * math.cos(a), r * math.sin(a), 0.105 + 0.045 * math.cos(s)


def grid(shape):
    points = [shape(0.0, 0.0)]
    points += [shape(v / FINE_V, u / FINE_U) for v in range(1, FINE_V + 1) for u in range(FINE_U)]
    return np.array(points)


def index(v, u):
    return 0 if v == 0 else 1 + (v - 1) * FINE_U + u % FINE_U


def faces():
    result = [(0, index(1, u), index(1, u + 1)) for u in range(FINE_U)]
    for v in range(1, FINE_V):
        result += [(index(v, u), index(v + 1, u), index(v + 1, u + 1), index(v, u + 1)) for u in range(FINE_U)]
    return result


def skirt(line):
    return index(FINE_V, line * FINE_U // GORES)


def _collider(name, points, polygons, friction, thickness=0.006):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], polygons)
    thing = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(thing)
    thing.modifiers.new("Collision", "COLLISION")
    thing.collision.thickness_outer = thickness
    thing.collision.cloth_friction = friction
    thing.collision.damping = 0.6
    return thing


def floor(friction=12.0, edge=None):
    """A flat surface, or a roof whose edge lies downwind."""
    far = 4.0 if edge is None else edge
    points = [(-4, -4, 0), (far, -4, 0), (far, 4, 0), (-4, 4, 0)]
    polygons = [(0, 1, 2, 3)]
    if edge is not None:
        points += [(far, -4, -3), (far, 4, -3)]
        polygons.append((1, 4, 5, 2))
        # The solver pushes cloth out along face normals, so the wall below the edge faces downwind.
    return _collider("Floor", points, polygons, friction)


def wall(start, stop, last):
    """An upright plane that glides from x = start to x = stop."""
    thing = _collider("Wall", [(0, -4, -4), (0, 4, -4), (0, 4, 4), (0, -4, 4)], [(0, 3, 2, 1)], 20.0)
    for frame, x in ((1, start), (last, stop)):
        thing.location.x = x
        thing.keyframe_insert("location", frame=frame)


def branch(path, radius, sides=10):
    points, polygons = [], []
    path = [np.array(p, float) for p in path]
    for i, p in enumerate(path):
        axis = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
        axis /= np.linalg.norm(axis)
        a = np.cross(axis, (0, 0, 1))
        a /= np.linalg.norm(a)
        b = np.cross(axis, a)
        for k in range(sides):
            w = math.tau * k / sides
            points.append(p + radius * (a * math.cos(w) + b * math.sin(w)))
        if i:
            m = (i - 1) * sides
            polygons += [(m + k, m + (k + 1) % sides, m + sides + (k + 1) % sides, m + sides + k) for k in range(sides)]
    polygons += [tuple(range(sides)), tuple(reversed(range(len(points) - sides, len(points))))]
    return _collider("Branch", [tuple(p) for p in points], polygons, 30.0)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.gravity = (0, 0, -9.81)


def simulate(start, frames, *, pressure=0.0, gravity=-9.81, wind=(), pins=None, targets=(), harness=None,
             mass=0.15, air=1.0, bend=0.05, build=None, self_distance=0.008, tension=15.0, squash=5.0, quality=8,
             self_collide=True, rest=None):
    """Steps the cloth from `start` and returns positions[frame, vertex].

    pressure: value or [(frame, value), ...]. pins: held points. targets: [(first, last, positions)], where the held
    points glide to in turn. harness: a held point tied to the skirt by eight lines (added after the cloth points)."""
    scene = bpy.context.scene
    scene.gravity = (0, 0, gravity)
    if build:
        build()
    start = np.asarray(start, float)
    count = len(start)
    rest = grid(dome) if rest is None else rest
    edges, pins = [], list(pins or [])
    if harness is not None:
        start, rest = np.vstack([start, harness]), np.vstack([rest, (0, 0, 0)])
        targets = [(a, b, np.vstack([p, h])) for a, b, p, h in targets]
        edges, pins = [(count, skirt(i)) for i in range(GORES)], pins + [count]
    mesh = bpy.data.meshes.new("Canopy")
    mesh.from_pydata(start.tolist(), edges, faces())
    cloth_object = bpy.data.objects.new("Canopy", mesh)
    bpy.context.collection.objects.link(cloth_object)

    def shape(name, points):
        key = cloth_object.shape_key_add(name=name, from_mix=False)
        key.data.foreach_set("co", np.asarray(points, float).ravel())
        key.value = 0.0
        return key

    shape("Start", start)
    rest_key = shape("Rest", rest)
    previous = None
    for i, (first, last, points) in enumerate(targets):
        key = shape(f"Target{i}", points)
        for frame, value in ((first, 0.0), (last, 1.0)):
            key.value = value
            key.keyframe_insert("value", frame=frame)
            if previous:
                previous.value = 1.0 - value
                previous.keyframe_insert("value", frame=frame)
        previous = key
    modifier = cloth_object.modifiers.new("Cloth", "CLOTH")
    s, c = modifier.settings, modifier.collision_settings
    if pins:
        cloth_object.vertex_groups.new(name="Pin").add(pins, 1.0, "REPLACE")
        s.vertex_group_mass = "Pin"
    s.quality = quality
    s.mass = mass
    s.air_damping = air
    s.tension_stiffness = tension
    s.compression_stiffness = squash
    s.shear_stiffness = 2.0
    s.bending_stiffness = bend
    s.tension_damping = 5.0
    s.compression_damping = 5.0
    s.shear_damping = 5.0
    s.bending_damping = 0.5
    s.rest_shape_key = rest_key
    steps = pressure if isinstance(pressure, list) else [(1, pressure)]
    s.use_pressure = any(value for _, value in steps)
    for frame, value in steps:
        s.uniform_pressure_force = value
        s.keyframe_insert("uniform_pressure_force", frame=frame)
    c.use_collision = build is not None
    c.collision_quality = 3
    c.distance_min = 0.006
    c.use_self_collision = self_collide
    c.self_distance_min = self_distance
    c.self_friction = 3.0
    if wind:
        bpy.ops.object.effector_add(type="WIND", rotation=(0, math.radians(90), 0))
        blower = bpy.context.object
        blower.field.flow = 0.3
        for frame, value in wind:
            blower.field.strength = value
            blower.field.keyframe_insert("strength", frame=frame)
    modifier.point_cache.frame_start = 1
    modifier.point_cache.frame_end = frames
    result = []
    for frame in range(1, frames + 1):
        scene.frame_set(frame)
        view = cloth_object.evaluated_get(bpy.context.evaluated_depsgraph_get())
        flat = np.empty(3 * len(start))
        view.data.vertices.foreach_get("co", flat)
        result.append(flat.reshape(-1, 3)[:count])
    return np.array(result)


# ---------------------------------------------------------------- the runs

LINE = math.hypot(0.5 * 0.955, SKIRT_Z)
ANGLES = [math.tau * i / GORES for i in range(GORES)]
SKIRT = [skirt(i) for i in range(GORES)]


def _held(apex, ring):
    points = grid(dome)
    points[0] = apex
    for i, a in enumerate(ANGLES):
        points[SKIRT[i]] = ring(a, i)
    return points


def _cinched(radius, top):
    height = math.sqrt(LINE ** 2 - radius ** 2)
    return _held((0, 0, top), lambda a, i: (radius * math.cos(a), radius * math.sin(a), height))


def run_filling():
    """Run backwards: an open canopy whose mouth is drawn shut. The game plays it from the closed end."""
    return simulate(grid(dome), 115, gravity=1.0, pins=SKIRT + [0], targets=[(5, 100, _cinched(0.05, 1.33))],
        pressure=5.0, squash=2.5, bend=0.03)


def run_grass():
    """The canopy tips over downwind and folds on its side."""
    uneven = (0.05, -0.03, 0.02, -0.06, 0.04, 0.0, -0.05, 0.03)

    def mouth(a, i, x, width, top):
        return np.array((x + uneven[i], width * math.sin(a), 0.012 + top * (0.5 - 0.5 * math.cos(a))))

    rest = grid(dome)
    tipping = _held((0.72, 0.02, 0.62), lambda a, i: 0.5 * (rest[SKIRT[i]] + mouth(a, i, 0.3, 0.42, 0.45)))
    lying = _held((0.92, 0.05, 0.03), lambda a, i: mouth(a, i, 0.28, 0.34, 0.08))
    return simulate(rest, 90, build=floor, pins=SKIRT + [0], targets=[(1, 14, tipping), (14, 34, lying)],
        pressure=[(1, 3.0), (12, 1.0), (30, 0.0)], squash=2.0, bend=0.02)


def run_water():
    long, wide = (1, 0.95, 1.04, 0.97, 1, 1.05, 0.94, 1), (1, 1.03, 0.96, 1, 0.94, 1, 1.04, 0.97)
    spread = _held((0.64, 0.02, 0.035),
        lambda a, i: (0.62 + 0.46 * math.cos(a) * long[i], 0.46 * math.sin(a) * wide[i], 0.01))
    frames = simulate(grid(dome), 90, build=lambda: floor(0.0), pins=SKIRT + [0], targets=[(1, 26, spread)],
        pressure=[(1, 3.0), (20, 0.0)], squash=2.0, bend=0.02)
    # Wet cloth has no air under it. Flatten the trapped bubble that the solver keeps.
    for i in range(len(frames)):
        frames[i][:, 2] *= 1 - 0.72 * min(1.0, max(0.0, (i - 12) / 16))
    return frames


def run_branch():
    """Caught from inside by a branch. The figure then drops until its lines pull."""
    twigs = [(-0.06, -0.34, 0.74), (0.02, 0.0, 0.77), (-0.03, 0.34, 0.80)]
    frames = simulate(grid(dome), 110, build=lambda: branch(twigs, 0.02), pressure=[(1, 2.0), (14, 0.0)], squash=2.0, bend=0.02)
    for i in range(len(frames)):
        frames[i][:, 2] += 0.26 * min(1.0, i / 24)
    return frames


EDGE = 0.40


def run_edge():
    rest = grid(dome)
    middle, last = rest + (0.30, 0, 0), rest.copy()
    held = [SKIRT[i] for i in (3, 4, 5)]
    for k, i in enumerate(held):
        last[i] = (0.14 + 0.05 * k, 0.27 - 0.25 * k, 0.012)
        middle[i] = 0.5 * (rest[i] + last[i]) + (0, 0, 0.06)
    middle[0], last[0] = (0.55, 0, 0.62), (0.50, 0.02, -0.12)
    return simulate(rest, 110, build=lambda: floor(4.0, EDGE), pins=held + [0], targets=[(1, 14, middle), (14, 34, last)],
        pressure=[(1, 3.0), (20, 0.0)], squash=2.0, bend=0.02)


def run_wall():
    """Pressed flat by the wall on its downwind side."""
    return simulate(grid(dome), 100, build=lambda: wall(0.52, 0.06, 40), pressure=[(1, 3.0), (30, 0.0)], squash=2.0,
        gravity=-2.0, pins=[SKIRT[i] for i in (4, 3, 5)], targets=[(1, 40, _cinched(0.2, 1.0))])


def area(points):
    return float((np.hypot(points[:, 0], points[:, 1]).max() / 0.5) ** 2)


def keys():
    """All 32 shapes in texture order: [(state, moment, fine points, surface)], moment 0..1 within the state."""
    result = []
    reset()
    filling = run_filling()
    size = np.array([area(p) for p in filling])
    closed = filling[int(size.argmin())]
    result.append(("air", 0.0, grid(bundle), "air"))
    result.append(("air", 0.0, 0.45 * grid(bundle) + 0.55 * grid(lambda t, u: streamer(t, u, 0.05, 0.75)), "air"))
    result.append(("air", 0.0, grid(streamer), "air"))
    for target in (0.035, 0.09):
        k = math.sqrt(target / size.min())
        shape = closed * (k, k, 1)
        shape[:, 2] = LINE + (shape[:, 2] - LINE) * (1 + 0.12 * (1 - k))
        result.append(("air", target, shape, "air"))
    for target in (size.min() + 0.01, 0.33, 0.45, 0.59, 0.74, 0.88):
        i = int(np.nonzero(size >= target)[0].max())
        result.append(("air", float(size[i]), filling[i], "air"))
    result.append(("air", 1.0, filling[4], "air"))
    for state, run, picks, surface in (
            ("grass", run_grass, (6, 11, 16, 22, 29, 38, 89), "floor"),
            ("water", run_water, (8, 16, 25, 89), "floor"),
            ("branch", run_branch, (10, 20, 34, 109), None),
            ("edge", run_edge, (10, 24, 109), "edge"),
            ("wall", run_wall, (22, 70), "wall")):
        reset()
        frames = run()
        for n, i in enumerate(picks):
            result.append((state, (n + 1) / len(picks), frames[i], surface))
    return result


def line_points(shape, surface, nodes=5):
    """Eight suspension lines from the harness at the origin to the skirt. Slack ones sag and wander."""
    result = []
    for i in range(GORES):
        end = shape[SKIRT[i]]
        slack = max(0.0, LINE - float(np.linalg.norm(end))) if surface != "air" else 0.0
        side = np.array((-end[1], end[0], 0.0))
        side /= max(np.linalg.norm(side), 1e-6)
        for n in range(nodes):
            s = n / (nodes - 1)
            bow = math.sin(math.pi * s)
            p = end * s + side * bow * min(slack, 0.35) * 0.30 * (-1) ** i
            p[2] -= bow * min(slack, 0.45) * (0.45 if surface != "wall" else 0.2)
            if surface in ("floor", "edge"):
                p[2] = max(p[2], 0.004) if s < 1 else p[2]
            result.append(p)
    return np.array(result)
