#!/usr/bin/env python3
"""Validate generated BG-07 assets with the Python standard library only.

This checks the recorded output and never executes the authoring decoder.
"""
import copy
import hashlib
import json
import math
import struct
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FAMILY = ROOT / 'assets/aircraft/big-gasser-123'
ASSETS = ROOT / 'app/assets/aircraft/big-gasser-123'
FINISHES = {
    'base': ('base','0c33ba27cb5d488469eb1da503ad1e308753393d12401765ba0bc975df3cdc22'),
    'hot_rod': ('hotrod','e92065dda302931cdca3a77f130bd88d4257140fe6ed0cad49d215491306aa9d'),
    'delirio': ('delirio','d0d031e4bca5b3eccd1fe6a37b51c7f57408022add225ba256e2853e6beab7a3'),
    'transparent': ('transparente','3587cbe493226453a207bdea0bdf4bb12ee7b9c21461263d1821bb0861f7c87f'),
}


def read_glb(path):
    raw = path.read_bytes()
    magic, version, size = struct.unpack_from('<4sII', raw)
    if (magic, version, size) != (b'glTF', 2, len(raw)): raise ValueError('invalid GLB')
    length, kind = struct.unpack_from('<I4s', raw, 12)
    if kind != b'JSON': raise ValueError('missing JSON')
    start = 20 + length
    n, kind = struct.unpack_from('<I4s', raw, start)
    if kind != b'BIN\0' or start + 8 + n != size: raise ValueError('invalid buffer')
    return json.loads(raw[20:start]), raw[start+8:]


def basis(q):
    length = math.sqrt(sum(x*x for x in q))
    x, y, z, w = (x/length for x in q)
    return [[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)],
            [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)],
            [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]]


def matmul(a, b):
    return [[sum(a[i][k]*b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]


def matvec(a, b):
    return [sum(a[i][k]*b[k] for k in range(3)) for i in range(3)]


def mesh_stats(doc, binary, name, film_only=False):
    nodes = doc['nodes']
    index = next(i for i, n in enumerate(nodes) if n.get('name') == name)
    mesh = doc['meshes'][nodes[index]['mesh']]
    parents = {c: i for i, n in enumerate(nodes) for c in n.get('children', [])}
    matrix = [[1.,0.,0.],[0.,1.,0.],[0.,0.,1.]]
    translation = [0.,0.,0.]
    current = index
    while True:
        node = nodes[current]
        local = basis(node.get('rotation', [0,0,0,1]))
        scale = node.get('scale', [1,1,1])
        local = [[local[i][j]*scale[j] for j in range(3)] for i in range(3)]
        matrix = matmul(local, matrix)
        transformed = matvec(local, translation)
        translation = [transformed[i] + node.get('translation', [0,0,0])[i] for i in range(3)]
        if current not in parents: break
        current = parents[current]
    mins, maxs, sums = [math.inf]*3, [-math.inf]*3, [0.]*3
    min_z_point, max_radius, count = None, 0., 0
    shaft_y = .03415 * (2.6416/1.029)
    for primitive in mesh['primitives']:
        if film_only and not doc['materials'][primitive['material']]['name'].startswith('Film_'):
            continue
        acc = doc['accessors'][primitive['attributes']['POSITION']]
        view = doc['bufferViews'][acc['bufferView']]
        if acc['componentType'] != 5126 or acc['type'] != 'VEC3': raise ValueError('expected float positions')
        offset = view.get('byteOffset', 0) + acc.get('byteOffset', 0)
        stride = view.get('byteStride', 12)
        for i in range(acc['count']):
            source = struct.unpack_from('<3f', binary, offset + i*stride)
            point = matvec(matrix, source)
            point = [point[j] + translation[j] for j in range(3)]
            if point[2] < mins[2]: min_z_point = point
            for j in range(3):
                mins[j], maxs[j] = min(mins[j], point[j]), max(maxs[j], point[j])
                sums[j] += point[j]
            max_radius = max(max_radius, math.hypot(point[0], point[1] - shaft_y))
            count += 1
    return {'min':mins, 'max':maxs, 'mean':[x/count for x in sums],
            'min_z_point':min_z_point, 'radius':max_radius}


class VisualContract(unittest.TestCase):
    def test_all_stock_rigs(self):
        self.geometry = json.loads((FAMILY / 'geometry.json').read_text(encoding='utf8'))
        records = self.geometry['liveries']
        self.assertEqual([entry['id'] for entry in records], list(FINISHES))
        self.assertEqual(len({entry['glb_sha256'] for entry in records}), len(FINISHES))
        self.assertEqual(self.geometry['inputs']['glb_sha256'], records[0]['glb_sha256'])
        for record in records:
            key = record['id']
            with self.subTest(livery=key):
                stem, digest = FINISHES[key]
                source = FAMILY / 'source' / f'extra300-v19-{stem}-lod2.glb'
                self.assertEqual(hashlib.sha256(source.read_bytes()).hexdigest(), digest)
                self.assertEqual(self.geometry['inputs'][('' if key == 'base' else key + '_') + 'source_sha256'], digest)
                filename = ASSETS / Path(record['path']).name
                self.assertEqual(record['glb_sha256'], hashlib.sha256(filename.read_bytes()).hexdigest())
                self.doc, self.binary = read_glb(filename)
                self.assertFalse({'KHR_mesh_quantization', 'EXT_meshopt_compression', 'EXT_texture_webp'}
                                 & set(self.doc.get('extensionsRequired', [])))
                self.nodes = {n.get('name'): n for n in self.doc['nodes']}
                self.parents = {self.doc['nodes'][c]['name']: n['name'] for n in self.doc['nodes']
                                for c in n.get('children', [])}
                self._decoded_span_and_blade_diameter(key)
                self._pivots_match_geometry_and_expected_travel()
                self._positive_control_deflections_move_in_declared_direction()

    def _decoded_span_and_blade_diameter(self, key):
        left = mesh_stats(self.doc, self.binary, 'Film_Ala_L_mesh')
        right = mesh_stats(self.doc, self.binary, 'Film_Ala_R_mesh')
        self.assertAlmostEqual(right['max'][0] - left['min'][0], 2.6416, delta=.0001)
        blade = mesh_stats(self.doc, self.binary, 'Helice_9x6E_mesh')
        self.assertAlmostEqual(blade['radius'] * 2, .7112, delta=.0001)
        spinner = mesh_stats(self.doc, self.binary, 'Spinner_mesh')
        for a,b in zip(spinner['min_z_point'], self.geometry['landmarks']['nose_spinner_tip']['model_m']):
            # Separately quantized spinner tips vary by a few millimetres around the axis.
            self.assertAlmostEqual(a, b, delta=1e-9 if key == 'base' else .002)

    def _pivots_match_geometry_and_expected_travel(self):
        records = dict(self.geometry['articulations'], thrust_frame=self.geometry['thrust'])
        expected = {'aileron_left_hinge':30, 'aileron_right_hinge':30,
                    'elevator_hinge':35, 'rudder_hinge':35}
        for name, record in records.items():
            with self.subTest(node=name):
                self.assertEqual(sum(n.get('name') == name for n in self.doc['nodes']), 1)
                node = self.nodes[name]
                self.assertEqual(record['parent'], self.parents[name])
                for a,b in zip(record['rest_translation'], node.get('translation', [0,0,0])):
                    self.assertAlmostEqual(a, b, delta=1e-9)
                measured = basis(node.get('rotation', [0,0,0,1]))
                for j,axis in enumerate(('x','y','z')):
                    for i in range(3): self.assertAlmostEqual(record['rest_basis'][axis][i], measured[i][j], delta=1e-9)
                if name in expected:
                    self.assertEqual(record['range_deg'], [-expected[name], expected[name]])
                    self.assertEqual(record['app_sign'], 1)
        self.assertEqual(self.parents['propeller_spin'], 'thrust_frame')
        self.assertEqual(self.parents['tailwheel_axle'], 'rudder_content')

    def _positive_control_deflections_move_in_declared_direction(self):
        def quat_mul(a, b):
            x,y,z,w=a; X,Y,Z,W=b
            return [w*X+x*W+y*Z-z*Y, w*Y-x*Z+y*W+z*X,
                    w*Z+x*Y-y*X+z*W, w*W-x*X-y*Y-z*Z]
        # The two detailed finishes batch each moving skin with its wooden structure.
        batches = {
            'Film_Aleron_L_mesh': 'Pivote_Aleron_L__nm_c_L_mesh',
            'Film_Aleron_R_mesh': 'Pivote_Aleron_R__nm_c_R_mesh',
            'Film_Elevador_L_mesh': 'Pivote_Elevador__nm_c_L_mesh',
            'Film_Timon_mesh': 'Pivote_Timon__nm_c_mesh',
        }
        for pivot, mesh, axis in [('aileron_left_hinge','Film_Aleron_L_mesh',1),
                                  ('aileron_right_hinge','Film_Aleron_R_mesh',1),
                                  ('elevator_hinge','Film_Elevador_L_mesh',1),
                                  ('rudder_hinge','Film_Timon_mesh',0)]:
            with self.subTest(pivot=pivot):
                if mesh not in self.nodes: mesh = batches[mesh]
                neutral = mesh_stats(self.doc, self.binary, mesh, film_only=True)['mean']
                moved_doc = copy.deepcopy(self.doc)
                node = next(n for n in moved_doc['nodes'] if n.get('name') == pivot)
                half_angle = math.radians(10) / 2
                node['rotation'] = quat_mul(node.get('rotation',[0,0,0,1]),
                                            [math.sin(half_angle),0,0,math.cos(half_angle)])
                moved = mesh_stats(moved_doc, self.binary, mesh, film_only=True)['mean']
                self.assertGreater(moved[axis] - neutral[axis], .001)


if __name__ == '__main__': unittest.main()
