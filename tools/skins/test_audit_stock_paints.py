"""Exercise the shipped registry and disposable malformed inputs."""

import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import audit_stock_paints as paints


class StockPaintAudit(unittest.TestCase):
    def test_stock_rules_and_declared_files(self):
        report = paints.audit()
        self.assertTrue(report["families"])
        self.assertTrue(any(row["group"].startswith("layer/") for row in report["rules"]))
        self.assertTrue(any(row["node"] for row in report["rules"]))
        for asset in report["resources"].values():
            if "image" in asset:
                self.assertIsInstance(asset["import"]["mipmaps"], bool)
                self.assertGreater(asset["image"]["width"], 0)
                self.assertGreater(asset["image"]["height"], 0)

    def test_reject_ambiguous_or_unresolved_rules(self):
        with self.assertRaisesRegex(ValueError, "duplicate JSON key"):
            json.loads('{"base": {}, "base": {}}', object_pairs_hook=paints.unique_keys)
        for field, value, reason in [("same_as", "plane", "invalid same_as"),
                                     ("skins", [{"id": "p", "label": "P", "node_layer": "missing"}], "node layer"),
                                     ("base", {"wing": {"roughness_texture": "res://a.png"}}, "Low mean"),
                                     ("base", {"wheel": {"rougness": 0.3}}, "unknown fields")]:
            registry = {"format": "openrc-vehicle-paints-v1", "version": 1, "detail_map_means": {},
                        "vehicles": {"plane": {"skins": [], field: value}}}
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, reason):
                list(paints.rules(registry))

    def test_high_map_and_receipts(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(paints, "APP", Path(folder)):
            registry = Path(folder) / "registry.json"
            registry.write_text(json.dumps({
                "format": "openrc-vehicle-paints-v1", "version": 1, "detail_map_means": {},
                "vehicles": {"plane": {"skins": [], "base": {"fin": {"high_albedo_texture": "res://fin.png"}}}}
            }), encoding="utf-8")
            with patch.object(paints, "REGISTRY", registry):
                with self.assertRaisesRegex(ValueError, "fin.png"):
                    paints.audit()
                with self.assertRaisesRegex(ValueError, "do not match"):
                    paints.audit({"format": "openrc-stock-skin-inventory-v1", "registry_sha256": "old"})

    def test_same_size_edits_change_receipt(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(paints, "APP", Path(folder)):
            source = Path(folder) / "trial.glb"
            sidecar = Path(folder) / "trial.glb.import"
            source.write_bytes(b"one")
            sidecar.write_text('[remap]\nimporter="scene"\n[deps]\nsource_file="res://trial.glb"\n[params]\nscale=1\n')
            initial = paints.resource("res://trial.glb")
            source.write_bytes(b"two")
            sidecar.write_text(sidecar.read_text().replace("scale=1", "scale=2"))
            updated = paints.resource("res://trial.glb")
            self.assertNotEqual(initial["sha256"], updated["sha256"])
            self.assertNotEqual(initial["import"]["sha256"], updated["import"]["sha256"])


if __name__ == "__main__":
    unittest.main()
