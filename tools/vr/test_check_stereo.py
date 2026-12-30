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
