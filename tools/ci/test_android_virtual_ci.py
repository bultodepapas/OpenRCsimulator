"""AND-01 / AND-03. Check which installed-package jobs CI can select."""
import io
import json
from pathlib import Path
import re
import subprocess
import sys
import tarfile
import tempfile
import unittest


class AndroidVirtualWorkflowTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.workflow = (Path(__file__).resolve().parents[2] / ".github/workflows/ci.yml").read_text(encoding="utf-8")
        cls.jobs = dict(re.findall(r"^  ([\w-]+):\n(.*?)(?=^  [\w-]+:|\Z)", cls.workflow, re.M | re.S))
        cls.job = cls.jobs["android-virtual"]

    def test_only_preview_builds_run_and_desktop_keeps_its_own_gates(self):
        self.assertRegex(self.workflow, r"android_extended:\n +description:[^\n]*\n +type: boolean\n +default: false")
        self.assertIn("|| inputs.android_extended", self.jobs["android-preview"])
        self.assertIn("needs: android-preview\n", self.job)
        self.assertNotIn("continue-on-error: true", self.job)
        self.assertNotIn("contents: write", self.job)
        self.assertNotIn("secrets.", self.job)
        for gate in ("required", "release"):
            self.assertNotIn("android-virtual", self.jobs[gate])

    def test_each_case_reuses_one_verified_build_and_retains_only_evidence(self):
        preview = self.jobs["android-preview"]
        for kind in ("apk", "aab"):
            self.assertIn(kind + "_id: ${{ steps." + kind + ".outputs.artifact-id }}", preview)
            upload = preview.split("id: " + kind + "\n", 1)[1].split("\n      - ", 1)[0]
            self.assertIn("name: android-preview-" + kind + "-${{ github.sha }}-${{ github.run_attempt }}", upload)
            self.assertCountEqual(re.findall(r"/android-preview/(\S+)", upload), ["*." + kind, "preview.json"])
        self.assertIn("ARTIFACT_ID: ${{ needs.android-preview.outputs[matrix.case == 'splits' && 'aab_id' || 'apk_id'] }}",
                      self.job)
        self.assertIn("artifact-ids: ${{ env.ARTIFACT_ID }}", self.job)
        self.assertEqual(self.job.count("uses: actions/download-artifact@"), 1)
        self.assertIn("merge-multiple: true", self.job)
        self.assertNotIn("tools/android/preview.py", self.job)
        self.assertIn('tools/android/virtual.py --artifact "$RUNNER_TEMP/android-preview"', self.job)
        self.assertIn('--commit "$GITHUB_SHA" --serial emulator-5554', self.job)
        self.assertIn('test -s "$RUNNER_TEMP/android-virtual/summary.json"', self.job)
        upload = self.job.split("uses: actions/upload-artifact@", 1)[1]
        self.assertIn("if: always()", upload)
        self.assertIn("android-virtual-${{ matrix.case }}-${{ github.sha }}-${{ github.run_attempt }}", upload)
        globs = re.findall(r"^            (\S+.*)$", upload, re.M)
        self.assertCountEqual(globs, ["${{ runner.temp }}/android-host.log"] + [
            "${{ runner.temp }}/android-virtual/**/*." + suffix for suffix in ("json", "log", "png")])

    def test_trial_and_extended_coverage(self):
        condition = re.search(r"case: .*?fromJSON\(\((.*?)\) && '(.+?)' \|\| '(.+?)'\)", self.job)
        self.assertEqual(condition[1], "github.event_name == 'push' || inputs.android_extended")
        self.assertEqual(json.loads(condition[3]), ["phone"])
        self.assertCountEqual(json.loads(condition[2]), ["phone", "minimum", "page16k", "wide", "splits", "cycles"])
        for choice in ("'minimum' && '30' || '36'", "'page16k' && 'google_apis_ps16k' || 'google_apis'",
                       "'page16k' && '--page-size 16384'", "'wide' && '1080x2400' || '1080x1920'",
                       "'wide' && '--width 2400'", "'splits' && 'splits' || 'apk'", "'cycles' && '--cycles 10'"):
            self.assertIn("matrix.case == " + choice, self.job)
        self.assertIn("env.MULTITOUCH == 'true' && '--extended'", self.job)
        self.assertIn("uiautomator2==", self.job)
        self.assertIn("fail-fast: false", self.job)
        self.assertRegex(self.job, r"reactivecircus/android-emulator-runner@[0-9a-f]{40}\b")
        self.assertIn("arch: x86_64", self.job)
        self.assertIn("-accel on -no-window -no-snapshot -gpu software", self.job)
        self.assertIn("disable-linux-hw-accel: false", self.job)
        self.assertIn("system-image-api-level: ${{ env.IMAGE_API }}", self.job)
        self.assertIn('--api "$IMAGE_API"', self.job)


@unittest.skipUnless(sys.platform.startswith("linux"), "Uranio uses Linux")
class UranioEvidenceTests(unittest.TestCase):
    def run_guest(self, mode, status):
        # Exercise only the guest's result handling. Never invoke SSH or Proxmox.
        launcher = Path(__file__).resolve().parents[1] / "android/uranio.sh"
        body = launcher.read_text().split("\ncd src\n", 1)[1].split("\nGUEST\n", 1)[0]
        with tempfile.TemporaryDirectory() as tmp:
            runner = Path(tmp) / "tools/android/run_virtual.sh"
            runner.parent.mkdir(parents=True)
            runner.write_text("""#!/bin/bash
mkdir -p "$3/flight"
cat >/dev/null
echo "runner output"
echo "emulator" > "$3/emulator.log"
echo '{"completed":1}' > "$3/flight/summary.json"
touch "$3/flight/home.png" "$3/flight/logcat.log" "$3/flight/unrelated.apk"
exit """ + str(status) + "\n")
            runner.chmod(0o700)
            return subprocess.run(["bash", "-eu", "-s", "--", "a" * 40, "trial", "phone", mode],
                                  cwd=tmp, input=body.encode(), capture_output=True)

    def test_stdout_is_only_the_report(self):
        result = self.run_guest("json", 0)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout), {"completed": 1})

    def test_failed_run_returns_diagnostics_and_the_original_exit_code(self):
        result = self.run_guest("--archive", 7)
        self.assertEqual(result.returncode, 7, result.stderr)
        with tarfile.open(fileobj=io.BytesIO(result.stdout)) as evidence:
            self.assertCountEqual(evidence.getnames(), ["emulator.log", "flight/summary.json",
                                                       "flight/home.png", "flight/logcat.log"])


if __name__ == "__main__":
    unittest.main()
