"""Offline failure cases for the Monado Hangar journey."""

import json
from pathlib import Path
import tempfile
import unittest

try:
    from PIL import Image
except ImportError:
    Image = None

from tools.vr import check_hangar


@unittest.skipIf(Image is None, "Stereo checks require Pillow")
class HangarEyes(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.out = Path(tmp.name)
        profile = self.out / "profile"
        profile.mkdir()
        self.log = self.out / "check" / "trial" / "engine.log"
        self.log.parent.mkdir(parents=True)
        self.xr = {
            "template": True, "use_xr": True, "window_focused": True, "view_count": 2, "eye_size": [330, 330],
            "projections": {"args": [{"args": [1, 0, 0, 0, 0, 1, 0, 0, 0, 0]}] * 2},
            "offsets": {"args": [{"args": [0] * 9 + [x]} for x in (-.03, .03)]},
        }
        records = ["VR_HANGAR started", "VR_PILOT diagnostics " + json.dumps(self.xr)]
        for index, tag in enumerate(check_hangar.SCREENS):
            for eye, center in enumerate((168, 162)):
                path = profile / f"{tag}-123-{eye}.png"
                records.append(f"VR_PROBE {tag}_eye={eye} size=(330, 330) file={path}")
                image = Image.new("RGB", (330, 330))
                dx, dy = (102, 58) if tag == "compact" else (128, 72)
                image.paste((255, 10 * index, 0), (center - dx, 165 - dy, center + dx, 165 + dy))
                image.save(path)
        records.extend(["VR_HANGAR_PROBE completed start=14 held=42", "VR_HANGAR exit running=false"])
        self.log.write_text("\n".join(records))

    def test_quad_and_resize(self):
        result = check_hangar.verify(self.out)
        self.assertEqual(result["home"]["panel_edges_px"][0], (40, 93, 296, 237))
        self.assertEqual(result["compact"]["panel_edges_px"][1], (60, 107, 264, 223))

    def test_missing_or_duplicate_station_eye(self):
        left = self.out / "profile/station-123-0.png"
        right = self.out / "profile/station-123-1.png"
        right.write_bytes(left.read_bytes())
        with self.assertRaisesRegex(ValueError, "Identical"):
            check_hangar.verify(self.out)
        right.unlink()
        with self.assertRaisesRegex(ValueError, "station pair"):
            check_hangar.verify(self.out)

    def test_unresized_or_swapped(self):
        left = self.out / "profile/home-123-0.png"
        with Image.open(left) as image:
            for eye, tag in [(0, "compact"), (1, "home")]:
                with self.subTest(tag=tag), self.assertRaisesRegex(ValueError, "edges"):
                    check_hangar.measure_panel(image, self.xr, eye, tag)

    def test_unexpected_restart(self):
        self.log.write_text("Graphics mode: restarting into high.\n" + self.log.read_text())
        with self.assertRaisesRegex(ValueError, "restart"):
            check_hangar.verify(self.out)
