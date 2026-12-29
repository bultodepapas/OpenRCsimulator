"""Servo installations and articulated display linkages.

Mounting depth × length × width (18 × 28 × 12.6 mm) and 25-tooth output from
https://www.precisionaerobatics.com/product/nexatec-nxt-200hv/. The arms,
horns, linkage geometry and all installation measurements are design estimates.
"""

from math import cos, sin, tau

from mathutils import Vector

from body import body, RUDDER_ARM, EXIT_Y
from wings import section

SERVO = "Servos"
LINK = "Linkages"
END = 15.1


def servo(g, name, mount, parent, arm, double=False):
    """Local coordinates are across the case, aft and out of the mounting face."""
    def panel(label, path, z, height, mat, holes=()):
        g.plate(name + " • " + label, path, holes, lambda u, v, d: mount(u, v, z + d),
                height, mat, parent, SERVO, bevel=0)

    def post(label, u, v, start, end, r, mat, n=16):
        g.rod(name + " • " + label, mount(u, v, start), mount(u, v, end), r, mat, parent, SERVO, n)

    panel("Mounting frame", g.rounded(0, 0, 22, 46, 3), -1.4, 2.8, "birch",
          [g.rounded(0, 0, 13, 28.6, 1.5)])
    panel("Electronics cover", g.rounded(0, 0, 12.6, 28, 1.4), -16.5, 3, "black")
    panel("Drive case", g.rounded(0, 0, 12, 27.4, 1.5), -7.3, 15.6, "black")
    for i in range(7):
        panel("Cooling fin", g.rounded(0, 0, 12.6, 28, 1.45), -14.1 + 1.9 * i, 0.65, "alloy")
    for sign in (-1, 1):
        panel("Mounting ear", g.rounded(0, sign * 16.4, 12.6, 6.4, 1.4), 0.8, 1.65, "black")
        for u in (-3.5, 3.5):
            post("Shoulder washer", u, 17 * sign, 1.55, 2.15, 2.1, "alloy")
            post("Cap screw", u, 17 * sign, 2, 3.15, 1.52, "steel")
            post("Hex socket", u, 17 * sign, 3.1, 3.22, 0.78, "black", 6)
    panel("Gearbox", g.rounded(0, 0, 12.6, 28, 1.4), 3.1, 5.8, "black")
    panel("Seal", g.rounded(0, 0, 12.65, 28.1, 1.4), 3.9, 0.46, "alloy")
    panel("ID plate", g.rounded(0, -6.3, 10, 10, 0.65), 6, 0.22, "navy")
    for i, mat in enumerate(("ivory", "teal", "red")):
        panel("Phase mark", g.rounded(0, -9 + 2 * i, 7.5 - 1.3 * i, 1, 0.4), 6.12, 0.14, mat)

    post("Output bearing", 0, 7, 5.9, 7.4, 5.3, "alloy", 28)
    post("Dust shield", 0, 7, 7.3, 8, 4.5, "rubber", 28)
    spline = [(r * cos(i * tau / 50), 7 + r * sin(i * tau / 50))
              for i in range(50) for r in [2.8 if i % 2 else 3.05]]
    fixed = parent
    parent = name + " • servo pivot"
    g.node(parent, mount(0, 7, END), fixed, 0 if name == "Elevator" else 2)
    panel("25T spline", spline, 9.2, 2.6, "chrome")
    post("Servo disc", 0, 7, 9.6, 10.7, 5.7, "ivory", 24)
    start = -arm if double else -1.5
    arm_path = g.rounded((start + arm) / 2, 7, arm - start + (5.6 if double else 8), 8.2, 3.95)
    holes = [g.ellipse(s * r, 7, 1, 1, 12) for s in ((-1, 1) if double else (1,))
             for r in (9, 13, arm - 3.5, arm)]
    if double:
        # Swept tips match the offset of both rudder studs.
        arm_path.insert(5, (0, 11.1))
        arm_path.insert(16, (0, 2.9))
        def sweep(path):
            return [(u, v + 6*abs(u)/arm) for u, v in path]
        arm_path = sweep(arm_path)
        holes = [sweep(h) for h in holes]
    panel("Extended carbon arm", arm_path, END - 3.9, 1.8, "carbon", holes)
    post("Retaining washer", 0, 7, 12, 12.6, 3.25, "alloy", 24)
    post("Retaining screw", 0, 7, 12.55, 13.7, 2.05, "black")
    return Vector(mount(arm, 7, END))


def harness(g, frame, path, parent):
    """A bonded three-conductor pigtail with a crimp housing at the extension."""
    plug = Vector(path[-1])
    entry = (plug - Vector(path[-2])).normalized()
    g.beam("Keyed servo plug", plug - entry * 5, plug + entry * 0.6, 4.7, 3.1,
           "black", parent, SERVO, 0.3)
    for i, mat in enumerate(("black", "red", "orange")):
        side = i - 1
        start = frame(side, -13.5, -15)
        points = [start] + [Vector(p) + Vector((0, 0, side)) for p in path]
        g.wire("PWM • " + mat, points, 0.54, mat, parent, SERVO)
        g.rod("Crimp", points[-1] - entry * 1.4, points[-1] + entry * 0.8, 0.6,
              "gold", parent, SERVO, 8)


def ball_end(g, center, axis, rod_parent, pin_parent):
    """The spherical eye belongs to the rod. The bolt follows its horn."""
    vector = Vector(axis)
    up = Vector((0, 1, 0))
    lateral = vector.cross(up)

    def turn(label, section, mat):
        rings = [[center + vector * z + r * (up * cos(i * tau / 16) + lateral * sin(i * tau / 16))
                  for i in range(16)] for z, r in section]
        g.loft(label, rings, mat, rod_parent, LINK, smooth=True, loop=True)

    turn("Nylon rose joint", [(-1.65, 2.23), (-1.65, 3.25), (-1.3, 3.7),
                              (1.3, 3.7), (1.65, 3.25), (1.65, 2.23)], "black")
    turn("Captured ball", [(-2.7, 1), (-2.7, 1.55), (-1.8, 2.3),
                           (0, 2.55), (1.8, 2.3), (2.7, 1.55), (2.7, 1)], "chrome")
    for start, end, radius, mat, n in ((-5.5, 3.2, 1.04, "steel", 10),
                                       (-5.9, -4.6, 2.2, "gold", 6),
                                       (2.6, 3.8, 1.94, "alloy", 12)):
        g.rod("Ball stud", center + vector * start, center + vector * end, radius,
              mat, pin_parent, LINK, n)


def linkage(g, a, b, servo_axis, horn_axis, fixed, moving, cable=False):
    """Terminate the rigid drive or tension wire with a pair of adjustable eyes."""
    unit = (b - a).normalized()
    rod = "Drive • " + moving + (" L" if a.x < 0 else " R")
    target = rod + " end"
    mount = g.node(rod, a, fixed)
    eye = g.node(target, b, moving)
    other = target if cable else rod
    ball_end(g, a, servo_axis, rod, fixed)
    ball_end(g, b, horn_axis, other, moving)
    for point, direction, parent in ((a, unit, rod), (b, -unit, other)):
        if cable and parent == rod:
            # Compact swaged input eye under the removable servo cover.
            g.rod("Clevis ferrule", point+2.4*direction, point+6.4*direction,
                  1.65, "black", parent, LINK)
            g.rod("Crimp sleeve", point+6*direction, point+8*direction,
                  .87, "gold", parent, LINK)
            continue
        for start, end, radius, mat, n in [(2.4, 10.5, 2.12, "black", 12),
                                          (10, 15.5, 1.14, "steel", 12),
                                          (11, 12.8, 1.83, "alloy", 6),
                                          (15, 20, 1.6, "gold" if cable else "teal", 12)]:
            g.rod("Clevis ferrule", point + start * direction, point + end * direction,
                  radius, mat, parent, LINK, n)
    if cable:
        guided_cable(g, a, b, mount, eye)
        return
    g.rod("Pushrod", a + unit * 19.5, b - unit * 19.5, 1.2, "carbon", rod, LINK)
    # Aim the whole rod at the second stud without stretching it. The diagonal
    # elevator linkage needs an initial correction into local -Y.
    align = g.axes(unit).rotation_difference(Vector((0, -1, 0)))
    for part in mount.children:
        part.location = align @ part.location
        part.rotation_euler = align.to_euler()
    track = mount.constraints.new('DAMPED_TRACK')
    track.target = eye
    track.track_axis = 'TRACK_NEGATIVE_Y'
    mount["eye_distance_mm"] = (b-a).length


def guided_cable(g, a, b, mount, eye):
    """Fixed guides at the shell and aft support. The two free spans take up
    their displayed length independently. There is no simulated spring load.
    """
    side = "L" if a.x < 0 else "R"
    front = Vector((a.x, EXIT_Y-2, a.z))
    rear = Vector((b.x, 1250, b.z))
    g.rod("Tension wire", front, rear, .48, "steel", "airplane", LINK)
    for label, pivot, goal, owner, forward in [("Input", a, front, mount, True),
                                                ("Output", b, rear, eye, False)]:
        name = label + " cable " + side
        anchor = g.node(name+" guide", goal)
        track = owner.constraints.new("DAMPED_TRACK")
        track.target = anchor
        track.track_axis = "TRACK_NEGATIVE_Y" if forward else "TRACK_Y"
        # Only the thin free span changes length. The ball and crimp are rigid.
        span = g.node(name, pivot, owner.name)
        wire = g.rod("Tension wire", pivot, goal, .48, "steel", span.name, LINK)
        length = (goal-pivot).length*.001
        wire.location = (0, length/2, 0)
        if forward:
            wire.rotation_euler.x = tau/2
        tension = span.constraints.new("STRETCH_TO")
        tension.target = anchor
        tension.rest_length = length
        tension.volume = "NO_VOLUME"
        span["span_length"] = length

    for pt in (front, rear):
        s = -1 if a.x < 0 else 1
        x = s*(body(pt.y)[0]-.55)
        g.beam("Cable guide foot", (x, pt.y, pt.z+2), (pt.x+s*1.9, pt.y, pt.z+2),
               4, 1.6, "carbon", "airplane", LINK, .45)
        g.sleeve("Cable guide", (pt.x, pt.y-.35, pt.z), (pt.x, pt.y+.35, pt.z),
                 1.78, 2.36, "ivory", "airplane", LINK, 24)


def follow(g, name, hinge, axis, expression="angle"):
    """Native simple-expression driver. Works with Python auto-execution off."""
    crank = g.nodes[name]
    driver = crank.driver_add("rotation_euler", axis).driver
    v = driver.variables.new()
    v.name = "angle"
    v.type = "SINGLE_PROP"
    v.targets[0].id = g.nodes[hinge]
    component = "XYZ".index(g.nodes[hinge]["axis"])
    v.targets[0].data_path = f"rotation_euler[{component}]"
    driver.expression = expression


def horn(g, end, axis, parent, reach, inset):
    """A hooked carbon horn sweeps forward from its glued tongue to the hinge."""
    center = end - Vector(axis) * 3.9
    # v is distance from the pin towards the airfoil. The foot penetrates the
    # skin and the pin hole lies over the hinge, ahead of the foot.
    profile = [(-3.5, 0), (-3, -2.1), (-1, -3.3), (2, -3.7), (9, -2.8),
               (16, 0), (22, reach * 0.28), (27, reach * 0.62), (29, reach),
               (27, reach), (27, reach + inset), (15, reach + inset), (15, reach),
               (12, reach), (13, reach * 0.76), (12, reach * 0.53),
               (9, reach * 0.33), (4, 4.5), (-1, 3.3), (-3, 2)]
    inward = Vector((0, 0, 1)) if axis[0] else Vector((-1 if center.x > 0 else 1, 0, 0))
    def place(u, v, d):
        return center + Vector((0, u, 0)) + inward * v + Vector(axis) * d
    g.plate("Hook • " + parent, profile,
            [g.ellipse(0, 0, 1.05, 1.05, 16), g.ellipse(18, reach * .6, 2.3, 2.3, 16)],
            place, 1.9, "carbon", parent, LINK, 0.08)
    g.plate("Horn doubler", g.rounded(21, 0, 19, 7, 2), [],
            lambda u, d, v: place(u, reach + v, d), 2.1, "birch", parent, LINK, .12)


def wing(g, s, tag):
    fixed, moving = "wing_" + tag, "aileron_" + tag + "_hinge"
    hinge = g.D["wing"][1]

    def frame(u, v, h):
        return s * (340.5 + u), 535 + v, -section(340.5, 542) - h

    for y in (515, 555):
        g.beam("Servo bearer " + tag, (s * 325, y, 3.4 - section(325, y)),
               (s * 390, y, 3.4 - section(390, y)), 6, 4, "birch", fixed, SERVO)
    radius = 37
    a = servo(g, "Aileron " + tag, frame, fixed, radius)
    harness(g, frame, [(s * 352, 503, -3), (s * 346, 483, -1),
                       (s * 333, 473, -2), (s * 293, 471, -2), (s * 215, 474, 1),
                       (s * 139, 472, -1), (s * 82, 480, -3)], fixed)
    axis = (-s, 0, 0)
    b = Vector((a.x, hinge, a.z))
    horn(g, b, axis, moving, -a.z - section(abs(a.x)+3.9, hinge + 22), 6)
    g.box("Aileron hardpoint", (a.x + s*3.9, hinge + 25, -6.2), (11, 23, 7),
          "balsa", moving, LINK, .35)
    # The crank and horn turn in perpendicular planes. Intersect the crank
    # circle with the sphere of constant pushrod length on the neutral branch.
    crank = "Aileron " + tag + " • servo pivot"
    reach = -a.z
    length = b.y-a.y
    v = f"({length:g}-{reach:.6f}*sin(angle))"
    num = (f"({radius**2}-{length*reach:.6f}*sin(angle)"
           f"+{reach**2:.6f}*(1-cos(angle)))")
    ratio = f"{num}/({radius}*sqrt({radius**2}+{v}**2))"
    follow(g, crank, moving, 2,
           f"{-s}*(atan2({v},{radius})-acos(min(1,max(-1,{ratio}))))")
    linkage(g, a, b, (0, 0, -1), axis, crank, moving)


def elevator(g):
    fixed, moving = "airplane", "elevator_hinge"
    # Keep the drive behind the diagonal rising from former 990 to 1090.
    def frame(u, v, h):
        return -body(1048 + v)[0] - h, 1048 + v, -46 - u

    for z in (-55, -37):
        g.beam("Elevator servo rail", (-body(1024)[0] + 3, 1024, z),
               (-body(1090)[0] + 3, 1090, z), 5, 4, "birch", fixed, SERVO)
    a = servo(g, "Elevator", frame, fixed, 31.5)
    harness(g, frame, [(-31, 1025, -42), (-30, 1019, -32), (-31, 1017, -19),
                       (-35, 1020, 0)], fixed)
    b = Vector((a.x, g.D["tail"][2], -43.5))
    horn(g, b, (1, 0, 0), moving, 25.5, 6)
    g.box("Elevator hardpoint", (b.x - 3.9, b.y + 17, -13), (13, 24, 8.5),
          "balsa", moving, LINK, .35)
    crank = "Elevator • servo pivot"
    follow(g, crank, moving, 0)
    linkage(g, a, b, (-1, 0, 0), (1, 0, 0), crank, moving)


def rudder(g):
    fixed, moving = "airplane", "rudder_hinge"

    def frame(u, v, h):
        return u, 1120 + v, 13.5 + h

    for side in (-1, 1):
        g.beam("Rudder tray runner", (side * (body(1090)[0] - 4), 1090, 9),
               (side * (body(1195)[0] - 4), 1195, 9), 4, 6, "birch", fixed, SERVO)
    for y in (1101, 1139):
        w = body(y)[0]
        g.box("Rudder tray beam", (0, y, 9), (2 * w - .6, 6.4, 5), "oak", fixed, SERVO, .45)
    servo(g, "Rudder", frame, fixed, RUDDER_ARM, double=True)
    crank = "Rudder • servo pivot"
    follow(g, crank, moving, 2)
    follow(g, "tail_steer", moving, 2)
    harness(g, frame, [(4, 1099, -1.5), (12, 1099, -1.5), (15, 1105, 0),
                       (15, 1120, 0)], fixed)
    g.box("Rudder hardpoint", (0, g.D["tail"][4] + 21, 24.7), (8, 21, 13),
          "balsa", moving, LINK, .35)
    for s in (-1, 1):
        # Keep both eyes below the servo arm and clear of the top longerons.
        a = Vector(frame(s * RUDDER_ARM, 13, END - 7.8))
        b = Vector((s * RUDDER_ARM, g.D["tail"][4]+6, a.z))
        axis = (0, 0, -1)
        horn(g, b, axis, moving, RUDDER_ARM - 6, 5)
        linkage(g, a, b, axis, axis, crank, moving, cable=True)
        # A shallow cable meets the taper over several mm of station travel.
        g.plate("Pull-pull fairlead", g.rounded(EXIT_Y+5, a.z, 34, 8, 3),
                [g.rounded(EXIT_Y+5, a.z, 28, 3.8, 1.8)],
                lambda y, z, t: (s * (body(y)[0] + t + .55), y, z),
                1.6, "carbon", fixed, LINK, .08)


def build(g):
    wing(g, -1, "L")
    wing(g, 1, "R")
    elevator(g)
    rudder(g)
