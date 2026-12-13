"""Sequence gates without optional video quality dependencies."""
from copy import deepcopy
import unittest

from sequence_quality import validate


class SequenceTests(unittest.TestCase):
    def setUp(self):
        samples = [dict(tick=i * 4, view="pilot" if i < 60 else "chase", transform=str(i),
                        state=str(i), fov=55, flags=3389128, rays=[4, 3, 1], lit=166, baked=0, sha256="a")
                   for i in range(121)]
        trial = dict(arguments=["--rt_quality=high", "--rt=full", "--rt_realism=balanced"],
                     quad_azimuth_requested=False, seed="seed", msaa4=True, scale_3d=1,
                     sequence=True, full=True, cut="chase", matched=481, rate=240, step_ticks=4,
                     frames=121, samples=samples, source_sha256="tape", engine_sha256="build",
                     backend="reference", device="gpu")
        self.inputs = [deepcopy(trial), deepcopy(trial), trial]
        self.inputs[2]["quad_azimuth_requested"] = True
        self.inputs[2]["samples"][0]["sha256"] = "b"
        self.inputs[0]["arguments"][-1] = "--rt_realism=combined"
        for row in self.inputs[0]["samples"]:
            row["rays"] = [16, 4, 1]

    def test_ok(self):
        validate(self.inputs)

    def test_pose_and_sampling(self):
        for field, value in (("rays", [4, 1, 1]), ("view", "pilot"), ("transform", "changed"),
                             ("tick", 244), ("state", "different"), ("lit", 0), ("baked", 34)):
            with self.subTest(field=field), self.assertRaises(ValueError):
                inputs = deepcopy(self.inputs)
                inputs[-1]["samples"][60][field] = value
                validate(inputs)

    def test_mismatched_replay(self):
        for key, value in (("source_sha256", "other"), ("engine_sha256", "other"),
                           ("matched", 480), ("step_ticks", 2), ("samples", [])):
            with self.subTest(field=key), self.assertRaises(ValueError):
                inputs = deepcopy(self.inputs)
                inputs[1][key] = value
                validate(inputs)

    def test_identical(self):
        self.inputs[2]["samples"][0]["sha256"] = "a"
        with self.assertRaises(ValueError):
            validate(self.inputs)

    def test_switch_and_scene(self):
        for key, value in (("quad_azimuth_requested", False), ("field_budget", "both"), ("hit_data_requested", True),
                           ("seed", "another"), ("msaa4", False),
                           ("scale_3d", 0.75)):
            with self.subTest(field=key), self.assertRaises(ValueError):
                inputs = deepcopy(self.inputs)
                inputs[2][key] = value
                validate(inputs)

    def test_override(self):
        self.inputs[1]["arguments"].append("--rt_samples=4")
        with self.assertRaises(ValueError):
            validate(self.inputs)
