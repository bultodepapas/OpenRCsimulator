"""Exercise the Windows Club staging contract without a compiler or Godot."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import build_windows as win


class WindowsChecksTest(unittest.TestCase):
    def test_git_bash_fixtures_avoid_subject_path_conversion(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            git = root / "Git for Windows"
            bash = git / "usr/bin/bash.exe"
            bash.parent.mkdir(parents=True)
            bash.touch()
            with patch.object(win.subprocess, "check_output", return_value=str(git / "mingw64/libexec/git-core")), \
                    patch.object(win.subprocess, "run") as run:
                fixture = win.credentials(root)
            command = run.call_args.args[0]
            self.assertEqual(command[0], bash)
            self.assertTrue(Path(command[-1]).samefile(Path(__file__).with_name("trial_credentials.sh")))
            self.assertEqual(run.call_args.kwargs["env"]["MSYS2_ARG_CONV_EXCL"], "*")
            self.assertEqual(run.call_args.kwargs["cwd"], fixture)
            self.assertTrue(fixture.is_dir())

    def test_native_check_needs_marker_even_on_clean_exit(self):
        with patch.object(win.subprocess, "run"), patch.object(win.subprocess, "check_output", return_value=""):
            with self.assertRaises(ValueError):
                win.native_check(Path.cwd(), Path.cwd(), ["g++"], "test_windows", "loopback PASS")

    def test_dll_imports_require_quiche_and_static_compiler_runtimes(self):
        dlls = {win.LIBRARY: ["KERNEL32.dll"], "codec.dll": ["openrc_quiche.dll", "WS2_32.dll"]}

        def imports(path):
            return dlls[path.name]

        win.check_imports(Path.cwd(), imports)
        for name, dependency in (("codec.dll", "libwinpthread-1.dll"), (win.LIBRARY, "VCRUNTIME140.dll")):
            dlls[name].append(dependency)
            with self.assertRaises(ValueError):
                win.check_imports(Path.cwd(), imports)
            dlls[name].pop()
        dlls["codec.dll"].remove(win.LIBRARY)
        with self.assertRaises(ValueError):
            win.check_imports(Path.cwd(), imports)


class WindowsPackageTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        self.package = root / "package"
        self.runtime = root / "experimental-club"
        self.runtime.mkdir()
        self.bindings = root / "godot-cpp"
        self.bindings.mkdir()
        (self.bindings / "LICENSE.md").write_text("gdextension license")
        self.package.mkdir()
        (self.package / "LICENSE").write_bytes((win.ROOT / "LICENSE").read_bytes())
        (self.package / "Cargo.lock").write_bytes((win.quic.CRATE / "Cargo.lock").read_bytes())
        for name in ("lib/openrc_quiche.dll", "include/quiche.h", "dependencies.json",
                     "notices/rust/COPYRIGHT-library.html", "notices/boring-sys-5.7.2/deps/boringssl/LICENSE"):
            file = self.package / name
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text(name)
        self.receipt()

    def receipt(self, **changes):
        data = dict(target=win.TARGET, inputs=win.inputs(), files=win.quic.inventory(self.package))
        (self.package / "receipt.json").write_text(json.dumps(data | changes))

    def stage(self):
        with patch.object(win.quic, "HEADER_HASH", win.quic.digest(self.package / "include/quiche.h")):
            win.stage(self.package, self.runtime, self.bindings)

    def test_stages_exact_windows_files_before_linking(self):
        self.stage()
        self.assertEqual({p.name for p in self.runtime.iterdir()}, {
            "codec.gdextension", "openrc_quiche.dll", "PLAY.md", "LICENSE", "LICENSE.godot-cpp.md",
            "quiche-notices.zip"})
        self.assertIn('windows.x86_64 = "codec.dll"', (self.runtime / "codec.gdextension").read_text())
        with zipfile.ZipFile(self.runtime / "quiche-notices.zip") as archive:
            self.assertEqual(set(archive.namelist()), {
                "quiche/receipt.json", "quiche/dependencies.json", "quiche/LICENSE", "quiche/Cargo.lock",
                "quiche/notices/rust/COPYRIGHT-library.html", "quiche/notices/boring-sys-5.7.2/deps/boringssl/LICENSE"})
            receipt = json.loads(archive.read("quiche/receipt.json"))
            self.assertEqual(receipt["files"]["lib/openrc_quiche.dll"],
                             win.quic.digest(self.runtime / "openrc_quiche.dll"))

    def test_refuses_another_platform_or_stale_input(self):
        for changes in ({"target": "aarch64-apple-darwin"}, {"inputs": {}}):
            self.receipt(**changes)
            with self.assertRaises(ValueError):
                self.stage()

    def test_refuses_changed_library(self):
        (self.package / "lib/openrc_quiche.dll").write_text("changed")
        with self.assertRaises(ValueError):
            self.stage()

    def test_refuses_missing_notice_even_if_receipt_matches(self):
        (self.package / "notices/rust/COPYRIGHT-library.html").unlink()
        self.receipt()
        with self.assertRaises(ValueError):
            self.stage()

    def test_refuses_stale_lock_even_if_receipt_matches(self):
        (self.package / "Cargo.lock").write_text("stale")
        self.receipt()
        with self.assertRaises(ValueError):
            self.stage()

    def test_refuses_unexpected_files(self):
        (self.package / "pilot.key").write_text("fixture")
        self.receipt()
        with self.assertRaises(ValueError):
            self.stage()


if __name__ == "__main__":
    unittest.main()
