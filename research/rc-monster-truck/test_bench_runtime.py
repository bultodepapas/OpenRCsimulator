"""Exercise cost-tool admission and recording failures through the checked engine."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
BENCH = ROOT / "research/rc-monster-truck/bench_runtime.gd"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--recording-only", action="store_true")
    args = parser.parse_args()
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    rows = []

    def run(name: str, script: Path, options: list[str], expected_exit: int) -> dict:
        command = [sys.executable, str(ROOT / "tools/godot/run_checked.py"),
                   "--out-dir", str(out / name), "--timeout", "180", "--",
                   str(args.godot.resolve()), "--headless", "--path", str(ROOT / "app"),
                   "--audio-driver", "Dummy", "--script", str(script)]
        if options:
            command += ["--", *options]
        with (out / (name + ".console.log")).open("w") as log:
            completed = subprocess.run(command, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT)
        report_path = next((out / name).glob("*/report.json"))
        receipt = json.loads(report_path.read_text())
        output = Path(receipt["log"]).read_text()
        assert receipt["process_exit"] == expected_exit, (name, receipt, output)
        assert receipt["ok"] is (expected_exit == 0), (name, receipt)
        assert completed.returncode == (0 if expected_exit == 0 else 1), name
        assert not any(x in output for x in ["SCRIPT ERROR:", "ERROR:", "leaked at exit"]), (name, output)
        start = output.index("{")
        result = json.JSONDecoder().raw_decode(output[start:])[0]
        assert ("error" in result) is (expected_exit != 0), (name, result)
        rows.append({"case": name, "expected_process_exit": expected_exit,
                     "report": str(report_path), "passed": True})
        (out / "results.json").write_text(json.dumps(rows, indent=2) + "\n")
        return result

    with tempfile.TemporaryDirectory(prefix="cost-fixtures-", dir=out) as tmp:
        fixtures = Path(tmp)
        broken = fixtures / "interrupted_session.gd"
        broken.write_text('extends "res://sim/ground_vehicle/session.gd"\n'
                          'func _recording_sample_is_valid(telemetry: Dictionary, controls: Dictionary) -> bool:\n'
                          '\tif tick == 3: return false\n'
                          '\treturn super._recording_sample_is_valid(telemetry, controls)\n')
        cost = fixtures / "interrupted_cost.gd"
        original = BENCH.read_text()
        binding = 'const Session = preload("res://sim/ground_vehicle/session.gd")'
        assert original.count(binding) == 1
        cost.write_text(original.replace(binding, f'const Session = preload({json.dumps(str(broken))})'))
        # The real Session accepts the tick while refusing one recording sample.
        # The real cost loop must reject that run rather than report recording=true.
        run("interrupted-recording", cost, [], 1)
        if not args.recording_only:
            rejected = [
                ["--unknown"], ["--require-native", "--require-native"],
                ["--vehicle=mt8-bisonte", "--vehicle=mt8-bisonte"],
                ["--vehicle=mt8-bisonte", "--vehicle=monster-car-2"],
                ["--vehicle=unknown"], ["--vehicle="],
            ]
            for i, options in enumerate(rejected):
                run(f"invalid-{i}", BENCH, options, 1)
            for vehicle in ["mt8-bisonte", "monster-car-2"]:
                result = run(vehicle, BENCH, ["--vehicle=" + vehicle], 0)
                assert result["vehicle_id"] == vehicle
                assert len(result["results"]) == 2
                assert [x["recording"] for x in result["results"]] == [False, True]
                assert all(x["samples"] == 240 and x["identities"]["vehicle_id"] == vehicle
                           for x in result["results"])
                assert result["results"][1]["recorded_samples"] == 301
            run("default-cli", BENCH, [], 0)
            wrapper = fixtures / "source_consumer.gd"
            wrapper.write_text('extends SceneTree\n'
                f'const Cost = preload({json.dumps(str(BENCH))})\n'
                'func _initialize():\n'
                '\tvar result: Dictionary = Cost.measure()\n'
                '\tprint(JSON.stringify(result))\n'
                '\tquit(1 if result.has("error") else 0)\n')
            result = run("source-package-consumer", wrapper, [], 0)
            assert result["vehicle_id"] == "mt8-bisonte"
            admission = fixtures / "require_native.gd"
            admission.write_text('extends SceneTree\n'
                f'const Cost = preload({json.dumps(str(BENCH))})\n'
                'const Kernel = preload("res://physics/ground_vehicle/vehicle_dynamics.gd")\n'
                'func _initialize():\n'
                '\tassert(Kernel.set_backend_override_for_tests(Kernel.BACKEND_GDSCRIPT_REFERENCE))\n'
                '\tfor id in ["mt8-bisonte", "monster-car-2"]:\n'
                '\t\tvar result: Dictionary = Cost.measure(id, true)\n'
                '\t\tassert(result.has("error") and result.body_backend_identity.backend == "gdscript_reference")\n'
                '\tprint(JSON.stringify({"refusals": 2}))\n\tquit(0)\n')
            run("native-required-refusal", admission, [], 0)
    print(f"Cost-tool checks: {len(rows)} passed")


if __name__ == "__main__":
    main()
