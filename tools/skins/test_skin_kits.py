"""Validate catalog coverage and the shipped image-only skin kits.

Run from the repository root: python tools/skins/test_skin_kits.py
"""

import hashlib
import json
from pathlib import Path
import re
import runpy
import struct
import subprocess
import sys
import tempfile
import types
import unittest
from unittest import mock
import zipfile
import zlib

import pack_image


ROOT = Path(__file__).resolve().parents[2]
REGISTRY = ROOT / "app/assets/skin-kit/models.json"
APP = ROOT / "app"
ASSET_RIGHTS = {
    "moonrunner-x99": APP / "assets/aircraft/skywalker-x8",
    "turbo-lumber-evolution": APP / "assets/aircraft/turbo-lumber-evolution",
}


def local_path(resource):
    if not resource.startswith("res://"):
        raise ValueError("Expected a res:// resource path")
    path = (APP / resource[6:]).resolve()
    if not path.is_relative_to(APP.resolve()):
        raise ValueError("Resource path escapes app/")
    return path


def families_without_kit():
    """NO_KIT in test_skin_fleet.gd is the only list; that test checks that Home offers these airplanes no template."""
    source = (APP / "tests/test_skin_fleet.gd").read_text(encoding="utf-8")
    return json.loads(re.search(r"^const NO_KIT := (\[.*\])$", source, re.M)[1])


def uv_has_interior_marks(data, width, height):
    # The generated UV references are 8-bit grayscale, filter 0, non-interlaced.
    offset, parts = 8, []
    while offset + 12 <= len(data):
        size = int.from_bytes(data[offset:offset + 4], "big")
        kind = data[offset + 4:offset + 8]
        if kind == b"IDAT":
            parts.append(data[offset + 8:offset + 8 + size])
        offset += 12 + size
        if kind == b"IEND":
            break
    pixels = zlib.decompress(b"".join(parts))
    if len(pixels) != (width + 1) * height:
        return False
    for y in range(2, height - 2):
        row = pixels[y * (width + 1):(y + 1) * (width + 1)]
        if row[0] != 0:
            return False
        if any(value != 255 for value in row[3:-2]):
            return True
    return False


class SkinKits(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        source = json.loads(REGISTRY.read_text(encoding="utf-8"))
        if source.get("format") != "openrc-skin-kits-v1":
            raise ValueError("Unsupported registry format")
        cls.models = source["models"]

    def test_catalog_coverage(self):
        families = {json.loads(path.read_text(encoding="utf-8"))["family_id"]
                    for path in (APP / "data/aircraft_models").glob("*.json")
                    if json.loads(path.read_text(encoding="utf-8")).get("schema") == "openrc-aircraft-model"}
        # The old wing manifest remains a frozen Workshop binding; registered
        # overlay families have their own active skin kits.
        self.assertIn("skywalker-x8", families)
        families.remove("skywalker-x8")
        for family in ("moonrunner-x99", "stik-electric-6s"):
            overlay = json.loads((APP / f"data/aircraft_model_overlays/{family}.json").read_text(encoding="utf-8"))
            self.assertEqual(overlay["family_id"], family)
            self.assertNotIn(family, families)
            families.add(family)
        families.add("hx-700")
        for family in families_without_kit():
            self.assertIn(family, families)
            families.remove(family)
        self.assertEqual(set(self.models), families)

    def test_generator_clears_active_and_inactive_browser_paths(self):
        with mock.patch.dict(sys.modules, {"bpy": types.ModuleType("bpy")}):
            generator = runpy.run_path(str(ROOT / "tools/skins/build_skin_kits.py"))
        active = types.SimpleNamespace(type="FILE_BROWSER", params=types.SimpleNamespace(directory=b"C:\\Users\\owner\\Documents", filename="private.blend"))
        inactive = types.SimpleNamespace(type="FILE_BROWSER", params=types.SimpleNamespace(directory=b"D:\\scratch", filename="other.blend"))
        other = types.SimpleNamespace(type="VIEW_3D")
        area = types.SimpleNamespace(spaces=[active, other, inactive])
        workspaces = [types.SimpleNamespace(screens=[types.SimpleNamespace(areas=[area])])]
        generator["clear_file_browser_paths"](workspaces)
        for space in (active, inactive):
            self.assertEqual(space.params.directory, b"//")
            self.assertEqual(space.params.filename, "")

    def test_declared_reductions_preserve_aspect_and_total_budget(self):
        with mock.patch.dict(sys.modules, {"bpy": types.ModuleType("bpy")}):
            generator = runpy.run_path(str(ROOT / "tools/skins/build_skin_kits.py"))
        validate = generator["validate_paint_sizes"]
        groups = [
            {"width": 3072, "height": 1536, "source_width": 4096, "source_height": 2048},
            {"width": 3072, "height": 1536, "source_width": 4096, "source_height": 2048},
            {"width": 2048, "height": 2048},
            {"width": 2048, "height": 1024},
        ]
        validate(groups)
        validate([{"width": 4096, "height": 440, "source_width": 8192, "source_height": 880}])
        for bad in (
            [{"width": 3072, "height": 1535, "source_width": 4096, "source_height": 2048}],
            [{"width": 3072, "height": 1536, "source_width": 4096}],
            [{"width": 4096, "height": 4096}, {"width": 1, "height": 1}],
            [{"width": 2048, "height": 1024, "source_width": 1024, "source_height": 512}],
        ):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                validate(bad)

    def test_blender_preview_resolves_implicit_gltf_material(self):
        with mock.patch.dict(sys.modules, {"bpy": types.ModuleType("bpy")}):
            generator = runpy.run_path(str(ROOT / "tools/skins/build_skin_kits.py"))
        document = {"asset": {"version": "2.0"}, "materials": [{"name": "paint"}, {"name": "unused"}],
                    "meshes": [{"primitives": [{"attributes": {"POSITION": 0}, "material": 0},
                                                {"attributes": {"POSITION": 1}}]}]}
        encoded = json.dumps(document, separators=(",", ":")).encode("utf-8")
        encoded += b" " * (-len(encoded) % 4)
        tail = struct.pack("<II", 4, 0x004E4942) + b"data"
        source = (b"glTF" + struct.pack("<II", 2, 20 + len(encoded) + len(tail)) +
                  struct.pack("<II", len(encoded), 0x4E4F534A) + encoded + tail)
        with tempfile.TemporaryDirectory(prefix="openrc-preview-test-") as scratch:
            path, hidden, names = generator["blender_glb"](source, scratch, ["paint"])
            translated = path.read_bytes()
            with self.assertRaisesRegex(ValueError, "must be used"):
                generator["blender_glb"](source, scratch, ["unused"])
        length = struct.unpack_from("<I", translated, 12)[0]
        preview = json.loads(translated[20:20 + length])
        self.assertEqual(hidden, [])
        self.assertEqual(names, ["paint", "__openrc_kit_default_material"])
        self.assertEqual(preview["materials"][2], {"name": "__openrc_kit_default_material"})
        self.assertEqual(preview["meshes"][0]["primitives"][0], document["meshes"][0]["primitives"][0])
        self.assertEqual(preview["meshes"][0]["primitives"][1],
                         {"attributes": {"POSITION": 1}, "material": 2})
        self.assertEqual(translated[20 + length:], tail)
        self.assertNotIn("material", document["meshes"][0]["primitives"][1])

    def test_kits_and_roundtrip_image_packages(self):
        for family, model in self.models.items():
            with self.subTest(family=family), tempfile.TemporaryDirectory(prefix="openrc-kit-test-") as scratch:
                if model.get("adapter") != "procedural_skin":
                    self.assertEqual(hashlib.sha256(local_path(model["source_path"]).read_bytes()).hexdigest(),
                                     model.get("source_sha256", model["stock_sha256"]))
                archive_path = local_path(model["kit"])
                self.assertLessEqual(archive_path.stat().st_size, 100 * 1024 * 1024)
                with zipfile.ZipFile(archive_path) as archive:
                    self.assertIsNone(archive.testzip())
                    kit = json.loads(archive.read("kit.json"))
                    self.assertEqual(kit["format"], "openrc-skin-kit-v1")
                    self.assertEqual(kit["aircraft_id"], family)
                    self.assertEqual(kit["stock_sha256"], model["stock_sha256"])
                    self.assertEqual(kit["template_kind"], model.get("template_kind", "stock_atlas"))
                    self.assertEqual(kit["paints"], model["paints"])
                    solids = model.get("solids", [])
                    self.assertEqual(kit.get("solids", []), solids)
                    self.assertLessEqual(sum(len(p["materials"]) for p in kit["paints"]) + len(solids), 9)
                    self.assertEqual(archive.read("pack_image.py"), (ROOT / "tools/skins/pack_image.py").read_bytes())
                    self.assertEqual(archive.read("Export OpenRC Skin.py"), (ROOT / "tools/skins/export_openrc_skin.py").read_bytes())
                    if family in ASSET_RIGHTS:
                        rights = ASSET_RIGHTS[family]
                        self.assertEqual(archive.read("ASSET-LICENSE.txt"), (rights / "LICENSE.txt").read_bytes())
                        self.assertEqual(archive.read("BETA-DISTRIBUTION.txt"), (APP / "assets/aircraft-notices" / f"{family}.txt").read_bytes())
                        self.assertIn(b"does not establish permission to modify the asset or distribute modifications", archive.read("README.txt"))
                    if family == "extra-300-electric":
                        self.assertEqual(archive.read("ASSET-LICENSE.txt"),
                                         (ROOT / "tools/skins/licenses/extra-300-electric.txt").read_bytes())
                    if family == "guaro3d-twin-porter":
                        self.assertEqual(archive.read("ASSET-LICENSE.txt"),
                                         (ROOT / "tools/skins/licenses/guaro3d-twin-porter.txt").read_bytes())
                        self.assertIn(b"asset-specific terms are unknown", archive.read("README.txt"))
                    guide = (APP / "assets/skin-kit/guide.html").read_bytes()
                    stamped = guide.replace(b'data-aircraft-id=""', f'data-aircraft-id="{family}"'.encode("ascii"), 1)
                    self.assertEqual(archive.read("guide.html"), stamped)
                    self.assertIn("Aircraft.blend", archive.namelist())
                    names = []
                    total_pixels = 0
                    for paint in kit["paints"]:
                        size = paint["width"], paint["height"]
                        total_pixels += size[0] * size[1]
                        self.assertEqual(pack_image.inspect_png(archive.read(paint["image"])), size)
                        reference = archive.read(paint["uv"])
                        self.assertEqual(pack_image.inspect_png(reference), size)
                        self.assertTrue(uv_has_interior_marks(reference, *size), paint["uv"])
                        names.extend(paint["materials"])
                    self.assertLessEqual(total_pixels, pack_image.MAX_PIXELS)
                    self.assertEqual(len(names), len(set(names)))
                    self.assertLessEqual(len(names), 9)
                    archive.extractall(scratch)
                out = Path(scratch) / "paint.orskin"
                result = subprocess.run([sys.executable, str(Path(scratch) / "pack_image.py"),
                                         "--output", str(out), "--label", "Kit test"],
                                        text=True, capture_output=True, check=False)
                self.assertEqual(result.returncode, 0, result.stderr)
                with zipfile.ZipFile(out) as archive:
                    manifest = json.loads(archive.read("manifest.json"))
                    self.assertEqual(manifest["aircraft_id"], family)
                    self.assertEqual(manifest["base_asset_sha256"], model["stock_sha256"])
                    self.assertEqual([record["name"] for record in manifest["materials"]], names)
                    for index, paint in enumerate(kit["paints"], 1):
                        texture = f"texture-{index:02d}.png"
                        self.assertEqual(archive.read(texture), (Path(scratch) / paint["image"]).read_bytes())
                        for name in paint["materials"]:
                            record = next(record for record in manifest["materials"] if record["name"] == name)
                            self.assertEqual(record["texture"], texture)
                            self.assertEqual(record["base_color"], paint["base_colors"][name])


if __name__ == "__main__":
    unittest.main()
