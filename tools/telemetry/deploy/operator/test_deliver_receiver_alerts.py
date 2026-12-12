from copy import deepcopy
from datetime import datetime, timezone
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import Mock, patch

from tools.telemetry.deploy.operator import deliver_receiver_alerts as delivery


class DeliveryCase(unittest.TestCase):
    def test_pending_retry_dedup_recovery_and_stale_snapshot(self):
        now = datetime.now(timezone.utc)
        event = {"title": "Day overdue", "detail": "6 h", "utc": now.isoformat(), "state": "open"}
        report = {"checked_utc": now.isoformat(), "active": {event["title"]: event["detail"]}, "events": [event]}
        send = Mock(side_effect=[OSError(), None])
        with TemporaryDirectory() as temp, patch.object(delivery.shutil, "which", return_value=None):
            path = Path(temp) / "inbox.json"
            with self.assertRaisesRegex(ValueError, "pending"):
                delivery.deliver(deepcopy(report), path, "device", now, send)
            self.assertEqual(json.loads(path.read_text())["device_delivered"], [])
            for _ in range(2):
                delivery.deliver(deepcopy(report), path, "device", now, send)
            self.assertEqual(send.call_count, 2)
            self.assertEqual(json.loads(path.read_text())["device_delivered"], [event])
            report["active"] = {}
            report["events"].append({**event, "state": "resolved"})
            delivery.deliver(deepcopy(report), path, "device", now, send)
            self.assertEqual(send.call_count, 2)
            with self.assertRaisesRegex(ValueError, "stale"):
                delivery.deliver({**report, "checked_utc": "2000-01-01T00:00:00Z"}, path, "device", now, send)

    def test_device_must_be_online_owned_untagged_and_pinned(self):
        peer = dict(ID="device", UserID=7, Online=True, TailscaleIPs=["100.64.0.2"])
        s = {"BackendState": "Running", "Self": {"UserID": 7}, "Peer": {"peerkey": peer}}
        self.assertEqual(delivery.device_address(s, "device"), "100.64.0.2")
        for changes in ({"ID": "other"}, {"UserID": 8}, {"Tags": ["tag:server"]}, {"Online": False}):
            with self.assertRaises(ValueError):
                delivery.device_address({**s, "Peer": {"peerkey": {**peer, **changes}}}, "device")
