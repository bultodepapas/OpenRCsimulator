#!/usr/bin/env python3
"""Bake the original SC-BAL mesh and six sRGB cloth/transmission maps. Run with --check in CI."""
import argparse
import io
import json
import math
from pathlib import Path
import struct

import numpy as np
from PIL import Image

import detailed

OUT = Path(__file__).resolve().parents[3] / 'app/data/scenery/balloon'
MOUTH = -8.756
FLOOR = MOUTH - 4.8
LOWER = np.array([(0, 2), (2.5, 4.5), (4.5, 8.15), (8.8, 8.15)])
UPPER = np.array([(8.8, 8.15), (13.5, 8.15), (16.4, 5), (16.4, 0)])
LEVELS = {'far': (24, 5, 5, 600), 'mid': (48, 8, 7, 2400), 'close': (96, 16, 14, 14000)}
SKINS = {
    'boyaca': '0a4142 078066 f2be4e fbefd1 ca4b24',
    'sol': '892133 d33b23 f57926 ffc334 fff0bc',
    'lago': '142d54 266c99 42b9c6 f3eedc df622a',
    'cafe': '41202a 843d2a cc7742 f8e9c5 b33126',
    'paramo': '293b52 526c83 afc3c9 fcf4db ed9137',
    'fiesta': '263451 ed5842 fac33a 0ca19b fff1cd',
}


def panel(skin, gore, row):
    step = abs(gore % 6 - 3)
    if skin == 'boyaca':
        d = row - 5 - step
        if d in (0, 1):
            return 2 + d
        return 0 if row < 3 or d == -1 else (2 if row > 12 else int(gore % 3 != 0))
    if skin == 'sol':
        return 0 if row < 2 else (3 if row > 12 else (0, 1, 2, 3, 4, 3, 2, 1)[gore % 8])
    if skin == 'lago':
        if row in (2, 12):
            return 4
        if row in (7, 8):
            return 2 if (gore + row) % 2 else 3
        return 0 if row < 5 or row > 10 else (1 if row in (5, 10) else 2)
    if skin == 'cafe':
        d = step + abs(row - 8)
        if row == 4:
            return 4
        return 3 if d <= 2 else (2 if d == 3 else int(row > 3))
    if skin == 'paramo':
        if row > 12:
            return 4
        return 0 if row - step < 3 else (1 if row - step < 6 else (3 if row - step < 8 else 2))
    return 0 if row < 2 else 1 + (gore // 2 + (row - 2) // 3) % 4


def transmission(width, height, skirt):
    """Relative interior light in cloth coordinates, shared by all presentations.

    The upward jet lights the throat directly. Repeated scattering lights the
    shoulders more softly. Doubled seams, webbing and the heat skirt transmit
    less light. The mip chain averages these narrow features at pilot distance.
    """
    v = (np.arange(height)[:, None] + .5) / height
    u = (np.arange(width)[None, :] + .5) / width
    # Periodic distance to the stitched edge of each gore and each panel row.
    tape = abs((u * 24 + .5) % 1 - .5)
    seam = abs((v * 15 + .5) % 1 - .5)
    direct = .72 * np.exp(-np.maximum(v - skirt, 0) / .27)
    bounce = .28 * (1 - v * .55)
    crown = np.clip((.97 - v) / .19, 0, 1)
    layers = (1 - .95 * np.exp(-(tape / .046)**2)) * (1 - .41 * np.exp(-(seam / .046)**2))
    response = (direct + bounce) * layers * crown * (v >= skirt)
    return np.rint(255 * response).astype('uint8')


def texture(skin):
    # Wrap at the load tape. Bake seams/transmission into filterable texels.
    swatches = [tuple(bytes.fromhex(rgb)) for rgb in SKINS[skin].split()]
    size = 16
    w, h = 24 * size, 15 * size
    pixels = bytearray()
    for y in range(h):
        row, iy = divmod(y, size)
        v = (y + 0.5) / h
        for x in range(w):
            gore, ix = divmod(x, size)
            rgb = swatches[panel(skin, gore, row)]
            tape = ix in (0, size - 1)
            seam = iy in (0, size - 1)
            strength = 0.70 if tape else (0.86 if seam else 1.0)
            if v < 0.055:
                rgb = (50, 40, 38)
            pixels.extend(round(c * strength) for c in rgb)
    out = io.BytesIO()
    image = Image.frombytes('RGB', (w, h), bytes(pixels))
    image.putalpha(Image.fromarray(transmission(w, h, .055)))
    image.save(out, format='PNG', compress_level=9)
    return out.getvalue()


def srgb_to_linear_byte(c):
    s = c / 255
    return round(255 * (s / 12.92 if s <= .04045 else ((s + .055) / 1.055) ** 2.4))


def unit(vector):
    return vector / np.linalg.norm(vector)


class Geometry:
    def __init__(self):
        self.pos, self.norm, self.uv, self.color, self.indices = [], [], [], [], []

    def vertex(self, p, n, uv=(0, -1), rgb=(255, 255, 255)):
        i = len(self.pos)
        self.pos.append(tuple(p))
        self.norm.append(tuple(n))
        self.uv.append(uv)
        self.color.append(tuple(srgb_to_linear_byte(c) for c in rgb) + (255,))
        return i

    def face(self, points, color, uv=(0, -1)):
        a, b, c = np.array(points[:3])
        n = unit(np.cross(b - a, c - a))
        ring = [self.vertex(p, n, uv, color) for p in points]
        for i in range(1, len(ring) - 1):
            self.indices.extend((ring[0], ring[i], ring[i + 1]))

    def box(self, center, size, color):
        half = np.array(size) * 0.5
        pts = [center + half * [x, y, z]
               for z in (-1, 1) for y in (-1, 1) for x in (-1, 1)]
        for face in ((0, 2, 3, 1), (4, 5, 7, 6), (0, 4, 6, 2),
                     (1, 3, 7, 5), (2, 6, 7, 3), (0, 1, 5, 4)):
            self.face([pts[i] for i in face], color)

    def tube(self, a, b, r0, r1, color, sides=6, uv=(0, -1)):
        a, b = np.array(a), np.array(b)
        axis = unit(b - a)
        helper = (1, 0, 0) if abs(axis[0]) < .85 else (0, 0, 1)
        x = unit(np.cross(axis, helper))
        z = np.cross(axis, x)
        ring = [x * math.cos(math.tau * i / sides) + z * math.sin(math.tau * i / sides) for i in range(sides)]
        lo = [a + r0 * v for v in ring]
        hi = [b + r1 * v for v in ring]
        for i in range(sides):
            j = (i + 1) % sides
            pts = [lo[i], lo[j], hi[j]]
            if r1 > 0:
                pts.append(hi[i])
            self.face(pts, color, uv)
        self.face(lo[::-1], color, uv)
        if r1 > 0:
            self.face(hi, color, uv)

    def glb(self, name):
        data = bytearray()
        views, accessors = [], []

        def put(array, dtype, component, shape, target, **props):
            data.extend(bytes(-len(data) % 4))
            start = len(data)
            values = np.array(array, dtype=dtype)
            data.extend(values.tobytes())
            views.append(dict(buffer=0, byteOffset=start, byteLength=len(data) - start, target=target))
            accessors.append(dict(bufferView=len(views) - 1, componentType=component,
                                  count=len(values), type=shape, **props))
            return len(accessors) - 1

        attrs = dict(POSITION=put(self.pos, '<f4', 5126, 'VEC3', 34962,
                                  min=np.min(self.pos, axis=0).tolist(), max=np.max(self.pos, axis=0).tolist()),
                     NORMAL=put(self.norm, '<f4', 5126, 'VEC3', 34962),
                     TEXCOORD_0=put(self.uv, '<f4', 5126, 'VEC2', 34962),
                     COLOR_0=put(self.color, 'u1', 5121, 'VEC4', 34962, normalized=True))
        indices = put(self.indices, '<u2', 5123, 'SCALAR', 34963)
        doc = dict(asset={'version': '2.0', 'generator': 'OpenRC SC-BAL bake.py'}, scene=0,
                   scenes=[{'nodes': [0]}], nodes=[dict(mesh=0, name=name.title())],
                   meshes=[dict(primitives=[dict(attributes=attrs, indices=indices)])],
                   buffers=[dict(byteLength=len(data))], bufferViews=views, accessors=accessors)
        header = json.dumps(doc, separators=(',', ':')).encode()
        header += b' ' * (-len(header) % 4)
        data.extend(bytes(-len(data) % 4))
        return (struct.pack('<4sII', b'glTF', 2, 28 + len(header) + len(data)) +
                struct.pack('<I4s', len(header), b'JSON') + header +
                struct.pack('<I4s', len(data), b'BIN\x00') + data)


def envelope(mesh, segments, lower, upper):
    """Smooth, seam-split faceted gores, with a genuine open throat and single crown."""
    for j in range(lower + upper):
        ctrl = LOWER if j < lower else UPPER
        t = j / lower if j < lower else (j - lower) / upper
        h, rad = np.array([(1-t)**3, 3*t*(1-t)**2, 3*t*t*(1-t), t**3]) @ ctrl
        dh, dr = 3 * np.array([(1-t)**2, 2*t*(1-t), t*t]) @ np.diff(ctrl, axis=0)
        for i in range(segments + 1):
            angle = math.tau * i / segments
            c, s = math.cos(angle), math.sin(angle)
            factor = 1 - .003 * (1 + math.cos(24 * angle)) if segments > 24 else 1
            deriv = .072 * math.sin(24 * angle) if segments > 24 else 0
            r = rad * factor
            tangent = np.array([rad * deriv * c - r*s, 0, rad * deriv * s + r*c])
            meridian = np.array([dr * factor * c, dh, dr * factor * s])
            mesh.vertex((r*c, MOUTH + h, r*s), unit(np.cross(meridian, tangent)),
                        (i / segments, j / (lower + upper)))
    apex = mesh.vertex((0, MOUTH + 16.40, 0), (0, 1, 0), (.5, 1))
    for j in range(lower + upper):
        for i in range(segments):
            a = j * (segments + 1) + i
            b = a + segments + 1
            if j == lower + upper - 1:
                mesh.indices.extend((a, apex, a + 1))
            else:
                mesh.indices.extend((a, b, a + 1, a + 1, b, b + 1))


def basket(mesh, level):
    wicker, leather, steel = (149, 103, 62), (73, 46, 35), (103, 107, 103)
    mesh.box((0, FLOOR - .03, 0), (1.25, .06, 1.16), (121, 86, 54))
    for side in (-1, 1):
        mesh.box((side * .59, FLOOR + .56, 0), (.07, 1.12, 1.16), wicker)
        if level == 'close':
            # Through-steps, leaving the interior and floor open.
            for x in (-.36, .36):
                mesh.box((x, FLOOR + .56, side * .545), (.39, 1.12, .07), wicker)
            mesh.box((0, FLOOR + .13, side * .545), (.33, .26, .07), wicker)
            mesh.box((0, FLOOR + .84, side * .545), (.33, .56, .07), wicker)
        else:
            mesh.box((0, FLOOR + .56, side * .545), (1.11, 1.12, .07), wicker)
        mesh.box((side * .36, FLOOR - .1, 0), (.09, .08, 1.16), leather)
    if level == 'far':
        return
    for x in (-.57, .57):
        for z in (-.525, .525):
            mesh.tube((x, FLOOR + 1.07, z), (x, FLOOR + 1.88, z), .042, .042, leather, 5)
            if x > 0:
                mesh.tube((x, FLOOR + 1.88, z), (-x, FLOOR + 1.88, z), .027, .027, steel, 5)
            if level == 'close':
                if x > 0:
                    mesh.tube((x, FLOOR + 1.10, z), (-x, FLOOR + 1.10, z), .05, .05, leather)
                if z > 0:
                    mesh.tube((x, FLOOR + 1.10, z), (x, FLOOR + 1.10, -z), .05, .05, leather)
        mesh.tube((x, FLOOR + 1.88, -.525), (x, FLOOR + 1.88, .525), .027, .027, steel, 5)
    for i in range(24 if level == 'close' else 4):
        angle = math.tau * (i + .5) / (24 if level == 'close' else 4)
        c, s = math.cos(angle), math.sin(angle)
        mesh.tube((math.copysign(.57, c), FLOOR + 1.88, math.copysign(.525, s)),
                  (1.988*c, MOUTH, 1.988*s), .011, .011, steel, 3)
    for side in (-1, 1):
        x = side * .24
        mesh.tube((x, FLOOR + 1.78, 0), (x, FLOOR + 2.13, 0), .11, .14, steel, 8)
        if level == 'close':
            for j in range(4):
                h = FLOOR + 1.83 + j*.075
                mesh.tube((x, h, 0), (x, h + .026, 0), .145, .145, (66, 61, 58), 10)
            mesh.tube((x, FLOOR+2.13, 0), (x, FLOOR+4.18, 0), .095, 0, (253, 154, 35), 8, (0, -2))
            mesh.tube((x, FLOOR+2.13, .05), (x, FLOOR+2.73, .07), .079, 0, (54, 124, 242), 8, (0, -2))
            mesh.tube((side*.39, FLOOR, .25), (side*.39, FLOOR+.84, .25), .14, .13, (99, 93, 71), 10)
            for h in (.22, .66):
                mesh.tube((side*.39, FLOOR+h, .25), (side*.39, FLOOR+h+.045, .25), .145, .145, leather, 10)


def model(level):
    mesh = Geometry()
    segments, lower, upper, budget = LEVELS[level]
    envelope(mesh, segments, lower, upper)
    # Signed volume about the mouth: the temporary cap contributes zero.
    pts = np.array(mesh.pos) - (0, MOUTH, 0)
    tris = pts[np.array(mesh.indices).reshape(-1, 3)]
    a, b, c = tris[:, 0], tris[:, 1], tris[:, 2]
    cross = np.cross(b-a, c-a)
    assert np.min(np.linalg.norm(cross, axis=1)) > 1e-8
    assert np.min(np.sum(cross * np.array(mesh.norm)[np.array(mesh.indices)[::3]], axis=1)) > 0
    volume = np.sum(a * np.cross(b, c)) / 6
    if level == 'close':
        assert abs(volume/2200 - 1) < .005
        assert abs(np.max(np.hypot(pts[:, 0], pts[:, 2])) - 8.15) < .02
    basket(mesh, level)
    count = len(mesh.indices) // 3
    assert count <= budget and len(mesh.pos) <= 65535
    print(f'{level}: {count} triangles, signed envelope volume {volume:.2f} m3')
    return mesh.glb(level)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    assets = {name+'.glb': model(name) for name in LEVELS}
    assets.update({name+'.png': texture(name) for name in SKINS})
    assets.update({'detailed_'+level+'.glb': detailed.build(Geometry(), level, MOUTH, LOWER, UPPER)
                   for level in detailed.LEVELS})
    assets.update({'detailed_'+skin+'.png': detailed.cloth(palette, transmission) for skin, palette in SKINS.items()})
    for name, data in assets.items():
        path = OUT / name
        if args.check:
            if not path.exists() or data != path.read_bytes():
                raise SystemExit(f'Out of date: {path}')
        else:
            path.write_bytes(data)


if __name__ == '__main__':
    main()
