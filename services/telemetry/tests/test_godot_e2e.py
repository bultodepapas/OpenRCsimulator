"""TELEM-08 qualification: the real Godot client against this receiver over loopback HTTP.

Skipped unless OPENRC_GODOT names a Godot 4.8 executable. Starts `python -m openrc_telemetry serve` on a free
loopback port with a temporary data directory, runs app/tests/telemetry_receiver_e2e.gd, then checks that every
batch the client reported as sent is stored once, passes this receiver's own validation and carries no
identifying field.
"""
from __future__ import annotations

import json
import os
from pathlib import Path
import socket
import sqlite3
import subprocess
import sys
import tempfile
import time
import unittest
import urllib.request

from openrc_telemetry.audience import HARDWARE, WORKLOAD

SERVICE_DIR = Path(__file__).resolve().parents[1]
REPO_ROOT = SERVICE_DIR.parents[1]
GODOT = os.environ.get("OPENRC_GODOT", "")


def free_port():
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


@unittest.skipUnless(GODOT and Path(GODOT).is_file(), "OPENRC_GODOT is not set")
class GodotClientEndToEnd(unittest.TestCase):
    def test_godot_client_batches_are_accepted_and_stored(self):
        # Windows may hold the receiver's database briefly after it exits.
        with tempfile.TemporaryDirectory(prefix="telemetry-e2e-", ignore_cleanup_errors=True) as data:
            port = free_port()
            env = dict(os.environ, OPENRC_TELEMETRY_DATA_DIR=data, OPENRC_TELEMETRY_RELEASES="v0.0.0",
                       PYTHONDONTWRITEBYTECODE="1")
            for key in ("OPENRC_TELEMETRY_RAW_DIR", "OPENRC_TELEMETRY_AGGREGATES_DIR"):
                env.pop(key, None)
            server = subprocess.Popen([sys.executable, "-m", "openrc_telemetry", "serve", "--host", "127.0.0.1",
                                       "--port", str(port)], cwd=SERVICE_DIR, env=env,
                                      stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            try:
                deadline = time.monotonic() + 20
                while True:
                    try:
                        with urllib.request.urlopen(f"http://127.0.0.1:{port}/healthz", timeout=1) as answer:
                            if answer.status == 200:
                                break
                    except OSError:
                        if time.monotonic() > deadline or server.poll() is not None:
                            self.fail("receiver did not start")
                        time.sleep(0.2)
                client = subprocess.run(
                    [sys.executable, str(REPO_ROOT / "tools/godot/run_checked.py"), "--timeout", "540",
                     "--require-text", "E2E sent=", "--", GODOT, "--headless", "--path", str(REPO_ROOT / "app"), "--audio-driver", "Dummy", "--script",
                     "res://tests/telemetry_receiver_e2e.gd", "--", f"--url=http://127.0.0.1:{port}/v1/batches"],
                    capture_output=True, text=True, timeout=600)
                output = client.stdout + client.stderr
                self.assertNotIn("SCRIPT ERROR", output)
                self.assertEqual(client.returncode, 0, output[-4000:])
                summary = [line for line in output.splitlines() if line.startswith("E2E sent=")]
                self.assertTrue(summary, output[-2000:])
                sent = int(summary[-1].split()[1].split("=")[1])
            finally:
                server.terminate()
                server.wait(timeout=20)
            # The receiver was killed (Windows TerminateProcess): its WAL/shm files can be briefly held or need
            # recovery, which intermittently surfaces as "disk I/O error" under load. Retry the read for a bounded time.
            for attempt in range(20):
                db = sqlite3.connect(str(Path(data) / "raw.sqlite"))
                try:
                    bodies = [bytes(row[0]) for row in db.execute("SELECT body FROM batches ORDER BY rowid")]
                    break
                except sqlite3.OperationalError:
                    if attempt == 19:
                        raise
                    time.sleep(0.5)
                finally:
                    db.close()
        self.assertEqual(len(bodies), sent)
        names = set()
        hardware = []
        audience = []
        milestones = []
        for body in bodies:
            payload = json.loads(body)
            self.assertEqual(payload["build"], {"release_id": "v0.0.0", "channel": "preview", "engine_minor": "4.8"})
            self.assertEqual((payload["schema_version"], payload["notice_version"]), (4, "2026-12-27-hw"))
            self.assertEqual(set(payload["context"]["workload"]), set(WORKLOAD))
            self.assertEqual(payload["context"]["workload"]["window_size"], "1920x1080")
            hardware.extend(event["hardware"] for event in payload["events"] if event["name"] == "session_started")
            names.update(event["name"] for event in payload["events"])
            audience.extend(event["audience"] for event in payload["events"] if "audience" in event)
            milestones.extend((event["seq"], event["milestone"]) for event in payload["events"]
                              if event["name"] == "pilot_progress")
            self.assertNotIn("private-", body.decode("utf-8"))
            text = body.decode("utf-8").lower()
            for forbidden in ("user", "path", "\\\\", "c:/", "home/", "godot", "geforce", "radeon ", "intel(r)"):
                self.assertNotIn(forbidden, text)
        self.assertEqual([set(fields) for fields in hardware], [set(HARDWARE)])
        self.assertEqual(audience, [{"ui_language": "en", "system_language": "pt"}])
        self.assertEqual([step for _, step in sorted(milestones)],
                         ["ready", "chosen", "takeoff_lt60", "airborne_30", "airborne_120", "landed", "again"])
        self.assertTrue({"session_started", "performance_window", "activity_summary"} <= names, names)


if __name__ == "__main__":
    unittest.main()
