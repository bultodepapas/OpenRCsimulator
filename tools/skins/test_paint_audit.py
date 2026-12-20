"""Run with the visual environment. The reference uses a 3D pseudoinverse and SVD."""
import contextlib
import io
import itertools
import sys
import unittest
from unittest.mock import patch

import numpy as np
from PIL import Image

import build_vehicle_paints as paints
import normal_mip_audit
import paint_audit


class PaintAuditTests(unittest.TestCase):
    def test_filtered_normal_length(self):
        image = Image.new("RGB", (8, 72), (128, 128, 255))
        np.testing.assert_allclose(normal_mip_audit.mean_length_loss(image, 8), (0, 0), atol=1e-6)
        # The final block has equal and opposite directions, all others are flat.
        image.paste((127, 127, 0), (0, 68, 8, 72))
        np.testing.assert_allclose(normal_mip_audit.mean_length_loss(image, 8), (1 / 9, 1), atol=1e-6)
        with self.assertRaises(ValueError):
            normal_mip_audit.mean_length_loss(image, 5)

    def test_shear_mirror_and_vertex_order(self):
        # Equal lengths along two edges mask a nearly collapsed diagonal.
        world = np.array([[0., 0., 0.], [1., 0., 0.], [0., 1., 0.]])
        uv = np.array([[0., 0.], [1., 0.], [0.96, 0.28]])
        for order in itertools.permutations(range(3)):
            for sign in (-1, 1):
                p = world[list(order)][None, ...] / 1000
                t = uv[list(order)][None, ...] * [sign, 1]
                area, density, stretch = paint_audit.triangle_metrics(p, t)
                np.testing.assert_allclose([area[0], density[0], stretch[0]], [0.5, np.sqrt(0.28), 7.])

    def test_reference_and_resolution(self):
        rng = np.random.default_rng(42)
        p = rng.random((256, 3, 3))
        t = rng.random((256, 3, 2)) * [2048, 1024]
        world = 1000 * (p[:, 1:] - p[:, :1])
        jacobian = np.linalg.pinv(world) @ (t[:, 1:] - t[:, :1])
        major, minor = np.linalg.svd(jacobian, compute_uv=False).T
        for scale in (1, 2):
            _, density, stretch = paint_audit.triangle_metrics(p, t * scale)
            np.testing.assert_allclose(density, scale * np.sqrt(major * minor))
            np.testing.assert_allclose(stretch, major / minor)

    def test_lettering_uses_weakest_direction(self):
        triangle = np.eye(3, 2)
        positions = np.column_stack([triangle, np.zeros(3)]) / 1000
        part = ("fin", positions, np.eye(3), triangle * [1, 0.01], np.array([[0, 1, 2]]))
        output = io.StringIO()
        with patch.object(paints, "scene_primitives", return_value=[part]), \
                patch.object(sys, "argv", ["audit", "x.glb", "fin", "100x100"]), \
                contextlib.redirect_stdout(output):
            self.assertEqual(paint_audit.main(), 0)
        self.assertIn("p50 10.00", output.getvalue())
        self.assertIn("1.00 px/mm): 20 mm", output.getvalue())

    def test_integer_uvs_cannot_be_misread_as_float_coordinates(self):
        primitive = {"material": 0, "indices": 3, "attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}}
        doc = {"materials": [{"name": "film"}], "nodes": [{"mesh": 0}], "scenes": [{"nodes": [0]}],
               "meshes": [{"primitives": [primitive]}], "accessors": [{"componentType": 5126}] * 2 +
               [{"componentType": 5123, "normalized": True}]}
        with patch.object(paints, "read_glb", return_value=(doc, None)), self.assertRaisesRegex(ValueError, "float"):
            paints.scene_primitives("film.glb", ["film"])

    def test_collapsed_uv_and_empty_faces(self):
        p = np.array([np.eye(3), np.zeros((3, 3))])
        with np.errstate(all="raise"):
            area, density, stretch = paint_audit.triangle_metrics(p, np.zeros((2, 3, 2)))
        self.assertEqual(len(area), 1)
        self.assertEqual(density[0], 0.)
        self.assertEqual(stretch[0], np.inf)

    def test_each_requested_material_needs_usable_uvs(self):
        def face(name, uv):
            return name, np.eye(3), np.eye(3), uv, np.array([[0, 1, 2]])

        flat = face("trim", np.zeros((3, 2)))
        wing = face("wing", np.eye(3, 2))
        for targets, surfaces in [("trim", [flat]), ("wing,trim", [wing, flat])]:
            errors = io.StringIO()
            with patch.object(paints, "scene_primitives", return_value=surfaces), \
                    patch.object(sys, "argv", ["audit", "x.glb", targets, "128x128"]), \
                    contextlib.redirect_stderr(errors), self.assertRaises(SystemExit):
                paint_audit.main()
            self.assertIn("no measurable UV triangles for trim", errors.getvalue())
        with patch.object(paints, "scene_primitives", return_value=[flat, face("trim", wing[3])]), \
                patch.object(sys, "argv", ["audit", "x.glb", "trim", "128x128"]), \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(paint_audit.main(), 0)

    def test_extra_skips_only_unassigned(self):
        path = paints.APP / "assets/aircraft/extra-300-electric/extra-300-electric.glb"
        targets = {"Film_Ala", "Film_Fuselaje", "Film_Estabilizador", "Film_Deriva_Timon"}
        skipped = []
        parts = paints.scene_primitives(path, targets, on_skip=lambda *row: skipped.append(row))
        self.assertEqual({part[0] for part in parts}, targets)
        self.assertIn(("Forro_Balsa_2mm_Laterales_Fondo", None, "no assigned material"), skipped)

    def test_missing_uv_cannot_pass_in_combined_report(self):
        path = paints.APP / "assets/aircraft/avanti-s-a200/avanti_s.glb"
        errors = io.StringIO()
        argv = ["paint_audit.py", str(path), "paint_fin,canopy_glass", "1024x1024"]
        with patch.object(sys, "argv", argv), contextlib.redirect_stderr(errors), self.assertRaises(SystemExit) as result:
            paint_audit.main()
        self.assertEqual(result.exception.code, 2)
        self.assertIn("no TEXCOORD_0", errors.getvalue())
        self.assertIn("no measurable UV triangles for canopy_glass", errors.getvalue())


if __name__ == "__main__":
    unittest.main()
