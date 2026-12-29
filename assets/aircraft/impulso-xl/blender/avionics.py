"""Removable 6S pack, receiver and wire harness. Dimensions in assembly mm.

The XL iPAs configuration permits a single 2600 mAh 6S pack. The pack
installation, label graphics, radio and connectors are visual design choices.
"""

from math import cos, sin, tau

POWER = ("airplane", "Power")
RADIO = ("airplane", "Avionics")


def artwork(Sheet, dest):
    """One original print sheet for the battery and receiver labels."""
    ink, white, cyan = "#071633", "#fffaf0", "#00d1d7"
    red, gold = "#fa2636", "#ffb528"
    s = Sheet(680, 500, ink, 2)
    s.path("#133576", (0, 0), (446, 0), (177, 340), (0, 340))
    s.path(red, (0, 64), (352, 64), (231, 246), (0, 246))
    s.path(cyan, (0, 52), (391, 52), (336, 130), (359, 64), (0, 64))
    s.path(white, (269, 227), (380, 81), (347, 164), (461, 164), (448, 182), (310, 182))
    s.label(156, 146, 158, "6S", white, 3)
    s.label(510, 116, 78, "2600", white)
    s.label(551, 171, 24, "m A h", cyan, italic=False)
    s.label(117, 29, 27, "O P E N R C", white)
    s.label(480, 29, 21, "X L   /   P O W E R   S E R I E S", white, italic=False)
    s.label(478, 226, 32, "22.2 V   •   57.72 Wh", white, italic=False)
    s.path(ink, (0, 251), (680, 251), (680, 340), (0, 340))
    s.path(gold, (22, 318), (54, 262), (86, 318))
    s.label(54, 295, 35, "!", ink, italic=False)
    s.label(260, 278, 20, "LITHIUM POLYMER   /   6S1P", white, italic=False)
    s.label(260, 308, 16, "BALANCE CHARGE   •   25.2 V MAX", gold, italic=False)
    for i in range(6):
        x = 460 + 32 * i
        s.path(cyan, (x, 311), (x + 12, 275), (x + 35, 275), (x + 23, 311))
    s.path(cyan, (0, 350), (102, 350), (38, 500), (0, 500))
    s.label(132, 403, 60, "RX7", white, 3)
    s.label(118, 467, 21, "2.4 GHz  •  HV", white, 1, False)
    s.save(dest, "equipment")


def _rail(points):
    """Round the wire bends without overshooting the control polygon."""
    out = [points[0]]
    for a, b, c in zip(points, points[1:], points[2:]):
        for t in (0, .25, .5, .75, 1):
            out.append(tuple(y + .34 * ((1 - t)**2 * (x - y) + t*t * (z - y))
                             for x, y, z in zip(a, b, c)))
    out.append(points[-1])
    return out


def _strap(g, name, y, center, width, height, depth, mat, group):
    """A continuous thin band around both pack and support, or receiver."""
    def ring(d, offset):
        return [(x, y + offset, z) for x, z in g.rounded(
            0, center, width + 2*d, height + 2*d, 3 + d)]
    outer = .85 if group == POWER else .55
    section = [ring(d, s * depth / 2) for d, s in
               ((0, -1), (outer, -1), (outer, 1), (0, 1))]
    g.loft(name, section[::-1], mat, *group, smooth=True, loop=True)
    for sign in (-1, 1):
        x = width / 2
        z = center + height / 2 + outer
        g.box(name + " • piping", (0, y + sign * (depth / 2 - .8), z),
              (width - 5.5, .45, .15), "red", *group)
        # Moulded catches on the exposed return, flush with the band.
        g.box(name + " • catch", (sign * (x + outer), y, center),
              (1.4, depth + 1, 5), "black", *group, bevel=.45)
        g.rod(name + " • catch pin", (sign * (x + outer), y - depth / 2 - 1, center),
              (sign * (x + outer), y + depth / 2 + 1, center), .85, "alloy", *group)


def _pack(g):
    g.box("Pack • foam bed", (0, 370, 16.45), (42, 126, 1.2), "rubber", *POWER, bevel=.3)
    for i in range(6):
        g.box(f"6S • foil pouch {i + 1}", (0, 370, 21.5 + i*7), (42.2, 130, 6.95),
              "alloy", *POWER, bevel=.8)

    def wrap(station, extent):
        return [(x, station, z) for x, z in g.rounded(0, 39, extent, extent, 3.6)]
    jacket = [wrap(y, width) for y, width in ((305, 44), (435, 44), (435, 43), (305, 43))]
    g.loft("Pack • shrink sleeve", jacket[::-1], "teal", *POWER, smooth=True, loop=True)
    for y in (304, 436):
        g.box("Pack • reinforced end", (0, y, 39), (43.5, 3, 43.5),
              "black", *POWER, bevel=1.2)
        for x in (-17, 17):
            g.box("Pack • seam", (x, y, 39), (1.3, 3.4, 36), "rubber", *POWER, bevel=.5)
    for y in (326, 414):
        _strap(g, f"Pack tie {y}", y, 37.45, 51, 46.9, 15, "rubber", POWER)
    label = g.box("Battery • rating plate", (0, 370, 61.01), (34, 68, .12),
                  "equipment", *POWER)
    g.film(label, lambda x, y, z: ((y - 336) / 68, (160 + 10*(17 + x)) / 500))


def _power_leads(g):
    """Mated keyed plug, shrouds, heat shrink and two independent circuits."""
    # Section across the yellow plug, with the polarising bevels on one side.
    section = [(-7.8, -4.8), (4.6, -4.8), (7.8, -1.6), (7.8, 1.6),
               (4.6, 4.8), (-7.8, 4.8)]

    def connector(name, y0, y1, scale, mat):
        ends = [[(-43 + x * scale, y, 45 + z * scale) for x, z in section] for y in (y0, y1)]
        g.loft(name, ends[::-1], mat, *POWER, bevel=.36)

    connector("XT60 • battery", 327, 341, 1, "amber")
    connector("XT60 • ESC", 341, 355, 1, "amber")
    connector("XT60 • waist", 340.6, 341.4, 1.04, "black")
    for y in (327, 352):
        connector("XT60 • grip", y, y+3, 1.1, "orange")
        for dy in (0, 3, 6):
            station = 331 + dy if y == 327 else 345 + dy
            g.box("XT60 • grip rib", (-44, station, 49.8),
                  (10, 1.1, .6), "amber", *POWER, bevel=.27)
    for s, mat in ((-1, "red"), (1, "black")):
        x = -43 - 3.5 * s
        # The plug doubles back alongside the pack. Its two poles reverse
        # their lateral order as the leads go around the bend.
        g.wire("Pack lead " + mat, _rail([
            (s*6, 304, 44), (s*6, 284 - 6*s, 44), (-10 + 5*s, 273 - 5*s, 44),
            (-32, 273 - 5*s, 44), (x, 282 - 4*s, 44), (x, 308, 45), (x, 328, 45)
        ]), 2.1, mat, *POWER, n=12)
        g.wire("ESC feed " + mat, _rail([
            (s*6, 251, -26), (s*6, 261 + 3*s, -26), (s*6, 261 + 3*s, 7),
            (-9, 261 + 3*s, 25 + 3*s), (x, 279, 25 + 3*s),
            (x, 366, 25 + 3*s), (x, 390, 25 + 3*s), (x, 393, 44),
            (x, 376, 45), (x, 354, 45)
        ]), 2.1, mat, *POWER, n=12)
        g.rod("Cable gland " + mat, (s*6, 298, 44), (s*6, 303, 44), 3.7, "rubber", *POWER)
        for y, direction in ((327, -1), (355, 1)):
            g.rod("XT60 • contact", (x, y - direction, 45), (x, y + direction*4, 45),
                  2.5, "gold", *POWER, n=16)
            g.rod("XT60 • boot", (x, y + direction*2, 45), (x, y + direction*11, 45),
                  2.85, "rubber", *POWER, n=16)

    # Seven-way balance connector, retained in an insulated side clip.
    g.box("Balance plug", (40, 353, 34), (19.5, 10, 5.5), "ivory", *POWER, bevel=.55)
    g.box("Balance latch", (40, 353, 37), (9, 7, 1.4), "ivory", *POWER, bevel=.28)
    g.box("Balance tab", (40, 354, 37.9), (10, 1.1, .8), "ivory", *POWER, bevel=.2)
    g.box("Plug keeper", (29, 353, 32), (15, 6, 4), "teal", *POWER, bevel=.4)
    for i in range(7):
        dx = (i - 3) * 2.5
        mat = "red" if i == 0 else "black"
        g.wire(f"Cell tap {i}", _rail([
            (7 - dx*.7, 303, 31), (7 - dx*.7, 290 - dx*.7, 31),
            (21, 282 - dx, 32), (40 + dx, 286 - dx, 33),
            (40 + dx, 322, 34), (40 + dx, 349, 34)
        ]), .59, mat, *POWER)
        g.box("Balance cavity", (40 + dx, 358, 34), (1.95, .3, 2.4), "black", *POWER)
        g.box("Balance contact", (40 + dx, 358.15, 34), (1, .15, 1.1), "gold", *POWER)


def _receiver(g):
    """Foam-mounted seven-channel receiver and two independent antenna tails."""
    g.box("RX • damping pad", (0, 545, 11.1), (27, 44, 2.4), "rubber", *RADIO, bevel=.6)
    g.box("RX • lower case", (0, 545, 15.1), (28, 46, 6.1), "black", *RADIO, bevel=1.8)
    g.box("RX • gasket", (0, 545, 18.25), (27.5, 45.5, .8), "teal", *RADIO, bevel=.35)
    g.box("RX • lid", (0, 551, 21.2), (28, 34, 5.5), "navy", *RADIO, bevel=1.2)
    g.box("RX • socket rail", (0, 528.7, 19.25), (20, 9.3, 2.2), "rubber", *RADIO, bevel=.4)
    label = g.box("RX • data plate", (0, 546.5, 23.98), (24, 15, .12), "equipment", *RADIO)
    g.film(label, lambda x, y, z: ((12 - x) / 68, (y - 539) / 50))
    _strap(g, "RX tie", 559, 15.5, 38, 17, 6, "rubber", RADIO)
    for x in (-11.8, 11.8):
        for y in (526, 531):
            g.rod("RX • screw", (x, y, 18.5), (x, y, 19.1), 1.1, "steel", *RADIO)
            g.rod("RX • socket", (x, y, 19), (x, y, 19.2), .56, "black", *RADIO, n=6)
    g.rod("RX • bind", (-9, 536.6, 23.8), (-9, 536.6, 24.7), 1.3, "black", *RADIO)
    for x, mat in ((6, "amber"), (10, "led")):
        g.box("RX • bezel", (x, 536.6, 23.9), (3.5, 1.9, .8), "black", *RADIO, bevel=.35)
        g.box("RX • status", (x, 536.6, 24.25), (2.7, 1.2, .5), mat, *RADIO, bevel=.2)

    for i in range(-3, 4):
        x = 2.54 * i
        for row in (-1, 0, 1):
            g.box("RX • header pin", (x, 528.7 + 2.54 * row, 23.1), (.64, .64, 5.8),
                  "gold", *RADIO, bevel=.08)
        if abs(i) < 3:
            g.box(f"CH{i+4} • servo plug", (x, 528.7, 25), (2.47, 7.55, 9.4),
                  "black", *RADIO, bevel=.24)
            g.box(f"CH{i+4} • key", (x, 532.5, 24), (1.9, .55, 4),
                  "teal" if i else "red", *RADIO, bevel=.18)
    for s in (-1, 1):
        g.rod("RX • antenna gland", (s*8, 567, 19), (s*8, 573, 19), 1.3, "rubber", *RADIO)
        g.wire("Diversity coax", _rail([(s*8, 572, 19), (s*8, 582, 19), (s*13, 589, 18),
                                        (s*24, 600, 17)]), .6, "black", *RADIO)
        g.rod("Diversity whip", (s*24, 600, 17), (s*46, 622, 15), .49, "ivory", *RADIO)
        g.rod("Whip sleeve", (s*22, 598, 17.2), (s*26, 602, 16.8), .85, "red", *RADIO)


def _servo_lead(g, name, channel, route):
    """Transport the wire bundle along the route, preserving a 39 mm lay."""
    x = channel * 2.54
    keypoints = _rail([(x, 528.7, 29.3), (x, 528.7, 36), *route])
    path = [g.Vector(keypoints[0])]
    for end in keypoints[1:]:
        a, b = path[-1], g.Vector(end)
        count = 1 + int((b - a).length / 3.5)
        path.extend(a.lerp(b, j / count) for j in range(1, count+1))
    offset = g.Vector((0, 1, 0))
    distance = 0
    wires = [[], [], []]
    for i, p in enumerate(path):
        if i:
            distance += (p - path[i-1]).length
        tangent = (path[min(i+1, len(path)-1)] - path[max(0, i-1)]).normalized()
        side = tangent.cross(offset).normalized()
        offset = side.cross(tangent).normalized()
        for j, wire in enumerate(wires):
            angle = 5*tau/12 + tau*(j/3 + max(0, distance - 8)/39)
            twist = .71 * (cos(angle) * offset + sin(angle) * side)
            terminal = g.Vector((0, (j - 1) * 2.54, 0))
            wire.append(p + terminal.lerp(twist, min(1, distance / 5)))
    for wire, mat in zip(wires, ("black", "red", "orange")):
        g.wire(name + " • " + mat, wire, .52, mat, *RADIO, n=7)


def _harness(g):
    for s in (-1, 1):
        wing = "L" if s < 0 else "R"
        _servo_lead(g, f"Aileron {wing}", 2*s, [
            (s*14, 520, 39), (s*35, 504, 33), (s*57, 501, 22),
            (s*70, 491, 15), (s*74, 480, -3), (s*82, 480, -3)])
        tail = [(s*12, 532, 43), (s*34, 549, 30), (s*42, 580, 22),
                (s*47, 625, 17), (s*48, 715, 3), (s*43, 804, -3),
                (s*39, 889, 1), (s*34, 990, 0), (s*35, 1020, 0)]
        if s > 0:
            tail.extend([(20, 1060, 0), (15, 1120, 0)])
        _servo_lead(g, "Elevator" if s < 0 else "Rudder", s, tail)
    _servo_lead(g, "Throttle", 0, [
        (1, 511, 47), (10, 490, 42), (48, 478, 37), (56, 451, 27),
        (57, 371, 23), (55, 303, 20), (43, 264, 19), (18, 263, 12),
        (14, 263, -20), (12, 261, -26), (12, 251, -26)])


def build(g):
    _pack(g)
    _power_leads(g)
    _receiver(g)
    _harness(g)
