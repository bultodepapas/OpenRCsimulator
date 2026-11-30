#!/usr/bin/env python3
"""Check geometry, materials and rest poses against the owner delivery."""

import hashlib
import importlib.util
import json
import io
import math
import struct
import unittest
from pathlib import Path

SPEC = importlib.util.spec_from_file_location("extra_visual", Path(__file__).with_name("build_visual.py"))
visual = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(visual)


def view_bytes(doc, binary, index):
    view = doc["bufferViews"][index]
    start = view.get("byteOffset", 0)
    return binary[start:start + view["byteLength"]]


def transform_point(doc, index, value):
    parents = {child: i for i, node in enumerate(doc["nodes"]) for child in node.get("children", [])}
    while True:
        node = doc["nodes"][index]
        value = [a*b for a, b in zip(value, node.get("scale", [1, 1, 1]))]
        value = visual.rotate(node.get("rotation", [0, 0, 0, 1]), value)
        value = [a+b for a, b in zip(value, node.get("translation", [0, 0, 0]))]
        if index not in parents:
            return value
        index = parents[index]


class DeliveryEquivalence(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source, cls.source_bin = visual.read_glb(visual.SOURCE.read_bytes())
        cls.output, cls.output_bin = visual.read_glb(visual.GLB.read_bytes())
        working, _ = visual.read_glb(visual.SOURCE.read_bytes())
        root, pivots = visual.prepare_hierarchy(working)
        cls.groups = visual.consolidate(working, root, pivots)["groups"]
        cls.group_of = {i: (number, group[0]) for number, group in enumerate(cls.groups) for i in group}
        cls.source_reader = visual.BufferBuilder(cls.source, cls.source_bin)
        cls.output_reader = visual.BufferBuilder(cls.output, cls.output_bin)
        cls.output_nodes = {n["name"]: i for i, n in enumerate(cls.output["nodes"])}

    def candidate_name(self, source_index):
        if source_index not in self.group_of:
            return self.source["nodes"][source_index]["name"]
        number, first = self.group_of[source_index]
        # The generated batch name includes its crash section.
        suffix = "_%03d" % number
        matches = [name for name in self.output_nodes if name.startswith("batch_") and name.endswith(suffix)]
        self.assertEqual(len(matches), 1)
        return matches[0]

    def test_mandatory_crash_binding_is_pinned(self):
        manifest = json.loads((visual.ROOT / "app/data/aircraft_models/extra-300-electric.json").read_text(encoding="utf-8"))
        resource = "res://aircraft/extra_300_electric_crash.gd"
        records = [item for item in manifest["dependencies"] if item["path"] == resource]
        self.assertEqual(len(records), 1)
        source = (visual.ROOT / "app/aircraft/extra_300_electric_crash.gd").read_bytes()
        canonical = source.decode("utf-8").replace("\r\n", "\n").replace("\r", "\n").encode("utf-8")
        self.assertEqual(records[0], {"path": resource, "sha256": hashlib.sha256(canonical).hexdigest(),
                                      "hash_mode": "lf_text", "role": "script_dependency"})

    def test_materials_and_decoded_embedded_pixels_unchanged(self):
        self.assertEqual(len(self.source["materials"]), len(self.output["materials"]))
        for authored, delivered in zip(self.source["materials"], self.output["materials"]):
            candidate = dict(delivered)
            if "KHR_materials_transmission" in authored.get("extensions", {}):
                self.assertEqual(candidate.pop("alphaMode"), "BLEND")
                pbr = candidate["pbrMetallicRoughness"].copy()
                color = list(pbr["baseColorFactor"])
                self.assertTrue(0.0 < color[3] < 0.2)
                color[3] = authored["pbrMetallicRoughness"]["baseColorFactor"][3]
                pbr["baseColorFactor"] = color
                candidate["pbrMetallicRoughness"] = pbr
            self.assertEqual(authored, candidate)
        self.assertEqual(len(self.source["images"]), len(self.output["images"]))
        for a, b in zip(self.source["images"], self.output["images"]):
            self.assertEqual({k: v for k, v in a.items() if k not in ("bufferView", "mimeType")},
                             {k: v for k, v in b.items() if k not in ("bufferView", "mimeType")})
            self.assertEqual((a["mimeType"], b["mimeType"]), ("image/jpeg", "image/png"))
            with visual.Image.open(io.BytesIO(view_bytes(self.source, self.source_bin, a["bufferView"]))) as original:
                with visual.Image.open(io.BytesIO(view_bytes(self.output, self.output_bin, b["bufferView"]))) as decoded:
                    self.assertEqual((original.mode, original.size), (decoded.mode, decoded.size), a["name"])
                    self.assertEqual(original.tobytes(), decoded.tobytes(), a["name"])

    def test_all_mesh_rest_transforms_and_sections(self):
        source_count = 0
        for i, node in enumerate(self.source["nodes"]):
            if "mesh" not in node:
                continue
            source_count += 1
            candidate = self.output_nodes[self.candidate_name(i)]
            section = self.output["nodes"][candidate].get("extras", {}).get("openrc_section")
            self.assertIn(section, ["core", "wing_left", "wing_right", "wing_center", "engine", "propeller",
                                    "horizontal_tail", "vertical_tail", "gear", "canopy"])
            for point in ([0, 0, 0], [1, 0, 0], [0, 1, 0], [0, 0, 1]):
                original = transform_point(self.source, i, point)
                expected = [-original[0], original[1] + 0.03415, 0.05982472 - original[2]]
                actual = transform_point(self.output, candidate, point)
                self.assertLess(math.dist(expected, actual), 1e-6, node["name"])
        self.assertEqual(source_count, 459)

    def test_merged_attribute_and_index_data(self):
        for number, group in enumerate(self.groups):
            name = self.candidate_name(group[0])
            node = self.output["nodes"][self.output_nodes[name]]
            output = self.output["meshes"][node["mesh"]]["primitives"][0]
            originals = [self.source["meshes"][self.source["nodes"][i]["mesh"]]["primitives"][0] for i in group]
            for attr in output["attributes"]:
                expected = b"".join(self.source_reader.raw_accessor(p["attributes"][attr]) for p in originals)
                self.assertEqual(expected, self.output_reader.raw_accessor(output["attributes"][attr]), (number, attr))
            expected, offset = [], 0
            for p in originals:
                acc = self.source["accessors"][p["indices"]]
                fmt = {5123: "<H", 5125: "<I"}[acc["componentType"]]
                expected.extend(value[0] + offset for value in struct.iter_unpack(fmt, self.source_reader.raw_accessor(p["indices"])))
                offset += self.source["accessors"][p["attributes"]["POSITION"]]["count"]
            actual = [value[0] for value in struct.iter_unpack("<I", self.output_reader.raw_accessor(output["indices"]))]
            self.assertEqual(expected, actual, number)

    def test_unmerged_accessors_and_morphs(self):
        def compare_accessor(a, b):
            original, target = self.source["accessors"][a], self.output["accessors"][b]
            for key in ("componentType", "count", "type", "min", "max", "normalized"):
                self.assertEqual(original.get(key), target.get(key))
            if "bufferView" in original:
                self.assertEqual(self.source_reader.raw_accessor(a), self.output_reader.raw_accessor(b))
            if "sparse" in original:
                self.assertEqual(original["sparse"]["count"], target["sparse"]["count"])
                for part in ("indices", "values"):
                    x, y = original["sparse"][part], target["sparse"][part]
                    self.assertEqual({k: v for k, v in x.items() if k != "bufferView"},
                                     {k: v for k, v in y.items() if k != "bufferView"})
                    self.assertEqual(view_bytes(self.source, self.source_bin, x["bufferView"]),
                                     view_bytes(self.output, self.output_bin, y["bufferView"]))
        for i, node in enumerate(self.source["nodes"]):
            if "mesh" not in node or i in self.group_of:
                continue
            other = self.output["nodes"][self.output_nodes[node["name"]]]
            old_mesh, new_mesh = self.source["meshes"][node["mesh"]], self.output["meshes"][other["mesh"]]
            self.assertEqual(old_mesh.get("weights"), new_mesh.get("weights"), node["name"])
            self.assertEqual(old_mesh.get("extras"), new_mesh.get("extras"), node["name"])
            for old, new in zip(old_mesh["primitives"], new_mesh["primitives"]):
                self.assertEqual(old.get("material"), new.get("material"))
                compare_accessor(old["indices"], new["indices"])
                for attr in old["attributes"]:
                    compare_accessor(old["attributes"][attr], new["attributes"][attr])
                for x, y in zip(old.get("targets", []), new.get("targets", [])):
                    for attr in x:
                        compare_accessor(x[attr], y[attr])


if __name__ == "__main__":
    unittest.main()
