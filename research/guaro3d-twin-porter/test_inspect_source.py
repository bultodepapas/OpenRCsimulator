#!/usr/bin/env python3
"""Focused synthetic checks for the source inspector."""

import hashlib
from pathlib import Path, PurePosixPath
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import inspect_source


class SourceInspectorTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.directory = Path(self.tmp.name)
        self.source = self.directory / "fixture.obj"

    def write_source(self, text):
        raw = text.encode("utf-8")
        self.source.write_bytes(raw)
        return raw

    def test_geometry_material_inheritance_and_dependencies(self):
        raw = self.write_source(
            "mtllib Present.mtl\nmtllib Missing Paint.mtl\nmtllib nested\\Coat.mtl\n"
            "v 0 0 0\nv 1 0 0\nv 0 2 0\nv 1 2 0\n"
            "vt 0 0\nvn 0 0 1\ng first\nusemtl red paint\n"
            "f 1/1/1 2/1/1 3/1/1 4/1/1\ng second\nf -4//1 -3//1 -2//1\n"
        )
        (self.directory / "Present.mtl").write_text("# fixture\n", encoding="utf-8")
        (self.directory / "nested").mkdir()
        (self.directory / "nested" / "Coat.mtl").write_text("# fixture\n", encoding="utf-8")
        report = inspect_source.inspect_source(self.source, hashlib.sha256(raw).hexdigest())
        self.assertEqual(self.source.read_bytes(), raw)
        self.assertEqual(report["coordinate_units"], "unknown")
        self.assertEqual(report["bounds"], {"min": [0.0, 0.0, 0.0], "max": [1.0, 2.0, 0.0]})
        self.assertEqual(report["counts"], {"vertices": 4, "normals": 1, "uvs": 1,
                                            "faces": 2, "triangles": 3, "groups": 2})
        self.assertEqual([group["material_faces"] for group in report["groups"]],
                         [{"red paint": 1}, {"red paint": 1}])
        self.assertEqual(report["material_libraries"],
                         [{"name": "Present.mtl", "present": True},
                          {"name": "Missing Paint.mtl", "present": False},
                          {"name": "nested\\Coat.mtl", "present": True}])

    def test_bad_face_indices_are_rejected(self):
        prefix = "v 0 0 0\nv 1 0 0\nv 0 1 0\nvt 0 0\nvn 0 0 1\n"
        for token in ("0", "4", "-4", "1/0", "1/2", "1//0", "1//2", "1/", "x"):
            with self.subTest(token=token):
                self.write_source(prefix + f"f {token} 2 3\n")
                with self.assertRaises(ValueError):
                    inspect_source.inspect_source(self.source, expected_sha256=None)

    def test_windows_library_path_uses_posix_fallback(self):
        root = PurePosixPath("/fixture")
        paths = list(inspect_source._library_candidates(root, "nested\\Coat.mtl"))
        self.assertEqual([str(path) for path in paths],
                         ["/fixture/nested\\Coat.mtl", "/fixture/nested/Coat.mtl"])
        with patch.object(PurePosixPath, "is_file", create=True, side_effect=[False, True]) as probe:
            self.assertTrue(inspect_source._library_exists(root, "nested\\Coat.mtl"))
            self.assertEqual(probe.call_count, 2)
        with patch.object(PurePosixPath, "is_file", create=True, return_value=True) as probe:
            self.assertTrue(inspect_source._library_exists(root, "nested\\Coat.mtl"))
            self.assertEqual(probe.call_count, 1)

    def test_face_index_must_be_a_decimal_integer(self):
        self.write_source("v 0 0 0\n" * 10 + "f 1_0 2 3\n")
        with self.assertRaisesRegex(ValueError, "invalid vertices index"):
            inspect_source.inspect_source(self.source, expected_sha256=None)

    def test_nonfinite_vertex_coordinates_are_rejected(self):
        for value in ("nan", "inf", "-inf", "1e999"):
            with self.subTest(value=value):
                self.write_source(f"v 0 {value} 0\n")
                with self.assertRaisesRegex(ValueError, "nonfinite"):
                    inspect_source.inspect_source(self.source, expected_sha256=None)

    def test_default_pin_rejects_a_different_source(self):
        self.write_source("v 0 0 0\n")
        with self.assertRaisesRegex(ValueError, "SHA-256 mismatch"):
            inspect_source.inspect_source(self.source)

    def test_cli_refuses_existing_output(self):
        self.write_source("v 0 0 0\n")
        output = self.directory / "report.json"
        output.write_text("existing evidence", encoding="utf-8")
        result = subprocess.run(
            [sys.executable, "-B", inspect_source.__file__, "--source", str(self.source),
             "--out", str(output), "--fixture"], capture_output=True, text=True, check=False
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("output already exists", result.stderr)
        self.assertEqual(output.read_text(encoding="utf-8"), "existing evidence")


if __name__ == "__main__":
    unittest.main()
