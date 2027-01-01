"""Check the Windows lane against the shell lane and exercise its pair receipt with synthetic tools."""
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
PS1 = (HERE / "build_lane.ps1").read_text(encoding="utf-8")
SH = (HERE / "build_lane.sh").read_text(encoding="utf-8")


class BuildLanePs1Test(unittest.TestCase):
    def test_pin_matches_shell_script(self):
        sh_pin = re.search(r"^PIN=([0-9a-f]{40})$", SH, re.MULTILINE).group(1)
        ps_pin = re.search(r"^\$Pin = '([0-9a-f]{40})'$", PS1, re.MULTILINE).group(1)
        self.assertEqual(sh_pin, ps_pin)

    def test_refuses_c_drive(self):
        self.assertIn("StartsWith('C:'", PS1)
        self.assertIn("Refusing WorkDir", PS1)
        self.assertNotRegex(PS1, r"(?i)\$WorkDir\s*=\s*'C:")
        self.assertRegex(PS1, r"@\('F', 'U', 'D'\)")
        self.assertIn("-lane'", PS1)

    def test_strict_error_handling(self):
        self.assertIn("$ErrorActionPreference = 'Stop'", PS1)

    def test_patches_in_name_order_with_check_first(self):
        self.assertRegex(PS1, r"\*\.patch.*\| Sort-Object -Property Name")
        check = PS1.index("'apply', '--check'")
        apply = PS1.index("'apply', $patch.FullName")
        self.assertLess(check, apply)

    def test_realism_is_explicit_and_covers_the_ordered_experiments(self):
        realism = HERE.parents[2] / "research/performance/raytracing/realism"
        series = (realism / "series").read_text(encoding="ascii").splitlines()
        self.assertCountEqual(series, [path.name for path in realism.glob("*.patch")])
        for name in series:
            self.assertRegex(name, r"^[a-z0-9-]+[.]patch$")
        self.assertIn("${RT_REALISM:-0}", SH)
        self.assertIn("$env:RT_REALISM -eq '1'", PS1)
        self.assertIn('done < "$realism/series"', SH)
        self.assertIn("foreach ($name in $series)", PS1)

    def test_logs_patch_hashes(self):
        self.assertIn("Get-FileHash", PS1)
        self.assertIn("SHA256", PS1)
        self.assertIn("patches: $appliedText", PS1)
        self.assertIn("pin=$Pin target=$Target jobs=$Jobs", PS1)

    def test_scons_arguments(self):
        self.assertIn("'platform=windows'", PS1)
        self.assertIn("'accesskit=no'", PS1)
        self.assertIn("'SCons'", PS1)

    def test_pair_patch_lock(self):
        patches = sorted((HERE / "patches").glob("*.patch"))
        self.assertEqual([int(p.name[:4]) for p in patches], [i for i in range(1, 26) if i != 12])
        self.assertEqual((HERE / "patches.sha256").read_text(encoding="ascii").splitlines(),
                         [f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}" for p in patches])

    def test_pair_requires_fresh_bulk_drive_and_fixed_options(self):
        self.assertIn(r"$WorkDir -notmatch '^[FUD]:[\\/]'", PS1)
        self.assertIn("New-Item -ItemType Directory -Path $WorkDir | Out-Null", PS1)
        self.assertIn("$env:TEMP = $env:TMP = $env:TMPDIR = $WorkDir", PS1)
        self.assertIn("'vulkan=yes', 'module_openrc_fireflies_enabled=no'", PS1)
        self.assertIn("'apply', '--index'", PS1)
        self.assertIn("'diff', '--quiet'", PS1)
        self.assertLess(PS1.index("if ($status -ne 0)"), PS1.index("WriteAllText($Receipt"))

    def test_autocrlf_disabled_before_checkout(self):
        self.assertLess(PS1.index("'core.autocrlf', 'false'"), PS1.index("'checkout', '-q', 'FETCH_HEAD'"))


@unittest.skipUnless(sys.platform == "linux" and shutil.which("pwsh"), "requires PowerShell on Linux")
class PairReceiptTest(unittest.TestCase):
    """Exercise the actual script offline with local stand-ins for Git and the compiler."""

    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        self.script = self.root / "build_lane.ps1"
        # Substitute the temporary root for the Windows drive constraint only.
        self.script.write_text(PS1.replace(r"'^[FUD]:[\\/]'", "'^/'"), encoding="utf-8")
        shutil.copytree(HERE / "patches", self.root / "patches")
        shutil.copy(HERE / "patches.sha256", self.root)
        self.pin = re.search(r"^PIN=([0-9a-f]{40})$", SH, re.MULTILINE).group(1)
        (self.root / "git").write_text(f"""#!/bin/sh
case "$3" in
    rev-parse) echo {self.pin};;
    write-tree) if [ "$FAILURE" = source ] && [ -f "$2/../template_release" ]; then echo changed; else echo tree; fi;;
    apply) echo "$4 $5" >> "$2/../applied";;
esac
""")
        (self.root / "python").write_text(f"#!{sys.executable}\n" + r"""
import os, struct, sys
from pathlib import Path

if sys.argv[1] == "-c":
    sys.exit(0)
target = sys.argv[3].split("=")[1]
Path("../" + target).write_text(" ".join(sys.argv[4:]))
Path("bin").mkdir(exist_ok=True)
image = bytearray(512)
struct.pack_into("<H", image, 0, 0x5a4d)
struct.pack_into("<I", image, 60, 128)
struct.pack_into("<IH", image, 128, 0x4550, 0x8664)
struct.pack_into("<HH", image, 150, 2, 0x20b)
image.extend(target.encode())
if target == "template_release":
    mode = os.environ.get("FAILURE")
    if mode == "failed":
        sys.exit(3)
    if mode == "missing":
        sys.exit(0)
    if mode == "changed":
        Path("bin/godot.windows.editor.x86_64.exe").write_bytes(image)
    if mode == "invalid":
        struct.pack_into("<H", image, 132, 0x14c)
Path(f"bin/godot.windows.{target}.x86_64.exe").write_bytes(image)
""")
        for name in ("git", "python"):
            (self.root / name).chmod(0o700)

    def invoke(self, case, *args, target="pair", **env):
        work = self.root / case
        result = subprocess.run(["pwsh", "-NoProfile", "-File", self.script, "-Target", target,
                                 "-WorkDir", work, *args], cwd=self.root, text=True, capture_output=True,
                                env={**os.environ, "PATH": f"{self.root}:{os.environ['PATH']}",
                                     "RT_REALISM": "0", "POWERSHELL_TELEMETRY_OPTOUT": "1", **env})
        return result, work

    def test_matching_pair(self):
        result, work = self.invoke("build")
        self.assertEqual(result.returncode, 0, result.stderr)
        data = json.loads((work / "engine-pair.json").read_text(encoding="utf-8"))
        self.assertEqual((data["schema"], data["variant"], data["godot_commit"]), (1, "windows-rt", self.pin))
        patches = sorted((HERE / "patches").glob("*.patch"))
        self.assertEqual(data["patches"], [{"name": p.name, "sha256": hashlib.sha256(p.read_bytes()).hexdigest()}
                                           for p in patches])
        self.assertEqual((work / "applied").read_text().splitlines(),
                         [f"{flag} {work / 'patches' / p.name}" for p in patches for flag in ("--check", "--index")])
        for target in ("editor", "template_release"):
            path = f"godot/bin/godot.windows.{target}.x86_64.exe"
            self.assertEqual(data[target], {"path": path, "sha256": hashlib.sha256((work / path).read_bytes()).hexdigest()})
            self.assertEqual((work / target).read_text().split(), data["scons_args"] + ["-j8"])
        self.assertNotEqual(self.invoke("build")[0].returncode, 0)

    def test_no_receipt_after_error_or_mutation(self):
        for case in ("failed", "missing", "changed", "invalid", "source"):
            with self.subTest(case=case):
                result, work = self.invoke(case, FAILURE=case)
                self.assertNotEqual(result.returncode, 0)
                self.assertTrue((work / "template_release").is_file(), result.stderr)
                self.assertFalse((work / "engine-pair.json").exists())

    def test_refuse_overrides_and_patch_drift(self):
        for case, args, env in (("extra", ["-Extra", "vulkan=no"], {}), ("research", [], {"RT_REALISM": "1"}),
                                ("flags", [], {"SCONSFLAGS": "--no-exec"}), ("patch", [], {})):
            with self.subTest(case=case):
                if case == "patch":
                    next((self.root / "patches").glob("*.patch")).write_text("changed")
                result, work = self.invoke(case, *args, **env)
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse((work / "godot").exists())

    def test_development_target_stays_independent(self):
        result, work = self.invoke("development", "-Extra", "use_mingw=yes", target="editor")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("use_mingw=yes", (work / "editor").read_text())
        self.assertFalse((work / "template_release").exists())
        self.assertFalse((work / "engine-pair.json").exists())


if __name__ == "__main__":
    unittest.main()
