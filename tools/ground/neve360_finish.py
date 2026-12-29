"""Match Blender inspection materials to the high-detail Godot paint recipe."""

from pathlib import Path
import json

import bpy

import export_neve360 as game

APP = Path(__file__).resolve().parents[2] / "app"


def studio(key, parts):
    """Pack inspection maps into the blend. Game maps remain shared and optional."""
    registry = json.loads((APP / "data/vehicle_paints.json").read_text())
    family = registry["vehicles"]["neve-360"]
    overrides = next(
        (skin["materials"] for skin in family["skins"] if skin["id"] == key), {}
    )
    copies = {}
    for obj in parts:
        slot = game.material_key(obj, "Body")
        name = "Neve_" + slot
        source = obj.active_material
        if obj.type == "MESH":
            if obj.data.users > 1:
                obj.data = obj.data.copy()
            game.project(obj.data, [slot], obj.matrix_world)
        if name not in family["base"] and name not in overrides:
            continue
        if source not in copies:
            mat = source.copy()
            mat["neve_finish"] = slot
            mat.use_backface_culling = True
            recipe = {**family["base"].get(name, {}), **overrides.get(name, {})}
            nodes = mat.node_tree.nodes
            connect = mat.node_tree.links.new
            inputs = nodes["Principled BSDF"].inputs
            for field, pin in (
                ("metallic", "Metallic"),
                ("roughness", "Roughness"),
                ("clearcoat", "Coat Weight"),
                ("clearcoat_roughness", "Coat Roughness"),
            ):
                if field in recipe:
                    inputs[pin].default_value = recipe[field]
            if "albedo" in recipe:
                color = recipe["albedo"]
                rgb = tuple(
                    (int(color[i : i + 2], 16) / 255) ** 2.2 for i in (1, 3, 5)
                ) + (1,)
                inputs["Base Color"].default_value = mat.diffuse_color = rgb
            for channel in ("normal", "roughness"):
                path = recipe.get(channel + "_texture")
                if not path:
                    continue
                image = bpy.data.images.load(
                    str(APP / path.removeprefix("res://")), check_existing=True
                )
                if not image.packed_file:
                    image.colorspace_settings.name = "Non-Color"
                    image.pack()
                tex = nodes.new("ShaderNodeTexImage")
                tex.image = image
                if channel == "normal":
                    normal = nodes.new("ShaderNodeNormalMap")
                    normal.inputs["Strength"].default_value = recipe["normal_scale"]
                    connect(tex.outputs["Color"], normal.inputs["Color"])
                    connect(normal.outputs["Normal"], inputs["Normal"])
                    tex.location, normal.location = (-950, -390), (-560, -390)
                else:
                    multiply = nodes.new("ShaderNodeMath")
                    multiply.operation = "MULTIPLY"
                    multiply.inputs[1].default_value = recipe["roughness"]
                    connect(tex.outputs["Color"], multiply.inputs[0])
                    connect(multiply.outputs[0], inputs["Roughness"])
                    tex.location, multiply.location = (-950, 290), (-560, 290)
            copies[source] = mat
        obj.active_material = copies[source]
