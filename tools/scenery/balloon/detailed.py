"""Touring balloon. All geometry shares the presenter's cloth, rig and flame surface."""
import io
import math

import numpy as np
from PIL import Image

# Around the envelope, below and above the equator, and maximum triangle count.
LEVELS = {'far': (48, 8, 7, 1800), 'mid': (96, 11, 9, 6000),
          'close': (144, 12, 12, 14000)}
TAU = math.tau
WILLOW = (175, 119, 66)
CANE = (201, 153, 90)
HIDE = (90, 47, 32)
METAL = (147, 157, 158)


def cloth(palette, transmission):
    """Dyed gores, a continuous double chevron, woven load tapes and lap seams."""
    w, h = 768, 480
    v, u = np.mgrid[0:h, 0:w]
    gore = (u + .5) * 24 / w
    height = (v + .5) / h
    dark, body, gold, ivory, accent = np.array([list(bytes.fromhex(s)) for s in palette.split()])
    # Six diamonds repeat around the shoulder; split tips keep them legible at pilot distance.
    diamond = abs((gore % 4) - 2) / 2
    band = height - (.52 + .135 * diamond)
    rgb = np.tile(body, (h, w, 1))
    rgb[gore.astype(int) % 4 == 0] = dark
    rgb[(band > -.048) & (band < .111)] = gold
    rgb[(band > -.026) & (band < .077)] = ivory
    rgb[(band > .02) & (band < .051)] = accent
    rgb[height < .10 + .19 * diamond] = dark
    rgb[height < .11] = gold
    rgb[height < .084] = accent
    rgb[height < .059] = (66, 46, 41)
    rgb[height > .89] = gold
    rgb[height > .935] = accent
    tape = np.minimum(gore % 1, 1 - gore % 1)
    seam = abs((height * 15 + .5) % 1 - .5)
    relief = 1 - .25 * np.exp(-(tape / .042)**2) - .12 * np.exp(-(seam / .035)**2)
    pixels = np.dstack((rgb * relief[:, :, None], transmission(w, h, .059)))
    out = io.BytesIO()
    Image.fromarray(pixels.round().astype('uint8')).save(out, format='PNG', compress_level=9)
    return out.getvalue()


def hull(mesh, level, mouth, lower_curve, upper_curve):
    segments, lower, upper, _ = LEVELS[level]
    # Inflated bays between 24 recessed load tapes. Reduce fullness at the open
    # throat and flattened parachute crown. Analytic tangents carry across LODs.
    for j in range(lower + upper):
        curve = lower_curve if j < lower else upper_curve
        t = j / lower if j < lower else (j - lower) / upper
        h, radius = np.array([(1-t)**3, 3*t*(1-t)**2, 3*t*t*(1-t), t**3]) @ curve
        dh, dr = 3 * np.array([(1-t)**2, 2*t*(1-t), t*t]) @ np.diff(curve, axis=0)
        dent = .052
        for i in range(segments + 1):
            a = TAU * i / segments
            c, s = math.cos(a), math.sin(a)
            f = 1 - dent * (.5 + .5 * math.cos(24*a))
            da = 12 * dent * math.sin(24*a)
            n = np.array([dh*(f*c+da*s), -dr*f*f, dh*(f*s-da*c)])
            mesh.vertex((radius*f*c, mouth+h, radius*f*s), n / np.linalg.norm(n),
                        (i / segments, j / (lower + upper)))
    # Give each crown triangle its own UV apex so colours wrap without a pinwheel.
    for j in range(lower + upper):
        for i in range(segments):
            a = j * (segments + 1) + i
            if j == lower + upper - 1:
                b = mesh.vertex((0, mouth+16.40, 0), (0, 1, 0), ((i+.5)/segments, 1))
                mesh.indices.extend((a, b, a+1))
            else:
                b = a + segments + 1
                mesh.indices.extend((a, b, a+1, a+1, b, b+1))


def cord(mesh, points, radius, color, sides=5, closed=False):
    """A continuous round rail, rope or coil, without caps between segments."""
    points = np.asarray(points, dtype=float)
    rings = []
    for i, point in enumerate(points):
        prev = points[i-1] if i or closed else point
        after = points[(i+1) % len(points)] if closed or i+1 < len(points) else point
        tangent = after - prev
        tangent /= np.linalg.norm(tangent)
        # Horizontal rings and upright burner helices both run around the Y axis.
        radial = np.cross(tangent, (0, 1, 0))
        radial /= np.linalg.norm(radial)
        up = np.cross(tangent, radial)
        ring = []
        for side in range(sides):
            a = TAU * side / sides
            normal = radial * math.cos(a) + up * math.sin(a)
            ring.append(mesh.vertex(point + radius*normal, normal, rgb=color))
        rings.append(ring)
    for i in range(len(rings) if closed else len(rings)-1):
        lo, hi = rings[i], rings[(i+1) % len(rings)]
        for k in range(sides):
            j = (k+1) % sides
            mesh.indices.extend((lo[k], lo[j], hi[j], lo[k], hi[j], hi[k]))


def basket_outline():
    # Rounded corners alternate with four straight runs. Subdivide those runs
    # so a handhold and the wicker's over-under pattern can be built into them.
    outline = []
    for quadrant in range(4):
        a = quadrant * math.pi/2
        cx = math.copysign(.50, math.cos(a+math.pi/4))
        cz = math.copysign(.44, math.sin(a+math.pi/4))
        for j in range(4):
            angle = a + j*math.pi/6
            outline.append((cx+.12*math.cos(angle), cz+.12*math.sin(angle)))
        x, z = outline[-1]
        nx = -cx if quadrant % 2 == 0 else x
        nz = z if quadrant % 2 == 0 else -cz
        for j in range(1, 8):
            outline.append((x+(nx-x)*j/8, z+(nz-z)*j/8))
    return np.asarray(outline)


def wicker(mesh, floor, close):
    outline = basket_outline()
    heights = (0, .26, .48, 1.08)
    def point(i, height, inset=0):
        x, z = outline[i] * (.92 + .08*height - inset)
        return np.array([x, floor+height, z])
    def handhold(i, height):
        mid = (outline[i] + outline[(i+1) % len(outline)]) * .5
        return abs(mid[0]) < .17 and abs(mid[1]) > .50 and .26 < height < .48

    # Double-sided wicker shell, open top and two through-steps.
    for i in range(len(outline)):
        j = (i+1) % len(outline)
        for lo, hi in zip(heights, heights[1:]):
            if not handhold(i, (lo+hi)*.5):
                mesh.face([point(i, lo), point(i, hi), point(j, hi), point(j, lo)], WILLOW)
    for i in range(len(outline)):
        mesh.face([(0, floor+.01, 0), point((i+1) % len(outline), .01), point(i, .01)], HIDE)
    for height, radius in ((1.08, .064), (.045, .038)):
        cord(mesh, [point(i, height) for i in range(len(outline))], radius, HIDE, closed=True)
    for side in (-1, 1):
        mesh.box((side*.32, floor-.09, 0), (.09, .10, .97), HIDE)
    if not close:
        return
    # Courses weave in and out around the stakes. Break the reeds at the steps.
    for row in range(12):
        height = .09 + .080*row
        ring = [point(i, height, -.018 - .018*((i+row) % 2)) for i in range(len(outline))]
        if .26 < height < .48:
            start = next(i for i in range(len(ring)) if handhold(i, height))
            strand = []
            for step in range(1, len(ring)+1):
                i = (start + step) % len(ring)
                if handhold(i, height):
                    if strand:
                        cord(mesh, strand, .018, CANE, 4)
                        strand = []
                else:
                    if not strand:
                        strand.append(ring[i])
                    strand.append(ring[(i+1) % len(ring)])
        else:
            cord(mesh, ring, .018, CANE if row % 3 else (164, 109, 57), 4, True)


def burner_jet(mesh, x, nozzle):
    # An expanding mixing region feeds an asymmetric tip above the blue core.
    # The open base sits inside the coil. The nozzle and jet share one draw.
    color, tag = (255, 163, 44), (0, -2)
    tip = (x * .36, nozzle + 1.85, math.copysign(.055, x))
    rings = [[(x + r*math.cos(i*TAU/8), nozzle + h, r*math.sin(i*TAU/8))
              for i in range(8)] for r, h in ((.080, 0), (.145, .56), (.120, 1.10))]
    for i in range(8):
        j = (i+1) % 8
        for lo, hi in zip(rings, rings[1:]):
            mesh.face([lo[j], lo[i], hi[i], hi[j]], color, tag)
        mesh.face([rings[-1][j], rings[-1][i], tip], color, tag)


def rig(mesh, level, mouth):
    floor = mouth - 4.8
    close = level == 'close'
    if level == 'far':
        mesh.box((0, floor+.51, 0), (1.22, 1.02, 1.12), WILLOW)
        mesh.box((0, floor+1.03, 0), (1.28, .10, 1.18), HIDE)
        mesh.box((0, floor-.07, 0), (1.16, .14, 1.07), HIDE)
    else:
        wicker(mesh, floor, close)
    for x in (-.55, .55):
        for z in (-.49, .49):
            mesh.tube((x, floor+1.05, z), (x, floor+1.88, z), .048, .035, HIDE, 5)
    if level != 'far':
        cord(mesh, [(x, floor+1.88, z) for x,z in ((-.55,-.49),(.55,-.49),(.55,.49),(-.55,.49))],
             .042, METAL, 6, True)
    # Split flying wires gathered at four frame corners, terminating on load tapes.
    lines = {'far': 4, 'mid': 8, 'close': 24}[level]
    for i in range(lines):
        a = TAU * (i + .5) / lines
        c, s = math.cos(a), math.sin(a)
        mesh.tube((math.copysign(.55, c), floor+1.88, math.copysign(.49, s)),
                  (1.95*c, mouth, 1.95*s), .015, .015, METAL, 3)
    if level == 'far':
        return
    for sign in (-1, 1):
        x = sign*.22
        mesh.tube((x, floor+1.78, 0), (x, floor+2.17, 0), .115, .15, (78, 78, 72), 10)
        burner_jet(mesh, x, floor+2.17)
        mesh.tube((x, floor+2.17, .06), (x, floor+2.70, .075), .068, 0, (93, 149, 249), 8, (0,-2))
        mesh.tube((sign*.36, floor+.04, .22), (sign*.36, floor+.86, .22),
                  .148, .14, (95, 105, 90), 10)
        if close:
            coil = []
            for j in range(55):
                a = TAU * j / 12
                coil.append((x+.163*math.cos(a), floor+1.82+.35*j/54, .163*math.sin(a)))
            cord(mesh, coil, .019, METAL, 5)
            for h in (.25, .66):
                mesh.tube((sign*.36, floor+h, .22), (sign*.36, floor+h+.045, .22),
                          .15, .15, HIDE, 10)
            cord(mesh, [(sign*.36, floor+.86, .22), (sign*.47, floor+.98, .29),
                        (sign*.50, floor+1.70, .31), (x, floor+1.81, .02)], .018, HIDE)


def build(mesh, level, mouth, lower_curve, upper_curve):
    # Fuller shoulders compensate for the displaced air removed by the deeper
    # seams. Keep the original throat, maximum radius, crown and centroid.
    lower, upper = lower_curve.copy(), upper_curve.copy()
    lower[1, 1], upper[2, 1] = 5.27, 5.94
    hull(mesh, level, mouth, lower, upper)
    if level == 'close':
        points = np.asarray(mesh.pos) - (0, mouth, 0)
        triangles = points[np.asarray(mesh.indices).reshape(-1, 3)]
        # The virtual mouth cap passes through the origin and contributes zero.
        volumes = np.einsum('ij,ij->i', triangles[:, 0],
                            np.cross(triangles[:, 1], triangles[:, 2])) / 6
        volume = volumes.sum()
        centroid = (volumes * triangles[:, :, 1].sum(axis=1)).sum() / (4 * volume)
        assert abs(volume / 2200 - 1) < .005 and abs(centroid + mouth) < .02
        assert abs(np.max(np.hypot(points[:, 0], points[:, 2])) - 8.15) < .02
        print(f'detailed envelope: {volume:.2f} m3, centroid {centroid:.3f} m above mouth')
    rig(mesh, level, mouth)
    count = len(mesh.indices) // 3
    assert count <= LEVELS[level][3] and len(mesh.pos) < 65536
    assert np.isfinite(mesh.norm).all()
    faces = np.asarray(mesh.pos)[np.asarray(mesh.indices).reshape(-1, 3)]
    area = np.cross(faces[:, 1] - faces[:, 0], faces[:, 2] - faces[:, 0])
    assert np.min(np.linalg.norm(area, axis=1)) > 1e-8
    print(f'detailed {level}: {count} triangles')
    return mesh.glb('detailed_' + level)
