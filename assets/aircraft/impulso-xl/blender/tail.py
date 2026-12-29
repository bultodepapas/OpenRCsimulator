"""Strip-built tail surfaces with separate counterbalances and film."""
import workshop as g
from body import markings

S, LE, H, Z, R = g.D["tail"]
L = g.D["length"]


def panel(name, outline, webs, place, parent, group, vertical=False, nose=None):
    parts = (parent, group)
    ob = g.plate(name+" • print", outline, [], place, 12, "port" if vertical else "tail",
                 parent, "Tail film", .58, ridge=nose)
    if vertical:
        markings(ob)
    else:
        g.film(ob, lambda x, y, z: ((x+360)/720, (1440-y)/360))
    # Set the outer strips in from the film by half their chordwise width.
    from mathutils import Vector
    from mathutils.geometry import intersect_line_line_2d
    pts = [Vector(v) for v in outline]
    lines = []
    winding = sum(a.x*b.y-a.y*b.x for a, b in zip(pts, pts[1:]+pts[:1]))
    for a, b in zip(pts, pts[1:]+pts[:1]):
        d = b-a
        n = Vector((-d.y, d.x)).normalized()*(4.35 if winding > 0 else -4.35)
        lines.append((a+n-d*2, b+n+d*2))
    trim = []
    for i, line in enumerate(lines):
        p = intersect_line_line_2d(*lines[i-1], *line)
        trim.append(p if p is not None else pts[i])
    up = (1, 0, 0) if vertical else (0, 0, 1)
    for i, (a, b) in enumerate(zip(trim, trim[1:]+trim[:1])):
        g.beam(name+f" • rim {i+1}", place(*a, 0), place(*b, 0), 7.6, 10.5,
               "oak" if i == 0 else "balsa", *parts, up=up)
    for i, (a, b) in enumerate(webs):
        g.beam(name+f" • web {i+1}", place(*a, 0), place(*b, 0), 5, 9.8,
               "birch" if i % 3 == 0 else "balsa", *parts, up=up)


def build():
    fixed = [(0, LE), (240, 1128), (240, H-3), (0, H-3)]
    moving = [(34, H+8), (244, H+8), (244, 1128), (S, 1141),
              (S, 1322), (126, 1377), (44, 1311), (34, 1276)]
    fixed_webs = [((x, LE+3+28*x/240), (x, H-4)) for x in [32, 84, 162]]
    fixed_webs += [((31, H-5), (84, LE+12)), ((84, LE+12), (162, H-5)),
                   ((162, H-5), (236, 1131))]
    moving_webs = [((45, H+12), (45, 1302)), ((125, H+12), (125, 1372)),
                   ((225, H+12), (225, 1348)), ((244, H+12), (344, H+12)),
                   ((247, 1134), (344, H+12)), ((45, 1302), (125, H+12)),
                   ((125, 1372), (225, H+12)), ((225, 1348), (341, H+12))]
    for side in (1, -1):
        def point(x, y, t):
            return side*x, y, Z+t
        panel("Stabilizer", fixed, fixed_webs, point, "airplane", "Tailplane")
        panel("Elevator", moving, moving_webs, point, "elevator_hinge", "Tailplane",
              nose=[(34, H+1.5), (244, H+1.5)])
        for x in (66, 145, 216):
            g.rod("Hinge barrel", (side*x-8, H, Z), (side*x+8, H, Z), 2.6,
                  "ivory", "airplane", "Tailplane")
            for k, owner in [(-1, "airplane"), (1, "elevator_hinge")]:
                g.box("Hinge plate", (side*x, H+k*7, Z), (15, 14, 1.6), "steel", owner, "Tailplane")
        g.rod("Torque arm", (side*40, H, Z), (side*40, H+35, Z), 2.2,
              "steel", "elevator_hinge", "Tailplane")
        g.sleeve("Elevator bearing", (side*23, H, Z), (side*33, H, Z), 2.6, 3.6,
                 "ivory", "airplane", "Tailplane")
    g.rod("Elevator joiner", (-41, H, Z), (41, H, Z), 2.5, "carbon",
          "elevator_hinge", "Tailplane", 24)
    # Fixed dorsal fin and a horn-balanced rudder. Leave the step open for travel.
    fin = [(1154, 44), (1190, 61), (1216, 93), (1239, 140), (R-2, 140), (R-2, 27)]
    blade = [(R+8, -95), (R+8, 144), (1240, 144), (1265, 193), (1278, 206),
             (1297, 211), (1435, 211), (L+.18, -108)]  # Rounded tip loses 0.18 mm.
    def side(y, z, t):
        return t, y, z
    panel("Fin", fin, [((1212, 81), (1319, 81)), ((1240, 136), (1318, 82)),
                       ((1200, 44), (1317, 81))], side, "airplane", "Fin and rudder", True)
    panel("Rudder", blade, [((1337, -29), (1543, -29)), ((1337, 47), (1511, 47)),
                            ((1337, 116), (1476, 116)), ((1337, 146), (1337, 208)),
                            ((1337, -91), (1542, -29)), ((1543, -29), (1337, 47)),
                            ((1337, 47), (1474, 116)), ((1474, 116), (1337, 205)),
                            ((1246, 148), (1337, 204))], side, "rudder_hinge", "Fin and rudder",
          True, [(R+1.5, -95), (R+1.5, 144)])
    for z in (-70, 14, 81, 122):
        g.rod("Rudder knuckle", (0, R, z-9), (0, R, z+9), 2.6, "ivory",
              "airplane", "Fin and rudder")
        for k, owner in [(-1, "airplane"), (1, "rudder_hinge")]:
            g.box("Rudder hinge leaf", (0, R+k*7, z), (1.5, 14, 16), "steel", owner, "Fin and rudder")
