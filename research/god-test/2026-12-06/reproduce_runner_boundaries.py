#!/usr/bin/env python3
"""Offline audit probes. Does not launch Godot or alter repository source."""
from __future__ import annotations

import contextlib
import hashlib
import io
import json
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
from unittest import mock

sys.dont_write_bytecode = True

REPO = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / "OpenRCsimulator"
sys.path.insert(0, str(REPO / "tools/godtest"))
sys.path.insert(0, str(REPO))
import catalog
import runner


def finalization_probe(failure_point: str) -> dict:
    with tempfile.TemporaryDirectory(prefix="godtest-audit-") as temporary:
        root = Path(temporary).resolve()
        engine = root / "fixture-engine"
        engine.write_bytes(b"offline fixture, not an executable")
        output = root / "run"
        stopped = []
        identity_calls = []
        identity = dict(files={}, digest="same", commit="fixture", excluded_or_missing=[])
        snapshot = dict(root=str(root / "source"), files={}, imports={})

        def launch(arguments):
            runner.write_json(output / "runtime.json", {"complete": True})
            print(json.dumps({"ok": True, "port": 49001, "pid": 12345}))
            return 0

        def stop(arguments):
            stopped.append(arguments)
            if failure_point == "shutdown":
                raise OSError("injected session metadata I/O failure during stop")
            print(json.dumps({"stopped": True, "forced": False, "launcher_exit_code": 0}))
            return 0

        def source_identity():
            identity_calls.append(True)
            if failure_point == "identity_after" and len(identity_calls) == 2:
                raise FileNotFoundError("injected current-checkout file removal during final hashing")
            return identity

        def check_frozen(receipt):
            if failure_point == "frozen_check":
                raise PermissionError("injected frozen artifact read failure during final hashing")
            return []

        bridge = SimpleNamespace(launch=launch, stop=stop, godot=lambda: str(engine),
                                 alive=lambda pid: True, session_for=lambda port: {"command": [str(engine)]})
        escaped = None
        with contextlib.ExitStack() as stack:
            stack.enter_context(mock.patch.object(runner.sys, "platform", "linux"))
            stack.enter_context(mock.patch.object(runner, "ROOT", root))
            stack.enter_context(mock.patch.object(runner, "source_identity", side_effect=source_identity))
            stack.enter_context(mock.patch.object(runner, "freeze_inputs", return_value=snapshot))
            stack.enter_context(mock.patch.object(runner, "check_frozen", side_effect=check_frozen))
            stack.enter_context(mock.patch.object(runner, "_bridge", return_value=bridge))
            stack.enter_context(mock.patch("tools.testqueue.common.enabled", return_value=False))
            stack.enter_context(contextlib.redirect_stdout(io.StringIO()))
            try:
                runner.run(catalog.scenario("smoke", {"headless": True}), output)
            except Exception as error:
                escaped = f"{type(error).__name__}: {error}"
        return {"failure_point": failure_point, "exception_escaped": escaped,
                "stop_calls": stopped, "runtime_retained": (output / "runtime.json").is_file(),
                "execution_receipt_retained": (output / "execution.json").is_file()}


def snapshot_addition_probe() -> dict:
    with tempfile.TemporaryDirectory(prefix="godtest-snapshot-audit-") as temporary:
        root = Path(temporary).resolve()
        app = root / "app"
        app.mkdir()
        project = app / "project.godot"
        project.write_text('[application]\nconfig/name="OpenRC Simulator"\n', encoding="utf-8")
        receipt = {"format": "openrc-godtest-source-v1", "root": str(root),
                   "files": {"app/project.godot": hashlib.sha256(project.read_bytes()).hexdigest()}, "imports": {}}
        before = runner.check_frozen(receipt)
        # A new settings file is a runtime input, even when every old byte is unchanged.
        (app / "override.cfg").write_text('[application]\nrun/max_fps=30\n', encoding="utf-8")
        after_addition = runner.check_frozen(receipt)
        project.write_text(project.read_text(encoding="utf-8") + "# tracked mutation\n", encoding="utf-8")
        after_known_edit = runner.check_frozen(receipt)
        return {"before": before, "after_new_override_cfg": after_addition,
                "known_file_edit_control": after_known_edit}


if __name__ == "__main__":
    results = {"method": "offline dependency fault injection and temporary filesystem fixtures; no process launched",
               "finalization": [finalization_probe(point) for point in ("none", "shutdown", "identity_after", "frozen_check")],
               "snapshot_membership": snapshot_addition_probe()}
    assert results["finalization"][0]["execution_receipt_retained"] is True
    assert all(item["execution_receipt_retained"] is False for item in results["finalization"][1:])
    assert results["snapshot_membership"]["after_new_override_cfg"] == []
    assert results["snapshot_membership"]["known_file_edit_control"] == ["app/project.godot"]
    print(json.dumps(results, indent=2))
