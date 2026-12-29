"""Inspect a reopened master or reimport a GLB. Report contacts in assembly space."""
import bmesh
import bpy
from mathutils.bvhtree import BVHTree
from pathlib import Path
import json
import sys

out = Path(sys.argv[sys.argv.index("--")+1]).resolve()
exchange = out.suffix.lower() == ".glb"
if exchange:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(out))
else:
    assert len(bpy.data.scenes) == 5
    assert all(im.packed_file for im in bpy.data.images if im.source == 'FILE')
    print("Scenes:", list(bpy.data.scenes.keys()))
    for sc in bpy.data.scenes:
        print(sc.name, sc.camera.name, len(sc.view_layers[0].objects))
for name in ("airplane", "propeller", "rudder_hinge", "elevator_hinge",
             "aileron_R_hinge", "aileron_L_hinge", "wheel_tail", "wheel_L", "wheel_R"):
    assert name in bpy.data.objects, name

skin = bpy.data.objects["Taut sides and belly"].data
for side, direction in (("port", -1), ("starboard", 1)):
    broadside = [p for p in skin.polygons if p.normal.x*direction > .98 and p.area > .001]
    assert broadside and all(skin.materials[p.material_index].name == "Print • "+side
                             for p in broadside), f"Missing {side} print"

trees, boxes = {}, {}
issues = []
tris = 0
dg = bpy.context.evaluated_depsgraph_get()
for obj in bpy.context.scene.objects:
    if obj.type != "MESH" or obj.name == "Floor":
        continue
    assert obj.matrix_world.determinant() > 0, obj.name
    ev = obj.evaluated_get(dg)
    me = ev.to_mesh()
    me.calc_loop_triangles()
    tris += len(me.loop_triangles)
    bm = bmesh.new()
    bm.from_mesh(me)
    if exchange:
        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=.0000005)
    open_edges = sum(not e.is_manifold for e in bm.edges)
    if open_edges or bm.calc_volume(signed=True) <= 0:
        issues.append([obj.name, open_edges, bm.calc_volume(signed=True)])
    bm.free()
    xyz = [obj.matrix_world @ v.co * 1000 for v in me.vertices]
    boxes[obj.name] = [[min(row), max(row)] for row in zip(*xyz)]
    if not exchange:
        trees[obj.name] = BVHTree.FromPolygons(xyz, [t.vertices[:] for t in me.loop_triangles],
                                               all_triangles=True, epsilon=.025)
    ev.to_mesh_clear()

bounds = [[min(x[i][0] for x in boxes.values()), max(x[i][1] for x in boxes.values())] for i in range(3)]
assert all(abs(a-b) < .1 for a, b in zip(bounds[0]+bounds[1], [-750, 750, -1585, 0])), bounds
clusters = []
if not exchange:
    links = {name: set() for name in trees}
    nearby = []
    for name in sorted(boxes, key=lambda k: boxes[k][1][0]):
        b = boxes[name]
        nearby = [k for k in nearby if boxes[k][1][1] >= b[1][0]-.05]
        for other in nearby:
            if any(a[1]+.05 < c[0] or a[0] > c[1]+.05 for a, c in zip(b, boxes[other])):
                continue
            if trees[name].overlap(trees[other]):
                links[name].add(other)
                links[other].add(name)
        nearby.append(name)
    remaining = set(links)
    while remaining:
        todo = [remaining.pop()]
        found = []
        while todo:
            n = todo.pop()
            found.append(n)
            new = links[n].intersection(remaining)
            remaining.difference_update(new)
            todo.extend(new)
        clusters.append(sorted(found))
    clusters.sort(key=len, reverse=True)
report = dict(meshes=len(boxes), triangles=tris, bounds_mm=bounds, non_solid=issues,
              contact_groups=[len(c) for c in clusters], inspect=clusters[1:])
print(json.dumps(report)[:3000])
out.with_suffix(".audit.json" if not exchange else ".exchange.json").write_text(
    json.dumps(report, indent=2)+"\n")
assert not issues, "Non-solid meshes in the evaluated model"
assert exchange or len(clusters) == 1, "Detached or completely enclosed parts require inspection"
