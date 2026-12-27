#!/usr/bin/env python3
"""Build the interim giant Extra visual from the owner's immutable v19 LOD2.

On Linux x86_64, install ``requirements.txt`` into a dedicated Python 3
environment. Pillow must use libwebp 1.5.0 and Python must use zlib 1.3.
Install the project's Blender 5.2.2 under .tools using tools/blender/README.md;
its meshopt bridge is checked by SHA-256 below. Then run::

    python3 research/big-gasser/build_visual.py
    python3 research/big-gasser/build_visual.py --check
    python3 -S research/big-gasser/test_visual.py

The last command is an independent output check using the standard library;
it does not need Blender or the generator dependencies. Godot imports and
their sidecars are handled separately by the admitted import workflow.

Each finish uses its own decoded mesh, materials and textures. The physical
datum, thrust frame and pivots must match the Base rig. Rights to the supplied artwork are
not established by the source hashes. The electric components, unsolved
linkages, and class-limited throws remain provisional. The resized 9x6E blades
are an appearance proxy, not a gas prop.
"""
from __future__ import annotations

import argparse
import copy
import ctypes
import hashlib
import io
import json
import math
import struct
import zlib
from pathlib import Path

import numpy as np
import PIL
from PIL import Image, features

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'assets/aircraft/big-gasser-123/source/extra300-v19-base-lod2.glb'
SOURCE_SHA256 = '0c33ba27cb5d488469eb1da503ad1e308753393d12401765ba0bc975df3cdc22'
# Stable menu ID, label, supplier stem, SHA-256. Base establishes the shared rig.
FINISHES = (
    ('base', 'Base', 'base', SOURCE_SHA256),
    ('hot_rod', 'Hot Rod', 'hotrod', 'e92065dda302931cdca3a77f130bd88d4257140fe6ed0cad49d215491306aa9d'),
    ('delirio', 'Delirio', 'delirio', 'd0d031e4bca5b3eccd1fe6a37b51c7f57408022add225ba256e2853e6beab7a3'),
    ('transparent', 'Transparent', 'transparente', '3587cbe493226453a207bdea0bdf4bb12ee7b9c21461263d1821bb0861f7c87f'),
)
LIBRARY = ROOT / '.tools/blender-5.2.2-linux-x64/lib/libbf_intern_meshopt_bridge.so'
LIBRARY_SHA256 = '5862e73db9b3773d0935dd93cd54a4c48b88de32b070210abc990c8c4d2acb6e'
OUT = ROOT / 'app/assets/aircraft/big-gasser-123/big-gasser-123.glb'
GEOMETRY = ROOT / 'assets/aircraft/big-gasser-123/geometry.json'
SCRIPT = ROOT / 'app/aircraft/big_gasser_123_geometry.gd'
BINDINGS = ROOT / 'assets/aircraft/big-gasser-123/model-bindings.json'
S = 2.6416 / 1.029
PROP_SCALE = .7112 / (.2286 * S)
GENERATOR = 'research/big-gasser/build_visual.py'


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read_glb(data):
    magic, version, total = struct.unpack_from('<4sII', data)
    if (magic, version, total) != (b'glTF', 2, len(data)):
        raise ValueError('invalid source GLB')
    jlen, jtype = struct.unpack_from('<I4s', data, 12)
    if jtype != b'JSON':
        raise ValueError('missing JSON')
    start = 20 + jlen
    blen, btype = struct.unpack_from('<I4s', data, start)
    if btype != b'BIN\0' or start + 8 + blen != len(data):
        raise ValueError('missing binary')
    return json.loads(data[20:start]), data[start+8:]


def write_glb(doc, binary):
    js = json.dumps(doc, ensure_ascii=False, separators=(',', ':')).encode('utf8')
    js += b' ' * (-len(js) % 4)
    binary += b'\0' * (-len(binary) % 4)
    return (struct.pack('<4sII', b'glTF', 2, 28 + len(js) + len(binary))
            + struct.pack('<I4s', len(js), b'JSON') + js
            + struct.pack('<I4s', len(binary), b'BIN\0') + binary)


def decode_views(doc, binary):
    if sha(LIBRARY.read_bytes()) != LIBRARY_SHA256:
        raise ValueError('Blender meshopt bridge does not match the pinned 5.2.2 Linux build')
    lib = ctypes.CDLL(str(LIBRARY))
    for name in ('decodeVertexBuffer', 'decodeIndexBuffer', 'decodeIndexSequence'):
        f = getattr(lib, name)
        f.restype = ctypes.c_int
        f.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_size_t,
                      ctypes.c_void_p, ctypes.c_size_t]
    for name in ('decodeFilterOct', 'decodeFilterQuat', 'decodeFilterExp'):
        f = getattr(lib, name)
        f.restype = None
        f.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_size_t]
    results = []
    for view in doc['bufferViews']:
        ext = view.get('extensions', {}).get('EXT_meshopt_compression')
        if ext:
            size = ext['count'] * ext['byteStride']
            if size != view['byteLength'] or ext['buffer'] != 0:
                raise ValueError('unexpected compressed view')
            dst = ctypes.create_string_buffer(size)
            compressed = binary[ext.get('byteOffset', 0):ext.get('byteOffset', 0) + ext['byteLength']]
            source = ctypes.create_string_buffer(compressed)
            f = {'ATTRIBUTES': lib.decodeVertexBuffer, 'TRIANGLES': lib.decodeIndexBuffer,
                 'INDICES': lib.decodeIndexSequence}[ext['mode']]
            if f(dst, ext['count'], ext['byteStride'], source, len(compressed)):
                raise ValueError('meshopt decode failed')
            filt = ext.get('filter')
            if filt:
                {'OCTAHEDRAL': lib.decodeFilterOct, 'QUATERNION': lib.decodeFilterQuat,
                 'EXPONENTIAL': lib.decodeFilterExp}[filt](dst, ext['count'], ext['byteStride'])
            results.append(dst.raw)
        else:
            if view['buffer'] != 0:
                raise ValueError('unexpected uncompressed buffer')
            start = view.get('byteOffset', 0)
            results.append(binary[start:start + view['byteLength']])
    return results


class Buffer:
    def __init__(self):
        self.data = bytearray()
        self.views = []

    def add(self, data, **kwargs):
        self.data.extend(b'\0' * (-len(self.data) % 4))
        result = len(self.views)
        self.views.append(dict(buffer=0, byteOffset=len(self.data), byteLength=len(data), **kwargs))
        self.data.extend(data)
        return result


def unpack(doc, views):
    """Convert quantized attributes to standard glTF FLOAT; keep indices exact."""
    out = Buffer()
    d = copy.deepcopy(doc)
    # Preserve index views and any views referenced by sparse data; image views are replaced below.
    view_map = {}
    for i, a in enumerate(d['accessors']):
        if 'sparse' in a or 'bufferView' not in a:
            raise ValueError('unexpected sparse/unbacked accessor')
        view_index = a['bufferView']
        view = doc['bufferViews'][view_index]
        component = a['componentType']
        n = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a['type']]
        kind = {5120: 'i1', 5121: 'u1', 5122: '<i2', 5123: '<u2', 5125: '<u4', 5126: '<f4'}[component]
        dtype = np.dtype(kind)
        stride = view.get('byteStride', n * dtype.itemsize)
        values = np.ndarray((a['count'], n), dtype=dtype, buffer=views[view_index],
                            offset=a.get('byteOffset', 0), strides=(stride, dtype.itemsize))
        is_index = view.get('target') == 34963
        if is_index:
            if view_index not in view_map:
                view_map[view_index] = out.add(views[view_index], target=34963)
            a['bufferView'] = view_map[view_index]
        else:
            converted = values.astype('<f4')
            if a.get('normalized', False):
                if component in (5120, 5122):
                    converted = np.maximum(converted / {5120: 127., 5122: 32767.}[component], -1.)
                elif component in (5121, 5123):
                    converted /= {5121: 255., 5123: 65535.}[component]
                else:
                    raise ValueError('unexpected normalized accessor')
            a['bufferView'] = out.add(converted.astype('<f4', copy=False).tobytes(), target=34962)
            a['byteOffset'] = 0
            a['componentType'] = 5126
            a.pop('normalized', None)
            if 'min' in a:
                a['min'] = converted.min(axis=0).astype(float).tolist()
            if 'max' in a:
                a['max'] = converted.max(axis=0).astype(float).tolist()
    for image in d.get('images', []):
        if image['mimeType'] != 'image/webp':
            raise ValueError('unexpected image format')
        with Image.open(io.BytesIO(views[image['bufferView']])) as decoded:
            stream = io.BytesIO()
            decoded.save(stream, format='PNG', compress_level=6)
        image['bufferView'] = out.add(stream.getvalue())
        image['mimeType'] = 'image/png'
    for texture in d.get('textures', []):
        ext = texture.get('extensions', {})
        texture['source'] = ext.pop('EXT_texture_webp')['source']
        if not ext:
            texture.pop('extensions', None)
    for key in ('extensionsUsed', 'extensionsRequired'):
        d[key] = [e for e in d.get(key, []) if e not in
                  ('KHR_mesh_quantization', 'EXT_meshopt_compression', 'EXT_texture_webp')]
        if not d[key]:
            del d[key]
    d['bufferViews'] = out.views
    d['buffers'] = [{'byteLength': len(out.data)}]
    return d, bytes(out.data)


def accessor_values(doc, binary, index):
    a = doc['accessors'][index]
    view = doc['bufferViews'][a['bufferView']]
    components = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a['type']]
    dtype = np.dtype({5120:'i1', 5121:'u1', 5122:'<i2', 5123:'<u2',
                      5125:'<u4', 5126:'<f4'}[a['componentType']])
    return np.ndarray((a['count'], components), dtype=dtype, buffer=binary,
                      offset=view.get('byteOffset', 0) + a.get('byteOffset', 0),
                      strides=(view.get('byteStride', components * dtype.itemsize), dtype.itemsize))


def section(name, inherited=''):
    if inherited and inherited != 'core': return inherited
    if name.startswith(('Film_Ala_L', 'Film_Aleron_L')): return 'wing_left'
    if name.startswith(('Film_Ala_R', 'Film_Aleron_R')): return 'wing_right'
    if name.startswith(('Film_Elevador', 'Film_Estabilizador')): return 'horizontal_tail'
    if name.startswith(('Film_Timon', 'Film_Deriva')): return 'vertical_tail'
    if name.startswith(('Tren_', 'Giro_Rueda', 'Collarin_', 'Eje_', 'Carenado_', 'Prisionero_', 'Refuerzo_Carenado_')): return 'gear'
    if name.startswith(('Canopy', 'Marco_Canopy')): return 'canopy'
    return 'core'


def vector_basis(q):
    x, y, z, w = q
    length = math.sqrt(x*x + y*y + z*z + w*w)
    x, y, z, w = (v / length for v in (x, y, z, w))
    return {'x': [1-2*(y*y+z*z), 2*(x*y+z*w), 2*(x*z-y*w)],
            'y': [2*(x*y-z*w), 1-2*(x*x+z*z), 2*(y*z+x*w)],
            'z': [2*(x*z+y*w), 2*(y*z-x*w), 1-2*(x*x+y*y)]}


def rig(doc):
    nodes = doc['nodes']
    roots = doc['scenes'][doc.get('scene', 0)]['nodes']
    source_root, = [i for i in roots if nodes[i].get('name') == 'Extra300_root']
    for i in roots:
        if i == source_root: continue
        if nodes[i].get('name') != 'Camara_Objetivo' or 'mesh' in nodes[i] or nodes[i].get('children'):
            raise ValueError('unexpected additional root')
    by_name = {node.get('name'): i for i, node in enumerate(nodes) if node.get('name')}
    for node in nodes:
        if 'matrix' in node: raise ValueError('unexpected node matrix')
        if 'translation' in node: node['translation'] = [v * S for v in node['translation']]
        if 'mesh' in node: node['scale'] = [v * S for v in node.get('scale', [1., 1., 1.])]
    root = nodes[source_root]
    root['name'] = 'BigGasser123'
    frame = len(nodes)
    nodes.append({'name': 'visual_frame', 'translation': [0., .03415*S, .05982472*S],
                  'rotation': [0., 1., 0., 0.], 'children': root['children']})
    root['children'] = [frame]
    # Hide electric motor and components whose movement we cannot yet reproduce.
    hidden = ('Motor_', 'Tornillo_Motor_', 'Horquilla_', 'Varilla_', 'Pivote_Servo_')
    removed = []
    def prune(index):
        parent = nodes[index]
        kept = []
        for child in parent.get('children', []):
            name = nodes[child].get('name', '')
            if name.startswith(hidden):
                removed.append(name)
            else:
                kept.append(child)
                prune(child)
        if 'children' in parent: parent['children'] = kept
    prune(source_root)
    for old, new, part in [('Pivote_Aleron_L','aileron_left_hinge','wing_left'),
                           ('Pivote_Aleron_R','aileron_right_hinge','wing_right'),
                           ('Pivote_Elevador','elevator_hinge','horizontal_tail'),
                           ('Pivote_Timon','rudder_hinge','core'),
                           ('Pivote_Helice','thrust_frame','core'),
                           ('Giro_Rueda_L','wheel_left_axle','gear'),
                           ('Giro_Rueda_R','wheel_right_axle','gear'),
                           ('Giro_Rueda_Cola','tailwheel_axle','gear')]:
        node = nodes[by_name[old]]
        node['name'] = new
        node['extras'] = dict(node.get('extras', {}), openrc_section=part, articulation=True)
    thrust = nodes[by_name['Pivote_Helice']]
    spin = len(nodes)
    nodes.append({'name':'propeller_spin','children':thrust['children'],
                  'extras':{'openrc_section':'propeller','articulation':True}})
    thrust['children'] = [spin]
    blade = nodes[by_name['Helice_9x6E']]
    blade['translation'] = [x * PROP_SCALE for x in blade.get('translation', [0.,0.,0.])]
    blade['scale'] = [PROP_SCALE] * 3
    rudder = nodes[by_name['Pivote_Timon']]
    h = math.sqrt(.5)
    rudder['rotation'] = [0.,0.,h,h]
    content = len(nodes)
    nodes.append({'name':'rudder_content','rotation':[0.,0.,-h,h], 'children':rudder['children']})
    rudder['children'] = [content]
    # Every retained mesh has a section, but the donor's material-merged
    # structural groups cannot always be separated into crash sections.
    def tag(index, inherited='', parent_name='root'):
        node = nodes[index]
        name = node.get('name', '')
        part = node.get('extras', {}).get('openrc_section', inherited)
        if 'mesh' in node:
            if not name: node['name'] = parent_name + '_mesh'
            node['extras'] = dict(node.get('extras', {}), openrc_section=section(parent_name, part))
        for child in node.get('children', []): tag(child, part, name or parent_name)
    tag(source_root)
    # Empty descendants do not participate in the scene. Reindex only reachable nodes.
    ordered = []
    def visit(i):
        ordered.append(i)
        for c in nodes[i].get('children', []): visit(c)
    visit(source_root)
    remap = {old:i for i,old in enumerate(ordered)}
    compact = []
    for i in ordered:
        node = nodes[i]
        if node.get('children'): node['children'] = [remap[c] for c in node['children']]
        else: node.pop('children', None)
        compact.append(node)
    doc['nodes'] = compact
    doc['scenes'] = [{'name':'BigGasser123','nodes':[0]}]
    doc['scene'] = 0
    # Transmission-only source glass otherwise appears opaque in Compatibility.
    for mat in doc['materials']:
        if mat.get('name') in ('Canopy_PETG_Claro', 'Instrumento_Vidrio'):
            mat['alphaMode'] = 'BLEND'
            pbr = mat.setdefault('pbrMetallicRoughness', {})
            factor = pbr.setdefault('baseColorFactor', [1.,1.,1.,1.])
            factor[3] = .12 if mat['name'] == 'Canopy_PETG_Claro' else .06
    return removed


def mesh_points(doc, binary, node_name):
    """Resolve every POSITION in a named mesh into the authored model frame."""
    nodes = doc['nodes']
    by_name = {n.get('name'): i for i, n in enumerate(nodes)}
    parents = {child: i for i, n in enumerate(nodes) for child in n.get('children', [])}
    index = by_name[node_name]
    source = nodes[index]
    points = []
    for primitive in doc['meshes'][source['mesh']]['primitives']:
        acc = doc['accessors'][primitive['attributes']['POSITION']]
        view = doc['bufferViews'][acc['bufferView']]
        if acc['componentType'] != 5126 or acc['type'] != 'VEC3':
            raise ValueError('expected unpacked positions')
        offset = view['byteOffset'] + acc.get('byteOffset', 0)
        xyz = np.frombuffer(binary, dtype='<f4', count=acc['count'] * 3, offset=offset).reshape(-1, 3).astype(float)
        node_index = index
        while True:
            node = nodes[node_index]
            xyz *= node.get('scale', [1., 1., 1.])
            q = np.asarray(node.get('rotation', [0., 0., 0., 1.]), dtype=float)
            q /= np.linalg.norm(q)
            u = q[:3]
            xyz += 2 * np.cross(u, np.cross(u, xyz) + q[3] * xyz)
            xyz += node.get('translation', [0., 0., 0.])
            if node_index not in parents: break
            node_index = parents[node_index]
        points.append(xyz)
    return np.concatenate(points)


def geometry(doc, binary, glb, source_sha, removed):
    nodes = {n['name']:n for n in doc['nodes'] if 'name' in n}
    parents = {doc['nodes'][c]['name']:n['name'] for n in doc['nodes'] for c in n.get('children', [])}
    def record(name, **extra):
        n = nodes[name]
        return dict(node=name,parent=parents[name],rest_translation=n.get('translation',[0.,0.,0.]),
                    rest_basis=vector_basis(n.get('rotation',[0.,0.,0.,1.])),**extra)
    controls = {}
    aircraft = json.loads((ROOT / 'app/data/aircraft/big_gasser_123.json').read_bytes())
    stops = aircraft['controls']['max_throw']
    for name in ('aileron_left_hinge', 'aileron_right_hinge', 'elevator_hinge', 'rudder_hinge'):
        axis = name.split('_')[0]
        travel = stops[axis]['value']
        positive = 'trailing edge right' if axis == 'rudder' else 'trailing edge up'
        controls[name] = record(name, range_deg=[-travel,travel],app_sign=1,positive=positive,
                                range_source='BG-04 aircraft stops, sampled mesh clearance only')
    controls['propeller_spin'] = record('propeller_spin', positive='CCW viewed from the nose; +X of thrust_frame')
    for name in ('wheel_left_axle','wheel_right_axle','tailwheel_axle'): controls[name] = record(name)
    spinner = mesh_points(doc, binary, 'Spinner_mesh')
    spinner_tip = spinner[spinner[:, 2].argmin()].tolist()
    return {'schema':'openrc-big-gasser-123-geometry v1', 'revision':'visual-v1-'+sha(glb)[:12],
            'catalog_id':'big-gasser-123','source_alias':'big_gasser_123',
            'status':'Experimental v19 LOD2 gas conversion; hardware and linkages provisional',
            'generator':GENERATOR,
            'inputs':{'source':str(SOURCE.relative_to(ROOT)),'source_sha256':source_sha,
                      'glb_sha256':sha(glb),'decoder_sha256':LIBRARY_SHA256},
            'units':'m','axes':{'nose':'-Z','right':'+X','up':'+Y'},
            'datum':{'position':[0.,0.,0.], 'definition':'wing-root leading edge, centreline, wing chord height',
                     'contract_frame':f'[x_aft, y_right, z_up] = [z_model, x_model, y_model - {0.03415*S}]; structural z = 0 is thrust height'},
            'dimensions':{'span_m':2.6416,'source_scale':S,'propeller_diameter_m':.7112,
                          'propeller_visual_scale_about_hub':PROP_SCALE},
            'articulations':controls,
            'thrust':dict(record('thrust_frame'), spin_node='propeller_spin',
                          propeller_diameter={'value':.7112,'unit':'m','kind':'manual',
                                              'source':'28 inch interim gas installation; donor blade visual proxy'}),
            'landmarks':{'nose_spinner_tip':{'model_m':spinner_tip,
                         'source':'foremost vertex of the decoded LOD2 Spinner mesh in the model frame'}},
            'exhausts':[{'position':[0.,-.109,-.18], 'direction':[0.,-.3,.9539392014],
                         'radius_m':.008, 'kind':'glow_prop', 'pump':True}],
            'suppressed_source_nodes':sorted(removed),
            'limits':['LOD2 donor geometry is material-merged, so some electric internals and mixed crash sections cannot be separated.',
                      'Unverified servo arms and linkages are hidden.',
                      'No visual clearance, runtime import, exported package, livery, or device qualification.']}


def bindings():
    path='res://assets/aircraft/big-gasser-123/big-gasser-123.glb'
    controls={}
    for key in ('aileron_left','aileron_right','elevator','rudder'):
        controls[key]={'visual_only':False,'hinges':[{'key':key,'node':key+'_hinge',
                       'source':'geometry_articulation','geometry_ref':'articulations.'+key+'_hinge'}]}
    return {'schema':'openrc-aircraft-model-bindings','version':2,'families':[{
        'family_id':'big-gasser-123', 'builder':{'script':'res://aircraft/imported_model.gd','adapter':'imported_glb'},
        'geometry':{'script':'res://aircraft/big_gasser_123_geometry.gd','source':'assets/aircraft/big-gasser-123/geometry.json',
                    'revision_path':'revision','identity_path':'catalog_id',
                    'datum':{'model_z_le':{'value':0},'model_y_thrust':{'value':.03415*S}}},
        'asset':{'kind':'imported_glb','path':path,'identity_path':'source_alias','liveries_path':'liveries'},
        'bindings':{'controls':controls,
                    'rotor':{'present':True,'node':'propeller','spin_node':'propeller_spin',
                             'diameter':{'path':'thrust.propeller_diameter.value'},'source':'geometry_articulation',
                             'geometry_ref':'articulations.propeller_spin'},
                    'gear':{'keys':{'left':'left','right':'right','tail':'tail'}},
                    'crash':{'provider':'gltf_extras','metadata_script':'','asset_node':''}},
        'authoring_sources':[], 'construction':{'version':1,'hinge_axis':'+X',
            'rotor':{'frame_node':'thrust_frame','geometry_ref':'thrust','axis':'+X'},
            'gear':[{'role':role,'node':node,'wrapper':'gear_'+role+'_wheel','geometry_ref':'articulations.'+node}
                    for role,node in [('left','wheel_left_axle'),('right','wheel_right_axle'),('tail','tailwheel_axle')]],
            'material_grow':[]}}]}


def main():
    p=argparse.ArgumentParser(); p.add_argument('--check',action='store_true'); args=p.parse_args()
    versions=(np.__version__, PIL.__version__, features.version('webp'), zlib.ZLIB_RUNTIME_VERSION)
    if versions != ('1.26.4','11.3.0','1.5.0','1.3'):
        raise SystemExit(f'Pinned NumPy, Pillow, libwebp, zlib required; got {versions}')
    outputs = []
    for key, label, stem, digest in FINISHES:
        path = SOURCE.with_name(f'extra300-v19-{stem}-lod2.glb')
        source = path.read_bytes()
        if sha(source) != digest: raise SystemExit(f'{label} owner source hash mismatch')
        doc, binary = read_glb(source)
        doc, binary = unpack(doc, decode_views(doc, binary))
        removed = rig(doc)
        glb = write_glb(doc, binary)
        record = geometry(doc, binary, glb, digest, removed)
        if key == 'base':
            data = record
            data['liveries'] = []
            target = OUT
        else:
            for field in ('articulations', 'thrust', 'datum'):
                if data[field] != record[field]: raise ValueError(f'{label} differs in {field}')
            data['inputs'][key + '_source'] = str(path.relative_to(ROOT))
            data['inputs'][key + '_source_sha256'] = digest
            target = OUT.with_stem(OUT.stem + '-' + key.replace('_', '-'))
        outputs.append((target, glb))
        data['liveries'].append({'id':key, 'label':label,
            'path':'res://' + str(target.relative_to(ROOT / 'app').as_posix()), 'glb_sha256':sha(glb)})
    json_data=(json.dumps(data,ensure_ascii=False,indent=2)+'\n').encode()
    gd=('# Generated by '+GENERATOR+'; do not edit.\nextends RefCounted\n\nconst DATA := '+
        json.dumps(data,ensure_ascii=False,indent='\t')+'\n').encode()
    registry=(json.dumps(bindings(),ensure_ascii=False,indent=2)+'\n').encode()
    for path,content in [*outputs,(GEOMETRY,json_data),(SCRIPT,gd),(BINDINGS,registry)]:
        if args.check:
            if not path.is_file() or path.read_bytes()!=content: raise SystemExit('stale output: '+str(path))
        elif not path.is_file() or path.read_bytes()!=content:
            path.parent.mkdir(parents=True,exist_ok=True);path.write_bytes(content)
    print(json.dumps(data['liveries'], indent=2))


if __name__=='__main__': main()
