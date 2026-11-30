"""Static GLB JSON census. Read a first-JSON-chunk file; no binary payload or asset code required."""
from collections import Counter, defaultdict
from hashlib import sha256
from pathlib import Path
import argparse
import json
import struct
import urllib.request

def census(path):
    data = path.read_bytes()
    d = json.loads(data)
    nodes, meshes, accessors, views, mats = (d[k] for k in ('nodes','meshes','accessors','bufferViews','materials'))
    scene = d['scenes'][d['scene']]
    seen = set()
    todo = list(scene['nodes'])
    while todo:
        idx = todo.pop()
        if idx in seen:
            raise ValueError(f'repeated node {idx}')
        seen.add(idx)
        todo.extend(nodes[idx].get('children', ()))
    primitives = [(n, p) for n in sorted(seen) if 'mesh' in nodes[n] for p in meshes[nodes[n]['mesh']]['primitives']]
    unique_meshes = {nodes[n]['mesh'] for n in seen if 'mesh' in nodes[n]}
    def triangles(p):
        assert p.get('mode', 4) == 4
        count = accessors[p.get('indices',p['attributes']['POSITION'])]['count']
        assert count % 3 == 0
        return count // 3
    def buffers(a):
        v = accessors[a]
        ids = {v['bufferView']} if 'bufferView' in v else set()
        if 'sparse' in v:
            ids.update(v['sparse'][k]['bufferView'] for k in ('indices','values'))
        return ids
    roles = defaultdict(set)
    for mesh in meshes:
        for p in mesh['primitives']:
            for k,a in p['attributes'].items():
                roles['ATTR_'+k].update(buffers(a))
            if 'indices' in p:
                roles['INDICES'].update(buffers(p['indices']))
            for t in p.get('targets', []):
                for k,a in t.items():
                    roles['MORPH_'+k].update(buffers(a))
    for a in d.get('animations', []):
        for s in a['samplers']:
            for k in ('input','output'):
                roles['ANIM'].update(buffers(s[k]))
    for s in d.get('skins', []):
        if 'inverseBindMatrices' in s:
            roles['SKIN'].update(buffers(s['inverseBindMatrices']))
    roles['IMAGES'].update(i['bufferView'] for i in d.get('images',[]) if 'bufferView' in i)
    all_used = set.union(*roles.values())
    assert len(all_used) == len(views) == sum(map(len, roles.values()))
    segments = sorted((v.get('byteOffset',0), v.get('byteOffset',0)+v['byteLength']) for v in views)
    assert all(v['buffer']==0 for v in views)
    assert all(b<=c for (_,b),(c,_) in zip(segments,segments[1:])), 'overlapping buffer ranges'
    def mname(p):return mats[p['material']]['name'] if 'material' in p else '<default>'
    return {
        'file':path.stem, 'generator':d['asset'].get('generator'), 'sha256_json_with_padding':sha256(data).hexdigest(),
        'counts':{k:len(d.get(k,[])) for k in ('scenes','nodes','meshes','materials','images','textures','skins','animations','accessors','bufferViews')},
        'root':[nodes[n].get('name') for n in scene['nodes']], 'reachable_nodes':len(seen), 'mesh_instances':sum('mesh'in nodes[n] for n in seen),
        'unique_meshes_reached':len(unique_meshes), 'primitive_instances':len(primitives), 'triangles':sum(triangles(p) for n,p in primitives),
        'positions_per_primitive_total':sum(accessors[p['attributes']['POSITION']]['count'] for n,p in primitives),
        'without_explicit_material':sum('material' not in p for _,p in primitives),
        'morphs':[{k:m.get(k) for k in ('name','weights','extras')} for m in meshes if any(p.get('targets') for p in m['primitives'])],
        'node_weights':[(n['name'],n['weights'])for n in nodes if 'weights' in n],
        'pivots':{n['name']:len(n.get('children',[])) for n in nodes if n.get('name','').startswith('Pivote_')},
        'canonical_names':[n['name'] for n in nodes if n.get('name','').lower() in ('airplane','propeller') or n.get('name','').lower().endswith('_hinge')],
        'node_extra_keys':dict(Counter(k for n in nodes for k in n.get('extras',{}))),
        'mesh_extra_keys':dict(Counter(k for m in meshes for k in m.get('extras',{}))),
        'used_material_extensions':d.get('extensionsUsed'), 'alpha_modes':dict(Counter(m.get('alphaMode','OPAQUE') for m in mats)),
        'source_buffer_bytes':d['buffers'][0]['byteLength'], 'view_bytes_by_role':{k:sum(views[i]['byteLength'] for i in ids) for k,ids in roles.items()},
        'largest_meshes':sorted([(sum(triangles(p) for p in meshes[nodes[n]['mesh']]['primitives']),nodes[n]['name']) for n in seen if 'mesh' in nodes[n]],reverse=True)[:12],
        'largest_prim':sorted([(triangles(p),nodes[n]['name'],mname(p)) for n,p in primitives],reverse=True)[:8],
        'animations':[{'name':a.get('name'), 'channels':len(a['channels']), 'samplers':len(a['samplers']), 'unique_targets':len({c['target']['node'] for c in a['channels']}), 'paths':dict(Counter(c['target']['path'] for c in a['channels'])), 'min':min(accessors[s['input']]['min'][0] for s in a['samplers']), 'max':max(accessors[s['input']]['max'][0] for s in a['samplers'])} for a in d.get('animations',[])],
    }

def verify_source(case, local, remote):
    raw = local.read_bytes()
    if len(raw) != case["json_chunk_length"] or sha256(raw).hexdigest() != case["json_chunk_sha256"]:
        raise ValueError("Padded first JSON chunk differs from its recorded source: " + local.name)
    if not remote:
        return
    end = len(raw) + 19
    url = case["source_url"] + "?openrc_json_length=" + str(len(raw))
    request = urllib.request.Request(url, headers={"Range": f"bytes=0-{end}", "Accept-Encoding": "identity"})
    with urllib.request.urlopen(request, timeout=25) as response:
        if response.status != 206 or response.headers.get("Content-Range") != case["response_prefix"]:
            raise ValueError("Server did not return the exact requested partial response")
        prefix = response.read(end + 2)
    if len(prefix) != end + 1 or sha256(prefix).hexdigest() != case["prefix_sha256"]:
        raise ValueError("GLB prefix changed")
    head = struct.pack("<4s4I", b"glTF", 2, case["total_glb_bytes"], len(raw), 0x4e4f534a)
    if prefix[:20] != head or prefix[20:] != raw:
        raise ValueError("Source GLB header/JSON does not match retained metadata")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Compare the computed summary to census.json")
    parser.add_argument("--verify-remote", action="store_true", help="Additionally check the original HTTP ranges")
    args = parser.parse_args()
    here = Path(__file__).resolve().parent
    manifest = json.loads((here / "header_manifest.json").read_bytes())
    summary = []
    for case in manifest["files"]:
        path = here / case["retained_json_file"]
        verify_source(case, path, args.verify_remote)
        record = census(path)
        roots = record.pop("root")
        record["root_count"] = len(roots)
        record["single_root_name"] = roots[0] if len(roots) == 1 else None
        summary.append(record)
    output = json.dumps(summary, ensure_ascii=False, indent=2) + "\n"
    if args.check:
        if output.encode("utf-8") != (here / "census.json").read_bytes():
            raise SystemExit("Census differs from the retained result")
        print("Verified three source metadata files and the census")
    else:
        print(output, end="")


if __name__ == "__main__":
    main()
