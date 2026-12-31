"""Check a tiny Windows candidate without launching the executable."""

from hashlib import sha256
import json
from pathlib import Path
import struct
import tempfile
import unittest

from tools.graphics.raytracing.test_package_windows import embedded, pe
from tools.vr import pilot_kit, pilot_source, windows_candidate as candidate


class CandidateTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.vr = self.root / "tools/vr"
        self.vr.mkdir(parents=True)
        self.kits = self.root / "kits"
        self.pins = self.vr / candidate.PINS
        self.receipt = self.vr / pilot_source.RECEIPT
        source = dict(commit="a" * 40, commit_date="2026-01-01T00:00:00Z", version="v0.8.1",
                      dirty=False, worktree_sha256=sha256(b"").hexdigest())
        self.pilot = dict(source=source, inputs_sha256="b" * 64)
        self.receipt.write_text(json.dumps(self.pilot))
        dll = bytearray(pe(b"bridge"))
        struct.pack_into("<H", dll, 64 + 22, 0x2002)
        self._install(dll, pilot_source.build_info(self.pilot))

    def _install(self, dll, info):
        exe = embedded([
            (b"native/vr_exit/vr_exit.gdextension", b"res://openrc_vr_exit.dll"),
            (b"native/vr_exit/openrc_vr_exit.dll.sha256", sha256(dll).hexdigest().encode()),
            (b"native/vr_exit/LICENSE.godot-cpp.md", b"license"),
            (b"build_info.json", json.dumps(info).encode()),
        ])
        self.files = {pilot_kit.EXE: exe, "openrc_vr_exit.dll": dll, "LICENSE.godot-cpp.md": b"license"}
        self.expected = {name: sha256(data).hexdigest() for name, data in self.files.items()}
        self.pins.write_text(json.dumps(self.expected))
        self.folder = self.kits / self.expected[pilot_kit.EXE]
        self.folder.mkdir(parents=True)
        for name, data in self.files.items():
            (self.folder / name).write_bytes(data)

    def verify(self):
        return candidate.verify(self.root, self.kits)

    def test_exact_candidate_and_embedded_identity(self):
        self.assertEqual(pilot_kit.EXE, "OpenRC Simulator VR.exe")
        self.assertEqual(self.verify(), (self.folder / pilot_kit.EXE, self.pilot, self.expected))
        self.pilot["source"]["commit"] = "c" * 40
        self.receipt.write_text(json.dumps(self.pilot))
        with self.assertRaisesRegex(ValueError, "frozen pilot identity"):
            self.verify()

    def test_only_three_exact_pins(self):
        invalid = [{}, dict(self.expected, extra="a" * 64), []]
        invalid.extend({**self.expected, pilot_kit.EXE: value} for value in ("../kit", "A" * 64, 123))
        for pins in invalid:
            self.pins.write_text(json.dumps(pins))
            with self.subTest(pins=pins), self.assertRaisesRegex(ValueError, "binary pins"):
                self.verify()
        self.pins.write_text('{' + json.dumps(pilot_kit.EXE) + ':"x",' + json.dumps(self.expected)[1:])
        with self.assertRaisesRegex(ValueError, "duplicate"):
            self.verify()

    def test_development_export_requires_its_own_inventory_and_exact_pins(self):
        inventory = self.vr / "edition.json"
        inventory.write_bytes(b'{"private_dirty":true}')
        receipt = self.vr / candidate.DEVELOPMENT
        identity = dict(format=candidate.DEVELOPMENT_FORMAT, snapshot_sha256=sha256(inventory.read_bytes()).hexdigest(),
                        sha256=self.expected)
        receipt.write_text(json.dumps(identity))
        with self.assertRaisesRegex(ValueError, "Ambiguous"):
            self.verify()
        self.receipt.unlink()
        with self.assertRaisesRegex(ValueError, "Unexpected Windows"):
            self.verify()  # A clean pilot executable cannot pose as a local development build.
        self._install(self.files["openrc_vr_exit.dll"], dict(dirty=True, variant="openrc_vr_experimental"))
        with self.assertRaisesRegex(ValueError, "development receipt"):
            self.verify()
        identity["sha256"] = self.expected
        receipt.write_text(json.dumps(identity))
        self.assertEqual(self.verify(), (self.folder / pilot_kit.EXE, identity, self.expected))
        receipt.write_text(json.dumps(dict(identity, compare_replay="true")))
        with self.assertRaisesRegex(ValueError, "development receipt"):
            self.verify()
        for opts in [dict(compare_msaa=True), dict(compare_msaa=1, compare_replay=True),
                     dict(time_spotter=True), dict(time_spotter=1, compare_replay=True),
                     dict(time_spotter=True, compare_replay=True, compare_msaa=True)]:
            receipt.write_text(json.dumps(dict(identity, **opts)))
            with self.assertRaisesRegex(ValueError, "development receipt"):
                self.verify()
        timed = dict(identity, compare_replay=True, time_spotter=True)
        receipt.write_text(json.dumps(timed))
        self.assertEqual(self.verify()[1], timed)
        identity.update(compare_replay=True, compare_msaa=True)
        receipt.write_text(json.dumps(identity))
        self.assertEqual(self.verify()[1], identity)
        inventory.write_bytes(b'{}')
        with self.assertRaisesRegex(ValueError, "development receipt"):
            self.verify()

    def test_extra_file_or_changed_bytes(self):
        extra = self.folder / "override.cfg"
        extra.touch()
        with self.assertRaisesRegex(ValueError, "contents"):
            self.verify()
        extra.unlink()
        for name, data in self.files.items():
            path = self.folder / name
            path.write_bytes(data + b"x")
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "hash mismatch"):
                self.verify()
            path.write_bytes(data)

    def test_linked_kit(self):
        link = self.root / "alias"
        try:
            link.symlink_to(self.kits, target_is_directory=True)
        except OSError as error:
            self.skipTest(str(error))
        with self.assertRaisesRegex(ValueError, "linked"):
            candidate.verify(self.root, link)

    def test_valid_pin_cannot_substitute_an_exe_or_x86_image_for_the_bridge(self):
        name = "openrc_vr_exit.dll"
        x86 = bytearray(self.files[name])
        struct.pack_into("<H", x86, 64 + 4, 0x14C)
        for image in (pe(b"bridge"), x86, b"MZ"):
            (self.folder / name).write_bytes(image)
            self.expected[name] = sha256(image).hexdigest()
            self.pins.write_text(json.dumps(self.expected))
            with self.assertRaisesRegex(ValueError, "x64 PE|DOS header"):
                self.verify()


if __name__ == "__main__":
    unittest.main()
