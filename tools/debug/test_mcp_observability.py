"""MCP protocol and optional diagnostics integration, with no simulator or fleet."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

# Match test_mcp_transport: the script imports the sibling debugctl module.
sys.path.insert(0, str(Path(__file__).resolve().parent))
import mcp_server  # noqa: E402
from tools.testqueue import console_server, observability  # noqa: E402


REPO = Path(__file__).resolve().parents[2]


def tool_request(identifier, name, arguments):
    return {"jsonrpc": "2.0", "id": identifier, "method": "tools/call",
            "params": {"name": name, "arguments": arguments}}


class McpObservabilityTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="openrc-mcp-observe-",
                                                dir="/tmp" if os.name != "nt" else None)
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.state = self.root / "state"
        self.state.mkdir()
        self.logs = self.root / "logs"
        self.config = self.root / "config.json"
        self.config.write_text(json.dumps({"state_root": str(self.state), "hosts": []}), encoding="utf-8")
        self.environment = {"OPENRC_TESTPOOL_CONFIG": str(self.config),
                            "OPENRC_MCP_LOG_DIR": str(self.logs), "OPENRC_MCP_LOGGING": "1",
                            "OPENRC_TESTQUEUE_HANDLE": "", "OPENRC_DEBUG_BRIDGE": ""}

    def drain(self):
        # flush may report earlier loss on a shared process writer; this call is
        # still required to wait for the records accepted by this test.
        observability.flush(5)
        with observability._WRITERS_LOCK:
            writer = observability._WRITERS.get(os.getpid())
        if writer is not None:
            self.assertEqual(writer.queue.unfinished_tasks, 0, "diagnostic writer did not drain")

    def log_records(self):
        path = self.logs / "mcp-events.jsonl"
        data = path.read_text(encoding="utf-8")
        self.assertTrue(data.endswith("\n"))
        return [json.loads(line) for line in data.splitlines()]

    def test_real_stdio_protocol_records_safe_correlated_events_visible_in_snapshot(self):
        secret_method = "private-method-name-not-for-logs"
        secret_rpc_id = "private-client-id-not-for-logs"
        messages = [
            {"jsonrpc": "2.0", "id": 1, "method": "initialize",
             "params": {"protocolVersion": "2025-06-18", "capabilities": {},
                        "clientInfo": {"name": "fixture", "version": "1"}}},
            tool_request(secret_rpc_id, "sim_test_list", {"limit": 2}),
            {"jsonrpc": "2.0", "id": 3, "method": secret_method},
        ]
        env = os.environ.copy()
        env.update(self.environment)
        completed = subprocess.run(
            [sys.executable, str(REPO / "tools/debug/mcp_server.py")], cwd=REPO,
            input="".join(json.dumps(message) + "\n" for message in messages),
            capture_output=True, text=True, encoding="utf-8", env=env, timeout=30,
        )
        self.assertEqual(completed.returncode, 0, completed.stderr)
        lines = completed.stdout.splitlines()
        self.assertEqual(len(lines), 3, completed.stdout)
        replies = [json.loads(line) for line in lines]
        self.assertTrue(all(reply.get("jsonrpc") == "2.0" for reply in replies))
        by_id = {reply["id"]: reply for reply in replies}
        self.assertEqual(set(by_id), {1, secret_rpc_id, 3})
        self.assertEqual(by_id[1]["result"]["protocolVersion"], "2025-06-18")
        result = by_id[secret_rpc_id]["result"]
        self.assertFalse(result["isError"])
        self.assertEqual(json.loads(result["content"][0]["text"]), {"requests": []})
        self.assertEqual(by_id[3]["error"]["code"], -32601)

        raw = "".join(path.read_text(encoding="utf-8") for path in self.logs.glob("mcp-events.jsonl*"))
        self.assertNotIn(secret_method, raw)
        self.assertNotIn(secret_rpc_id, raw)
        events = self.log_records()
        started = [event for event in events if event.get("event") == "mcp.call.started"]
        finished = [event for event in events if event.get("event") == "mcp.call.finished"]
        self.assertEqual((len(started), len(finished)), (1, 1))
        self.assertEqual(started[0]["tool"], "sim_test_list")
        self.assertEqual(finished[0]["tool"], "sim_test_list")
        self.assertTrue(started[0]["correlation_id"])
        self.assertEqual(started[0]["correlation_id"], finished[0]["correlation_id"])
        self.assertTrue(started[0]["rpc_id"].startswith("sha256:"))
        self.assertEqual(started[0]["rpc_id"], finished[0]["rpc_id"])
        snapshot = console_server.snapshot(self.config, self.logs)
        self.assertTrue(snapshot["sources"]["logs"]["available"])
        self.assertEqual(snapshot["fleet"], [])
        self.assertEqual(snapshot["requests"], [])
        snapshot_ids = {event["event_id"] for event in snapshot["events"]}
        self.assertTrue({started[0]["event_id"], finished[0]["event_id"]} <= snapshot_ids)
        self.assertIsNotNone(snapshot["summary"]["p95_duration_ms"])

    def test_extreme_integer_limit_preserves_tool_result_with_logging_on_and_off(self):
        huge = 10 ** 400
        returned = [{"type": "text", "text": '{"requests": []}'}]
        for enabled in ("1", "0"):
            with self.subTest(logging=enabled), \
                    mock.patch.dict(os.environ, {**self.environment, "OPENRC_MCP_LOGGING": enabled}), \
                    mock.patch.object(mcp_server, "call_tool", return_value=returned) as call:
                reply, invocation = mcp_server._prepare(tool_request(10, "sim_test_list", {"limit": huge}))
                self.assertIsNotNone(invocation)
                try:
                    response = mcp_server._invoke(reply, invocation)
                    self.assertFalse(response["result"]["isError"])
                    self.assertIs(response["result"]["content"], returned)
                    call.assert_called_once_with("sim_test_list", {"limit": huge})
                finally:
                    self.drain()
        events = self.log_records()
        started = [event for event in events if event.get("event") == "mcp.call.started"]
        finished = [event for event in events if event.get("event") == "mcp.call.finished"]
        self.assertEqual((len(started), len(finished)), (1, 1), "disabled logging wrote events")
        self.assertEqual(started[0]["detail"]["limit"], "[invalid number]")

    def test_malformed_or_none_tool_content_is_returned_without_logging_failure(self):
        malformed = [None, "not a content block", {}, {"type": "text", "text": None},
                     {"type": "text", "text": "{broken json"},
                     {"type": "text", "text": "[" * 2000},
                     {"type": "image", "data": "fixture"}, {"type": "text", "text": '{"request_id":3}'}]
        with mock.patch.dict(os.environ, self.environment):
            try:
                for content in (None, malformed, {"unexpected": "object"}):
                    with self.subTest(content_type=type(content).__name__), \
                            mock.patch.object(mcp_server, "call_tool", return_value=content) as call:
                        reply, invocation = mcp_server._prepare(tool_request(11, "sim_test_list", {}))
                        response = mcp_server._invoke(reply, invocation)
                        self.assertFalse(response["result"]["isError"])
                        self.assertIs(response["result"]["content"], content)
                        call.assert_called_once_with("sim_test_list", {})
            finally:
                self.drain()
        finished = [event for event in self.log_records() if event.get("event") == "mcp.call.finished"]
        self.assertEqual(len(finished), 3)
        self.assertTrue(all(event["status"] == "RETURNED" for event in finished))

    def test_custom_command_keeps_tool_result_but_redacts_command_and_arguments(self):
        command = "custom-private-command"
        arguments = {"api_key": "private-api-value", "value": "private-ui-value"}
        result = {"accepted": True, "message": "fixture result"}
        with mock.patch.dict(os.environ, self.environment), \
                mock.patch.object(mcp_server.debugctl, "result_of", return_value=result) as bridge:
            reply, invocation = mcp_server._prepare(tool_request(12, "sim_command",
                                                                   {"command": command, "args": arguments}))
            self.assertIsNotNone(invocation)
            try:
                response = mcp_server._invoke(reply, invocation)
                self.assertFalse(response["result"]["isError"])
                self.assertEqual(json.loads(response["result"]["content"][0]["text"]), result)
                bridge.assert_called_once_with(command, arguments, timeout=600.0)
            finally:
                self.drain()
        raw = (self.logs / "mcp-events.jsonl").read_text(encoding="utf-8")
        for secret in (command, "private-api-value", "private-ui-value"):
            self.assertNotIn(secret, raw)
        events = self.log_records()
        by_event = {event["event"]: event for event in events}
        self.assertEqual(by_event["bridge.send"]["detail"]["command"], "[custom command]")
        self.assertEqual(by_event["bridge.reply"]["status"], "ACKNOWLEDGED")
        self.assertEqual(len({event["correlation_id"] for event in events}), 1)


if __name__ == "__main__":
    unittest.main()
