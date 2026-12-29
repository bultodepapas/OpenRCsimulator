"""Audit saved R4 assemblies and reimport their installed GLBs in clean scenes.

Run in background Blender with -- DIRECTORY, the body generator output root.
"""

import hashlib
import json
from pathlib import Path
import sys

import bpy
from mathutils import Vector

APP = Path(__file__).resolve().parents[2] / "app"
GAME = APP / "assets/vehicles/neve-360"
ROOT = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
FAMILY = json.loads((APP / "data/vehicle_paints.json").read_text())["vehicles"][
    "neve-360"
]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def check_assembly(path, report):
    bpy.ops.wm.open_mainfile(filepath=str(path), load_ui=False, use_scripts=False)
    scene = bpy.context.scene
    assert not bpy.data.libraries and scene.frame_end == 97
    mount = scene.objects["Body_lift_off"]
    assert mount.parent == scene.objects["Neve_360"]
    assert mount.matrix_world.translation.length < 1e-6
    parts = [
        ob for ob in mount.children_recursive if ob.type in ("MESH", "FONT", "CURVE")
    ]
    assert len(parts) == report["parts"], path
    maps = {}
    for part in parts:
        assert part.matrix_world.determinant() > 0, part.name
        if part.type == "MESH":
            assert part.data.uv_layers.active, part.name
        mat = part.active_material
        assert mat.use_backface_culling, mat.name
        for node in mat.node_tree.nodes:
            if node.type == "TEX_IMAGE" and node.outputs["Color"].is_linked:
                maps[node.image.name] = node.image
    for binding in FAMILY["base"].values():
        for key in ("normal_texture", "roughness_texture"):
            if key not in binding:
                continue
            source = APP / binding[key].removeprefix("res://")
            image = maps[source.name]
            assert image.colorspace_settings.name == "Non-Color"
            assert image.packed_file and hashlib.sha256(
                image.packed_file.data
            ).hexdigest() == digest(source)
    for side in ("L", "R"):
        shoe = scene.objects[f"Shoe_{side}_00"]
        scene.frame_set(1)
        original = shoe.matrix_world.translation.copy()
        scene.frame_set(45)
        assert (shoe.matrix_world.translation - original).length > 0.001
    assert not report["intersections"] and min(report["track_bound_mm"]) > 0
    print(
        path.stem,
        len(parts),
        "parts",
        len(maps),
        "packed maps",
        min(report["track_bound_mm"]),
        "mm",
    )


def reimport(path, factory):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    scene = bpy.context.scene
    body = scene.objects["Body"]
    assert (body.matrix_world.translation - Vector((0, 0, -0.062))).length < 0.000001
    assert body.matrix_world.determinant() > 0 and body.data.uv_layers.active
    assert 0.31 < body.dimensions.y < 0.42 and 0.14 < body.dimensions.x < 0.29
    names = {mat.name for mat in body.data.materials}
    assert set(FAMILY["base"]) <= names
    assert {
        "Neve_Light_Head",
        "Neve_Glass",
        "Neve_Vermilion" if factory else "Neve_Coach",
    } <= names
    if factory:
        assert len(scene.objects["Shoe"].data.materials) == 1
    else:
        assert [obj.name for obj in scene.objects if obj.type == "MESH"] == ["Body"]
    print(path.name, len(names), "surfaces", list(body.dimensions))


def main():
    manifest = json.loads((GAME / "source-manifest.json").read_text())
    spec = json.loads((APP / "data/vehicles/ground/neve_360.json").read_text())[
        "geometry_source"
    ]
    assert digest(GAME / "neve_360.glb") == manifest["glb_sha256"] == spec["glb_sha256"]
    reimport(GAME / "neve_360.glb", True)
    for option in [{"id": "vermilion"}, *FAMILY["skins"]]:
        key = option["id"]
        folder = ROOT / key
        report = json.loads((folder / "fit.json").read_text())
        assert report["source_sha256"] == manifest["source_sha256"]
        check_assembly(folder / (key + ".blend"), report)
        if "body_scene" in option:
            path = APP / option["body_scene"].removeprefix("res://")
            assert digest(path) == digest(folder / path.name) == report["glb_sha256"]
            reimport(path, False)
    print("Névé collection passed")


if __name__ == "__main__":
    main()
