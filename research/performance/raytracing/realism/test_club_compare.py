"""Synthetic recorder controls. No rendering or visual claims."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import club_compare as club


def fixture(approach=False):
    reports = []
    end = 3360 if approach else 480
    for i, (arm, (mode, seam, rays)) in enumerate(club.ARMS.items()):
        report = dict(arm=arm, engine_sha256=str(i // 2), device="GPU", backend={"identity": {"backend": "native"}},
                      arguments=["--rt=settings", "--view=pilot", "--aircraft=jensen-das-ugly-stik-60", f"--out={i}"],
                      field="club_field", start="airborne", approach=approach, lighting={"mode": "astronomical"},
                      sky={}, sun="sun", exposure=1, cut="", sequence=not approach, rate=240, step_ticks=4,
                      frames=end // 4 + 1, matched=end + 1 if i else 0, tape_sha256="source", source_sha256="source" if i else "",
                      renderer="forward_plus", driver="vulkan", viewport=[1920, 1080], scale_3d=1, msaa4=True, seed="VQ-RTL",
                      field_budget="", hit_data_requested=False, quad_azimuth_requested=False, full=arm == "full",
                      admission=dict(route="settings", requested=dict(ray_tracing=mode, ray_tracing_quality="high"),
                                     self_test=dict(passed=bool(seam)), effective_mode=mode, effective_quality="high",
                                     reason="" if seam else "off_requested"),
                      coverage={"gear": "composite_candidate" if arm == "aircraft" else seam or "raster"},
                      casters=dict(whole_field=dict(live=True), admitted_nodes=1), traced_field_caster="Shelter/Roof",
                      samples=[], draws=[])
        for tick in range(0, end + 1, 4):
            frame = dict(tick=tick, view="pilot", fov=40, state=str(tick), rays=rays)
            report["draws"].append(dict(frame, clock=tick / 240, camera="eye", model="pose", support=tick >= 2748,
                                        active=bool(seam), owns_aircraft=bool(seam), engine_owner=arm == "full",
                                        cue=not seam, seam=seam, count=tick + 1 if seam else 0,
                                        traced_instances=int(arm == "full")))
            if not approach or tick % 120 == 0 or tick in (2744, 2748):
                report["samples"].append(dict(frame, transform="eye", flags=0))
        reports.append(report)
    return reports


class ClubComparison(unittest.TestCase):
    def test_blind_review_holds_back_repeated_controls(self):
        def encode(arm, samples, output):
            output.write_text(arm)

        with tempfile.TemporaryDirectory() as temp, patch.object(club, "clip", side_effect=encode) as clip:
            root = Path(temp) / "blind"
            club.blind_clips(root, list(club.ARMS), fixture())
            self.assertEqual(clip.call_count, 4)
            key = json.loads((root / "key.json").read_text())
            review = {p.name: p.read_text() for p in (root / "review").iterdir()}
            controls = {p.name: p.read_text() for p in (root / "controls").iterdir()}
            self.assertEqual(set(review), {"1A.mkv", "1B.mkv", "2A.mkv", "2B.mkv"})
            self.assertEqual(set(review.values()), set(club.ARMS))
            self.assertEqual(set(controls), {"3A.mkv", "3B.mkv"})
            self.assertEqual(set(controls.values()), {"official_off", "patched_off"})
            self.assertEqual(key, {**review, **controls})

    def test_matched(self):
        club.validate(fixture())
        club.validate(fixture(approach=True))

    def test_bad_draw_between_saved_images(self):
        for arm, key, value in [(1, "camera", "wrong"), (3, "active", False), (1, "count", 1),
                                (3, "cue", True), (2, "count", 1), (3, "engine_owner", False), (1, "support", True)]:
            with self.subTest(arm=arm, key=key):
                reports = fixture(approach=True)
                reports[arm]["draws"][1][key] = value
                with self.assertRaisesRegex(ValueError, "tick 4"):
                    club.validate(reports)

    def test_wrong_controls(self):
        for key, value in [("source_sha256", "other"), ("exposure", 2), ("engine_sha256", "other"), ("matched", 480)]:
            with self.subTest(key=key):
                reports = fixture()
                reports[3][key] = value
                with self.assertRaises(ValueError):
                    club.validate(reports)

    def test_swapped_image(self):
        reports = fixture()
        reports[2]["samples"][1]["transform"] = "other"
        with self.assertRaisesRegex(ValueError, "image metadata"):
            club.validate(reports)

    def test_aircraft_alone_cannot_confirm_full(self):
        reports = fixture()
        reports[3].pop("traced_field_caster")
        with self.assertRaisesRegex(ValueError, "Missing Full field"):
            club.validate(reports)


if __name__ == "__main__":
    unittest.main()
