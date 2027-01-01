"""Private volunteer ZIP launcher checks. Never start the game."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


PILOT = Path(__file__).with_name("pilot")
SETUP = (PILOT / "VR Setup.cmd").read_text(encoding="ascii")
VR = (PILOT / "Experimental VR.cmd").read_text(encoding="ascii")
DEMO = (PILOT.parent / "windows_demo.cmd").read_text(encoding="ascii")
SETUP_COMMAND = '"%GAME%" --xr-mode off --rendering-method gl_compatibility --rendering-driver opengl3 -- --vr-setup'


class PilotLaunchers(unittest.TestCase):
    @unittest.skipUnless(os.name == "posix", "Requires a POSIX shell")
    def test_linux_launcher_isolates_trials_and_preserves_runtime_selection(self):
        with tempfile.TemporaryDirectory(prefix="OpenRC Linux ") as temp:
            root = Path(temp)
            launcher = root / "openrc-vr.sh"
            shutil.copyfile(PILOT / launcher.name, launcher)
            game = root / "openrc-simulator-vr.x86_64"
            game.write_text('#!/bin/sh\nset -eu\ntest "$OPENRC_TELEMETRY_DISABLE" = 1\n'
                            'test "$XR_RUNTIME_JSON" = "active runtime"\ntest -z "${OPENRC_DEBUG_BRIDGE-}"\n'
                            "printf '%s\\n' \"$@\"\n")
            game.chmod(0o700)
            data = root / "test data"

            def run(*args, expected=0):
                result = subprocess.run(["sh", launcher, *args], cwd=root.parent, text=True, capture_output=True,
                                        env=dict(os.environ, XR_RUNTIME_JSON="active runtime", OPENRC_DEBUG_BRIDGE="1",
                                                 XDG_DATA_HOME=str(data)), timeout=5)
                self.assertEqual(result.returncode, expected, result)
                return result.stdout.splitlines()

            run("check", expected=1)
            (root / "libopenrc_vr_exit.so").touch()
            run("check")
            run("--vr-pilot", expected=2)
            run("setup", "--extra", expected=2)
            self.assertEqual(run("setup"), SETUP_COMMAND.split()[1:])
            self.assertFalse(data.exists())
            paths = []
            for _ in range(2):
                lines = run()
                self.assertEqual(lines[-2], "--log-file")
                path = Path(lines[-1])
                self.assertTrue(path.parent.is_dir())
                self.assertEqual(path.parent.parent, data / "OpenRC Simulator VR")
                paths.append(path)
            self.assertNotEqual(*paths)

    def test_only_fixed_arguments_reach_the_game(self):
        self.assertIn('"%~dp0VR Setup.cmd" headset', VR)
        self.assertIn('if not "%~1"=="" exit /b 2', VR)
        for script, commands in [
            (SETUP, [SETUP_COMMAND, '"%GAME%" --log-file "%LOG%"']),
            (DEMO, [SETUP_COMMAND, '"%GAME%" --log-file "%PROFILE%\\pilot.log"',
                    '"%GAME%" --audio-driver Dummy --resolution 1920x1080']),
        ]:
            self.assertIn('set "GAME=%~dp0OpenRC Simulator VR.exe"', script)
            self.assertEqual([line.strip() for line in script.splitlines()
                              if line.strip().startswith('"%GAME%"')], commands)
        for forbidden in ("%*", "setx ", "reg add ", "runas ", "DEVIL", "D:\\", "openxr_simulator.json"):
            self.assertNotIn(forbidden.lower(), (VR + SETUP).lower())

    def test_shared_profile_and_distinct_pilot_logs(self):
        common, vr = SETUP.split("\n:headset\n")
        self.assertIn('set "PROFILE=%~dp0pilot-profile"', common)
        self.assertIn('if not exist "%PROFILE%\\.openrc-vr" goto folder_error', vr)
        self.assertNotRegex(SETUP + VR + DEMO, r'(?im)^\s*set\s+"?(?:LOCAL)?APPDATA=')
        for script, first_launch in [(common, "goto headset"), (DEMO, SETUP_COMMAND)]:
            for setting in ("OPENRC_TELEMETRY_DISABLE=1", "XR_RUNTIME_JSON=", "OPENRC_DEBUG_BRIDGE=",
                            "OPENRC_VR_DEMO_LOOK=", "SIMXR_DATA_DIR=", "SIMXR_AUTOMATION_ONLY="):
                self.assertLess(script.index(f'set "{setting}"'), script.index(first_launch))
        for setting in (r"SIMXR_DATA_DIR=%APPDATA%\OpenRC Simulator VR\simulator",
                        r"XR_RUNTIME_JSON=%RUNTIME%\openxr_simulator.json",
                        "SIMXR_AUTOMATION_ONLY=1", "OPENRC_VR_DEMO_LOOK=1"):
            self.assertIn(f'set "{setting}"', DEMO)
        self.assertIn('set "LOG=%PROFILE%\\pilot-%RUN%.log"', vr)
        self.assertLess(vr.index('if exist "%LOG%"'), vr.index('set /a "RUN+=1"'))
        self.assertLess(vr.index("goto next_log"), vr.index("--log-file"))
        guide = (PILOT / "README.txt").read_text(encoding="ascii")
        for phrase in ("Highly experimental", "VR Setup.cmd", "Experimental VR.cmd", "Recovery",
                       "OpenRC Simulator VR.exe", r"%APPDATA%\OpenRC Simulator VR",
                       "python pilot_trial.py pilot-profile\\pilot-1.log --out trial-1.md"):
            self.assertIn(phrase, guide)

    @unittest.skipUnless(os.name == "nt", "Requires Windows cmd.exe")
    def test_check_mode_is_read_only_and_detects_missing_files(self):
        with tempfile.TemporaryDirectory(prefix="OpenRC trial ") as temp:
            root = Path(temp)

            def check(name, expected):
                result = subprocess.run(f'"{os.environ["COMSPEC"]}" /d /s /c ""{root / name}" check"',
                                        env=dict(os.environ, APPDATA=str(root / "App Data")),
                                        cwd=root.parent, capture_output=True, stdin=subprocess.DEVNULL, timeout=5)
                self.assertEqual(result.returncode, expected, result)
                self.assertFalse((root / "pilot-profile").exists())
                self.assertFalse((root / "App Data").exists())

            for path in PILOT.glob("*.cmd"):
                shutil.copyfile(path, root / path.name)
            shutil.copyfile(PILOT.parent / "windows_demo.cmd", root / "Simulated VR.cmd")
            (root / "OpenRC Simulator VR.exe").touch()
            for expected in (1, 0):
                if expected == 0:
                    (root / "openrc_vr_exit.dll").touch()
                for name in ("VR Setup.cmd", "Experimental VR.cmd"):
                    check(name, expected)
            # The renamed add-on must use its own runtime, even on the Windows worker.
            runtime = root / "OpenXR-Simulator-v1.7.1-windows"
            runtime.mkdir()
            check("Simulated VR.cmd", 1)
            (runtime / "openxr_simulator.json").touch()
            check("Simulated VR.cmd", 1)
            (runtime / "openxr_simulator.dll").touch()
            check("Simulated VR.cmd", 0)
