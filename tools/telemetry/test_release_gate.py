"""Exercise the artifact and receiver checks used by the configured-release export."""
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import Mock, patch
from zipfile import ZipFile

from tools.telemetry import release_gate as gate


class GateCase(unittest.TestCase):
    def test_reads_standalone_and_embedded_release_resources(self):
        self.check_packages(configured=True)
        self.check_packages(configured=False)

    def check_packages(self, *, configured):
        settings = dict(format="openrc-telemetry-release v1", endpoint="https://example.org/v1/batches",
                        operator="Example", contact="hello@example.org")
        build = dict(format="openrc-build v1", describe="v0.5.3", commit="a" * 40, dirty=False)
        files = [(name.encode(), json.dumps(obj).encode()) for name, obj in
                 [("build_info.json", build), ("telemetry_release.json", settings)]]
        if not configured:
            files.pop()
        payload = b"".join(data for _, data in files)
        directory = struct.pack("<I", len(files))
        offset = 0
        for name, body in files:
            directory += struct.pack("<I", len(name)) + name + struct.pack("<QQ16sI", offset, len(body), b"", 0)
            offset += len(body)
        with tempfile.TemporaryDirectory() as tmp:
            archive = Path(tmp) / "release.zip"
            for version, member, embedded in [(3, "openrc-simulator.x86_64", True), (4, "OpenRC Simulator.exe", True),
                                               (4, "OpenRC Simulator.app/Contents/Resources/Game.pck", False)]:
                pack = struct.pack("<4sIIIIIQQ", b"GDPC", version, 4, 6, 0, 2, 40, 40+len(payload)) + payload + directory
                data = b"native" + pack + struct.pack("<Q4s", len(pack), b"GDPC") if embedded else pack
                with ZipFile(archive, "w") as target:
                    target.writestr(member, data)
                with self.subTest(member=member, configured=configured):
                    if not configured:
                        gate.verify_disabled(archive)
                        with self.assertRaisesRegex(ValueError, "missing telemetry"):
                            gate.package(archive, build["describe"], build["commit"], expected=settings)
                        continue
                    with self.assertRaisesRegex(ValueError, "unexpected telemetry"):
                        gate.verify_disabled(archive)
                    self.assertTrue(gate.package(archive, build["describe"], build["commit"], expected=settings))
                    with self.assertRaises(ValueError):
                        gate.package(archive, build["describe"], build["commit"], expected={"operator": "different"})
                    with self.assertRaises(ValueError):
                        gate.package(archive, build["describe"], "b" * 40, expected=settings)

    def test_receiver_requires_exact_canonical_contract_tag_and_admission(self):
        with tempfile.TemporaryDirectory() as tmp:
            schema = Path(tmp) / "schema.json"
            schema.write_text('{"b":2, "a":1}')
            digest = sha256(b'{"a":1,"b":2}').hexdigest()
            result = dict(format=1, release_id="v0.5.3", compatible=True, schema_sha256=digest)
            for change in ({}, {"format": True}, {"release_id": "v0.5.0"}, {"compatible": False}, {"schema_sha256": "0"*64}):
                response = BytesIO(json.dumps({**result, **change}).encode())
                with patch.object(gate, "build_opener", return_value=Mock(open=Mock(return_value=response))):
                    if change:
                        with self.assertRaises(ValueError):
                            gate.receiver("v0.5.3", schema, "https://example.org/v1/batches")
                    else:
                        self.assertEqual(gate.receiver("v0.5.3", schema, "https://example.org/v1/batches"), digest)
