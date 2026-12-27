"""Exercise a relocated Club launcher without starting the simulator or opening sockets."""
import os
from pathlib import Path
import select
import shutil
import subprocess
import tempfile
import unittest
import zipfile

from check_release import verify


class LauncherTests(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.home = Path(scratch.name).resolve()
        self.build = self.home / "Club build"
        self.build.mkdir()
        for name in ("openrc-club", "serve_lan.sh"):
            shutil.copy(Path(__file__).with_name(name), self.build)
        self.launcher = self.build / "openrc-club"
        self.env = dict(os.environ, HOME=str(self.home), OPENRC_CLUB_VPN_PEER="inherited",
                        OPENRC_MP_INVITATION="inherited", OPENRC_CLUB_CLOCK="utc", OPENRC_RC_TRACK="on")

    def program(self, name, body):
        path = self.build / name
        path.write_text("#!/bin/bash\nset -eu\n" + body + "\n")
        path.chmod(0o700)

    def launch(self, *args):
        return subprocess.run([self.launcher, *args], env=self.env, cwd=self.home, capture_output=True,
                              text=True, timeout=5)

    def test_only_explicit_options_reach_the_client(self):
        self.program("godot", """printf '%s\\n' "${OPENRC_MP_INVITATION-}" "${OPENRC_CLUB_VPN_PEER-}" \
            "${OPENRC_CLUB_CLOCK-}" "${OPENRC_RC_TRACK-}" "$@" """)
        default = self.launch()
        self.assertEqual(default.returncode, 0, default.stderr)
        self.assertEqual(default.stdout.splitlines(), ["", "", "", "", "--resolution", "1920x1080"])
        invitation = self.home / "One pilot"
        invitation.mkdir()
        joined = self.launch("join", invitation.name, "100.75.2.8")
        self.assertEqual(joined.returncode, 0, joined.stderr)
        self.assertEqual(joined.stdout.splitlines()[:2], [str(invitation), "100.75.2.8"])
        (self.home / "link").symlink_to(invitation)
        for args in (("join", "link"), ("join", "missing"), ("host",), ("host", "192.168.1.1")):
            self.assertNotEqual(self.launch(*args).returncode, 0)

    def test_linux_zip_uses_the_sibling_simulator_and_home(self):
        simulator = self.home / "openrc-simulator.x86_64"
        simulator.write_text('#!/bin/bash\nset -eu\ntest "$#" -eq 0\necho "$OPENRC_MP_INVITATION"\n')
        simulator.chmod(0o700)
        invitation = self.home / "pilot"
        invitation.mkdir()
        result = self.launch("join", "pilot")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Multiplayer (Experimental)", result.stdout)
        self.assertEqual(result.stdout.splitlines()[-1], str(invitation))

    def test_linux_archive_requires_runtime_and_excludes_room_data(self):
        package = self.home / "package"
        package.mkdir()
        (package / "receipt.json").write_text('{"files":{"lib/test.so":"fixture"}}')
        (package / "lib").mkdir()
        (package / "lib/test.so").write_text("fixture")
        self.program("club", "exit 0")
        self.program("trial_credentials.sh", "exit 0")
        for name in ("codec.so", "codec.gdextension", "PLAY.md", "LICENSE", "LICENSE.godot-cpp.md"):
            (self.build / name).write_text(name)
        archive = self.home / "test.zip"
        with zipfile.ZipFile(archive, "w") as bundle:
            for path in self.build.iterdir():
                bundle.write(path, "experimental-club/" + path.name)
            bundle.write(package / "receipt.json", "experimental-club/quiche/receipt.json")
        with self.assertRaisesRegex(ValueError, "Missing"):
            verify(archive, package, self.build)
        with zipfile.ZipFile(archive, "a") as bundle:
            bundle.write(package / "lib/test.so", "experimental-club/cloudflare-quiche/0.30.2/lib/test.so")
        verify(archive, package, self.build)
        with zipfile.ZipFile(archive, "a") as bundle:
            bundle.writestr("experimental-club/pilot.key", "fixture")
        with self.assertRaisesRegex(ValueError, "Unexpected"):
            verify(archive, package, self.build)

    def test_failed_issuer_or_bind_leaves_no_room(self):
        self.program("club", "exit 1")
        for script in ("touch ca.key; exit 1", "touch pilot4.der server.key"):
            self.program("trial_credentials.sh", script)
            self.assertNotEqual(self.launch("host", "192.168.1.1").returncode, 0)
            self.assertFalse(list(self.home.glob(".openrc-room.*")))

    def test_host_forwards_only_explicit_vpn_guests(self):
        self.program("club", "exit 1")
        self.program("serve_lan.sh", 'echo "$1 ${OPENRC_CLUB_VPN_PEER-}"')
        host, guest = "100.75.2.8", "100.75.2.9"
        self.assertEqual(self.launch("host", "192.168.1.1").stdout.strip(), "192.168.1.1")
        self.assertEqual(self.launch("host", host, guest).stdout.strip(), f"{host} {guest}")
        for args in (("192.168.1.1", guest), (host, ""), (host, guest, guest, guest, guest),
                     (host, guest + ",100.75.2.10")):
            self.assertNotEqual(self.launch("host", *args).returncode, 0)

    def test_stopping_host_reaps_relay_and_removes_invitations(self):
        self.program("trial_credentials.sh", "mkdir pilot1 pilot2 pilot3 pilot4; touch pilot4.der server.key")
        self.program("club", """test "$OPENRC_CLUB_VPN_PEER" = 100.75.2.9,100.75.2.10,100.75.2.11
echo $$ > relay.pid
echo 'PORT 12345'
exec sleep 20""")
        with subprocess.Popen([self.launcher, "host", "100.75.2.8", "100.75.2.9", "100.75.2.10", "100.75.2.11"],
                              env=self.env,
                              cwd=self.home, stdout=subprocess.PIPE, text=True) as relay:
            try:
                self.assertTrue(select.select([relay.stdout], [], [], 5)[0])
                room, = self.home.glob(".openrc-room.*")
                self.assertEqual(room.stat().st_mode & 0o077, 0)
                pid = int((room / "relay.pid").read_text())
                for seat in range(1, 5):
                    self.assertIn(f"Private invitation for pilot {seat}", relay.stdout.readline())
                    self.assertEqual((room / f"pilot{seat}/endpoint").read_text(), "100.75.2.8\n12345\n")
            finally:
                relay.terminate()
                relay.wait(timeout=5)
        self.assertFalse(room.exists())
        with self.assertRaises(ProcessLookupError):
            os.kill(pid, 0)


if __name__ == "__main__":
    unittest.main()
