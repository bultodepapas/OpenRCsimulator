"""Generate paint kits from the verified stock or prepared aircraft scenes.

Run in Blender 5.2.2: blender --background --factory-startup
    --python-exit-code 1 --python tools/skins/build_skin_kits.py -- [family ...]
"""

from collections import Counter
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import struct
import sys
import tempfile
import zipfile
import zlib

import bpy


ROOT = Path(__file__).resolve().parents[2]
REGISTRY = ROOT / "app/assets/skin-kit/models.json"
EXPORTER = ROOT / "tools/skins/export_openrc_skin.py"
IMAGE_PACKER = ROOT / "tools/skins/pack_image.py"
GUIDE = ROOT / "app/assets/skin-kit/guide.html"
LOCALES = ROOT / "tools/skins/locales"
ASSET_RIGHTS = {
    "moonrunner-x99": ROOT / "app/assets/aircraft/skywalker-x8",
    "turbo-lumber-evolution": ROOT / "app/assets/aircraft/turbo-lumber-evolution",
}
ASSET_NOTICES = ROOT / "app/assets/aircraft-notices"
EXTRA_EP_NOTICE = ROOT / "tools/skins/licenses/extra-300-electric.txt"
TWIN_PORTER_NOTICE = ROOT / "tools/skins/licenses/guaro3d-twin-porter.txt"
RIGHTS_WARNING = ("This kit is technically editable. Its beta distribution notice does not "
                  "establish permission to modify the asset or distribute modifications. "
                  "See BETA-DISTRIBUTION.txt and ASSET-LICENSE.txt.\n")
LANGUAGES = (("en", "English"), ("es", "Español"), ("de", "Deutsch"),
             ("fr", "Français"), ("it", "Italiano"), ("ja", "日本語"),
             ("pt_BR", "Português (Brasil)"), ("ru", "Русский"), ("zh_Hans", "简体中文"))


def quickstart():
    lines = ["OpenRC — guide.html", ""]
    for language, native_name in LANGUAGES:
        data = json.loads((LOCALES / f"{language}.json").read_text(encoding="utf-8"))
        lines.extend([f"{native_name} — {data['title']}", f"guide.html — {data['title']}",
                      data["get_body"], "", data["image_title"], data["image_body"],
                      data["image_steps"], data["image_limits"], ""])
    lines += ["Python 3:", 'python pack_image.py --output my-design.orskin --label "My design"', ""]
    return "\n".join(lines)


def local_path(path):
    if not path.startswith("res://"):
        raise ValueError("Registry paths must use res://")
    result = (ROOT / "app" / path[6:]).resolve()
    if not result.is_relative_to((ROOT / "app").resolve()):
        raise ValueError("Registry path escapes app/")
    return result


def validate_paint_sizes(paints):
    """Bound all editable images and require explicitly proportional reductions."""
    if not isinstance(paints, list) or not paints:
        raise ValueError("The kit needs paint image groups")
    total = 0
    for group in paints:
        width, height = group.get("width"), group.get("height")
        if type(width) is not int or type(height) is not int or not (1 <= width <= 4096 and 1 <= height <= 4096):
            raise ValueError("Paint image dimensions must be integers from 1 to 4096")
        total += width * height
        sw, sh = group.get("source_width"), group.get("source_height")
        if (sw is None) != (sh is None):
            raise ValueError("Reduced paint requires both source dimensions")
        if sw is not None:
            if (type(sw) is not int or type(sh) is not int or sw < width or sh < height or
                    (sw == width and sh == height) or sw * height != sh * width):
                raise ValueError("Reduced paint must retain its declared source aspect ratio")
    if total > 16_777_216:
        raise ValueError("Combined paint images exceed the player skin pixel limit")


def add_zip_file(archive, name, data):
    info = zipfile.ZipInfo(name, (2020, 1, 1, 0, 0, 0))
    info.compress_type = zipfile.ZIP_DEFLATED
    info.external_attr = 0o644 << 16
    archive.writestr(info, data)


def blender_glb(data, scratch, paint_names):
    """Prepare import-only identities and translate Godot node visibility.

    The source bytes remain unchanged. The returned names must be hidden along
    with their descendants after import, preserving the preview hierarchy.
    """
    length, kind = struct.unpack_from("<II", data, 12)
    if data[:4] != b"glTF" or struct.unpack_from("<I", data, 4)[0] != 2 or kind != 0x4E4F534A:
        raise ValueError("Expected a glTF JSON chunk")
    document = json.loads(data[20:20 + length])
    materials = document.get("materials", [])
    original_names = [m.get("name", "") for m in materials]
    counts = Counter(original_names)
    if not materials or any(counts[name] != 1 for name in paint_names):
        raise ValueError("Every paint material must have a unique source identity")
    assigned = set(name for name in original_names if name)
    names = []
    changed = False
    for index, material in enumerate(materials):
        name = original_names[index]
        if not name or counts[name] > 1:
            name = f"__openrc_kit_material_{index:04d}"
            if name in assigned:
                raise ValueError("Generated preview material name collides with a source material")
            assigned.add(name)
            material["name"] = name
            changed = True
        names.append(name)
    # glTF permits primitives without a material. Give the Blender-only
    # preview the equivalent glTF default so its editable starter has no empty
    # slots; the shipped aircraft and paint whitelist stay untouched.
    implicit = [primitive for mesh in document.get("meshes", [])
                for primitive in mesh.get("primitives", []) if "material" not in primitive]
    if implicit:
        name = "__openrc_kit_default_material"
        if name in assigned:
            raise ValueError("Generated default material name collides with a source material")
        index = len(materials)
        materials.append({"name": name})
        for primitive in implicit:
            primitive["material"] = index
        names.append(name)
        changed = True
    # The importer creates only materials referenced by primitives by default.
    # The starter baseline must likewise describe materials actually on meshes:
    # an unused glTF declaration cannot be recovered from a material slot.
    used = set()
    for mesh in document.get("meshes", []):
        for primitive in mesh.get("primitives", []):
            index = primitive["material"]
            if type(index) is not int or not 0 <= index < len(names):
                raise ValueError("A primitive references an invalid material")
            used.add(index)
    names = [name for index, name in enumerate(names) if index in used]
    if not set(paint_names).issubset(names):
        raise ValueError("Every paint material must be used by a source primitive")
    extension = "KHR_node_visibility"
    hidden = []
    if extension in document.get("extensionsUsed", []):
        changed = True
        for node in document.get("nodes", []):
            extensions = node.get("extensions", {})
            if extension in extensions:
                state = extensions.pop(extension)
                if not isinstance(state, dict) or not isinstance(state.get("visible", True), bool):
                    raise ValueError("Unsupported node visibility record")
                if not state.get("visible", True):
                    if not node.get("name"):
                        raise ValueError("A hidden source node has no name")
                    hidden.append(node["name"])
                if not extensions:
                    node.pop("extensions", None)
        for key in ("extensionsUsed", "extensionsRequired"):
            if key in document:
                document[key] = [item for item in document[key] if item != extension]
                if not document[key]:
                    del document[key]
    if not changed:
        return None, hidden, names
    encoded = json.dumps(document, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    encoded += b" " * (-len(encoded) % 4)
    tail = data[20 + length:]
    total = 20 + len(encoded) + len(tail)
    path = Path(scratch) / "blender-import.glb"
    path.write_bytes(b"glTF" + struct.pack("<II", 2, total) +
                     struct.pack("<II", len(encoded), 0x4E4F534A) + encoded + tail)
    return path, hidden, names


def _clip_line(start, end, tile_x, tile_y):
    """Clip a UV segment to one repeat tile and map it to the base image."""
    x, y = start
    dx, dy = end[0] - x, end[1] - y
    lo, hi = 0.0, 1.0
    for p, q in ((-dx, x - tile_x), (dx, tile_x + 1 - x),
                 (-dy, y - tile_y), (dy, tile_y + 1 - y)):
        if p == 0:
            if q < 0:
                return None
        elif p < 0:
            lo = max(lo, q / p)
        else:
            hi = min(hi, q / p)
        if lo > hi:
            return None
    return ((x + dx * lo - tile_x, y + dy * lo - tile_y),
            (x + dx * hi - tile_x, y + dy * hi - tile_y))


def uv_boundary_png(materials, width, height, repeat=True):
    """Rasterize stock UV boundary edges, including UVs in repeated tiles."""
    edges = Counter()
    for obj in bpy.data.objects:
        if obj.type != "MESH" or not obj.data.uv_layers:
            continue
        layer = obj.data.uv_layers.active.data
        for face in obj.data.polygons:
            if face.material_index >= len(obj.material_slots) or obj.material_slots[face.material_index].material not in materials:
                continue
            points = [tuple(layer[index].uv) for index in face.loop_indices]
            if any(not math.isfinite(v) for point in points for v in point):
                raise ValueError(f"{obj.name}: UV contains a non-finite value")
            for index, start in enumerate(points):
                end = points[(index + 1) % len(points)]
                if start != end:
                    edges[(obj.name, *sorted((start, end)))] += 1
    if not edges:
        raise ValueError("Paint surfaces have no usable UV boundaries")
    pixels = bytearray([255]) * width * height
    drawn = 0
    interior = 0

    def draw_line(start, end, value):
        nonlocal drawn, interior
        x0 = round(max(0, min(1, start[0])) * (width - 1))
        y0 = round((1 - max(0, min(1, start[1]))) * (height - 1))
        x1 = round(max(0, min(1, end[0])) * (width - 1))
        y1 = round((1 - max(0, min(1, end[1]))) * (height - 1))
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
        error = dx + dy
        while True:
            pixels[y0 * width + x0] = min(pixels[y0 * width + x0], value)
            drawn += 1
            if 1 < x0 < width - 2 and 1 < y0 < height - 2:
                interior += 1
            if x0 == x1 and y0 == y1:
                return
            twice = 2 * error
            if twice >= dy:
                error += dy
                x0 += sx
            if twice <= dx:
                error += dx
                y0 += sy

    def rasterize(start, end, value):
        if not repeat:
            start = tuple(max(0, min(1, v)) for v in start)
            end = tuple(max(0, min(1, v)) for v in end)
        x0, x1 = math.floor(min(start[0], end[0])), math.floor(max(start[0], end[0]))
        y0, y1 = math.floor(min(start[1], end[1])), math.floor(max(start[1], end[1]))
        if (x1 - x0 + 1) * (y1 - y0 + 1) > 256:
            raise ValueError("UV edge spans too many repeat tiles")
        for tx in range(x0, x1 + 1):
            for ty in range(y0, y1 + 1):
                segment = _clip_line(start, end, tx, ty)
                if segment:
                    draw_line(*segment, value)

    for (_, start, end), count in edges.items():
        if count != 2:
            rasterize(start, end, 0)
    if interior < 20:
        # A full-tile cylinder can have its entire island boundary on the
        # image border. Include real internal UV edges so its reference is
        # useful without inventing islands.
        for (_, start, end), count in edges.items():
            if count == 2:
                rasterize(start, end, 160)
    if not drawn:
        raise ValueError("Paint surfaces produced an empty UV reference")

    def chunk(kind, data):
        checksum = zlib.crc32(data, zlib.crc32(kind)) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", checksum)

    rows = b"".join(b"\0" + pixels[row * width:(row + 1) * width] for row in range(height))
    header = struct.pack(">IIBBBBB", width, height, 8, 0, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b"")


def clear_file_browser_paths(workspaces):
    """Avoid saving the author's local file-browser location in player kits."""
    for workspace in workspaces:
        for screen in workspace.screens:
            for area in screen.areas:
                # Inactive spaces are serialized along with the visible space.
                for space in area.spaces:
                    if space.type == "FILE_BROWSER" and space.params is not None:
                        space.params.directory = b"//"
                        space.params.filename = ""


def bake_film_mapping(material, image_node):
    """Match the Big Gasser's stock UV scale and offset in the Blender starter.

    Godot keeps the material transform when replacing the albedo texture. The
    exporter and UV guide need those same sampling coordinates in the mesh.
    """
    mapping = image_node.inputs["Vector"].links[0].from_node
    if (mapping.type != "MAPPING" or mapping.vector_type != "POINT" or
            any(mapping.inputs["Rotation"].default_value)):
        raise ValueError(f"Unsupported film mapping for {material.name}")
    offset = mapping.inputs["Location"].default_value
    scale = mapping.inputs["Scale"].default_value
    for mesh in bpy.data.meshes:
        if material.name not in mesh.materials:
            continue
        uv = mesh.uv_layers.active.data
        for face in mesh.polygons:
            if mesh.materials[face.material_index] == material:
                for index in face.loop_indices:
                    u, v = uv[index].uv
                    uv[index].uv = (u * scale.x + offset.x, v * scale.y + offset.y)
    for node in material.node_tree.nodes:
        if node.type == "TEX_IMAGE" and node.inputs["Vector"].is_linked:
            link = node.inputs["Vector"].links[0]
            other = link.from_node
            if (other.type != "MAPPING" or other.vector_type != "POINT" or
                    any(other.inputs["Rotation"].default_value) or
                    other.inputs["Location"].default_value != offset or
                    other.inputs["Scale"].default_value != scale):
                raise ValueError(f"Inconsistent film mapping for {material.name}")
            material.node_tree.links.remove(link)


def attach_paint(material, path, lib):
    """Give a material the stock paint that its airplane installs at load time instead of keeping it in the GLB."""
    shader = lib["_shader"](material)
    if shader.inputs["Base Color"].is_linked:
        raise ValueError(f"{material.name} already has a paint image in the model")
    node = material.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = bpy.data.images.load(str(path))
    node.image.pack()
    # Do not ship the builder's own folders.
    node.image.filepath_raw = "//" + path.name
    for packed in node.image.packed_files:
        packed.filepath = "//" + path.name
    node.location = (shader.location.x - 400, shader.location.y)
    material.node_tree.links.new(node.outputs["Color"], shader.inputs["Base Color"])


def detach_alpha(material, lib):
    """The exporter wants one Alpha value. A translucent print keeps its opacity in the PNG's own alpha channel."""
    shader = lib["_shader"](material)
    color, alpha = shader.inputs["Base Color"], shader.inputs["Alpha"]
    if not alpha.is_linked:
        return
    if not color.is_linked or alpha.links[0].from_node != color.links[0].from_node:
        raise ValueError(f"{material.name}: Alpha does not come from the paint image")
    material.node_tree.links.remove(alpha.links[0])
    alpha.default_value = 1.0


def build(family, model, output=None, source_override=None):
    if not family or any(c not in "abcdefghijklmnopqrstuvwxyz0123456789-" for c in family):
        raise ValueError("Unsafe aircraft family identity")
    validate_paint_sizes(model["paints"])
    if source_override:
        source = Path(source_override).resolve()
    elif model.get("adapter") == "procedural_skin":
        source = ROOT / "tmp/skin-standard-procedural" / f"{family}.glb"
    else:
        source = local_path(model["source_path"])
    glb = source.read_bytes()
    digest = hashlib.sha256(glb).hexdigest()
    # A prepared runtime adapter may supply a separate generation fingerprint.
    expected = model.get("source_sha256", model["stock_sha256"])
    if digest != expected:
        raise ValueError(f"{family}: source changed ({digest}); review the compatibility contract")
    script = EXPORTER.read_text(encoding="utf-8")
    image_packer = IMAGE_PACKER.read_text(encoding="utf-8")
    lib = {"__name__": "openrc_export_library"}
    exec(compile(script, str(EXPORTER), "exec"), lib)
    pnglib = {"__name__": "openrc_image_library"}
    exec(compile(image_packer, str(IMAGE_PACKER), "exec"), pnglib)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    with tempfile.TemporaryDirectory(prefix="openrc-blender-import-") as scratch:
        paint_names = [name for group in model["paints"] for name in group["materials"]]
        translated, hidden, names = blender_glb(glb, scratch, paint_names)
        bpy.ops.import_scene.gltf(filepath=str(translated or source))
    for name in hidden:
        node = bpy.data.objects.get(name)
        if node is None:
            raise ValueError(f"Could not restore hidden source node: {name}")
        todo = [node]
        while todo:
            obj = todo.pop()
            obj.hide_set(True)
            obj.hide_render = True
            todo.extend(obj.children)
    for name in names:
        mat = bpy.data.materials.get(name)
        if mat is None:
            raise ValueError(f"GLB material did not import with its original identity: {name}")
        mat["openrc_material_name"] = name
    for obj in bpy.data.objects:
        obj["openrc_object_id"] = obj.name
        if obj.type == "MESH":
            obj["openrc_mesh_id"] = obj.name

    selected, colors, extensions, group_images = [], {}, {}, []
    for group in model["paints"]:
        materials = [bpy.data.materials[name] for name in group["materials"]]
        for mat in materials:
            if "paint_source" in group:
                attach_paint(mat, local_path(group["paint_source"]), lib)
            detach_alpha(mat, lib)
        if not materials or any(name in selected for name in group["materials"]):
            raise ValueError("Empty or repeated paint material group")
        nodes = []
        for mat in materials:
            color = lib["_shader"](mat).inputs["Base Color"]
            node = color.links[0].from_node if color.is_linked else None
            if not node or node.type != "TEX_IMAGE" or not node.image:
                raise ValueError(f"{family}: {mat.name} has no original paint image")
            if family == "big-gasser-123":
                bake_film_mapping(mat, node)
            nodes.append(node)
            extensions[mat.name] = node.extension
            colors[mat.name] = group["base_colors"][mat.name]
        # Godot's GLB exporter may write the same atlas once per material.
        # Only merge those image datablocks when their packed source bytes are
        # identical; unequal images must remain separate paint groups.
        reference_image = nodes[0].image
        for node in nodes[1:]:
            if node.image == reference_image:
                continue
            duplicate = node.image
            if (not reference_image.packed_file or not duplicate.packed_file or
                    hashlib.sha256(bytes(reference_image.packed_file.data)).digest() !=
                    hashlib.sha256(bytes(duplicate.packed_file.data)).digest()):
                raise ValueError(f"{family}: grouped materials do not share identical original images")
            node.image = reference_image
            if duplicate.users == 0:
                bpy.data.images.remove(duplicate)
        if len({node.extension for node in nodes}) != 1 or nodes[0].extension not in {"REPEAT", "EXTEND"}:
            raise ValueError(f"{family}: incompatible texture sampling in paint group")
        image = nodes[0].image
        target = (group["width"], group["height"])
        if tuple(image.size) != target:
            original = tuple(image.size)
            if (original != (group.get("source_width"), group.get("source_height")) or
                    original[0] < target[0] or original[1] < target[1] or
                    original[0] * target[1] != original[1] * target[0]):
                raise ValueError(f"{family}: unexpected paint image size {original}")
            image.scale(*target)
            # The imported FILE image may already be packed: refresh those
            # bytes so reopening the starter does not restore its old size.
            image.pack()
        nodes[0].select = True
        materials[0].node_tree.nodes.active = nodes[0]
        selected.extend(group["materials"])
        group_images.append((group, materials, image, nodes[0].extension))
    # Coverings without UVs. Blender exports their Base Color; the PNG packer leaves them at the stock colour.
    for name in model.get("solids", []):
        if name in selected or lib["_shader"](bpy.data.materials[name]).inputs["Base Color"].is_linked:
            raise ValueError(f"{family}: {name} is not a separate solid colour")
        selected.append(name)
    if len(selected) > 9:
        raise ValueError("More than nine paint material records")
    bpy.ops.file.pack_all()
    for image in bpy.data.images:
        if image.source == "FILE" and image.has_data and image.packed_file is None:
            raise ValueError(f"Image was not packed: {image.name}")
    baseline = {"format": "openrc-skin-starter-baseline-v1", "aircraft_id": family,
                "base_asset_sha256": model["stock_sha256"], "materials": names,
                "export_materials": selected, "image_base_colors": colors,
                "image_extensions": extensions, "meshes": lib["mesh_signatures"]()}
    bpy.data.texts.new(lib["BASELINE_TEXT"]).write(json.dumps(baseline, indent=2) + "\n")
    exporter_text = bpy.data.texts.new("Export OpenRC Skin.py")
    exporter_text.write(script)
    for workspace in bpy.data.workspaces:
        for screen in workspace.screens:
            for area in screen.areas:
                if area.type == "TEXT_EDITOR":
                    area.spaces.active.text = exporter_text
                elif area.type == "VIEW_3D":
                    area.spaces.active.region_3d.view_distance = 4.5
                    area.spaces.active.shading.type = "MATERIAL"
    clear_file_browser_paths(bpy.data.workspaces)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in bpy.data.objects:
        if obj.type == "MESH" and any(slot.material == group_images[0][1][0] for slot in obj.material_slots):
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            obj.active_material_index = next(i for i, slot in enumerate(obj.material_slots) if slot.material == group_images[0][1][0])
            break
    output = Path(output).resolve() if output else local_path(model["kit"])
    output.parent.mkdir(parents=True, exist_ok=True)
    if model.get("template_kind", "stock_atlas") not in {"stock_atlas", "neutral_six_view"}:
        raise ValueError("Unsupported paint template kind")
    kit = {"format": "openrc-skin-kit-v1", "aircraft_id": family,
           "display_name": model["display_name"], "stock_sha256": model["stock_sha256"],
           "template_kind": model.get("template_kind", "stock_atlas"), "paints": model["paints"]}
    if model.get("solids"):
        kit["solids"] = model["solids"]
    guide = GUIDE.read_bytes()
    needle = b'data-aircraft-id=""'
    if guide.count(needle) != 1:
        raise ValueError("Guide must contain exactly one empty aircraft identity field")
    guide = guide.replace(needle, f'data-aircraft-id="{family}"'.encode("ascii"), 1)
    with tempfile.TemporaryDirectory(prefix="openrc-skin-kit-") as scratch:
        files = {}
        for group, materials, image, extension in group_images:
            paint, _ = lib["_png_bytes"](image, group["image"], scratch)
            reference = uv_boundary_png(materials, group["width"], group["height"], extension == "REPEAT")
            for data in (paint, reference):
                if pnglib["inspect_png"](data) != (group["width"], group["height"]):
                    raise ValueError("Unexpected paint or UV reference dimensions")
            files[group["image"]], files[group["uv"]] = paint, reference
        blend = Path(scratch) / "Aircraft.blend"
        bpy.ops.wm.save_as_mainfile(filepath=str(blend), compress=True)
        fd, temporary = tempfile.mkstemp(prefix=".openrc-kit-", suffix=".tmp", dir=str(output.parent))
        os.close(fd)
        try:
            with zipfile.ZipFile(temporary, "w") as archive:
                add_zip_file(archive, "Aircraft.blend", blend.read_bytes())
                add_zip_file(archive, "Export OpenRC Skin.py", script.encode("utf-8"))
                add_zip_file(archive, "pack_image.py", image_packer.encode("utf-8"))
                add_zip_file(archive, "kit.json", (json.dumps(kit, ensure_ascii=False, indent=2) + "\n").encode("utf-8"))
                for name, data in files.items():
                    add_zip_file(archive, name, data)
                readme = quickstart()
                if model.get("solids"):
                    readme += ("\nSolid colours: the parts with these materials have no paint image: " +
                               ", ".join(model["solids"]) + ".\nTo change them, open Aircraft.blend, edit the Base Color "
                               "of the material and run the exporter.\npack_image.py leaves them at the stock colour.\n")
                if family in ASSET_RIGHTS:
                    readme += "\n" + RIGHTS_WARNING
                    rights = ASSET_RIGHTS[family]
                    add_zip_file(archive, "ASSET-LICENSE.txt", (rights / "LICENSE.txt").read_bytes())
                    add_zip_file(archive, "BETA-DISTRIBUTION.txt", (ASSET_NOTICES / f"{family}.txt").read_bytes())
                if family == "extra-300-electric":
                    add_zip_file(archive, "ASSET-LICENSE.txt", EXTRA_EP_NOTICE.read_bytes())
                if family == "guaro3d-twin-porter":
                    readme += ("\nThe model's asset-specific terms are unknown. "
                               "See ASSET-LICENSE.txt for credit, provenance and UV limitations.\n")
                    add_zip_file(archive, "ASSET-LICENSE.txt", TWIN_PORTER_NOTICE.read_bytes())
                add_zip_file(archive, "README.txt", readme.encode("utf-8"))
                add_zip_file(archive, "guide.html", guide)
            os.replace(temporary, output)
        finally:
            if os.path.exists(temporary):
                os.unlink(temporary)
    print(f"OpenRC starter generated: {family}: {output} ({output.stat().st_size} bytes)")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Generate OpenRC aircraft skin kits")
    parser.add_argument("families", nargs="*", help="Family IDs (default: every registry entry)")
    parser.add_argument("--output-dir", help="Write kits to this directory instead of the app")
    parser.add_argument("--prepared-dir", help="Directory containing generated procedural <family>.glb scenes")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    models = json.loads(REGISTRY.read_text(encoding="utf-8"))["models"]
    for family in args.families or list(models):
        model = models[family]
        destination = Path(args.output_dir) / Path(model["kit"]).name if args.output_dir else None
        prepared = Path(args.prepared_dir) / f"{family}.glb" if args.prepared_dir and model.get("adapter") == "procedural_skin" else None
        build(family, model, output=destination, source_override=prepared)
