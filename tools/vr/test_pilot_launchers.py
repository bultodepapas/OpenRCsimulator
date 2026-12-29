"""Private volunteer ZIP launcher checks. Never start the game."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


PILOT = Path(__file__).with_name("pilot")
DESKTOP = (PILOT / "Desktop.cmd").read_text(encoding="ascii")
VR = (PILOT / "Experimental VR.cmd").read_text(encoding="ascii")


class PilotLaunchers(unittest.TestCase):
    def test_only_fixed_arguments_reach_the_game(self):
        self.assertIn('"%~dp0Desktop.cmd" headset', VR)
        self.assertIn('if not "%~1"=="" exit /b 2', VR)
        self.assertIn('set "GAME=%~dp0OpenRC Simulator.exe"', DESKTOP)
        game_lines = [s for s in DESKTOP.splitlines() if s.startswith('"%GAME%"')]
        self.assertEqual(game_lines, [
            '"%GAME%"',
            '"%GAME%" --log-file "%LOG%" --xr-mode on --rendering-method mobile '
            '--rendering-driver vulkan -- --vr-pilot',
        ])
        for forbidden in ("%*", "setx ", "reg add ", "runas ", "DEVIL", "D:\\", "openxr_simulator.json"):
            self.assertNotIn(forbidden.lower(), (VR + DESKTOP).lower())

    def test_shared_profile_and_distinct_pilot_logs(self):
        common, vr = DESKTOP.split("\n:headset\n")
        self.assertIn('set "PROFILE=%~dp0pilot-profile"', common)
        self.assertIn('if not exist "%PROFILE%\\.openrc-vr" goto folder_error', common)
        for setting in ("APPDATA=%PROFILE%", "LOCALAPPDATA=%PROFILE%", "TEMP=%PROFILE%", "TMP=%PROFILE%",
                        "OPENRC_TELEMETRY_DISABLE=1", "XR_RUNTIME_JSON=", "OPENRC_DEBUG_BRIDGE=",
                        "OPENRC_VR_DEMO_LOOK=", "SIMXR_DATA_DIR=", "SIMXR_AUTOMATION_ONLY="):
            self.assertLess(common.index(f'set "{setting}"'), common.index("goto headset"))
        self.assertIn('set "LOG=%PROFILE%\\pilot-%RUN%.log"', vr)
        self.assertLess(vr.index('if exist "%LOG%"'), vr.index('set /a "RUN+=1"'))
        self.assertLess(vr.index("goto next_log"), vr.index("--log-file"))
        guide = (PILOT / "README.txt").read_text(encoding="ascii")
        for phrase in ("Highly experimental", "Desktop.cmd", "Experimental VR.cmd", "Recovery",
                       "python pilot_trial.py pilot-profile\\pilot-1.log --out trial-1.md"):
            self.assertIn(phrase, guide)

    @unittest.skipUnless(os.name == "nt", "Requires Windows cmd.exe")
    def test_check_mode_is_read_only_and_detects_missing_files(self):
        with tempfile.TemporaryDirectory(prefix="OpenRC trial ") as temp:
            root = Path(temp)

            def check(name, expected):
                result = subprocess.run(f'"{os.environ["COMSPEC"]}" /d /s /c ""{root / name}" check"',
                                        cwd=root.parent, capture_output=True, stdin=subprocess.DEVNULL, timeout=5)
                self.assertEqual(result.returncode, expected, result)
                self.assertFalse((root / "pilot-profile").exists())

            for path in PILOT.glob("*.cmd"):
                shutil.copyfile(path, root / path.name)
            shutil.copyfile(PILOT.parent / "windows_demo.cmd", root / "Simulated VR.cmd")
            (root / "OpenRC Simulator.exe").touch()
            for expected in (1, 0):
                if expected == 0:
                    (root / "openrc_vr_exit.dll").touch()
                for name in ("Desktop.cmd", "Experimental VR.cmd"):
                    check(name, expected)
            # The renamed add-on must use its own runtime, even on the Windows worker.
            runtime = root / "OpenXR-Simulator-v1.7.1-windows"
            runtime.mkdir()
            check("Simulated VR.cmd", 1)
            (runtime / "openxr_simulator.json").touch()
            check("Simulated VR.cmd", 1)
            (runtime / "openxr_simulator.dll").touch()
            check("Simulated VR.cmd", 0)
