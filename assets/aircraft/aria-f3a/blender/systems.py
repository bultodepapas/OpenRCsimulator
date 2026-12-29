"""Aria equipment bay, neutral controls. Dimensions are millimetres.

Reference envelopes for these original parts, in length x width x height order
    Gens ace 5S1P pack 131 x 45 x 43 https://gensace.de/products/gea50005s30
    SPIN 99 Opto 65 x 55 x 17 https://shop.jetiusa.com/Jeti-Spin-Pro-99-Opto-Brushless-ESC-with-Telemetry-p/jetispin-99o.htm
    Receiver 47.3 x 24.9 x 14.3 https://futabausa.com/wp-content/uploads/2018/09/R7008SB.pdf
    Rudder servo 40 x 20 x 36.8 https://futabausa.com/wp-content/uploads/2018/09/BLS175SV.pdf
All other sizes, placement, detailing and routing are design estimates.
"""

from math import cos, dist, hypot, sin, tau

import bpy
from studio import box, cable, cut, group, label, loft, mesh, paint, pivot, reach, ring, tube, xyz


def _legend(text, xyz, size, mat='white', lengthwise=False, parent=None):
    right, up = ((0, -1, 0), (-1, 0, 0)) if lengthwise else ((1, 0, 0), (0, -1, 0))
    label('Equipment marking ' + text, text, xyz, right, up, size, mat, parent)


def _fastener(x, s, z):
    tube('Flange washer', (x, s, z - .2), (x, s, z + .35), 2.65, 'steel', 16)
    tube('Socket cap', (x, s, z + .25), (x, s, z + 1.65), 1.92, 'alloy', 16, .15)
    tube('Hex socket', (x, s, z + 1.6), (x, s, z + 1.7), 1.03, 'ink', 6)


def _lead(name, points, r, mat, parent=None):
    """Round polyline bends without changing the terminations or long straight runs."""
    path = [points[0]]
    for a, b, c in zip(points, points[1:], points[2:]):
        def tangent(p):
            f = min(.43, max(5, 6 * r) / dist(p, b))
            return [y + (x - y) * f for x, y in zip(p, b)]

        for t in (0, .25, .5, .75, 1):
            path.append(tuple((1-t)**2 * x + 2*t*(1-t) * y + t*t * z
                              for x, y, z in zip(tangent(a), b, tangent(c))))
    path.append(points[-1])
    cable(name, path, r, mat, parent)


def _tray():
    group('40 Equipment rails and removable pack sled')
    for side in (-1, 1):
        x = side * 51
        tube('Carbon equipment bearer', (x, 309, -31), (x, 1011, -31), 3.5, 'carbon')
        # Stand the sled off the round bearer. The two strap returns pass
        # under the sled, in the 4.5 mm gap above the fixed carbon tubes.
        box('Pack sled longeron', (x, 608, -21), (10, 174, 4), 'carbon', .65)
        for s in (531, 685):
            tube('Sled mounting boss', (x, s, -30), (x, s, -22.7), 4.5, 'graphite', 20, .36)
            _fastener(x, s, -19)
        for s in (540, 676):
            box('Forward and rear pack stops', (side*24, s, -16), (36, 4, 7), 'rubber', .65)
    box('Centre keel', (0, 608, -21), (12, 174, 4), 'carbon', .5)
    for side in (-1, 1):
        for s in (539, 568, 608, 648, 677):
            width = 18 if s in (568, 648) else 12
            box('Sled crosspiece', (side*26, s, -21), (40.6, width, 4), 'birch', .5)
            box('Non-slip pad', (side*26, s, -18.25), (38, width-1, 1.65), 'rubber', .5)


def _strap(s):
    edge = [(43.5, 26.15), (45.2, 25.82), (46.6, 24.7), (47.3, 23.1),
            (56.85, -18.9), (56.9, -22.4), (56.45, -23.45), (55.3, -23.85),
            (52, -23.85)]
    contour = edge + [(-x, z) for x, z in reversed(edge)]
    verts, faces = [], []
    for i, (x, z) in enumerate(contour):
        x0, z0 = contour[i - 1]
        x1, z1 = contour[(i + 1) % len(contour)]
        f = .72 / hypot(z0-z1, x1-x0)
        for a, b in ((1, -1), (1, 1), (-1, 1), (-1, -1)):
            verts.append((x + a*f*(z0-z1), s + b*7.5, z + a*f*(x1-x0)))
        j = 4*i
        k = 4*((i + 1) % len(contour))
        faces.extend((j+h, j+(h+1)%4, k+(h+1)%4, k+h) for h in range(4))
    mesh('Hook and loop webbing', verts, faces, 'rubber', bevel=.16)
    for side in (-1, 1):
        box('Webbing selvedge', (0, s + side*6, 26.9), (87, .65, .25), 'graphite', .1)
    box('Hook return', (-18, s, 27.55), (47, 14.5, 1.5), 'ink', .65)
    for x in (-42, -38):
        box('Moulded buckle bar', (x, s, 27.9), (2.2, 18, 2.35), 'graphite', .9)
    for y in (-8, 8):
        box('Moulded buckle stile', (-40, s+y, 27.9), (5.7, 2, 2.35), 'graphite', .8)
    box('Finger tab', (5, s, 28.3), (7, 15, .95), 'red', .4)
    _legend('A R I A', (-18, s, 28.32), 6.5)


def _drive(curve, owner, channel, expression):
    driver = curve.driver
    var = driver.variables.new()
    var.name = 'a'
    var.type = 'SINGLE_PROP'
    var.targets[0].id = owner
    var.targets[0].data_path = channel
    driver.expression = expression
    assert driver.is_simple_expression


def _power_lead(pack, x, mat):
    # Unplug by 8 mm. Shifting the U bend by half the stroke keeps the
    # sum of both straight legs constant. The battery ends stay put.
    path = [(x, 535, 54), (x, 535, 66)]
    for i in range(13):
        t = tau*i/24
        path.append((x, 543-8*cos(t), 69+8*sin(t)))
    path += [(x, 551, 66), (x, 551, 24)]
    lead = cable('Silicone pack lead', path, 2.65, mat, pack)
    lead.shape_key_add(name='Seated')
    release = lead.shape_key_add(name='Disconnected')
    count, rem = divmod(len(release.data), len(path))
    assert not rem
    for i, vert in enumerate(release.data):
        section = i // count
        if section < len(path) - 1:
            vert.co.z += .008 if section == 0 else .004
    _drive(release.driver_add('value'), pack, '["unplug_mm"]', 'a/8')


def _pack(side):
    x = side * 24
    pack = pivot('pack_' + ('left' if side < 0 else 'right'), (x, 608, 4))
    box('5S pouch stack in shrink film', (x, 608, 4), (45, 131, 43), 'shrink', 3, pack)
    for s in (549, 667):
        box('End reinforcement', (x, s, 4), (45.45, 9, 43.5), 'navy', 2.5, pack)
    box('Pack rating panel', (x, 608, 25.53), (39, 51, .21), 'navy', .1, pack)
    box('Pack chemistry band', (x, 590, 25.7), (38, 11, .23), 'gold', .1, pack)
    _legend('5S   /   30C', (x, 590, 25.83), 5, 'ink', parent=pack)
    _legend('5000', (x, 605, 25.65), 12, parent=pack)
    _legend('mAh   18.5 V', (x, 616, 25.65), 4.5, parent=pack)
    _legend('LiPo   92.5 Wh', (x, 626, 25.65), 3.4, 'cream', parent=pack)

    # Pull the keyed connector clear of both contacts before lifting
    # the cells. The strap on the moving half stands clear of the cables.
    cx = side * 18
    pack['unplug_mm'] = 0.
    pack.id_properties_ui('unplug_mm').update(min=0., max=8., description='Lift the plug before removing the pack')
    plug = pivot(pack.name + '_plug', (cx, 535, 47), pack)
    _drive(plug.driver_add('location', 2), pack, '["unplug_mm"]', '.043+a*.001')
    box('Socket pedestal', (side*5, 532, 4), (5, 11, 46.5), 'graphite', 1)
    box('Socket keeper', (side*6.8, 535, 28.1), (3.8, 11, 5), 'navy', .6)
    for z, height, part in ((30.8, 15.6, None), (47, 16, plug)):
        housing = box('Keyed two-pole connector', (cx, 535, z), (21.5, 11.5, height),
                      'connector', 1.8, part)
        if part is plug:
            upper_housing = housing
        box('Connector grip', (cx, 535, z), (22.4, 12.5, 3), 'connector', 1, part)
        box('Connector key', (cx+8, 529.45, z), (2.4, 1.2, 14), 'gold', .4, part)
    box('Mating seam', (cx, 535, 38.7), (21, 11.1, .5), 'ink', .2)
    _lead('Connector pull loop', [(cx-11, 535, 47), (cx-11, 535, 75), (cx-11, 546, 103),
                                  (cx+11, 546, 103), (cx+11, 535, 75), (cx+11, 535, 47)],
          1.25, 'ruby', plug)
    for offset, mat, mark in ((-5, 'positive', '+'), (5, 'rubber', '-')):
        pin = cx + offset
        cut(upper_housing, tube('Pole recess', (pin, 535, 37), (pin, 535, 45), 2.45, 'ink', 24))
        tube('Power contact', (pin, 535, 38), (pin, 535, 43.5), 2.12, 'gold', 24, .32)
        # Recess the live cups into the removable half. The spring face
        # has 0.02 mm of seating compression and releases axially.
        cup = [(43.48, 2.22), (39.8, 2.22), (39.45, 2.34), (39.45, 2.51),
               (44.7, 2.51), (44.85, 2.35), (45.3, 2.35)]
        loft('Power socket liner', [[(pin+r*cos(tau*i/24), 535+r*sin(tau*i/24), h)
              for i in range(24)] for h, r in cup], 'gold', plug)
        _power_lead(pack, pin, mat)
        for z, part in ((17, None), (52, plug)):
            tube('Insulated barrel', (pin, 535, z), (pin, 535, z+9), 3.95,
                 'graphite', 16, .5, part)
        label('Polarity ' + mark, mark, (pin, 540.81, 43), (1, 0, 0),
              (0, 0, 1), 3.6, 'ink', plug)

    # Each six-way balance plug parks on its own removable pack.
    bx = side * 37
    box('Balance plug dock', (bx, 549, 26.6), (18.5, 9, 2.3), 'graphite', .65, pack)
    box('Balance connector', (bx, 549, 30.5), (17, 8, 6), 'white', .45, pack)
    box('Latch', (bx, 548, 33.85), (8, 3, 1), 'cream', .25, pack)
    for i in range(6):
        u = bx + (i - 2.5)*2.5
        _lead('Balance tap', [(u, 546, 30.5), (u, 537, 30.5), (u, 537, 17),
                              (u, 546, 17)], .56, 'positive' if i == 5 else 'rubber', pack)
        box('Crimp opening', (u, 553, 30.5), (1.6, .4, 2), 'graphite', .18, pack)


def _controller():
    group('42 Opto controller and three phase loom')
    box('ESC bridge', (0, 394, -26), (108, 72, 4), 'birch', .8)
    box('Thermal isolation', (0, 394, -23), (54, 64, 2.2), 'rubber', .85)
    box('Controller stack', (0, 394, -17), (55, 65, 10), 'ink', 1.6)
    box('Anodised spreader', (0, 394, -11), (53, 62, 2.2), 'graphite', .45)
    box('Sink spine', (0, 394, -7.5), (13, 61, 5), 'navy', .8)
    _legend('99A   HV   /   OPTO', (0, 394, -4.98), 5.1, 'white', True)
    for side in (-1, 1):
        for i in range(6):
            box('Cooling vane', (side*(8.6 + i*3.3), 394, -7.6), (1.36, 60, 5.1), 'alloy', .48)
        for s in (368, 420):
            box('ESC mounting lug', (side*30, s, -21), (10, 9, 6), 'graphite', 1)
            _fastener(side*31, s, -18)
        for x in (side*7, side*20):
            tube('DC link capacitor', (x, 425, -16), (x, 444, -16), 5.9, 'ink', 24, .55)
            tube('Capacitor end cap', (x, 443, -16), (x, 444.5, -16), 5.15, 'alloy', 24)
            tube('Capacitor band', (x, 440, -16), (x, 441.5, -16), 6, 'graphite', 24)
        # At the aft corners, solder boots project past the capacitors.
        box('ESC input terminal', (side*29.5, 425.75, -14), (6.6, 5.5, 7), 'graphite', .75)
        tube('ESC input boot', (side*30, 425, -14), (side*30, 435, -14),
             3.6, 'positive' if side < 0 else 'rubber', 20, .6)
        _lead('DC input', [(30*side, 431, -14), (30*side, 447, -14),
                           (23*side, 468, 1), (23*side, 535, 1), (23*side, 535, 24)],
              2.65, 'positive' if side < 0 else 'rubber')
    _lead('Series jumper', [(-13, 535, 24), (-13, 535, 2), (-13, 506, 2),
                             (13, 506, 2), (13, 535, 2), (13, 535, 24)], 2.65, 'rubber')
    for i, colour in zip((-1, 0, 1), ('positive', 'connector', 'shrink')):
        x = 11*i
        _lead('Motor phase', [(6*i, 301, -20), (x, 325, -20), (x, 350, -20),
                              (17*i, 364, -17)], 2.55, 'rubber')
        tube('Bullet connector sleeve', (x, 327, -20), (x, 347, -20), 3.95, 'ink', 20, .5)
        tube('Phase index', (x, 337, -20), (x, 340, -20), 4.1, colour, 20, .35)


def _receiver():
    group('43 Radio deck and isolated supply')
    box('Radio tray', (0, 798, -26), (108, 100, 4), 'birch', 1)
    for x in (-50, 50):
        for s in (753, 843):
            _fastener(x, s, -24)
    box('Receiver foam', (0, 790, -22.5), (24, 47, 3.2), 'rubber', .75)
    box('Receiver case', (0, 790, -13.85), (24.9, 47.3, 14.3), 'ink', 1.3)
    box('Radio faceplate', (0, 792, -6.65), (22, 22, .4), 'navy', .18)
    _legend('RX  8', (0, 789, -6.43), 5.5)
    _legend('2.4 GHz', (0, 797, -6.43), 3.6, 'gold')
    tube('Link lamp', (-7, 807, -7), (-7, 807, -6), 1.3, 'link', 16, .2)
    tube('Bind switch', (7, 807, -7), (7, 807, -6), 1.85, 'graphite', 16, .2)
    box('Channel index strip', (0, 764, -23.9), (24, 3.2, .36), 'navy', .1)
    for i in range(9):
        x = (i-4)*2.54
        _legend(str(i+1) if i < 8 else 'B', (x, 764, -23.7), 1.8)
        box('Radio plug ' + str(i+1), (x, 773, -2.5), (2.45, 8, 9),
            'graphite' if i < 8 else 'positive', .24)
        box('Key rib', (x, 769, -3), (1.4, 1, 7.6), 'ink', .15)

    # Keep the two 30 mm active elements perpendicular and above the carbon bearers.
    _lead('Antenna A coax', [(-8, 812, -14), (-11, 822, -14),
                             (-45, 837, -2), (-45, 837, 12.4)], .68, 'rubber')
    _lead('Antenna B coax', [(8, 812, -14), (10, 821, -14),
                             (44, 832, 4), (44, 855.4, 4)], .68, 'rubber')
    for side, start, end in ((-1, (-45, 837, 12), (-45, 837, 42)),
                             (1, (44, 855, 4), (44, 885, 4))):
        tube('Whip radiator', start, end, .52, 'cream', 12)
        # Clip around the straight coax, beside the post and below the radiator.
        x, s = start[0], 837 if side < 0 else 839
        post = x + side*2.8
        axis = (0, 0, 1) if side < 0 else (0, 1, 0)
        tube('Aerial stand', (post, s, -25), (post, s, 6), 1.55, 'cream', 16)
        ring('Aerial clip', (x, s, 4), axis, 1.4, .57, 'rubber')

    # The opto ESC needs a separate receiver supply. Its switch sits across the tray.
    box('Receiver pack cushion', (33, 792, -22.5), (24, 62, 3.2), 'rubber', .8)
    box('Two cell radio supply', (33, 792, -12.5), (24, 62, 17), 'shrink', 1.9)
    for s in (770, 814):
        box('Pack fixing tape', (33, s, -13.9), (25, 7, 20.5), 'navy', 1.8)
    _legend('2S  6.6V', (33, 792, -3.98), 5.5, 'white', True)
    box('Switch module', (-32, 792, -16.5), (21, 39, 15.2), 'graphite', 1.5)
    box('Recessed power switch', (-32, 792, -8.9), (11, 21, 1.6), 'ink', .7)
    box('Switch slide', (-32, 788, -7), (8, 10, 4.4), 'positive', 1)
    for s in (785, 788, 791):
        box('Thumb grip', (-32, s, -4.7), (7, 1, 1), 'red', .35)
    _legend('ON', (-32, 777, -8.88), 3.2)
    _legend('OFF', (-32, 807, -8.88), 3.2)
    for s in (776, 808):
        for x in (-39, -25):
            tube('Switch fixing', (x, s, -9.35), (x, s, -8.35), 1.4, 'steel', 16, .16)
            tube('Switch fixing recess', (x, s, -8.45), (x, s, -8.29), .6, 'ink', 6)
    for i, mat in enumerate(('positive', 'rubber')):
        _lead('Switch supply pair', [(32+3*i, 821, -12), (32+3*i, 842+3*i, -12),
                                     (-32-3*i, 842+3*i, -12), (-32-3*i, 810, -12)], 1.14, mat)
        _lead('Switched radio supply', [(-32-3*i, 774, -12), (-32-3*i, 757-3*i, -12),
                                        (16+3*i, 757-3*i, -12), (16+3*i, 781+3*i, 4),
                                        (10.16, 781+3*i, 10-3*i), (10.16, 773+2.54*i, 10-3*i),
                                        (10.16, 773+2.54*i, 1)], .79, mat)


def _harness():
    group('44 Signal harnesses and breakouts')
    # Use the same six panel connector datums as the wing installation.
    from body import sidepoint
    from wings import PLUG

    # Three exposed conductors enter a braided sleeve at each breakout.
    def loom(channel, name, path):
        x = (channel - 5) * 2.54
        a, b, c = path[0]
        for i, mat in zip((-1, 0, 1), ('cream', 'positive', 'rubber')):
            y = 773 + 2.54*i
            z = c + (1.4 if b < 773 else -1.4)*i
            _lead(name + ' crimp lead', [(x, y, 1), (x, y, z), (a, b, z)], .59, mat)
        _lead(name + ' sleeve', path, 1.68, 'ink')
        tube(name + ' strain relief', (a, b, c-1.9), (a, b, c+1.9), 2.25, 'graphite', 16, .36)

    def panel_loom(channel, key, name, side, path):
        # The detachable panel starts at x-4.5. The fixed wire ends in
        # the socket, inboard of its three flush gold contacts.
        x, s, z = PLUG[key]
        loom(channel, name, path + [(side*(x-11), s, z)])
        box(name + ' socket', (side*(x-9.25), s, z), (8.5, 5.6, 5), 'ink', .55)
        box(name + ' mating ring', (side*(x-5), s, z), (.72, 6, 5.4), 'graphite', .22)
        for ds in (-1.8, 0, 1.8):
            tube(name + ' contact', (side*(x-4.9), s+ds, z), (side*(x-4.5), s+ds, z),
                 .54, 'gold', 12, .08)
        box(name + ' key', (side*(x-9), s, z+2.6), (6, 1.8, .82), 'cream', .23)
        tube(name + ' boot', (side*(x-17), s, z), (side*(x-13), s, z),
             2.1, 'rubber', 16, .25)
        # A bonded inner flange follows the curved fuselage laminate.
        # Its projecting socket holder fits the shell bore and root rib.
        rows = []
        for r, end in ((3.17, -3.2), (6, -3.2), (6, -.96), (4.1, -.96),
                       (4.1, None), (3.17, None)):
            row = []
            for i in range(32):
                t = tau*i/32
                ss, zz = s+r*cos(t), z+r*sin(t)
                dx = sidepoint(1, ss, zz)[0]+end if end is not None else x-7.2
                row.append((side*dx, ss, zz))
            rows.append(row)
        loft(name + ' socket holder', rows, 'birch', loop=True)

    for side, suffix in ((-1, 'L'), (1, 'R')):
        # Keep the upper bend clear of the battery extraction path.
        panel_loom(1 if side < 0 else 8, 'upper', 'Upper aileron ' + suffix, side,
                   [(side*27, 761, 10), (side*61, 725, -10), (side*61, 701, -10),
                    (side*61, 590, 6), (side*61, 580, 100), (side*54, 580, 164),
                    (side*62, 580, 164)])
        panel_loom(2 if side < 0 else 7, 'lower', 'Lower aileron ' + suffix, side,
                   [(side*21, 753, 18), (side*39, 720, -12), (side*39, 720, -107)])
        panel_loom(3 if side < 0 else 6, 'tail', 'Elevator ' + suffix, side,
                   [(side*19, 811, 23), (side*56, 827, 10), (side*56, 856, -4),
                    (side*56, 942, -9), (side*46, 1010, -2), (side*16, 1320, 9),
                    (side*16, 1580, 12), (side*16, 1607, 12), (side*16, 1625, 30)])
        for s, z in ((903, -6.7), (940, -8.7)):
            box('Extension lead standoff', (side*55, s, (z-33)/2), (6, 5, z+29), 'graphite', .5)
            ring('Extension lead saddle', (side*56, s, z), (0, 1, 0), 2, .65, 'rubber')
        # The clips stay on the fixed bearers when the sled is removed.
        box('Harness clip foot', (side*55, 620, -28.7), (9, 5, 4), 'graphite', .5)
        box('Harness clip back', (side*58, 620, -13), (1.6, 5, 31), 'graphite', .5)
        ring('Signal cable saddle', (side*61, 620, 1.68), (0, 1, 0), 2, .65, 'rubber')
    ring('Throttle cable saddle', (-61, 620, -21), (0, 1, 0), 2, .65, 'rubber')
    loom(4, 'Controller', [(-5, 747, 24), (-51, 706, -18), (-61, 691, -21),
                            (-61, 518, -21), (-39, 405, -17), (-26, 405, -17)])
    loom(5, 'Rudder', [(0, 823, 29), (0, 855, 4), (0, 877, -40), (0, 901, -40)])


def _fairlead(side, line):
    # The cable crosses the superelliptic body near s=1515. The moulded cheek follows
    # the taper, while the bore and pressed liner stay concentric with the cable.
    def section(s, out, inside, height):
        x, _, z = line(s)
        center = x + side * (out - inside) / 2
        radius = (out + inside) / 2
        return [(center + radius*cos(tau*i/24), s, z + height*sin(tau*i/24))
                for i in range(24)]

    cheek = [(1489, 1.55, 1.55, 1.9), (1497, 2.25, 1.6, 3.5),
             (1510, 2.65, 2.25, 4.6), (1526, 2.24, 3.05, 4.1),
             (1535, 1.9, 3.15, 3.6), (1536, 1.72, 3, 3.45),
             (1536, 1.12, 1.12, 1.12), (1489, 1.12, 1.12, 1.12)]
    loft('Rudder cable exit fairing', [section(*row) for row in cheek], 'white', loop=True)
    liner = [(1490, 1.18), (1536, 1.18), (1536, 1.48), (1537, 1.48),
             (1537, .69), (1490, .69)]
    loft('Fairlead liner', [section(s, r, r, r) for s, r in liner], 'steel', loop=True)


def _rudder():
    group('45 Rudder servo and pull-pull installation')
    for s in (896, 944):
        box('Servo mounting bridge', (0, s, -26), (108, 8, 4), 'carbon', .5)
        box('Servo screw backing', (0, s, -29.5), (25, 8, 3.5), 'birch', .45)
        box('Servo mounting lug', (0, s, -21.9), (20, 10, 2.4), 'ink', .45)
        for x in (-5, 5):
            tube('Vibration grommet', (x, s, -24.25), (x, s, -19.8), 3, 'rubber', 16, .45)
            _fastener(x, s, -20)
    box('Servo bottom shell', (0, 920, -44), (20, 40, 6), 'ink', 1.2)
    box('Brushless motor case', (0, 920, -32), (20, 40, 19), 'graphite', .8)
    box('Gear housing', (0, 920, -19.2), (20, 40, 7), 'ink', .9)
    _legend('HV', (0, 909, -15.68), 6, 'gold')
    tube('Output gear boss', (0, 930, -16), (0, 930, -13), 9.5, 'graphite', 28, .55)
    tube('Servo spline', (0, 930, -13.3), (0, 930, -10.2), 3, 'alloy')
    hub = pivot('rudder_servo_output', (0, 930, -10.2))
    hinge = bpy.data.objects['rudder_hinge']
    # Match longitudinal travel at the 38 mm arm and 42 mm horn.
    # The residual comes from the small change in off-axis cable angles.
    _drive(hub.driver_add('rotation_euler', 2), hinge, 'rotation_euler[2]',
           'asin(max(-1,min(1,42*sin(a)/38)))')
    tube('Clamping hub', (0, 930, -12), (0, 930, -6.8), 6, 'gold', 28, .4, parent=hub)
    tube('Spline retainer', (0, 930, -7), (0, 930, -5.7), 3, 'steel', 16, .2, parent=hub)
    tube('Retainer socket', (0, 930, -6), (0, 930, -5.65), 1.5, 'ink', 6, parent=hub)
    for side in (-1, 1):
        arm = [(1, -5), (38, -3.2), (41, -1.6), (41, 1.6), (38, 3.2), (1, 5)]
        verts = [(side*x, 930+s, z) for z in (-11, -8) for x, s in arm]
        faces = [tuple(range(6)), tuple(range(6, 12))]
        faces += [(i, (i+1)%6, (i+1)%6+6, i+6) for i in range(6)]
        mesh('Tapered servo arm', verts, faces, 'gold', parent=hub, smooth=False, bevel=.45)
        for x in (23, 28, 33):
            tube('Adjustment socket', (side*x, 930, -8.4), (side*x, 930, -7.95),
                 1.07, 'ink', 12, parent=hub)
        x = side * 38
        tube('Clevis pin', (x, 930, -12), (x, 930, -2.8), 1.2, 'alloy', 16, parent=hub)
        tube('Clevis eye', (x, 930, -8), (x, 930, -4), 2.8, 'graphite', 20, .4, hub)
        tube('Pin nut', (x, 930, -4.2), (x, 930, -2.75), 2.1, 'steel', 6, parent=hub)

        def line(s):
            f = (s - 930) / 900
            return (x + side * 4 * f, s, -6 - 23 * f)

        def segment(owner, a, b):
            start, end = line(a), line(b)
            guide = pivot('Guide point', end)
            direction = xyz(end) - xyz(start)
            q = direction.to_track_quat('Y', 'Z')
            # Cable feeds through a fixed liner. Only the visible wire
            # span changes length. The metal ends swivel without scaling.
            wire = pivot('Cable run', start, owner)
            wire.rotation_euler = q.to_euler()
            reach(wire, guide, direction.length*1000)
            end_fit = pivot('Rudder terminal', start, owner)
            end_fit.rotation_euler = q.to_euler()
            track = end_fit.constraints.new('DAMPED_TRACK')
            track.track_axis = 'TRACK_Y'
            track.target = guide
            return wire, end_fit, q.inverted().to_matrix().to_4x4()

        front, clevis, inv = segment(hub, 930, 1489)
        for name, a, b, r, mat, n, bevel in [
                ('Threaded rod end', 930, 949, 1.25, 'steel', 16, 0),
                ('Locknut', 938, 940, 2.25, 'alloy', 6, 0),
                ('Tension adjuster', 945, 961, 2.25, 'gold', 6, .15),
                ('Cable crimp', 960, 967, 1.1, 'alloy', 16, 0)]:
            part = tube(name, line(a), line(b), r, mat, n, bevel, clevis)
            part.matrix_parent_inverse = inv
        cable_front = tube('Braided rudder cable', line(964), line(1489.15), .48, 'steel', 12, parent=front)
        cable_front.matrix_parent_inverse = inv
        tube('Braided rudder in guide', line(1489), line(1537), .48, 'steel', 12)
        rear, swage, inv = segment(hinge, 1830, 1537)
        cable_rear = tube('Braided rudder aft', line(1536.85), line(1830), .48, 'steel', 12, parent=rear)
        cable_rear.matrix_parent_inverse = inv
        collar = bpy.data.objects['Swage collar'+('.001' if side > 0 else '')]
        collar.parent = swage
        collar.location -= xyz(line(1830))
        collar.matrix_parent_inverse = inv
        _fairlead(side, line)


def build():
    paint('positive', 'DB3025', rough=.45)
    paint('connector', 'FBAF21', rough=.46)
    paint('shrink', '126DAB', rough=.26, coat=.48)
    paint('birch', 'D9AC74', rough=.55)
    paint('link', '6DEC98')
    _tray()
    group('41 Ten cell power and restraints')
    for side in (-1, 1):
        _pack(side)
    group('46 Removable webbing and buckles')
    for s in (568, 648):
        _strap(s)
    _controller()
    _receiver()
    _harness()
    _rudder()
