"""MP-PUB-00b. Package staging checks without compiling Rust or loading code."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import build_quiche as builder


class StageTest(unittest.TestCase):
    target = "aarch64-apple-darwin"
    library = "lib/libopenrc_quiche.dylib"
    notice = "notices/boring-sys-5.7.2/deps/boringssl/LICENSE"

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name) / "package"
        self.out = Path(folder.name) / "out"
        for name in (self.library, self.notice, "include/quiche.h", "dependencies.json",
                     "notices/rust/COPYRIGHT-library.html"):
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(name)
        (self.root / "Cargo.lock").write_bytes((builder.CRATE / "Cargo.lock").read_bytes())
        (self.root / "LICENSE").write_bytes((builder.ROOT / "LICENSE").read_bytes())
        self.hash = builder.digest(self.root / "include/quiche.h")
        self.write_receipt()

    def write_receipt(self, **changes):
        receipt = dict(target=self.target, files=builder.inventory(self.root), inputs=builder.inputs())
        (self.root / "receipt.json").write_text(json.dumps(receipt | changes))

    def stage(self):
        with patch.object(builder, "HEADER_HASH", self.hash):
            builder.stage(self.root, self.out, self.target)

    def refused(self):
        with self.assertRaises(ValueError):
            self.stage()
        self.assertFalse(self.out.exists())

    def test_select_libclang_from_the_active_compiler(self):
        for layout in ("CommandLineTools", "Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain"):
            with self.subTest(layout=layout):
                usr = self.root / layout / "usr"
                clang = usr / "bin/clang"
                (usr / "lib").mkdir(parents=True)
                with self.assertRaisesRegex(ValueError, "libclang.dylib"):
                    builder.mac_libclang(clang)
                (usr / "lib/libclang.dylib").touch()
                self.assertEqual(builder.mac_libclang(clang), str(usr / "lib"))

    def test_only_stages_runtime_and_header(self):
        self.stage()
        self.assertEqual(builder.inventory(self.out), {
            self.library: builder.digest(self.root / self.library), "include/quiche.h": self.hash})

    def test_wrong_platform(self):
        self.write_receipt(target="x86_64-unknown-linux-gnu")
        self.refused()

    def test_stale_sources(self):
        self.write_receipt(inputs=builder.inputs() | {"src/lib.rs": "old"})
        self.refused()

    def test_library_changed_after_build(self):
        (self.root / self.library).write_bytes(b"changed")
        self.refused()

    def test_link_to_identical_library(self):
        path = self.root / self.library
        moved = path.rename(self.root.parent / "outside")
        path.symlink_to(moved)
        self.refused()

    def test_missing_notice_even_with_matching_inventory(self):
        (self.root / self.notice).unlink()
        self.write_receipt()
        self.refused()

    def test_incompatible_header_even_with_matching_inventory(self):
        (self.root / "include/quiche.h").write_bytes(b"wrong")
        self.write_receipt()
        self.refused()


if __name__ == "__main__":
    unittest.main()
