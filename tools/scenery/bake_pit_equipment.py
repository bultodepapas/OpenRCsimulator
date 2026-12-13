#!/usr/bin/env python3
"""Bake original Club pit props, their two static render levels and scalar contact boxes.

Run with the project visual Python environment. Pass --check for byte verification.
Coordinates are metres, X along the bench, Y up. The chair and cart are club-built
props. Aircraft are original scenery representations with no flight-model dependencies.
"""
import argparse
from contextlib import contextmanager
import json
import math
import struct
from pathlib import Path
import sys

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'app/assets/scenery/pit_equipment'
sys.path.insert(0, str(Path(__file__).resolve().parent / 'balloon'))
from bake import Geometry

RUBBER = (51, 52, 52)
ALLOY = (156, 164, 158)
GRAPHITE = (63, 72, 70)
IVORY = (223, 219, 193)
TEAL = (32, 111, 112)
ORANGE = (222, 112, 51)
BLUE = (58, 86, 105)


class Prop(Geometry):
    def __init__(self, detailed):
        super().__init__()
        self.sides = 16 if detailed else 8
        self.parts = []

    @contextmanager
    def part(self, name):
        first = len(self.pos)
        yield
        points = np.asarray(self.pos[first:])
        low, high = points.min(axis=0), points.max(axis=0)
        assert np.all(high > low), name
        self.parts.append(dict(part=name, center=((high+low)/2).round(6).tolist(),
                               size=(high-low).round(6).tolist()))

    def body(self, sections, top_color, belly_color, cap_start=True, cap_end=True):
        """Closed loft along X. Each section gives x, center height, vertical/lateral radii."""
        rings = []
        for x, y, ry, rz in sections:
            rings.append([(x, y+ry*math.cos(math.tau*i/self.sides), rz*math.sin(math.tau*i/self.sides))
                          for i in range(self.sides)])
        for front, rear in zip(rings, rings[1:]):
            for i in range(self.sides):
                j = (i+1) % self.sides
                col = top_color if math.cos(math.tau*(i+0.5)/self.sides) > -.35 else belly_color
                self.face([front[i], front[j], rear[j], rear[i]], col)
        if cap_start:
            self.face(rings[0][::-1], belly_color)
        if cap_end:
            self.face(rings[-1], top_color)

    def fin(self, profile, angle, thickness, color):
        """A thin closed fin defined in longitudinal/radial coordinates."""
        c, s = math.cos(angle), math.sin(angle)
        faces = [[(x, y+r*c-t*s, r*s+t*c) for x, y, r in profile]
                 for t in (-thickness/2, thickness/2)]
        self.face(faces[0][::-1], color)
        self.face(faces[1], color)
        for i in range(len(profile)):
            j = (i+1) % len(profile)
            self.face([faces[0][i], faces[0][j], faces[1][j], faces[1][i]], color)


def helicopter(m):
    # The measured radius of the stock HX-700 rotor is 0.791 m. Blades rest along the worktop.
    with m.part('bench_mat'):
        m.box([0, .005, 0], [.83, .01, .37], GRAPHITE)
    for side in (-1, 1):
        z = side*.115
        with m.part(f'skid_{side}'):
            m.tube((-.38, .024, z), (.29, .024, z), .014, .014, GRAPHITE)
            m.tube((.29, .024, z), (.35, .075, z), .014, .010, GRAPHITE)
            for x in (-.19, .17):
                m.tube((x, .027, z), (x, .131, z*.54), .01, .012, ALLOY)
    with m.part('canopy'):
        m.body([(-.28,.22,.064,.044),(-.16,.23,.113,.095),(.10,.235,.135,.106),
                (.27,.215,.09,.077),(.38,.19,.016,.018)], ORANGE, IVORY)
        m.body([(.035,.317,.045,.071),(.14,.319,.058,.078),(.26,.28,.025,.058)], BLUE, BLUE)
    with m.part('boom'):
        m.tube((-.18,.237,0),(-.87,.281,0),.026,.015,GRAPHITE,8)
    with m.part('tail_fin'):
        m.fin([(-.88,.28,-.095),(-.78,.28,-.06),(-.80,.28,.06),(-.89,.28,.135)],0,.015,ORANGE)
    with m.part('tail_blades'):
        m.box([-.852,.276,.026],[.035,.213,.012],IVORY)
    with m.part('mast'):
        m.tube((0,.35,0),(0,.429,0),.015,.013,ALLOY)
    with m.part('main_blades'):
        for sign in (-1,1):
            for x0,x1,col in ((.04,.665,GRAPHITE),(.665,.72,ORANGE),(.72,.791,IVORY)):
                m.box([sign*(x0+x1)/2,.434,sign*.011],[x1-x0,.011,.055],col)
        m.box([0,.433,0],[.102,.022,.043],ALLOY)


def trolley(m):
    for x in (-.47,.47):
        for z in (-.215,.215):
            with m.part(f'caster_{x}_{z}'):
                m.tube((x,.076,z-.026),(x,.076,z+.026),.076,.076,RUBBER,m.sides)
                m.box([x,.145,z],[.062,.093,.028],ALLOY)
                m.tube((x,.076,z-.028),(x,.076,z+.028),.035,.035,ALLOY,8)
    with m.part('tray'):
        m.box([0,.205,0],[1.15,.047,.485],TEAL)
        for sign in (-1,1):
            m.box([0,.241,.23*sign],[1.15,.029,.026],GRAPHITE)
    with m.part('drawbar'):
        m.tube((.49,.228,0),(.61,.54,0),.013,.013,ALLOY)
        m.tube((.61,.54,-.076),(.61,.54,.076),.018,.018,RUBBER)
    with m.part('spare_wheel'):
        m.tube((0,.259,.248),(0,.259,.30),.076,.076,RUBBER,m.sides)
        m.tube((0,.259,.30),(0,.259,.309),.025,.025,ALLOY,8)


def loaded_trolley(m, blimp):
    trolley(m)
    # Clear space for the gondola or fuselage keel between two padded supports.
    for x in (-.29,.29):
        with m.part(f'saddle_{x}'):
            for sign in (-1,1):
                m.tube((x,.227,sign*.045),(x,.41,sign*.172),.027,.027,GRAPHITE,4)
                m.tube((x,.358,sign*.13),(x,.422,sign*.177),.034,.034,RUBBER,6)
    if blimp:
        profile=[(-.75,.53,.01,.012),(-.58,.54,.105,.10),(-.32,.545,.174,.164),
                 (.08,.555,.197,.19),(.43,.555,.154,.154),(.66,.55,.086,.082),(.75,.55,.012,.012)]
        for i in range(len(profile)-1):
            with m.part(f'envelope_{i}'):
                m.body(profile[i:i+2],TEAL if i==4 else IVORY,BLUE,i==0,i==len(profile)-2)
        for i in range(3):
            with m.part(f'fin_{i}'):
                m.fin([(-.65,.54,.06),(-.39,.54,.1),(-.56,.54,.24),(-.72,.54,.25)],
                      math.tau*i/3,.014,TEAL)
        with m.part('gondola'):
            m.body([(-.095,.322,.029,.04),(.08,.322,.039,.043),(.15,.335,.018,.023)],BLUE,GRAPHITE)
    else:
        profile=[(-.97,.49,.054,.052),(-.72,.48,.095,.086),(-.45,.484,.123,.119),
                 (.14,.511,.147,.144),(.47,.507,.116,.113),(.81,.478,.06,.063),(.99,.464,.013,.014)]
        for i in range(len(profile)-1):
            with m.part(f'fuselage_{i}'):
                m.body(profile[i:i+2],ORANGE if i in (1,4) else IVORY,GRAPHITE,i==0,i==len(profile)-2)
        with m.part('canopy'):
            m.body([(.1,.617,.022,.044),(.22,.629,.068,.091),(.39,.613,.057,.083),(.53,.576,.018,.041)],BLUE,BLUE)
        with m.part('tail'):
            m.fin([(-.93,.49,.045),(-.53,.49,.073),(-.78,.49,.32),(-.92,.49,.35)],0,.016,ORANGE)
        # Wing roots and carry straps are visible in profile.
        for sign in (-1,1):
            m.box([-.09,.48,sign*.141],[.39,.051,.021],GRAPHITE)
        for x in (-.29,.29):
            m.box([x,.63,0],[.034,.014,.10],TEAL)


def wing_rack(m):
    source = ROOT / 'assets/aircraft/ugly-stik-60'
    wing = json.loads((source / 'geometry.json').read_text())['wing']
    paint = json.loads((source / 'appearance.json').read_text())
    palette = {key: tuple(bytes.fromhex(value[1:])) for key, value in paint['palette'].items()}
    semispan = wing['span'] / 2
    # Rest the covered leading edge on two padded feet. Map thickness and the
    # actual dihedral into depth, so the front face is visible from the aisle.
    floor = .153
    for x in (-.48, .48):
        with m.part(f'rack_foot_{x}'):
            m.box([x,.026,.025],[.075,.052,.30],GRAPHITE)
            m.box([x,.097,.025],[.061,.09,.104],ALLOY)
            m.box([x,.142,.025],[.091,.022,.125],RUBBER)
            for z in (-.033,.084):
                m.box([x,.175,z],[.075,.07,.025],RUBBER)
    with m.part('rack_beam'):
        m.box([0,.055,.023],[1.035,.044,.049],ALLOY)
    outline = wing['section'][::-1]
    span_marks = [0,.53,.60,.68,.75,.83,.9,wing['tip_start']/semispan,1]
    for side in (-1,1):
        with m.part('wing_left' if side < 0 else 'wing_right'):
            rings = []
            for frac in sorted(side * s for s in span_marks):
                span = frac * semispan
                ring = []
                for u, thickness in outline:
                    x = span
                    if abs(span) > wing['tip_start']:
                        scale = (abs(span)-wing['tip_start'])/(semispan-wing['tip_start'])
                        edge = (1-u)*wing['tip_le_span'] + u*semispan
                        x = math.copysign(wing['tip_start'] + scale*(edge-wing['tip_start']),span)
                    ring.append([x, floor+u*wing['chord'], abs(x)*math.tan(math.radians(wing['dihedral_deg']))+thickness*wing['chord']])
                rings.append(ring)
            for near, far in zip(rings,rings[1:]):
                for i in range(len(outline)):
                    j = (i+1) % len(outline)
                    frac = abs(near[i][0]+far[i][0])/(2*semispan)
                    chord = (outline[i][0]+outline[j][0])/2
                    col = palette['red']
                    if .53 <= frac <= .90:
                        col = palette['white']
                        if (.68 <= frac <= .75 and .21 <= chord <= .81) or (.60 <= frac <= .83 and .4 <= chord <= .62):
                            col = palette['black']
                    m.face([near[i],near[j],far[j],far[i]],col)
            tip = rings[0][::-1] if side < 0 else rings[-1]
            m.face(tip,palette['red'])


def chair(m):
    with m.part('folded_canvas'):
        m.box([0,.55,.0],[.43,.62,.052],TEAL)
    for sign in (-1,1):
        with m.part(f'chair_rail_{sign}'):
            m.tube((sign*.226,.013,-.056),(sign*.226,.906,.018),.013,.013,ALLOY,6)
            m.tube((sign*.226,.013,.074),(sign*.226,.55,-.035),.013,.013,GRAPHITE,6)
    with m.part('carry_grip'):
        m.tube((-.226,.889,.016),(.226,.889,.016),.013,.013,ALLOY,6)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check',action='store_true')
    check=parser.parse_args().check
    parts = {}
    outputs = {}
    builders = {'heli': helicopter,'blimp_cart':lambda m: loaded_trolley(m,True),
                'fuselage_cart':lambda m: loaded_trolley(m,False),'folded_chair':chair, 'wing_rack':wing_rack}
    for name, build in builders.items():
        for detail in (False, True) if name not in ('folded_chair', 'wing_rack') else (False,):
            mesh=Prop(detail)
            build(mesh)
            assert np.isfinite(mesh.pos).all() and np.isfinite(mesh.norm).all()
            assert len(mesh.indices)//3 < 2000, name
            path=OUT/(name+('_detail' if detail else '')+'.glb')
            raw = mesh.glb(name)
            header_len = struct.unpack_from('<I', raw, 12)[0]
            doc = json.loads(raw[20:20+header_len])
            doc['asset']['generator'] = 'OpenRC SC-09-R3 bake_pit_equipment.py'
            doc['materials'] = [dict(name='Pit equipment', pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=.78))]
            doc['meshes'][0]['primitives'][0]['material'] = 0
            header = json.dumps(doc,separators=(',',':')).encode()
            header += b' ' * (-len(header) % 4)
            binary = raw[20+header_len:]
            outputs[path] = struct.pack('<4sIII4s', b'glTF',2,20+len(header)+len(binary),len(header),b'JSON') + header + binary
            if not detail:
                parts[name]=mesh.parts
            else:
                assert parts[name] == mesh.parts, name
    outputs[ROOT/'app/data/club_pit_contacts.json']=(json.dumps(parts,indent=1)+'\n').encode()
    for path, data in outputs.items():
        if check:
            if not path.exists() or path.read_bytes()!=data:
                raise SystemExit('Stale pit asset: '+str(path))
        else:
            path.write_bytes(data)
    print(f'Verified {len(outputs)} Club pit assets' if check else f'Wrote {len(outputs)} Club pit assets')


if __name__=='__main__':
    main()
