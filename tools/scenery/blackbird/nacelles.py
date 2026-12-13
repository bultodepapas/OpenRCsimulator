"""Original SR-71A nacelle and tail artwork, in the flyby mesh's metre axes.

The NASA SR-71 fact sheet (FS-2008-06-030-DFRC, pp. 1 and 4) provides
the plan and face-on silhouette. The skin, openings and exhaust feathers
are simplified exterior shapes for close views of the flying model.
"""

from math import cos, sin, tau


CENTER_Y = 0.13
CENTER_Z = 4.26
SECTORS = 40

SKIN = "#30353b"
SKIN_LIGHT = "#353a40"
GASKET = "#22272c"
SHADOW = "#14181c"
LIP = "#45494c"


def _point(x, radius, angle, center_z):
    return x, CENTER_Y + radius * cos(angle), center_z + radius * sin(angle)


def _ring(x, radius, center_z):
    return [_point(x, radius, tau * i / SECTORS, center_z) for i in range(SECTORS)]


def _strip(mesh, aft, fore, color, smooth=True):
    for i in range(SECTORS):
        j = (i + 1) % SECTORS
        mesh.face([aft[i], aft[j], fore[j], fore[i]], color, smooth=smooth)


def _shell_and_spike(mesh, center_z):
    # Walk forward over the skin, turn around the lip, then return through
    # the shadowed annulus to the root of the projecting intake spike.
    stations = [
        (-12.16, .930, SKIN), (-12.06, .957, LIP), (-11.97, .955, GASKET),
        (-11.86, .978, SKIN), (-10.84, 1.015, SKIN),
        (-10.80, 1.015, GASKET), (-8.41, 1.040, SKIN_LIGHT),
        (-8.37, 1.040, GASKET), (-7.44, 1.043, SKIN),
        (-5.90, 1.024, SKIN), (-5.86, 1.024, GASKET),
        (-4.12, .986, SKIN_LIGHT), (-4.08, .985, GASKET),
        (-3.20, .954, SKIN), (-2.18, .876, SKIN), (-1.94, .857, SKIN_LIGHT),
        (-1.90, .842, LIP), (-1.96, .817, GASKET), (-2.42, .803, SHADOW),
        (-2.72, .752, SHADOW), (-2.75, .644, "#181d23"), (-2.45, .661, "#242a30"),
        (-2.20, .646, "#32373c"), (-1.28, .330, "#353a3f"),
    ]
    previous = _ring(*stations[0][:2], center_z)
    for x, radius, color in stations[1:]:
        current = _ring(x, radius, center_z)
        _strip(mesh, previous, current, color)
        previous = current
    tip = (-.42, CENTER_Y, center_z)
    for i in range(SECTORS):
        mesh.face([previous[i], previous[(i + 1) % SECTORS], tip], "#393e42", smooth=True)


def _exhaust(mesh, center_z):
    # Each pair of segments describes one folded petal. The recessed ends
    # and overlapping outer skins give the exit plane its serrated rim.
    def feathers(x, radius, overlap, scallop):
        return [
            _point(x + (i % 2) * scallop, radius + (i % 2) * overlap, tau * i / SECTORS, center_z)
            for i in range(SECTORS)
        ]

    back = (-12.1, CENTER_Y, center_z)
    previous = _ring(-12.12, .53, center_z)
    for i in range(SECTORS):
        mesh.face([back, previous[(i + 1) % SECTORS], previous[i]], "#0c1014")
    # Each row's two colors belong to the broad face and its turned edge.
    stations = [
        (-12.41, .635, .012, .00, "#202327", "#242629"),
        (-13.10, .723, .020, .00, "#2c2c2b", "#353332"),
        (-13.58, .771, .016, .045, "#383632", "#33302f"),
        (-13.58, .798, .016, .045, "#56514b", "#504d48"),
        (-13.31, .826, .033, .015, "#403d3a", "#494644"),
        (-12.50, .890, .026, .00, "#38383a", "#424245"),
        (-12.35, .912, .000, .00, "#4d4b49", "#454546"),
        (-12.16, .930, .000, .00, "#34373a", "#383a3b"),
    ]
    for x, radius, overlap, scallop, face, edge in stations:
        current = feathers(x, radius, overlap, scallop)
        for i in range(SECTORS):
            j = (i + 1) % SECTORS
            mesh.face([previous[i], previous[j], current[j], current[i]], face if i % 2 else edge)
        previous = current


def _doors(mesh, center_z):
    # Closed trapezoidal panels appear in pairs round the forward shoulders.
    # Place their narrow frames and slats directly on the curved skin.
    for angle in (-.93, .93):
        for x in (-4.83, -5.45):
            radius = .986 + (-4.12 - x) * (.038 / 1.78) + .012
            # Subdivide the curved face; chords across the whole opening
            # would disappear under the rounded skin at its center.
            for i in range(4):
                t0, t1 = i / 4, (i + 1) / 4
                aft = [angle + (2 * t - 1) * .21 for t in (t0, t1)]
                fore = [angle + (2 * t - 1) * .15 for t in (t0, t1)]
                mesh.face([
                    _point(x - .24, radius + .006, aft[0], center_z),
                    _point(x - .24, radius + .006, aft[1], center_z),
                    _point(x + .24, radius - .005, fore[1], center_z),
                    _point(x + .24, radius - .005, fore[0], center_z),
                ], GASKET)
                mesh.face([
                    _point(x - .19, radius + .010, angle + (aft[0] - angle)*.88, center_z),
                    _point(x - .19, radius + .010, angle + (aft[1] - angle)*.88, center_z),
                    _point(x + .15, radius + .002, angle + (fore[1] - angle)*.90, center_z),
                    _point(x + .15, radius + .002, angle + (fore[0] - angle)*.90, center_z),
                ], SKIN_LIGHT)


def _tail(mesh, side):
    # Cross sections run from the forward edge along +span, then return
    # along -span. Light catches the thick mid-chord and the thin trailing
    # edge. A dark horizontal break separates the fin from its root fairing.
    stations = [
        # height, forward x, aft x, half thickness, side color above last row
        (.90, -8.44, -13.55, .26, SKIN), (1.13, -8.95, -13.79, .18, SKIN),
        (1.17, -9.00, -13.80, .17, GASKET), (1.22, -9.07, -13.82, .17, SKIN),
        (2.60, -10.15, -13.64, .12, SKIN), (3.94, -11.28, -13.39, .075, SKIN),
        (4.07, -11.49, -13.35, .05, SKIN_LIGHT),
    ]
    section = [(0., 0.), (.09, .64), (.38, 1.), (.92, .24),
               (1., 0.), (.92, -.24), (.38, -1.), (.09, -.64)]
    cap = [(0, 1, 7), (1, 2, 6, 7), (2, 3, 5, 6), (3, 4, 5)]
    previous = None
    for y, nose, tail, thick, color in stations:
        mid = side * (CENTER_Z - .26 * (y - .90))
        ring = [(nose + (tail - nose) * chord, y, mid + width * thick) for chord, width in section]
        if previous is None:
            for indices in cap:
                mesh.face([ring[i] for i in indices], SKIN)
        else:
            for i in range(len(ring)):
                j = (i + 1) % len(ring)
                tint = SKIN_LIGHT if i in (0, 7) and color == SKIN else color
                mesh.face([previous[i], ring[i], ring[j], previous[j]], tint)
        previous = ring
    # Cap the wedge in strips, preserving the top's shallow camber outline.
    for indices in cap:
        mesh.face([ring[i] for i in reversed(indices)], SKIN_LIGHT)


def build(mesh):
    for side in (-1, 1):
        center_z = side * CENTER_Z
        _shell_and_spike(mesh, center_z)
        _exhaust(mesh, center_z)
        _doors(mesh, center_z)
        _tail(mesh, side)
