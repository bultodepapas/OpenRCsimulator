"""Bake the Névé R4 inspection model into a neutral, pivoted Godot GLB."""

import hashlib
import json
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

DATUM = Vector((0, 0, 0.062))
PIVOTS = ("Sprocket_", "Idler_", "Tensioner_", "Arm_", "Rocker_", "Roller_")
REAR = (
    "Rear housing",
    "Rear pad",
    "Rear lamp bezel",
    "Brake strip",
    "Rear plaque",
    "360   /   DUAL",
)
WHITE = (1, 1, 1, 1)
# Keep the underlying colours on the vertices, but give these three surfaces
# independent finish maps. Only the removable shell uses the new draw groups.
TRIM = {
    "Machined alloy": "Alloy",
    "Gunmetal": "Alloy",
    "Anodized amber": "Alloy",
    "EPDM": "Rubber",
    "Graphite": "Composite",
}
TILES = {"Alloy": 0.16, "Rubber": 0.08, "Composite": 0.115}


def project(mesh, slots, transform=None):
    """Box-project tileable grain in assembled metres, never the lettering."""
    layer = mesh.uv_layers.new(name="Finish")
    coords = [transform @ v.co if transform else v.co for v in mesh.vertices]
    basis = transform.to_3x3().inverted().transposed() if transform else None
    for polygon in mesh.polygons:
        normal = basis @ polygon.normal if basis else polygon.normal
        axis = max(range(3), key=lambda i: abs(normal[i]))
        u, v = ((1, 2), (0, 2), (0, 1))[axis]
        tile = TILES.get(slots[polygon.material_index], 0.1)
        flip = -1 if (normal[axis] < 0) != (axis == 1) else 1
        for index in polygon.loop_indices:
            p = coords[mesh.loops[index].vertex_index]
            layer.data[index].uv = (flip * p[u] / tile, p[v] / tile)


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def binding(part):
    section = part.users_collection[0].name[:2]
    parent = part.parent
    if section == "03":
        if parent.name == "Shoe_L_00" and not part.name.startswith("Cleat rivet"):
            return "Shoe", parent
        return None
    if section == "02" and parent.name.startswith(PIVOTS):
        name = parent.name
        if name.startswith("Roller_"):
            name = name.replace("-1", "_A").replace("1", "_B")
        return name, parent
    if part.name.startswith(REAR):
        return "Bumper_R", None
    if section == "07":
        return "Bumper_F", None
    if section in ("05", "06"):
        return "Body", None
    if section in ("01", "02", "04"):
        # The inspection model keeps complete internal gears, races and shims.
        if section == "04" and (
            parent.name.startswith(("Rotor_", "Countershaft_", "Sprocket_"))
            or part.name.startswith(
                ("Bearing_", "Final_", "Intermediate_", "Pinion_", "Compound_")
            )
        ):
            return None
        return "Frame", None
    return None


def material_key(part, group):
    if "neve_finish" in part.active_material:
        return part.active_material["neve_finish"]
    name = part.active_material.name
    if group == "Body" and name in TRIM:
        return TRIM[name]
    if name == "Vermilion enamel" and group == "Body":
        return "Vermilion"
    if name == "Smoked glazing":
        return "Glass"
    if name == "Running lights":
        return "Light_Head"
    if name == "Stop lamps":
        return (
            "Light_Backup" if part.matrix_world.translation.z < 0.099 else "Light_Tail"
        )
    return "Hardware"


def finish(key):
    if key in ("Glass", "Vermilion"):
        source = "Smoked glazing" if key == "Glass" else "Vermilion enamel"
        material = bpy.data.materials[source].copy()
    else:
        material = bpy.data.materials.new(key)
        material.use_nodes = True
        bsdf = material.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = WHITE
        metal, rough = {
            "Alloy": (0.78, 0.29),
            "Rubber": (0.0, 0.59),
            "Composite": (0.18, 0.26),
        }.get(key, (0.24, 0.41))
        bsdf.inputs["Metallic"].default_value = metal
        bsdf.inputs["Roughness"].default_value = rough
    material.name = "Neve_" + key
    material.use_backface_culling = True
    return material


def cube(bm, lower, upper):
    mid = (lower + upper) * 0.5
    scale = Matrix.Diagonal((*list(upper - lower), 1))
    bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Translation(mid) @ scale)


def bake(name, pivot, parts, graph, materials):
    verts, faces, colors, indices, slots = [], [], [], [], []
    origin = pivot.matrix_world.translation if pivot else Vector()
    base = Matrix.Translation(-origin)
    if name == "Shoe":
        base = pivot.matrix_world.inverted()

    def append(bm, transform, key, rgba):
        if key not in slots:
            slots.append(key)
        offset = len(verts)
        bm.verts.index_update()
        verts.extend(transform @ v.co for v in bm.verts)
        colors.extend(list(rgba) * len(bm.verts))
        faces.extend(tuple(offset + v.index for v in face.verts) for face in bm.faces)
        indices.extend([slots.index(key)] * len(bm.faces))
        bm.free()

    for part in parts:
        key = material_key(part, name)
        rgba = (
            part.active_material.diffuse_color
            if key == "Hardware" or key in TILES
            else WHITE
        )
        bm = bmesh.new()
        if name == "Shoe":
            cube(bm, Vector(part.bound_box[0]), Vector(part.bound_box[6]))
        else:
            evaluated = part.evaluated_get(graph)
            bm.from_mesh(evaluated.to_mesh())
            evaluated.to_mesh_clear()
            if part.type == "MESH":
                bmesh.ops.dissolve_limit(
                    bm,
                    angle_limit=math.radians(20),
                    verts=list(bm.verts),
                    edges=list(bm.edges),
                )
        append(bm, base @ part.matrix_world, key, rgba)

    if name == "Shoe":
        # The two cord bands overlap slightly on the drive and idler arcs.
        for x in (-0.032, 0.032):
            bm = bmesh.new()
            cube(
                bm,
                Vector((x - 0.006, -0.0073, -0.00274)),
                Vector((x + 0.006, 0.0073, 0.001)),
            )
            append(
                bm,
                Matrix.Identity(4),
                "Hardware",
                bpy.data.materials["EPDM"].diffuse_color,
            )

    mesh = bpy.data.meshes.new(name + "_Game")
    mesh.from_pydata(verts, [], faces)
    for key in slots:
        if key not in materials:
            materials[key] = finish(key)
        mesh.materials.append(materials[key])
    mesh.polygons.foreach_set("material_index", indices)
    mesh.polygons.foreach_set("use_smooth", [True] * len(faces))
    mesh.set_sharp_from_angle(angle=math.radians(42))
    if name == "Body":
        project(mesh, slots)
    color = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="POINT")
    color.data.foreach_set("color", colors)
    mesh.update()
    if name in bpy.data.objects:
        bpy.data.objects[name].name = "Source_" + name
    out = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(out)
    out.location = Vector() if name == "Shoe" else origin - DATUM
    out.select_set(True)


def main():
    dest = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
    dest.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    scene.frame_set(1)
    bpy.ops.object.select_all(action="DESELECT")
    graph = bpy.context.evaluated_depsgraph_get()
    groups, materials = {}, {}
    for part in scene.objects:
        if (
            part.type not in ("MESH", "FONT", "CURVE")
            or not part.parent
            or not part.active_material
        ):
            continue
        group = binding(part)
        if group:
            groups.setdefault(group, []).append(part)
    for (name, pivot), parts in groups.items():
        bake(name, pivot, parts, graph, materials)
    output = dest / "neve_360.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(output),
        export_apply=True,
        export_format="GLB",
        use_selection=True,
        export_animations=False,
        export_yup=True,
        export_vertex_color="ACTIVE",
    )
    data = output.read_bytes()
    gltf = json.loads(data[20 : 20 + int.from_bytes(data[12:16], "little")])
    triangles = {
        node["name"]: sum(
            gltf["accessors"][p["indices"]]["count"] // 3
            for p in gltf["meshes"][node["mesh"]]["primitives"]
        )
        for node in gltf["nodes"]
    }
    assert len(triangles) == len(groups) and "Shoe" in triangles
    manifest = {
        "source": "Original OpenRC Neve360.blend R4, tools/ground/neve360.py",
        "body_generator": "tools/ground/neve360_bodies.py",
        "source_sha256": sha(bpy.data.filepath),
        "exporter": "tools/ground/export_neve360.py",
        "blender": bpy.app.version_string,
        "glb_sha256": sha(output),
        "datum_m": round(DATUM.z, 3),
        "triangles": triangles,
        "instanced_triangles": sum(triangles.values()) + 103 * triangles["Shoe"],
    }
    (dest / "source-manifest.json").write_text(
        json.dumps(manifest, indent=2, sort_keys=True) + "\n"
    )
    print(manifest)


if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from neve360_bodies import trail

    trail()
    main()
