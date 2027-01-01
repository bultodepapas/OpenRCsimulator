"""Synthetic, offline checks for the pilot panel's stereo projection."""

from hashlib import sha256
import json
from pathlib import Path
import tempfile
import unittest

try:
    from PIL import Image
except ImportError:
    Image = None
else:
    from tools.vr import check_moving, check_spotter, check_stereo, check_visibility
    from tools.vr.check_stereo import verify, verify_cold


@unittest.skipIf(Image is None, "Stereo checks require Pillow")
class StereoTests(unittest.TestCase):
    def capture(self, *, windows=False):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name)
        self.profile = self.folder / "profile" / "OpenRC Simulator"
        self.profile.mkdir(parents=True)
        offsets, projections = [], []
        for sign in (-1, 1):
            offsets.append(dict(type="Transform3D", args=[1, 0, 0, 0, 1, 0, 0, 0, 1, sign * 0.032, 0, 0]))
            projections.append(dict(type="Projection", args=[
                1.03125, 0, 0, 0, 0, 1, 0, 0, sign * 0.1, 0, -1.00001, -1, 0, 0, -0.2, 0]))
        snapshot = dict(view_count=2, use_xr=True, eye_size=[320.0, 352.0], world_scale=1.0, eye_separation_m=0.064,
                        offsets=dict(args=offsets), projections=dict(args=projections))
        lines = ["VR_PILOT diagnostics " + json.dumps(snapshot)]
        # At 1.65 m the panel spans 138 px. Off-axis centres are 176 and 144 px
        # before the 3.2 px eye offsets. A 20 cm right lean shifts both edges left.
        pairs = [("vr", "eye", 0)] if windows else [("vr", "eye", 0), ("lean", "lean_eye", 20)]
        for prefix, marker, shift in pairs:
            for eye, (left, right) in enumerate(((110, 248), (72, 210))):
                image = Image.new("RGB", (320, 352), (210, 210, 210))
                image.paste((16, 29, 41), (left + 1 - shift, 130, right + 1 - shift, 222))
                path = self.profile / f"{prefix}-123-{eye}.png"
                image.save(path)
                source = f"D:\\profile\\{path.name}" if windows else path.as_posix()
                lines.append(f"VR_PROBE {marker}={eye} size=(320, 352) file={source}")
        log = self.folder / ("checks/flight-abc" if windows else "check/godot-abc") / "engine.log"
        log.parent.mkdir(parents=True)
        log.write_text("\n".join(lines) + "\n", encoding="utf-8")
        return log

    def test_rest_and_stale_lean(self):
        self.capture()
        self.assertEqual(verify(self.folder, lean=True)["leftward_shift_px"], [[20, 20], [20, 20]])
        for eye in (0, 1):
            (self.profile / f"lean-123-{eye}.png").write_bytes((self.profile / f"vr-123-{eye}.png").read_bytes())
        with self.assertRaises(ValueError):
            verify(self.folder, lean=True)

    def test_both_edges_can_fall_in_the_same_half_of_an_eye(self):
        xr, _ = check_stereo.diagnostics(self.capture(windows=True))
        for eye, (start, end, skew) in enumerate(((171, 282, -0.4), (38, 149, 0.4))):
            projection = xr["projections"]["args"][eye]["args"]
            projection[0], projection[8] = 0.825, skew
            image = Image.new("RGB", (320, 352), "white")
            image.paste((16, 29, 41), (start, 130, end, 222))
            self.assertEqual(check_stereo.panel_edges(image, xr, eye, "asymmetric"), [start - 1, end - 1])
            with self.assertRaisesRegex(ValueError, "panel edges"):
                check_stereo.panel_edges(image, xr, 1 - eye, "wrong eye")
            projection[8] = 0.99
            with self.assertRaisesRegex(ValueError, "Clipped"):
                check_stereo.panel_edges(image, xr, eye, "clipped")
            projection[8] = skew

    def test_spotting_screen_requires_both_eyes_and_preserves_the_original(self):
        log = self.capture()
        xr, _ = check_stereo.diagnostics(log)
        with log.open("a") as output:
            for eye in range(2):
                x, y = check_visibility.project(xr, eye, dict(azimuth=9, elevation=2.3), 100)
                sx, sy = check_spotter.screen_center(xr, eye)
                for mode in ("on", "off"):
                    for i, bank in enumerate(["empty", *check_spotter.BANKS]):
                        img = Image.new("RGB", (320, 352), (120, 160, 220))
                        if mode == "on":
                            img.paste((40, 80, 100), (sx - 14, sy - 14, sx + 14, sy + 14))
                            if i:
                                box = (sx - i, sy - 2, sx + i + 4, sy + 2)
                                if bank in (90, 270):
                                    box = (sx - 2, sy - i, sx + 2, sy + i + 4)
                                img.paste((200, 40, 30), box)
                        if i:
                            img.paste((200, 40, 30), (x - 1, y - 1, x + 1, y + 1))
                        tag = f"spot-{mode}-{bank}"
                        path = self.profile / f"{tag}-123-{eye}.png"
                        img.save(path)
                        print(f"VR_PROBE {tag}_eye={eye} size=(320, 352) file={path}", file=output)
            print("VR_PROBE spotter complete tick=0 banks=" + json.dumps(check_spotter.BANKS), file=output)
        result = check_spotter.verify(self.folder)
        self.assertEqual(len(result["samples"]), 16)
        self.assertEqual(result["samples"][0]["inset"]["width_px"], 6)
        self.assertEqual(result["samples"][0]["unaided"]["width_px"], 2)
        cases = check_spotter.practice_cases(result)
        self.assertEqual(len({case["image"] for case in cases}), 24)
        self.assertEqual(sum(case["answer"] == "inverted" for case in cases), 12)
        self.assertFalse(any(case["bank"] in (90, 270) for case in cases))
        right = self.profile / "spot-on-6-123-1.png"
        right.write_bytes((self.profile / "spot-on-0-123-1.png").read_bytes())
        with self.assertRaisesRegex(ValueError, "Repeated inset"):
            check_spotter.verify(self.folder)
        with Image.open(right) as image:
            image.putpixel((x, y), (0, 0, 0))
            image.save(right)
        with self.assertRaisesRegex(ValueError, "main aircraft"):
            check_spotter.verify(self.folder)

    def visibility(self):
        log = self.capture()
        # Known optical centres from the off-axis stereo fixture. Each
        # aircraft is deliberately smaller at greater range.
        poses = [dict(azimuth=az, elevation=el, heading=heading, bank=bank)
                 for el in (10, 1)
                 for az, heading, bank in ((-15, -90, 0), (-5, 180, -30), (5, 180, 30), (15, 90, 0))]
        with log.open("a") as output:
            print("VR_PROBE visibility complete tick=0 poses=" + json.dumps(poses), file=output)
            for eye, center in enumerate((176, 144)):
                for tag, width in (("before", 0), ("after", 0), ("range-50", 6),
                                   ("range-100", 3), ("range-200", 1)):
                    image = Image.new("RGB", (320, 352), (200, 200, 200))
                    image.putpixel((center, 40), (20, 20, 20))
                    if width:
                        for x in (-44, -14, 14, 44):
                            for y in (144, 173):
                                start = center + x - width // 2
                                image.paste((16, 29, 41), (start, y, start + width, y + 1))
                    path = self.profile / f"{tag}-123-{eye}.png"
                    image.save(path)
                    print(f"VR_PROBE {tag}_eye={eye} size=(320, 352) file={path}", file=output)

    def test_visibility_measures_all_paired_projections(self):
        self.visibility()
        samples = check_visibility.verify(self.folder)["samples"]
        self.assertEqual(len(samples), 48)
        self.assertEqual([row["width_px"] for row in samples], [6] * 16 + [3] * 16 + [1] * 16)
        self.assertEqual([samples[i]["center_px"] for i in (0, 8)], [(132, 144), (100, 144)])

    def test_visibility_rejects_stray_pixels_and_clipped_targets(self):
        empty = Image.new("RGB", (32, 32))
        for x, error in ((20, "misses projected aircraft"), (23, "Clipped mask")):
            target = empty.copy()
            target.putpixel((x, 16), (8, 0, 0))
            with self.subTest(x=x), self.assertRaisesRegex(ValueError, error):
                check_visibility.footprint(empty, empty, target, (16, 16), 8)

    def test_visibility_rejects_bad_controls_and_mixed_ranges(self):
        self.visibility()
        for replacement, original, error in (("range-100-123-0", "after-123-0", "Background changed"),
                                             ("before-123-0", "range-50-123-0", "No aircraft"),
                                             ("range-50-123-0", "range-50-123-1", "Duplicate eyes"),
                                             ("range-50-123-0", "range-200-123-0", "Repeated")):
            path = self.profile / (original + ".png")
            saved = path.read_bytes()
            path.write_bytes((self.profile / (replacement + ".png")).read_bytes())
            with self.subTest(original=original), self.assertRaisesRegex(ValueError, error):
                check_visibility.verify(self.folder)
            path.write_bytes(saved)

    def moving(self, paired=False, silhouette=False, right_y=80):
        log = self.capture()
        xr, _ = check_stereo.diagnostics(log)
        with log.open("a") as output:
            if silhouette:
                print("VR_PROBE silhouette_msaa original=4 requested=8 active=8", file=output)
                print("VR_PROBE target tag=vr samples=4", file=output)
                print("VR_PROBE target tag=lean samples=4", file=output)
                print("VR_PROBE silhouette factory manifest=" + "b" * 64 +
                      " groups=" + json.dumps(check_moving.GROUPS), file=output)
            if paired:
                print("VR_PROBE paint pair=factory,honeybee tier=low manifest=" + "c" * 64, file=output)
            print("VR_PROBE roll origin=(0, 80) desktop=(1920, 1080) span=1.5", file=output)
            if right_y != 80:
                print(f"VR_PROBE roll right_origin=(0, {right_y})", file=output)

            def crop(tag, eye, center=None, index=0):
                desktop = "pilot-" in tag or tag.startswith("empty-")
                size = (1920, 1080) if desktop else (320, 352)
                image = Image.new("RGB", (320, 192), (180, 190, 210 - eye))
                if center:
                    x, y = center
                    color = (120 + index, 170, 210) if tag.startswith("honeybee-") else (index, 20, 40)
                    left = x if tag.startswith("no-wing-") else x - 2
                    right = x + 2 if tag.startswith("no-tail-") and index else x + 3
                    image.paste(color, (left, y - 1, right, y + 1))
                path = self.profile / f"{tag}-123-{eye}.png"
                image.save(path)
                print(f"VR_PROBE {tag}_eye={eye} size={size} file={path}", file=output)
                if silhouette and eye == 0:
                    print(f"VR_PROBE target tag={tag} samples=8", file=output)

            for eye in range(2):
                crop("arc-before", eye)
                crop("arc-after", eye)
            for i in range(60):
                crop(f"empty-{i:02}", 0)
                crop(f"pilot-{i:02}", 0, (160, 96), i)
                if silhouette:
                    for prefix in check_moving.GROUPS:
                        crop(f"{prefix}pilot-{i:02}", 0, (160, 96), i)
                if paired:
                    crop(f"honeybee-pilot-{i:02}", 0, (160, 96), i)
                for eye in range(2):
                    pose = dict(azimuth=3 + 12 * i / 59, elevation=2.3)
                    x, y = check_visibility.project(xr, eye, pose, 100)
                    crop(f"arc-{i:02}", eye, (x, y - (right_y if eye else 80)), i)
                    if silhouette:
                        for prefix in check_moving.GROUPS:
                            crop(f"{prefix}arc-{i:02}", eye, (x, y - 80), i)
                    if paired:
                        crop(f"honeybee-arc-{i:02}", eye, (x, y - 80), i)
                print(f"VR_PROBE roll frame={i} range=100 fov=30.21915", file=output)
            print("VR_PROBE moving complete tick=0 frames=60", file=output)
        return log

    def test_asymmetric_eye_crops_survive_windows_transfer(self):
        log = self.moving(right_y=36)
        text = log.read_text().replace(str(self.profile) + "/", "C:\\profile\\")
        log.write_text(text)
        result = check_moving.verify(self.folder)
        self.assertEqual((result["eye_origin"], result["right_eye_origin"]), ((0, 80), (0, 36)))
        for invalid in ("(0, 161)", "(-1, 36)", "(0, 36)\nVR_PROBE roll right_origin=(0, 36)"):
            log.write_text(text.replace("right_origin=(0, 36)", f"right_origin={invalid}"))
            with self.assertRaisesRegex(ValueError, "eye crop"):
                check_moving.verify(self.folder)

    def test_silhouette_measures_lost_area_in_each_eye(self):
        log = self.moving(silhouette=True)
        result = check_moving.verify(self.folder)
        self.assertEqual((len(result["sources"]), len(result["samples"])), (604, 180))
        self.assertEqual(len(result["silhouette_summary"]), 6)
        self.assertEqual(result["msaa"], dict(original=4, requested="8", active=8))
        for summary in result["silhouette_summary"]:
            expected = (4, 0) if summary["part"] == "wing" else (2, 1)
            self.assertEqual((summary["median"], summary["zero"]), expected)
        for row in result["samples"]:
            self.assertEqual(row["tail_silhouette_px"], 2 if row["frame"] else 0)
            self.assertEqual(row["wing_silhouette_px"], 4)
        self.assertEqual(result["silhouette_maps"][0]["wing"], [95*320+158, 95*320+159, 96*320+158, 96*320+159])
        out = self.folder / "viewer"
        check_moving.write_report(self.folder, out, result)
        self.assertEqual(len(list(out.glob("*.png"))), 604)
        self.assertNotIn("SILHOUETTE_", (out / "index.html").read_text(encoding="utf-8"))
        exercise = (out / "orientation.html").read_text(encoding="utf-8")
        cases = json.loads(exercise.split("const cases = ")[1].split(";")[0])
        self.assertEqual(len(cases), 18)
        for view in check_moving.VIEWS:
            group = [c for c in cases if c["view"] == view]
            self.assertEqual([c["bank"] for c in group], [0, 6, 174, 180, 186, 354])
            self.assertEqual([c["answer"] for c in group], ["upright"] * 2 + ["inverted"] * 3 + ["upright"])
            for case in group:
                self.assertIn(case["image"], result["sources"])
                self.assertTrue(case["image"].startswith("pilot-" if view == "desktop" else "arc-"))
                self.assertTrue(case["image"].endswith("-1.png" if view == "right" else "-0.png"))
        motion = (out / "motion.html").read_text(encoding="utf-8")
        clips = json.loads(motion.split("const cases = ")[1].split(";")[0])
        self.assertEqual(len(clips), 18)
        for view in check_moving.VIEWS:
            group = [c for c in clips if c["view"] == view]
            self.assertEqual([c["bank"] for c in group], [54, 114, 174, 234, 294, 354])
            self.assertEqual([c["answer"] for c in group], ["upright"] + ["inverted"] * 3 + ["upright"] * 2)
            rows = [r for r in result["samples"] if r["view"] == view]
            for i, clip in enumerate(group):
                self.assertEqual(len(clip["frames"]), 10)
                self.assertEqual(clip["image"], clip["frames"][-1])
                self.assertEqual(clip["center"], list(rows[10 * i + 4]["center_px"]))
                for j, name in enumerate(clip["frames"]):
                    self.assertIn(name, result["sources"])
                    self.assertEqual(name, "{}-{:02}-123-{}.png".format(
                        "pilot" if view == "desktop" else "arc", 10 * i + j, int(view == "right")))
        text = log.read_text()
        for original, wrong in (("tag=lean samples=4", "tag=lean samples=8"),
                                ("tag=arc-42 samples=8", "tag=arc-42 samples=4"),
                                ("requested=8", "requested=default")):
            log.write_text(text.replace(original, wrong))
            with self.assertRaisesRegex(ValueError, "MSAA|sample counts"):
                check_moving.verify(self.folder)
        log.write_text(text.replace("wing_frame_left", "wrong-part"))
        with self.assertRaisesRegex(ValueError, "wing and tail"):
            check_moving.verify(self.folder)
        log.write_text(text.replace("no-tail-arc-00_eye=1", "discarded"))
        with self.assertRaisesRegex(ValueError, "Missing or duplicated"):
            check_moving.verify(self.folder)

    def test_msaa_comparison_requires_matching_pack_and_cameras(self):
        log = self.moving(silhouette=True)
        baseline = self.folder
        log.write_text(log.read_text().replace("requested=8 active=8", "requested=default active=4")
                       .replace("samples=8", "samples=4"))
        trial_log = self.moving(silhouette=True)
        for folder in (baseline, self.folder):
            (folder / "inputs.json").write_text(json.dumps({"pack": "f" * 64}))
        path = self.profile / "no-wing-pilot-00-123-0.png"
        with Image.open(path) as omitted:
            omitted.putpixel((160, 95), (180, 190, 210))
            omitted.save(path)
        report = self.folder / "comparison"
        trial = check_moving.verify(self.folder, baseline, report=report)
        for folder in (report, report / "default"):
            self.assertIn("if (true)", (folder / "index.html").read_text(encoding="utf-8"))
        self.assertNotEqual((report / path.name).read_bytes(), (report / "default" / path.name).read_bytes())
        self.assertEqual([r["same"] for r in trial["msaa_comparison"]], [59] + [60] * 5)
        self.assertEqual(trial["msaa_comparison"][0]["more"], 1)
        self.assertEqual(trial["samples"][0]["default_wing_silhouette_px"], 4)
        self.assertEqual(trial["samples"][0]["wing_silhouette_px"], 5)
        original = check_moving.verify(baseline)
        with self.assertRaisesRegex(ValueError, "different MSAA"):
            check_moving.compare_msaa(baseline, original, baseline, original)
        trial_log.write_text(trial_log.read_text().replace("0.064", "0.065"))
        with self.assertRaisesRegex(ValueError, "camera settings"):
            check_moving.compare_msaa(baseline, original, self.folder, trial)
        trial_log.write_text(trial_log.read_text().replace("0.065", "0.064"))
        (self.folder / "inputs.json").write_text(json.dumps({"pack": "a" * 64}))
        with self.assertRaisesRegex(ValueError, "input files"):
            check_moving.compare_msaa(baseline, original, self.folder, trial)

    def test_part_occlusion_is_not_silhouette_and_camera_drift_fails(self):
        background = Image.new("RGB", (96, 96))
        full = background.copy()
        full.paste((10, 0, 0), (46, 48, 50, 49))
        hidden = full.copy()
        hidden.putpixel((46, 48), (0, 0, 0))  # exposed background
        hidden.putpixel((47, 48), (0, 0, 16))  # fuselage still present
        hidden.putpixel((48, 48), (7, 0, 0))  # below-threshold change
        result, indices = check_moving.component(background, full, hidden, (48, 48))
        self.assertEqual(result, dict(silhouette_px=1, changed_px=2))
        self.assertEqual(indices, [96 * 48 + 46])
        hidden.putpixel((0, 0), (8, 0, 0))
        with self.assertRaisesRegex(ValueError, "outside"):
            check_moving.component(background, full, hidden, (48, 48))
        with self.assertRaisesRegex(ValueError, "entire aircraft"):
            check_moving.component(background, full, background, (48, 48))

    def test_factory_and_honeybee_share_controls_and_preserve_paint_identity(self):
        log = self.moving(paired=True)
        data = check_moving.verify(self.folder)
        self.assertEqual(data["tier"], "low")
        self.assertEqual(len(data["sources"]), 424)
        self.assertEqual(len(data["samples"]), 360)
        self.assertEqual(data["strong_delta"], 64)
        self.assertEqual(len(data["paired_counts"]), 6)
        for row in data["paired_counts"]:
            expected = (0, 60, 0) if row["metric"] == "changed_px" else (0, 0, 60)
            self.assertEqual((row["more"], row["same"], row["fewer"]), expected)
        for first, second in zip(data["samples"][::2], data["samples"][1::2]):
            self.assertEqual((first["paint"], second["paint"]), ("factory", "honeybee"))
            self.assertEqual((first["strong_px"], second["strong_px"]), (10, 0))
            for field in ("frame", "view", "bank_deg", "center_px", "changed_px"):
                self.assertEqual(first[field], second[field])
        out = self.folder / "viewer"
        check_moving.write_report(self.folder, out, data)
        self.assertEqual(len(list(out.glob("*.png"))), 424)
        self.assertNotIn("PAIRED_COUNTS", (out / "index.html").read_text(encoding="utf-8"))
        text = log.read_text()
        log.write_text(text.replace("factory,honeybee", "factory,unknown"))
        with self.assertRaisesRegex(ValueError, "comparison identity"):
            check_moving.verify(self.folder)
        log.write_text(text.replace("VR_PROBE honeybee-arc-00_eye=1", "discarded"))
        with self.assertRaisesRegex(ValueError, "Missing or duplicated"):
            check_moving.verify(self.folder)
        log.write_text(text)
        target = self.profile / "honeybee-arc-00-123-1.png"
        with Image.open(target) as img:
            img.putpixel((1, 1), (100, 0, 0))
            img.save(target)
        with self.assertRaisesRegex(ValueError, "outside the aircraft window"):
            check_moving.verify(self.folder)
        target.write_bytes((self.profile / "arc-00-123-1.png").read_bytes())
        with self.assertRaisesRegex(ValueError, "Repeated frame"):
            check_moving.verify(self.folder)

    def test_moving_matches_all_three_views_and_writes_verified_crops(self):
        self.moving()
        data = check_moving.verify(self.folder)
        self.assertEqual(len(data["samples"]), 180)
        self.assertEqual({s["changed_px"] for s in data["samples"]}, {10})
        self.assertEqual([s["view"] for s in data["samples"][:3]], ["desktop", "left", "right"])
        out = self.folder / "viewer"
        check_moving.write_report(self.folder, out, data)
        self.assertEqual(len(list(out.glob("*.png"))), 244)
        self.assertNotIn("SAMPLE_DATA", (out / "index.html").read_text(encoding="utf-8"))
        (self.profile / "arc-59-123-0.png").write_bytes(b"stale")
        with self.assertRaisesRegex(ValueError, "Changed after"):
            check_moving.write_report(self.folder, self.folder / "changed", data)

    def test_moving_rejects_drift_stale_frame_wrong_zoom_and_missing_sample(self):
        log = self.moving()
        text = log.read_text()
        for old, new, error in (("frame=25 ", "frame=24 ", "ordered"),
                                ("range=100", "range=101", "range"),
                                ("fov=30.21915", "fov=45", "zoom")):
            log.write_text(text.replace(old, new, 1))
            with self.assertRaisesRegex(ValueError, error):
                check_moving.verify(self.folder)
        log.write_text(text)
        for dest, source, error in (("arc-after", "arc-00", "Background changed"),
                                    ("arc-01", "arc-00", "Repeated frame"),
                                    ("pilot-00", "empty-00", "No aircraft")):
            path = self.profile / f"{dest}-123-0.png"
            saved = path.read_bytes()
            path.write_bytes((self.profile / f"{source}-123-0.png").read_bytes())
            with self.assertRaisesRegex(ValueError, error):
                check_moving.verify(self.folder)
            path.write_bytes(saved)

    def cold_capture(self):
        log = self.capture(windows=True)
        log.parent.rename(self.folder / "checks/cold-test")
        sim = self.folder / "simulator"
        sim.mkdir()
        pair = Image.new("RGB", (640, 352))
        for i, path in enumerate(sorted(self.profile.glob("vr-*.png"))):
            with Image.open(path) as image:
                pair.paste(image, (i * 320, 0))
        turn = pair.crop((16, 0, 656, 352))
        captures = []
        for frame, name in enumerate(("arrival", "pilot", "turn"), 1):
            eyes = [dict(eye=side, viewport=[320 * i, 0, 320, 352]) for i, side in enumerate(("left", "right"))]
            geometry = dict(projection_eyes=eyes, layout="side_by_side", frame_id=frame, session_id="test")
            status = dict(capture_id=name, layer="projection_native", eye="both", width=640, height=352,
                          requestFrame=frame, capturedFrame=frame, geometry=geometry)
            sidecar = sim / f"screenshot_status.{name}.json"
            sidecar.write_text(json.dumps(status))
            path = sim / f"screenshot.{name}.bmp"
            (turn if name == "turn" else pair).save(path)
            captures.append(dict(capture=name, frame=frame, sha256=sha256(path.read_bytes()).hexdigest()))
        return sim, captures, pair, turn

    def test_managed_export_requires_three_matching_captures(self):
        sim, captures, _, _ = self.cold_capture()
        arrival, pilot, turn = captures
        expected = [[110, 248], [72, 210]]
        self.assertEqual(verify_cold(self.folder)["pilot"], expected)
        private = self.folder / "OpenRC Simulator VR" / "simulator"
        private.parent.mkdir()
        sim.rename(private)
        measured = verify_cold(self.folder, captures=captures)
        self.assertEqual(measured["arrival"], expected)
        self.assertEqual(measured["pilot"], expected)
        self.assertTrue(measured["both_eyes_changed"])
        for invalid in ([], [pilot, turn], [pilot, arrival, turn], [arrival, pilot, pilot],
                        [arrival, dict(pilot, sha256="0" * 64), turn], [arrival, pilot, dict(turn, frame=4)]):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                verify_cold(self.folder, captures=invalid)
        private.rename(sim)
        (sim / "screenshot.arrival.bmp").unlink()
        with self.assertRaises(ValueError):
            verify_cold(self.folder, captures=captures)
        (sim / "screenshot_status.arrival.json").unlink()
        self.assertNotIn("arrival", verify_cold(self.folder))
        with self.assertRaises(ValueError):
            verify_cold(self.folder, captures=captures)

    def test_inset_projection_must_follow_turn_in_both_eyes(self):
        sim, captures, _, turn = self.cold_capture()
        status = json.loads((sim / "screenshot_status.turn.json").read_text())
        status.update(capture_id="spotter", requestFrame=4, capturedFrame=4)
        status["geometry"]["frame_id"] = 4
        (sim / "screenshot_status.spotter.json").write_text(json.dumps(status))
        path = sim / "screenshot.spotter.bmp"
        record = dict(capture="spotter", frame=4)
        captures.append(record)
        turn.putpixel((0, 0), (2, 3, 4))
        turn.save(path)
        record["sha256"] = sha256(path.read_bytes()).hexdigest()
        with self.assertRaisesRegex(ValueError, "Stale right eye"):
            verify_cold(self.folder, captures=captures)
        turn.putpixel((320, 0), (2, 3, 4))
        turn.save(path)
        record["sha256"] = sha256(path.read_bytes()).hexdigest()
        verify_cold(self.folder, captures=captures)

    def test_export_eyes_and_turn_belong_to_one_session(self):
        sim, captures, _, _ = self.cold_capture()
        sidecar = sim / "screenshot_status.turn.json"
        original = sidecar.read_text()
        for change in ("session", "eye", "viewport", "stale"):
            status = json.loads(original)
            geometry = status["geometry"]
            if change == "session":
                geometry["session_id"] = "different"
            elif change == "eye":
                geometry["projection_eyes"][1]["eye"] = "left"
            elif change == "viewport":
                geometry["projection_eyes"][0]["viewport"] = [320, 0, 320, 352]
            else:
                status["requestFrame"] = 2
            sidecar.write_text(json.dumps(status))
            with self.subTest(change=change), self.assertRaises(ValueError):
                verify_cold(self.folder, captures=captures)

    def test_managed_export_rejects_bad_pixels_even_with_matching_hashes(self):
        sim, captures, pair, turn = self.cold_capture()
        arrival_file = sim / "screenshot.arrival.bmp"
        # The runtime can report a tracked pose and a new frame even if
        # the export lacks multiview shaders and submitted two black eyes.
        Image.new("RGB", pair.size).save(arrival_file)
        blank = dict(captures[0], sha256=sha256(arrival_file.read_bytes()).hexdigest())
        with self.assertRaisesRegex(ValueError, "Blank left eye for arrival"):
            verify_cold(self.folder, captures=[blank, *captures[1:]])
        pair.crop((0, 141, 640, 493)).save(arrival_file)
        clipped = dict(captures[0], sha256=sha256(arrival_file.read_bytes()).hexdigest())
        with self.assertRaisesRegex(ValueError, "arrival left panel"):
            verify_cold(self.folder, captures=[clipped, *captures[1:]])
        pair.save(arrival_file)
        turn_file = sim / "screenshot.turn.bmp"
        for x, other in ((0, 320), (320, 0)):
            for reason, eye in [("Blank", Image.new("RGB", (320, 352), "blue")),
                                ("Duplicated", turn.crop((other, 0, other + 320, 352))),
                                ("Unchanged", pair.crop((x, 0, x + 320, 352)))]:
                broken = turn.copy()
                broken.paste(eye, (x, 0))
                broken.save(turn_file)
                captures[2]["sha256"] = sha256(turn_file.read_bytes()).hexdigest()
                with self.subTest(reason=reason, x=x), self.assertRaisesRegex(ValueError, reason):
                    verify_cold(self.folder, captures=captures)

    def test_windows_pair_identity_order_and_dimensions(self):
        log = self.capture(windows=True)
        self.assertEqual(verify(self.folder)["vr"], [[110, 248], [72, 210]])
        left, right = sorted(self.profile.glob("vr-*.png"))
        wrong = right.rename(self.profile / "vr-456-1.png")
        text = log.read_text(encoding="utf-8")
        log.write_text(text.replace(right.name, wrong.name), encoding="utf-8")
        with self.assertRaises(ValueError):
            verify(self.folder)
        log.write_text(text, encoding="utf-8")
        wrong.rename(right)
        a, b = left.read_bytes(), right.read_bytes()
        left.write_bytes(b)
        right.write_bytes(a)
        with self.assertRaises(ValueError):
            verify(self.folder)
        with Image.open(right) as original:
            original.crop((0, 0, 320, 351)).save(left)
        right.write_bytes(b)
        with self.assertRaises(ValueError):
            verify(self.folder)
