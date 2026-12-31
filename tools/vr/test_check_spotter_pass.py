import json
import unittest
from unittest.mock import patch

from tools.vr import check_monado, check_spotter_pass as probe

try:
    from PIL import Image
except ImportError:
    Image = None


class SpotterPassTest(unittest.TestCase):
    def test_crossing_includes_partial_and_full_coverage(self):
        def measure(values):
            return probe.crossing([dict(aircraft_px=12, covered_px=n) for n in values])

        self.assertEqual(measure([0, 1, 12, 3, 0, 0]), dict(
            first_overlap=1, last_overlap=3, first_clear=4, peak_fraction=1))
        for values in ([0, 0], [1, 0], [0, 1], [0, 1, 0, 1, 0]):
            with self.assertRaises(ValueError):
                measure(values)

    def test_missing_or_shifted_sample_cannot_pass(self):
        rows = []
        for mode in ("off", "on"):
            for tag, point in [("before", None), *probe.path(), ("after", None)]:
                rows.append(dict(tag=f"pass-{mode}-{tag}", position=point, draws=81, primitives=1200))

        def read(inputs, *, legacy=False):
            text = "".join(f"VR_PROBE pass sample={json.dumps(row)}\n" for row in inputs)
            return probe.samples(text + "VR_PROBE pass complete tick=0\n", legacy=legacy)

        with self.assertRaisesRegex(ValueError, "Missing screen visibility"):
            read(rows)
        self.assertEqual(len(read(rows, legacy=True)), 72)
        rows[0]["shown"] = False
        with self.assertRaisesRegex(ValueError, "Missing screen visibility"):
            read(rows, legacy=True)
        for broken in (rows[1:], [*rows[:-2], *rows[-1:]], rows[:-2] + [rows[1], rows[-1]]):
            with self.assertRaises(ValueError):
                read(broken)
        rows[-2]["position"] = [0, 0, -10]
        with self.assertRaisesRegex(ValueError, "position"):
            read(rows)

    def test_visibility_has_one_hidden_interval_and_no_hidden_draw_cost(self):
        def read(hidden, edit_tag=None, **edits):
            lines = []
            for mode in ("off", "on"):
                for tag, point in [("before", None), *probe.path(), ("after", None)]:
                    shown = mode == "on" and tag not in hidden
                    row = dict(tag=f"pass-{mode}-{tag}", position=point, draws=81 + shown,
                               primitives=1200, shown=shown)
                    if row["tag"] == edit_tag:
                        row.update(edits)
                    lines.append("VR_PROBE pass sample=" + json.dumps(row))
            return probe.samples("\n".join([*lines, "VR_PROBE pass complete tick=0"]))

        span = ["low-08", "low-09", "low-10"]
        self.assertFalse(read(span)["pass-on-low-09"]["shown"])
        for hidden in ([], span[::2], ["before"], ["after"], ["low-00"], ["low-20"], ["turn-02"]):
            with self.assertRaises(ValueError, msg=hidden):
                read(hidden)
        for tag, flag in [("off-before", True), ("on-after", None), ("on-low-09", 0)]:
            with self.assertRaisesRegex(ValueError, "visibility"):
                read(span, f"pass-{tag}", shown=flag)
        with self.assertRaisesRegex(ValueError, "draw count"):
            read(span, "pass-on-low-09", draws=82)

    def test_visible_overlap_fails_in_either_eye_but_preserves_legacy_crossing(self):
        row = dict(tag="pass-on-low-08")
        self.assertEqual(probe.blocked_pixels(row, 1, 0), 1)
        self.assertEqual(probe.blocked_pixels(dict(row, shown=False), 10, 1), 0)
        for eye in (0, 1):
            with self.assertRaisesRegex(ValueError, f"eye {eye}"):
                probe.blocked_pixels(dict(row, shown=True), 1, eye)
        with self.assertRaisesRegex(ValueError, "turn"):
            probe.blocked_pixels(dict(tag="pass-on-turn-00"), 1, 0)

    @unittest.skipIf(Image is None, "Stereo checks require Pillow")
    def test_hidden_screen_must_match_both_regions_at_eight_levels(self):
        off = Image.new("RGB", (10, 10))
        for xy in ((1, 1), (9, 9)):
            on = off.copy()
            args = off, on, (0, 0, 5, 5), (5, 5, 10, 10), "low-04"
            on.putpixel(xy, (0, 7, 0))
            probe.check_hidden(*args)
            on.putpixel(xy, (0, 8, 0))
            with self.assertRaisesRegex(ValueError, "low-04"):
                probe.check_hidden(*args)

    def test_completed_flight_matches_backend_and_paired_digest(self):
        flight = dict(backend="gdscript_reference", backend_ok=True, accepted_ticks=1200, native_ticks=0,
                      aircraft_out_of_view=True, aircraft_reacquired=True, numeric_sha256="a" * 64)
        text = "\n".join(["VR_PROBE pass complete tick=0", "VR_PROBE pass flight suspended tick=1200",
                          "VR_PROBE flight " + json.dumps(flight),
                          "VR_PROBE completed 1200 ticks, paused and restarted",
                          "VR_PILOT exit stopping_seen=true running=false"])
        args = flight["backend"], flight["numeric_sha256"]
        probe.check_completion(text, *args)
        for invalid in [text.replace("tick=1200", "tick=1199"), text.replace("running=false", "running=true"),
                        text.replace("a" * 64, "b" * 64), text.replace("true", "false", 1)]:
            with self.assertRaises(ValueError):
                probe.check_completion(invalid, *args)

    def test_pass_needs_its_own_packed_run(self):
        for extra in ([], ["--spotter", "--pack", "private.exe"]):
            argv = ["check_monado", "--godot", "godot", "--spotter-pass", "--backend", "gdscript_reference", *extra]
            with patch("sys.argv", argv), patch("sys.stderr"), self.assertRaises(SystemExit) as error:
                check_monado.main()
            self.assertEqual(error.exception.code, 2)
