"""Aria fixed gear. All dimensions are design estimates in millimetres.

The belly pads and wheel positions follow Aria's fuselage and stance layout.
The 194 x 42 mm spats, 46 to 20 mm leg chords and 29 mm tail tire take
proportional cues from PT Model and Gator RC's lightweight F3A hardware.
"""

from math import cos, hypot, pi, sin, sqrt, tau

from studio import box, cut, group, loft, mesh, pivot, tube


def _strip(start, end, count, close=True):
    """Join two rows of vertices, optionally wrapping a closed section."""
    for i in range(count if close else count - 1):
        j = (i + 1) % count
        yield start + i, start + j, end + j, end + i


def _bolt(name, base, direction, r, parent=None, grip=0):
    """Flanged socket screw, with a contrasting washer and hex socket."""
    def p(distance):
        return tuple(a + b * r * distance for a, b in zip(base, direction))

    if grip:
        tube(name + " shank", p(-grip/r), p(.1), .54*r, "steel", n=18, parent=parent)
    tube(name + " washer", p(-.28), p(.15), 1.36*r, "gold", n=24, bevel=.12, parent=parent)
    tube(name + " head", p(.08), p(.62), r, "steel", n=24, bevel=.22, parent=parent)
    tube(name + " socket", p(.57), p(.64), .46*r, "ink", n=6, parent=parent)


def _wheel(name, center, scale=1, parent=None):
    """Revolve the grooved tread and recessed, turned wheel about local X."""
    wheel = pivot(name, center, parent=parent)
    x, s, z = center
    n = 48 if scale == 1 else 32

    def lathe(part, profile, material, owner=wheel):
        verts, faces = [], []
        for offset, radius in profile:
            for i in range(n):
                angle = tau*i/n
                verts.append((x + scale*offset, s + scale*radius*cos(angle), z + scale*radius*sin(angle)))
        for i in range(len(profile)):
            faces.extend(_strip(i*n, (i+1)*n % len(verts), n))
        mesh(name + " " + part, verts, faces, material, parent=owner)

    half = [(8, 16), (9.8, 17), (10.5, 21), (10.7, 25), (10, 28.6),
            (8, 31.4), (6, 32.4), (4.6, 32.7), (4.2, 31.8), (3.6, 31.8),
            (3.2, 32.95), (1, 33)]
    lathe("tire", half + [(-a, b) for a, b in reversed(half)], "rubber")
    half = [(10, 4.5), (10, 6), (8, 7), (5.5, 8), (5.5, 13.6),
            (9, 14.6), (9, 16), (8, 16.5)]
    lathe("rim", half + [(-a, b) for a, b in reversed(half)], "alloy")
    # Castor and main axles differ in diameter independently of tyre size.
    # The bush runs on the axle. Its end faces bear on soft, fixed seals.
    shaft = (2.5 if scale == 1 else 1.15)/scale
    bore = shaft + .18
    lathe("bearing", [(-10.5, bore), (-10.5, 4.6), (10.5, 4.6), (10.5, bore)], "graphite")
    for side in (-1, 1):
        # The main spacers reach the pant standoff and outer boss. The
        # tail spacers reach the two fork cheeks and turn with the fork.
        end = (16.2 if side*x > 0 else 17.7) if scale == 1 else 14
        def collar(part, a, b, radius, mat):
            lathe(part, [(side*a, shaft-.04), (side*a, radius),
                         (side*b, radius), (side*b, shaft-.04)], mat, parent)
        collar("thrust seal", 10.46, 11.25, 3.95, "rubber")
        collar("axle spacer", 11.2, end, 3.6, "alloy")
        for i in range(5):
            angle = tau*i/5
            pos = (x + side*5.2*scale, s + 11*scale*cos(angle), z + 11*scale*sin(angle))
            tip = (pos[0] + side*.85*scale, *pos[1:])
            tube(name + " rim bolt", pos, tip, 1.1*scale, "steel", n=6, parent=wheel)


def _leg(side, name):
    """Sweep the airfoiled spring from a flat seat to a vertical axle tab."""
    verts, faces, colors = [], [], []
    steps = 32
    for i in range(steps + 1):
        t = i/steps
        u = 1-t
        # Keep the first three sections flat under the clamp. Blend back
        # into the original spring by section eight, with matching tangents.
        f = max(0, min(1, (i-3)/5))
        blend = f*f*(3-2*f)
        sweep = t*t*(3-2*t)*blend
        x = 20*u**3 + 3*143*u*u*t + 275.5*(3*u*t*t + t**3)
        z = -157*(u**3 + 3*u*u*t) - 3*284*u*t*t - 372*t**3
        dx = 123*u*u + 2*132.5*u*t
        dz = -2*127*u*t - 88*t*t
        # dx and dz are one third of the derivative with respect to t.
        dz = blend*dz + (z+161.55)*2*f*(1-f)*steps/5
        z = -161.55 + blend*(z+161.55)
        length = hypot(dx, dz)
        chord = 46 - 26*sweep
        thickness = 7.6 - 2.6*sweep
        # Paint boundaries follow the sweep instead of sitting on flat decals.
        cuts = [(0, 34, 3, "white"), (34, 72 + 22*t, 4, "red"),
                (72 + 22*t, 80 + 22*t, 1, "gold"), (80 + 22*t, 180, 7, "carbon")]
        angles, paints = [], []
        for a, b, k, paint in cuts:
            angles.extend(pi/180*(a + (b-a)*j/k) for j in range(k))
            paints.extend([paint]*k)
        for angle in angles + [pi] + [-a for a in reversed(angles[1:])]:
            section = sin(angle)*(1 + .32*cos(angle))
            seat = max(-1, min(1, 4*sin(angle)))
            d = .5*thickness*((1-blend)*seat + blend*section)
            verts.append((side*(x - d*dz/length), 525 - 75*sweep - .5*chord*cos(angle), z + d*dx/length))
        n = len(paints)*2
        if i:
            faces.extend(_strip((i-1)*n, i*n, n))
            colors.extend(paints + paints[::-1])
    # Triangulate the flat root explicitly along its straight edges.
    centre = len(verts)
    verts.append((side*20,525,-161.55))
    faces.extend((centre,(i+1)%n,i) for i in range(n))
    faces.append(tuple(range(steps*n, (steps+1)*n)))
    colors.extend(["carbon"]*(n+1))
    mesh(name + " tapered carbon leaf", verts, faces, colors)
    tube(name + " axle", (side*271, 450, -364), (side*320, 450, -364), 2.5, "steel")
    tube(name + " pant standoff", (side*276, 450, -364), (side*282.5, 450, -364),
         5.2, "graphite", bevel=.45)
    tube(name + " axle boss", (side*316, 450, -364), (side*319.1, 450, -364),
         4.9, "navy", bevel=.35)
    _bolt(name + " axle lock", (side*273, 450, -364), (-side, 0, 0), 3.6)
    _bolt(name + " axle cap", (side*319.1, 450, -364), (side, 0, 0), 3.5)


def _pant(side, name):
    """Hollow molded shell with a rolled-up keel and a radiused tire opening."""
    outer, inner, faces, colors = [], [], [], []
    # Elliptical nose and a longer, slightly upswept cubic boat tail.
    stations = [-59.96] + [-60*cos(i*pi/20) for i in range(1, 6)]
    stations += [-38, -37, -35, -32, *range(-30, 31, 5), 32, 35, 37, 38]
    stations += [*range(42, 127, 6), 130, 134]
    previous = 0
    for s in stations:
        t = max(s, 0)/135
        rise = t*t*(2-t)
        fullness = sqrt(1-(s/60)**2) if s < 0 else 1-rise
        # Continuous red and white sweeps with a narrow champagne dividing line.
        u = (s+60)/195
        sweep = u*u*(3-2*u)
        red = 94 - 86*sweep
        white = red + 18 + 24*sweep
        rim_angle = {32: 133, 35: 137, 37: 144}.get(abs(s), 160 if abs(s) >= 38 else 132)
        angles, paints = [], []
        for a, b, count, paint in [(0, red, 7, "red"), (red, white, 4, "white"),
                                    (white, white+4, 1, "gold"), (white+4, rim_angle, 8, "navy")]:
            angles.extend(a + (b-a)*i/count for i in range(count))
            paints.extend([paint]*count)
        angles.append(rim_angle)
        angles = [-a for a in reversed(angles[1:])] + angles
        paints = paints[::-1] + paints
        open_count = len(angles)
        if abs(s) >= 38:
            angles.extend(rim_angle + (360-2*rim_angle)*i/6 for i in range(1, 6))
            paints.extend(["navy"]*6)

        start = len(outer)
        for degrees in angles:
            a = degrees*pi/180
            x, z = fullness*sin(a), fullness*cos(a)
            center = -350 + 8*rise
            outer.append((side*(300 + 21*x), 450+s, center + 29*z))
            # Shorten the lining beyond the opening to leave solid tips.
            inside_s = s + 1.25*(max(-s-38, 0)/22)**2 - 3*(max(s-38, 0)/97)**2
            inner.append((side*(300 + 19.8*x), 450+inside_s, center + 27.8*z))

        if not start:
            faces.append(tuple(reversed(range(len(angles)))))
            colors.append("red")
        else:
            closed = min(start - previous, len(angles)) > open_count
            count = len(angles) if closed else open_count
            faces.extend(_strip(previous, start, count, close=closed))
            colors.extend(paints if closed else paints[:count-1])
        previous = start
    faces.append(tuple(range(previous, len(outer))))
    colors.append("navy")

    # Only edges around the opening occur once. Join them to their counterparts
    # in the dark lining so the rim has real thickness even when seen from below.
    rim = set()
    for face in faces:
        for a, b in zip(face, face[1:] + face[:1]):
            if (b, a) in rim:
                rim.remove((b, a))
            else:
                rim.add((a, b))
    n = len(outer)
    lining = [tuple(i+n for i in reversed(f)) for f in faces]
    lips = [(b, a, a+n, b+n) for a, b in sorted(rim)]
    pant = mesh(name + " wheel pant", outer + inner, faces + lining + lips,
                colors + ["carbon"]*len(lining) + ["graphite"]*len(lips))
    # The two fixed axle spacers pass through the shell. Their wider
    # standoff and boss seat against the annuli left around these holes.
    cut(pant, tube("Spat bore", (side*270,450,-364), (side*325,450,-364), 3.9, "carbon", 32))


def _tail():
    group("52 Tailwheel")
    box("Tail skid seat", (0, 1770, -79.5), (22, 39, 3), "navy", bevel=.9)
    # The leaf bends down from the fixed seat to the swivelling spindle.
    verts, faces = [], []
    for i in range(18):
        t = max(i-1, 0)/16
        x = 9 - 2*t
        z = -82.45 - 19.55*t*t*(3-2*t)
        s = 1750 if i == 0 else 1778 + 54*t
        start = len(verts)
        verts.extend([(-x, s, z-1.6), (x, s, z-1.6), (x, s, z+1.6), (-x, s, z+1.6)])
        if i:
            faces.extend(_strip(start-4, start, 4))
    faces.extend([(3, 2, 1, 0), tuple(range(start, start+4))])
    spring = mesh("Tail carbon spring", verts, faces, "carbon", smooth=False, bevel=.65)
    for s in (1756, 1770):
        _bolt("Tail seat", (0, s, -84.05), (0, 0, -1), 2.2, grip=15.05)
    cut(spring, tube("Kingpin seat", (0,1825,-108), (0,1825,-97), 4.94, "carbon", 32))

    def bush(name, top, bottom, radius, mat):
        b = min(.35,(top-bottom)*.25)
        profile = [(top,2.15), (top,radius-b), (top-b,radius),
                   (bottom+b,radius), (bottom,radius-b), (bottom,2.15)]
        loft(name, [[(r*cos(tau*i/32),1825+r*sin(tau*i/32),z) for i in range(32)]
                    for z,r in profile], mat, loop=True)

    bush("Tail spindle housing", -98, -108.1, 5, "alloy")
    bush("Tail spindle collar", -108, -110.1, 5.5, "gold")
    bush("Tail swivel seal", -110, -110.54, 4.3, "rubber")
    fork = pivot("tail_steer", (0, 1825, -111))
    tube("Caster spindle", (0,1825,-111.5), (0,1825,-96.45), 1.98, "steel", 24, .15, fork)
    tube("Caster retainer", (0,1825,-97.8), (0,1825,-96.5), 3.45, "gold", 24, .25, fork)
    box("Caster crown", (0, 1825, -113), (17, 9, 5), "graphite", bevel=2, parent=fork)
    for side in (-1, 1):
        # Tangent sides and rounded ends of the two machined fork cheeks.
        outline = []
        for s, z, r, angle in [(1825, -114, 4.5, pi/4), (1850, -139.5, 3.5, 5*pi/4)]:
            for i in range(11):
                a = angle + pi*i/10
                outline.append((s + r*cos(a), z + r*sin(a)))
        n = len(outline)
        verts = [(side*x, s, z) for x in (6, 8.6) for s, z in outline]
        faces = list(_strip(0, n, n)) + [tuple(reversed(range(n))), tuple(range(n, 2*n))]
        mesh("Caster fork", verts, faces, "graphite", parent=fork, smooth=False, bevel=.6)
        _bolt("Tail axle", (side*8.6, 1850, -139.5), (side, 0, 0), 1.8, parent=fork)
    tube("Tail axle", (-9, 1850, -139.5), (9, 1850, -139.5), 1.15, "steel", parent=fork)
    _wheel("tailwheel_axle", (0, 1850, -139.5), 14.5/33, parent=fork)


def build():
    group("50 Main gear")
    box("Gear bed isolator", (0, 525, -154.2), (94, 60, 2.4), "graphite", bevel=.8)
    box("Gear saddle", (0, 525, -156.55), (92, 58, 2.6), "navy", bevel=.8)
    box("Gear clamp bridge", (0,525,-161.55), (39.8,46,7.65), "navy", bevel=.5)
    for side, key in [(-1, "left"), (1, "right")]:
        name = key.title() + " main"
        box(name + " clamp", (side*29.5, 525, -167.1), (32, 45, 3.6), "carbon", bevel=1)
        for s in (509, 541):
            _bolt(name + " seat", (side*24, s, -168.9), (0, 0, -1), 3.5, grip=25.9)
        _leg(side, name)
        _pant(side, name)
        _wheel("wheel_" + key + "_axle", (side*300, 450, -364))
    _tail()
