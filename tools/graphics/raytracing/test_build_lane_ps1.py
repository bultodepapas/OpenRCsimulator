"""Static checks of build_lane.ps1 (it cannot run on Linux); keep it in step with build_lane.sh."""
import re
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

    def test_autocrlf_disabled_before_checkout(self):
        self.assertLess(PS1.index("'core.autocrlf', 'false'"), PS1.index("'checkout', '-q', 'FETCH_HEAD'"))


if __name__ == "__main__":
    unittest.main()
