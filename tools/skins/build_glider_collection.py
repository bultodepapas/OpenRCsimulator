"""Five original SG-02B stock liveries. Paint in rest-space millimetres, bake to the shared UVs."""
import argparse
import json

import numpy as np
from PIL import Image

from build_glider_paint import DEST, GROUPS, MODEL, REGISTRY, check_model
from build_vehicle_paints import bake_scene, encode

SIZE = 4096
ROOT = "res://assets/vehicle-paints/glider-trainer/"
INK, IVORY, GOLD = (17, 24, 40), (255, 247, 214), (255, 185, 44)


def gradient(a, b, f):
    f = np.clip(f, 0, 1)[:, None]
    return (1-f)*np.asarray(a, np.float32) + f*np.asarray(b, np.float32)


def repeat(x, pitch):
    return abs((x + pitch*.5) % pitch - pitch*.5)


def digits(u, v, text, height):
    """Italic seven-bar racing numerals. Both axes are local to the viewing face."""
    y = v / height
    x = u / height - .18*y
    mask = np.zeros_like(x, bool)
    for i, digit in enumerate(text):
        dx = x - (i - .5*(len(text)-1))*.79
        if digit == "7":
            mask |= ((abs(y-.415) < .085) & (abs(dx) < .33)) | (
                (abs(y) < .44) & (abs(dx-.49*y-.034) < .097))
            continue
        for bar in {"2": "abdeg", "4": "bcfg"}[digit]:
            if bar in "adg":
                a, b = abs(dx), abs(y - {"a": .415, "d": -.415, "g": 0}[bar])
                mask |= (a < .31) & (b < .085) & (a+b < .34)
            else:
                a, b = abs(dx - (.25 if bar in "bc" else -.25)), abs(y - (.21 if bar in "bf" else -.21))
                mask |= (a < .085) & (b < .19) & (a+b < .235)
    return mask


def star(u, v):
    # One pair of outer/inner vertices repeated five times.
    angle = abs((np.arctan2(u, v) + np.pi/5) % (2*np.pi/5) - np.pi/5)
    return np.hypot(u, v)*np.cos(angle - 2*np.pi/5) < np.cos(2*np.pi/5)


class Surface:
    def __init__(self, part, points, normals):
        self.part = part
        self.x, self.y, self.z = x, y, z = (points*1000).T
        self.up = normals[:, 1] >= 0
        self.side = np.where(normals[:, 0] > 0, -1, 1).astype('f')
        self.s = abs(x)
        # Local span, chord fraction and perpendicular distance along the skin.
        if part == 'wing':
            self.u = self.s
            self.v = z - self.s/12
            self.t = self.v / (245-110*self.s/900)
        elif part == 'tail':
            self.u, self.v = self.s, z-685
            self.t = self.v / 155
        elif part == 'fin':
            self.u, self.v = y, z-635-.53*(y-25)
            self.t = self.v / (205-.53*(y-25))
        else:
            self.u, self.v = z+300, y+28
            self.t = .5 - (self.v-.041*np.maximum(z-120, 0))/78
        self.rgb = np.zeros_like(points)
        self.polish = np.full_like(x, 86)
        self.metal = np.zeros_like(x)
        self.height = np.zeros_like(x)

    def coat(self, mask, color, roughness=86, metal=0):
        self.rgb[mask] = color
        self.polish[mask] = roughness
        self.metal[mask] = metal

    def hardware(self):
        x, y, z = self.x, self.y, self.z
        if self.part == 'wing':
            # Fixed servo covers, drive shrouds and two screws under each wing.
            d = self.s-470
            fittings = (abs(d) < 16) & (y < 21) & (z > 108) & (z < 202)
            self.coat(fittings, (47, 53, 66), 105, 82)
            self.coat(fittings & (abs(d) < 4) & (z > 128), (162, 173, 184), 78, 169)
            self.coat(fittings & (abs(abs(d)-8) < 2) & (y < 13), IVORY)
        elif self.part == 'core':
            self.coat((abs(x) < 18) & (y < -73), (40, 43, 48), 138)
            for station in (35, 155):
                r = np.hypot(x, z-station)
                self.coat((r < 7) & (y > 19), INK)
                self.coat((r < 4.7) & (y > 19), (192, 201, 209), 69, 192)
                self.coat((r < 2) & (y > 19), INK)


def insignia(p, u, v, region):
    navy = (16, 41, 83)
    r = np.hypot(u, v)
    p.coat(region & ((r < 1.11) | ((abs(u) < 1.93) & (abs(v) < .42))), navy)
    bars = (abs(u) < 1.80) & (abs(v) < .30) & (r > 1.04)
    p.coat(region & (bars | star(u, v)), (252, 249, 232))


def red_tail(p):
    x, y, z, s = p.x, p.y, p.z, p.s
    red, yellow = (195, 23, 37), (255, 193, 21)
    # Panel widths and lap direction follow the main structure.
    a, b = p.u, p.v
    pitch, depth = {'wing': (104, 71), 'tail': (83, 65), 'fin': (80, 93), 'core': (59, 41)}[p.part]
    # Stagger the joints across the spar. One short bay alternates with a long one.
    course = np.floor((b-16)/depth)
    offset = a - (course % 2)*.19*pitch
    du = np.minimum(repeat(offset, 2*pitch), repeat(offset-.79*pitch, 2*pitch))
    dv = repeat(b-16, depth)
    tile = np.sin(45*np.floor((offset+.21*pitch)/(2*pitch))*2 + 17*course)
    brush = np.sin(b*2.12 + .6*np.sin(.08*a)) + .45*np.sin(b*3.95)
    p.rgb[:] = (199, 207, 213) + (tile*11 + brush*4)[:, None]
    p.metal[:] = 188
    p.polish[:] = 93 + tile*11 + brush*9
    if p.part == 'wing':
        p.coat((s > 731) & (s < 774), yellow)
        p.coat(s > 809, red)
        p.coat((s > 791) & (s < 801), INK)
        p.coat((s < 107) & (s > 59) & p.up & (p.t > .27), (61, 65, 66), 147)
        p.coat((s < 100) & (s > 66) & p.up & (p.t > .27) & (repeat(z+s, 19) < 3), (124, 125, 114))
        # Alternate insignia and squadron number, as on the P-51.
        badge = (x < 0) == p.up
        insignia(p, (s-538)/56, (113-z)/56, badge)
        p.coat(~badge & digits(s-530, 114-z, '24', 98), INK)
        p.coat(~p.up & (repeat(s-278, 66) < 16) & (s > 250) & (s < 370), INK)
        for station in (184, 370, 660):
            r = np.hypot(s-station, p.v-41)
            p.coat((r < 12) & (r > 10), (91, 94, 99), 122, 110)
            p.height[r < 11] -= .27
            p.coat((r < 7) & (abs(s-station) < 1.2), INK)
    elif p.part == 'core':
        p.coat((y > -10) & (z < 0), (73, 79, 51), 158)
        p.coat((z < -184) | (z > 550), red)
        checks = (z > -248) & (z < -188)
        angle = np.arctan2(x, y+28)
        p.coat(checks, IVORY)
        p.coat(checks & ((np.floor((z+248)/20) + np.floor(angle*6/np.pi)) % 2 == 0), (29, 60, 127))
        p.coat(digits((z+87)*p.side, y+35, '24', 40), INK)
        insignia(p, (z-87)/27, (y+32)/27, y < 0)
        p.coat((z > 279) & (z < 340) & (repeat(z-285, 24) < 6), INK)
    else:
        p.coat(slice(None), red, 100)
        if p.part == 'fin':
            p.coat(y > 178, yellow)
            p.coat((y > 160) & (y < 168), INK)
            p.coat(digits((z-747)*p.side, y-109, '24', 49), IVORY)
        else:
            p.coat((s > 88) & (s < 161) & (p.t > .73), IVORY)
            p.coat((s > 222) & (s < 239), yellow)
    # Countersunk rivets and a dark joint with a narrow raised lip.
    seam = np.minimum(du, dv)
    rivet = np.minimum(np.hypot(du-3, repeat(b, 9)), np.hypot(dv-3, repeat(a, 9)))
    contrast = np.where(p.metal > 0, 1, .31)
    p.rgb *= (1 + contrast * (-.42*(seam < .55) + .09*((seam >= .55) & (seam < 1.2))
                               - .35*(rivet < .89)))[:, None]
    p.height -= contrast * (.58*np.exp(-seam**2) + .59*np.exp(-rivet**2))


def fracture(p):
    # Avanti Fractura's palette, broken paint boundaries and 2/2 twill.
    u, v, t = p.u, p.v, p.t
    orange, violet = (255, 74, 18), (140, 92, 232)
    a, b = (u+v)/4.9, (u-v)/4.9
    warp = (np.floor(a)-np.floor(b)) % 4 < 2
    strand = np.where(warp, a, b)
    weave = np.sin(np.pi*(strand % 1))**.6
    light = weave*np.where(warp, 1, .42)
    fibres = np.cos(6*np.pi*strand)
    p.rgb[:] = gradient((17, 19, 28), (50, 54, 65), light+.075*fibres)
    p.height[:] = .19*light+.024*fibres
    p.polish[:] = 50+25*light+4*fibres
    # Scaled shards across the planform, with a separate wrap down the pod.
    q = u / {'wing': 900, 'tail': 280, 'fin': 205, 'core': 1085}[p.part]
    if p.part == 'core':
        t = t + .26*np.sin(8*q+.4)
    edge = np.interp(q, [0, .19, .34, .49, .60, .72, .75, 1],
                       [.82, .39, .62, .19, .65, .33, .66, .08])
    if p.part in ('tail', 'wing'):
        edge = np.where(p.up, edge, 1-edge)
    d = t-edge
    cut = np.floor((u+v*.81)/42) + np.floor((u-v*1.8)/47)*29
    facet = np.sin(cut*59.1)
    broken = d + .06*facet
    field = broken < -.055
    p.coat(field, violet, 122)
    p.rgb[field] = gradient((68, 29, 162), (179, 110, 255), .84-.70*t[field]+.22*facet[field])
    p.coat((facet < -.75) & field, (64, 29, 126), 106)
    p.coat((broken > -.02) & (broken < .102), orange, 36)
    p.coat((d > .143) & (d < .164), IVORY, 51)
    p.coat((d > .194) & (d < .24), violet, 74)
    p.coat((q > .895) & (q < .916), IVORY)
    p.coat(q > .93, orange, 38)
    if p.part == 'wing':
        # Ruby-orange speed blades and a race number on port.
        p.coat(~p.up & (q > .25) & (q < .40), orange, 36)
        p.coat((p.s > 658) & (p.s < 808) & (repeat(p.s+62*t, 28) < 6) & (t > .51), orange, 36)
        field = (p.x < 0) & p.up
        p.coat(field & (abs(p.s-272+43*t) < 107) & (t > .14) & (t < .75), (38, 26, 72))
        p.coat(field & digits(p.x+253, 119-p.z, '27', 100), IVORY, 58)
    elif p.part == 'fin':
        number_x, number_y = (p.z-749)*p.side, p.y-109
        plate = np.maximum(abs(number_x-.18*number_y)/43, abs(number_y)/33)
        p.coat(plate < 1.08, orange, 39)
        p.coat(plate < 1, (33, 18, 66), 106)
        p.coat(digits(number_x, number_y, '27', 47), IVORY, 58)
    elif p.part == 'core':
        p.coat(p.z < -235, orange, 36)
        p.coat((p.z < -214) & (p.z > -224), IVORY)
    p.height[p.polish < 45] = .04
    p.height[p.polish > 100] = .11


def tide(p):
    """Seigaiha fans, floating gold cloud ribbons and folded ivory birds."""
    u, v = p.u, p.v
    sky, ocean, red = (15, 53, 91), (3, 109, 124), (244, 50, 31)
    wing, body = p.part == 'wing', p.part == 'core'
    if body:
        v = 45-v+.035*u
    # Fit the entire outer ring (1.17 radii) ahead of the aileron and elevator
    # hinges. Shift the ventral bird outboard of the fairing and control horn.
    if wing:
        cent = np.where(p.up, 510, 613)
        radius = np.where(p.up, 56, 52)
        a, b = u-cent, v-np.where(p.up, 69, 64)
    elif p.part == 'tail':
        cent, radius = 146, 40
        a, b = u-cent, v-52
    elif body:
        cent, radius = 205, 30
        a, b = u-cent, v-51
    else:
        cent, radius = 109, 44
        a, b = (p.z-737)*p.side, 109-p.y
    below = ~p.up if wing or p.part == 'tail' else np.zeros_like(u, bool)
    p.rgb[:] = gradient(sky, ocean, p.t)
    p.rgb[below] = gradient((124, 17, 39), red, p.t[below])
    # Staggered rows. Each fan masks the row behind it.
    for offset in (0, 1):
        h = v % 40 + 20*offset
        r = np.hypot(repeat(u-32*offset, 64), 40-h)
        inside = (r < 35) & (h < 40)
        p.rgb[inside] = gradient((7, 35, 76), (8, 139, 151), r[inside]/35)
        p.coat(inside & (repeat(r, 6.65) < 1), (89, 207, 198))
        p.coat(inside & (r > 32), GOLD)
    r = np.hypot(a, b)/radius
    quiet = np.maximum(.36, .76-.38*np.exp(-((r-1.13)/.48)**2))
    p.rgb[:] = gradient(sky, p.rgb, quiet)
    p.coat(r < 1.17, INK)
    p.coat(r < 1.06, GOLD)
    p.coat(r < 1, red)
    p.rgb[r < 1] = gradient((255, 101, 35), (196, 14, 51), .5+.48*(b/radius)[r < 1])
    for du, dv, length in [(-1.66, -.6, 1.01), (1.42, .45, .86), (1.75, .62, .64), (-1.35, .79, .84)]:
        cloud = np.hypot(np.maximum(abs(a/radius-du)-length, 0), b/radius-dv)
        p.coat(cloud < .063, GOLD)
        p.coat(cloud < .026, IVORY)
    # Origami silhouette in the red disk.
    if wing:
        a = a * np.sign(p.x)
    w = abs(a/radius)
    h = b/radius
    fold = (w < .89) & (h > .10-.59*w) & (h < .46-.99*w)
    p.coat(fold, IVORY)
    p.coat(fold & (h > .33-.86*w), (255, 178, 49))
    p.coat((w < .11*(1-h)) & (h > -.21) & (h < .54), IVORY)
    if body:
        p.coat(p.z < -235, red)
        p.coat(abs(p.z+235) < 4, GOLD)
    else:
        tip = {'wing': 752, 'tail': 214, 'fin': 177}[p.part]
        stripe = u-tip+.23*v
        p.coat(stripe > 0, INK)
        p.coat(stripe > 12, red)
        p.coat((stripe > 23) & (stripe < 32), GOLD)
        p.coat(stripe > (102 if wing else 52), INK)
        p.coat(below & (u < cent*.57), red)
        p.coat(below & (abs(u-cent*.57) < 9), IVORY)


def monarch(p):
    """Wing cells taper into a dotted charcoal margin. The ventral face is turquoise."""
    u, t = p.u, p.t
    q = u / {'wing': 900, 'tail': 280, 'fin': 205, 'core': 1085}[p.part]
    body = p.part == 'core'
    dark = (24, 15, 30)
    if body:
        t = .5 + .48*np.sin(np.arctan2(p.x, p.y+28)*2)
    if p.part == 'fin':
        t = 1-t
    colour = gradient((255, 219, 48), (237, 52, 14), .63*q+.4*t+.12*np.sin(16*q))
    if p.part in ('wing', 'tail'):
        colour[~p.up] = gradient((142, 255, 172), (3, 142, 161), .82*q[~p.up]+.3*t[~p.up])
    p.rgb[:] = colour
    # Main vein, branching teardrop cells and short secondary veins.
    fork = .31+.17*np.sin(q*4.6)
    leaf = np.where(t < fork, t/np.maximum(fork, .01), (1-t)/(1-fork))
    station = q - .10*np.cos(3*t) + .10*leaf + .028*np.sin(6*t+q*8)
    count = {'wing': 8, 'tail': 4, 'fin': 3, 'core': 11}[p.part]
    phase = station*count
    vein = repeat(phase, 1)
    cell = np.hypot((vein-.5)*1.89, (leaf-.56)*1.20)
    p.rgb *= (.75+.25*np.clip((1-cell)*4, 0, 1))[:, None]
    p.coat((cell > .94) | (abs(t-fork) < .025) | ((vein < .04) & (leaf > .20)), dark)
    rim = .11 + .052*(.5+.5*np.cos(phase*2*np.pi))
    p.coat((t < rim) | (t > 1-rim) | (q > .875-.042*np.cos(t*13)), dark)
    p.coat((leaf < .35) & (abs(vein-.5) < .024), dark)
    p.coat((q < .10) & (t < .84), dark)
    # Two staggered rows of spots follow the tip and trailing edge.
    pitch = {'wing': 35, 'tail': 22, 'fin': 17, 'core': 23}[p.part]
    chord = {'wing': 183, 'tail': 155, 'fin': 146, 'core': 78}[p.part]
    for edge in (() if body else (.055, .94)):
        spot = np.hypot(repeat(u, pitch), (t-edge)*chord)
        p.coat(spot < pitch*.186, IVORY)
        p.coat((spot > pitch*.219) & (spot < pitch*.244), (183, 121, 39))
    if not body:
        row = repeat(t+.04, .143)
        p.coat(np.hypot((q-.946)*4.8, row) < .043, IVORY)
        p.coat(np.hypot((q-.904)*4, repeat(t, .143)) < .034, GOLD)
    else:
        # Place actual circles on the flanks instead of stretching chord-space dots.
        station = p.y + 23 - .046*np.maximum(p.z-120, 0)
        p.coat(abs(station) < 8, dark)
        p.coat(np.hypot(repeat(p.z, 19), station) < 3.8, IVORY)
        p.coat((p.z < -230) | (p.z > 408), dark)
        p.coat((p.z > 429) & (repeat(p.z, 42) < 5), GOLD)
        p.coat(p.z < -264, (255, 92, 10))


def alpenglow(p):
    """A continuous cut-paper mountain panorama with snow, stars and a striped sun."""
    u, t = p.u, p.t
    q = u / {'wing': 900, 'tail': 280, 'fin': 205, 'core': 1085}[p.part]
    if p.part == 'fin':
        t, q = 1-q, (p.z-650)/190
    elif p.part == 'core':
        t = t+.15
    elif p.part == 'wing':
        q = (p.x+900)/1800
    p.rgb[:] = gradient((40, 16, 106), (250, 53, 121), t*2.3)
    p.rgb[:] = gradient(p.rgb, (255, 156, 76), (t-.18)*3)
    if p.part == 'wing':
        count = 52
        r = np.hypot(p.x-425, p.z-109)
    else:
        count = 21
        r = np.hypot((q-.52)*225, (t-.36)*169)*1.8
    # Equally spaced sun cutouts, scattered constellations.
    stars = np.hypot(repeat(q*count, 1), (t-.18-.12*np.sin(np.floor(q*count+.5)*42))*4)
    p.coat(stars < .056, IVORY)
    p.coat((r < 72) & ((t < .32) | (repeat(t, .058) > .007)), (255, 230, 112))
    # Three irregular ridge lines with sunlit rock faces and serrated snow caps.
    for i, (shade, light) in enumerate([((91, 52, 154), (211, 100, 182)),
                                       ((26, 43, 112), (40, 111, 173)),
                                       ((10, 25, 60), (15, 70, 99))]):
        freq = 13 if p.part == 'wing' else 4
        k = q*freq + i*.39 + .2*np.sin(15*q+i*4)
        ridge = .28+i*.198+.45*repeat(k, 1)+.075*np.cos(7*k+i)+.04*np.sin(18*k)
        ridge += .027*repeat(18*k, 1)
        p.coat(t > ridge, shade)
        p.coat((t > ridge) & ((k+.22*(t-ridge)) % 1 < .46), light)
        if i < 2:
            snow = .47+i*.17-.19*repeat(k, 1)+.034*np.sin(34*k)
            p.coat((t > ridge) & (t < snow), IVORY if i == 0 else (119, 235, 242))
        # Topographic contours trace the slope, with intermittent wind-scoured snow.
        cut = t-ridge
        contours = repeat(cut+.015*np.sin(29*k+i), .052)
        p.rgb[(cut > .01) & (contours < .005)] *= 1.23
        p.rgb[(cut > .01) & (contours > .020)] *= .96
        if i < 2:
            p.coat((cut > 0) & (t > snow) & (t < snow+.068) &
                   (repeat(k+.26*t, .039) < .005), (211, 229, 241))
    p.coat((t > .895) & (t < .92), (0, 227, 225))
    p.coat((t > .943) & (t < .96), (244, 41, 112))
    if p.part in ('wing', 'tail'):
        span = abs(p.x)/(900 if p.part == 'wing' else 280)
        band = span-.08*t
        p.coat(band > .79, INK)
        p.coat(band > .817, (25, 241, 235))
        p.coat(band > .863, (255, 43, 104))
        p.coat(band > .91, (54, 17, 103))
        p.coat(~p.up & (band < .35), INK)
        p.coat(~p.up & (band < .35) & (repeat(band, .11) < .026), (22, 219, 220))
    elif p.part == 'core':
        p.coat(p.z < -220, (249, 34, 113))
        p.coat(abs(p.z+225) < 5, (0, 221, 223))
    elif p.part == 'fin':
        p.coat(p.y > 173, (247, 48, 111))
        p.coat(abs(p.y-179) < 4, (32, 226, 227))


DESIGNS = {
    "red_squadron": red_tail,
    "violet_fracture": fracture,
    "golden_tide": tide,
    "monarch": monarch,
    "alpenglow": alpenglow,
}


def geometry():
    check_model()
    for part, names in GROUPS.items():
        pos, normal, materials, mask = bake_scene(MODEL, ["Satin"], (SIZE, SIZE), mesh_nodes=names)
        assert mask.any(), part
        yield part, np.flatnonzero(mask), pos[mask].astype('f'), normal[mask].astype('f')
        del pos, normal, materials, mask


def padding(parts):
    """Nearest occupied texel for twelve pixels of bleed, shared by all six channels."""
    source = np.full((SIZE, SIZE), -1, np.int32)
    for _, indices, _, _ in parts:
        source.flat[indices] = indices
    empty = source < 0
    for _ in range(12):
        border = source < 0
        for axis in (0, 1):
            for step in (-1, 1):
                neighbor = np.roll(source, step, axis)
                fill = border & (neighbor >= 0)
                source[fill] = neighbor[fill]
                border[fill] = False
    dest = np.flatnonzero(empty & (source >= 0))
    return dest, source.flat[dest]


def maps(name, parts, bleed):
    design = DESIGNS[name]
    atlas = np.zeros((SIZE*SIZE, 6), np.uint8)
    atlas[:, 3:5] = (86, 128)
    for part, indices, pos, normals in parts:
        for start in range(0, len(indices), 256000):
            chunk = slice(start, start+256000)
            p = Surface(part, pos[chunk], normals[chunk])
            design(p)
            p.hardware()
            atlas[indices[chunk]] = np.clip(np.column_stack(
                (p.rgb, p.polish, 128+100*p.height, p.metal)), 0, 255)
    dst, src = bleed
    atlas[dst] = atlas[src]
    atlas = atlas.reshape(SIZE, SIZE, 6)
    compact = (SIZE//2, SIZE//2)
    colour = Image.fromarray(atlas[:, :, :3])
    yield name+"_high.jpg", colour
    yield name+".jpg", colour.resize(compact, Image.Resampling.LANCZOS)
    if design in (red_tail, fracture):
        yield name+"_roughness.png", Image.fromarray(atlas[:, :, 3]).resize(compact, Image.Resampling.BOX)
        height = Image.fromarray(atlas[:, :, 4]).resize(compact, Image.Resampling.BOX)
        dy, dx = np.gradient(np.asarray(height, np.float32)/100)
        normal = np.stack((-dx, dy, np.ones_like(dx)), axis=-1)
        normal /= np.linalg.norm(normal, axis=2, keepdims=True)
        yield name+"_normal.png", Image.fromarray(np.rint(127.5*(1+normal)).astype(np.uint8))
    if design == red_tail:
        yield name+"_metal.png", Image.fromarray(atlas[:, :, 5]).resize(compact, Image.Resampling.BOX)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--only', choices=DESIGNS)
    args = parser.parse_args()
    parts = list(geometry())
    bleed = padding(parts)
    text = REGISTRY.read_text(encoding='utf-8')
    registry = json.loads(text)
    for name in DESIGNS:
        if args.only and args.only != name:
            continue
        for filename, image in maps(name, parts, bleed):
            path = DEST / filename
            data = encode(image, path.suffix)
            if args.check:
                if path.read_bytes() != data:
                    raise SystemExit("Stale atlas " + filename)
            else:
                path.write_bytes(data)
            if filename.endswith('_roughness.png'):
                value = float(np.asarray(image).mean()/255)
                key = ROOT+filename
                old = registry["detail_map_means"][key]
                if value != old:
                    entry = f'"{key}": {old}'
                    if args.check or text.count(entry) != 1:
                        raise SystemExit("Stale roughness mean " + filename)
                    text = text.replace(entry, f'"{key}": {value}')
        print(name, "checked" if args.check else "baked", flush=True)
    if not args.check:
        REGISTRY.write_text(text, encoding='utf-8')


if __name__ == "__main__":
    main()
