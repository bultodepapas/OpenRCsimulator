"""Small VQ-02-SK3a bakes, using synthetic UV islands and the real Radiolink artwork and bindings."""
import contextlib
import hashlib
import io
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import numpy as np
from PIL import Image

import build_extra300ep_radiolink as paint


def triangles(material):
    # Two fin sides, with reversed scene Z on the right, or one flank crossing the red wedge.
    fin = material == "Film_Deriva_Timon"
    assert fin or material == "Film_Fuselaje"
    positions, uvs = [], []
    for side in range(2 if fin else 1):
        u0, u1 = (0.05 + 0.5 * side, 0.45 + 0.5 * side) if fin else (0.05, 0.95)
        z0, z1 = (0.599, 0.670) if fin else (0.03, 0.10)
        if side:
            z0, z1 = z1, z0
        top, bottom = (0.100, 0.065) if fin else (0.07, 0.0)
        indices = [[0, 1, 2], [1, 3, 2]]
        uvs.extend(np.array([(u0, 0.05), (u1, 0.05), (u0, 0.95), (u1, 0.95)])[indices])
        positions.extend(np.array([(0., y, z) for y in (top, bottom) for z in (z0, z1)])[indices])
    normals = np.broadcast_to([1., 0., 0.], np.shape(positions))
    return np.array(positions), normals, np.array(uvs), np.arange(len(uvs)) // 2


class ExtraTrials(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.temp = Path(scratch.name)
        root = self.temp / "checkout"
        app = root / "app"
        out = app / paint.OUT.relative_to(paint.APP)
        out.mkdir(parents=True)
        for name in paint.ATLASES:
            (out / f"radiolink_{name}.png").write_bytes(name.encode())
        registry = app / "vehicle_paints.json"
        registry.write_bytes(paint.REGISTRY.read_bytes())
        self.stock = {path.name: path.read_bytes() for path in out.iterdir()}
        self.original = registry.read_bytes()
        fixture = patch.multiple(paint, ROOT=root, APP=app, OUT=out, REGISTRY=registry, PINNED={}, triangles=triangles)
        fixture.start()
        self.addCleanup(fixture.stop)

    def generate(self, trial, directory):
        atlas, _, filename = paint.TRIALS[trial]
        with patch.dict(paint.TRIALS, {trial: (atlas, (128, 64), filename)}), contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(paint.main(["--trial", trial, "--trial-dir", str(directory)]), 0)
        files = {path.name: path.read_bytes() for path in directory.iterdir()}
        self.assertEqual(set(files), {"vehicle_paints.json", "trial.json", filename})
        self.assertEqual(self.stock, {path.name: path.read_bytes() for path in paint.OUT.iterdir()})
        self.assertEqual(self.original, paint.REGISTRY.read_bytes())
        receipt = json.loads(files["trial.json"])
        self.assertEqual(receipt["sha256"], hashlib.sha256(files[filename]).hexdigest())
        self.assertEqual(receipt["registry_sha256"], hashlib.sha256(files["vehicle_paints.json"]).hexdigest())
        self.assertEqual(receipt["stock_sha256"], {k: hashlib.sha256(v).hexdigest() for k, v in self.stock.items()})
        return files

    def test_strip_edges_match_whole_image(self):
        label = paint.lettering("T16D", paint.RED, paint.WHITE, scale=2)
        for atlas in ("fin", "fuselage"):
            args = dict(size=(128, 64), label=label, satin=atlas == "fuselage")
            whole = paint.bake(atlas, **args)
            strips = paint.bake(atlas, **args, strip_rows=15)
            self.assertEqual(whole.tobytes(), strips.tobytes())

    def test_trials_are_independent_and_repeatable(self):
        for trial, size in (("fin", (4096, 2048)), ("satin", (1024, 512))):
            with self.subTest(trial=trial):
                self.assertEqual(paint.TRIALS[trial][1], size)
                files = self.generate(trial, self.temp / trial)
                self.assertEqual(files, self.generate(trial, self.temp / (trial + "-repeat")))
                expected = json.loads(self.original)
                skins = expected["vehicles"]["extra-300-electric"]["skins"]
                materials = next(s for s in skins if s["id"] == "radiolink")["materials"]
                filename = "radiolink_fin_albedo_high.png" if trial == "fin" else "radiolink_fuselage_roughness.png"
                path = "res://assets/vehicle-paints/extra-300-electric/" + filename
                with Image.open(io.BytesIO(files[filename])) as image:
                    self.assertEqual(image.size, (128, 64))
                    pixels = np.asarray(image)
                    if trial == "fin":
                        materials["Film_Deriva_Timon"]["high_albedo_texture"] = path
                        self.assertEqual(image.mode, "RGB")
                        self.assertTrue(np.any(pixels[..., 1] < 50))  # red T16D on white
                        np.testing.assert_allclose(pixels[:, :64], pixels[:, 64:], atol=1)
                    else:
                        materials["Film_Fuselaje"].update(roughness=0.36, roughness_texture=path)
                        self.assertEqual(image.mode, "L")
                        self.assertEqual((pixels[8, 64], pixels[32, 64], pixels[55, 64]), (85, 255, 85))
                        self.assertTrue(np.any((pixels > 85) & (pixels < 255)))
                        expected["detail_map_means"][path] = pixels.mean() / 255.0
                self.assertEqual(json.loads(files["vehicle_paints.json"]), expected)

    @patch.object(paint, "bake", side_effect=AssertionError("invalid arguments started a bake"))
    def test_trial_never_falls_through_to_stock_output(self, _bake):
        trial = ["--trial", "fin"]
        destination = ["--trial-dir", str(self.temp / "new")]
        for args in [trial, destination, trial + destination + ["--only", "fin"], trial + destination + ["--check"],
                     trial + ["--trial-dir", str(self.temp)], trial + ["--trial-dir", str(paint.APP / "new")]]:
            with self.subTest(args=args), contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                paint.main(args)
        self.assertFalse((paint.APP / "new").exists())
        self.assertFalse((self.temp / "new").exists())
        self.assertEqual(self.stock, {path.name: path.read_bytes() for path in paint.OUT.iterdir()})

    def test_stock_fin_still_checks_encoded_bytes(self):
        with patch.dict(paint.ATLASES, {"fin": ("Film_Deriva_Timon", (128, 64))}), \
                patch.object(paint, "load_logo"), patch.object(paint, "load_dark_logo"), \
                contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(paint.main(["--only", "fin"]), 0)
            self.assertEqual(paint.main(["--check", "--only", "fin"]), 0)
            (paint.OUT / "radiolink_fin.png").write_bytes(b"stale")
            self.assertEqual(paint.main(["--check", "--only", "fin"]), 1)
            self.assertEqual((paint.OUT / "radiolink_fin.png").read_bytes(), b"stale")


if __name__ == "__main__":
    unittest.main()
