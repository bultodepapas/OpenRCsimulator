# Blender Python without a window

Use this page when you write or change a generator. Every fact was tested with our Blender 5.2.2 LTS on 2026-12-25, unless a line says otherwise. Test again after a Blender upgrade.

## Run a script

```sh
blender -b --factory-startup --python-exit-code 1 --python build.py -- --out model.glb
```

- Put `--python-exit-code 1` **before** `--python`. After it, or without it, a script that fails still exits with 0.
- Everything after `--` belongs to your script.
- Start from an empty scene with `bpy.ops.wm.read_factory_settings(use_empty=True)`.
- Blender's Python has `numpy` and `OpenImageIO`. It has no `PIL`, `scipy`, `cv2` or `shapely`, so do that work in a separate script.

**Check:** the exit code is 0 and the output file is new. Then open the file and read it.

## Build meshes in this order

1. Create the geometry, weld it and make the cuts.
2. Mirror, triangulate and turn faces outward.
3. Mark sharp edges.
4. Set exact normals last, with `mesh.normals_split_custom_set()`.

**Use exact normals when** a large smooth skin has cut-outs. Otherwise the reflections follow the triangles left by each cut.

Later mesh changes can spoil exact normals without a warning. In our tests, a step done afterwards moved them by this much:

| Step done after setting normals | Largest error |
| --- | --- |
| None: saved, reloaded or exported to GLB | 0.03–0.04° |
| `set_sharp_from_angle()` | 11–13° |
| Triangulate | 6° |
| Turn faces around | 1° on smooth faces, 21° on flat ones |

If a later step cannot be avoided, save the normals first and write them back afterwards. Reverse those of any face you turned.

**Check:** read `mesh.corner_normals` at the end and compare it with the normals you asked for.

## Cut with booleans

**Use when** an opening crosses a finished surface. Close both meshes first.

| Solver | With closed meshes | With an open cutter |
| --- | --- | --- |
| `EXACT` (default) | Right volume | Right if the opening stays outside the part. Otherwise wrong volume and open edges |
| `FLOAT` | Right volume | The same as `EXACT` here, and once a broken shape |
| `MANIFOLD` | Right volume | Leaves the part uncut, with only a log warning |

**Check:** compare the volume before and after each cut, and count open edges.

```python
import bmesh


def solid(mesh):
    """Signed volume and number of open or shared-by-three edges. A closed part facing outward has volume > 0 and 0 edges."""
    bm = bmesh.new()
    bm.from_mesh(mesh)
    result = bm.calc_volume(signed=True), sum(not e.is_manifold for e in bm.edges)
    bm.free()
    return result
```

## Check every build

- **Faces point outward.** A new material hides the problem, because Blender draws both sides and marks the GLB `doubleSided`. Set `material.use_backface_culling = True` in previews. For open sheets such as glass and skirts, use `face_outside()` in the P-51's [p51lib.py](../../../../assets/aircraft/p51d-mustang-120/blender/p51lib.py).
- **Mirrored parts are not inside out.** `mesh.transform()` with a negative scale turns them inside out: call `mesh.flip_normals()` after it. The Apply Scale operator corrects this itself. List objects whose `matrix_world.determinant()` is negative.
- **No part floats.** Sink each small part slightly into the one that holds it, then list the parts that touch nothing:

```python
import bpy
from mathutils.bvhtree import BVHTree


def floating(objects, root):
    """Names of the parts that do not reach root through a chain of touching surfaces. Also lists parts buried whole."""
    dg = bpy.context.evaluated_depsgraph_get()
    trees = {}
    for ob in objects:
        ev = ob.evaluated_get(dg)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        points = [ob.matrix_world @ v.co for v in me.vertices]
        trees[ob.name] = BVHTree.FromPolygons(points, [tuple(t.vertices) for t in me.loop_triangles])
        ev.to_mesh_clear()
    seen, todo = {root.name}, [root.name]
    while todo:
        here = todo.pop()
        for name, tree in trees.items():
            if name not in seen and trees[here].overlap(tree):
                seen.add(name)
                todo.append(name)
    return sorted(set(trees) - seen)
```

- **The GLB is right.** Import the exported file into an empty scene. Check node names, size in metres and triangle count there. The export splits vertices at sharp edges and UV seams, so weld a copy before you look for open edges.

Unchanged input should give an identical file. Two exports of the same scene had the same SHA-256.

## Textures

**Use when** a generator bakes or paints images that go into a GLB.

- Bake color to a normal 8-bit image tagged sRGB. Tag roughness, metal and normal maps `Non-Color`.
- A 32-bit float image can export too dark. It did when we called `image.pack()` first, or when its color space was wrong: a gray of 124 became 51.
- glTF carries images and plain Principled values, not node networks. Bake procedural materials first.

**Check:** read a few pixels from the image inside the exported GLB.

## Render outline masks

**Use when** you compare a model with a drawing or photo.

Set `scene.render.film_transparent = True` and save RGBA PNG. Take `alpha > 0.5` as the mask. Turning RGBA into RGB first makes the empty background part of the shape. Cycles on the CPU with one sample is enough and needs no display.

## Advice from older Blender versions

Most public examples are older than 5.0. If one fails, look here, then use `search_api_docs`.

| Older code | Blender 5.2 |
| --- | --- |
| `mesh.use_auto_smooth`, `calc_normals_split()` | `set_sharp_from_angle()`, `corner_normals` |
| Engine `BLENDER_EEVEE_NEXT` | `BLENDER_EEVEE` |
| Boolean solver `FAST` | `FLOAT` |
| `scene.node_tree` for the compositor | `scene.compositing_node_group` |
| `action.fcurves` | `bpy_extras.anim_utils.action_get_channelbag_for_slot(action, slot).fcurves` |
| `modifier["Socket_2"] = 2.0` | `modifier.properties.inputs.Socket_2.value = 2.0` |
| Noise output `Fac` | `Factor` |
| Principled `Specular`, `Transmission`, `Clearcoat` | `Specular IOR Level`, `Transmission Weight`, `Coat Weight` |
| `material.use_nodes = True` | Not needed: new materials have nodes |

Blender 5.3 is out, but we stay on 5.2 LTS. Its new functions do not exist here.

## Where this comes from

Tests of our own, the official [Python API release notes](https://developer.blender.org/docs/release_notes/) and the manual bundled with the [Blender MCP](../../../../tools/blender/README.md). These skills pointed us to things worth testing. The code and text are ours.

- [EL4CTEO/blender-skills](https://github.com/EL4CTEO/blender-skills) (MIT): list of API changes.
- [Blender Kiln](https://github.com/elithril/blender-kiln) (MIT): dark textures from float images. Our test shows it happens only in the cases above.
- [kajisho5/blender-skill](https://github.com/kajisho5/blender-skill) (MIT): split vertices give false open edges.
- [MartinRapcan/blender-claude-skill](https://github.com/MartinRapcan/blender-claude-skill) (MIT): floating and mirrored parts.
