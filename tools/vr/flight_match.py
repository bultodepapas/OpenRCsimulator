"""Compare desktop and simulated VR takeoffs and validate a source replay."""

import argparse
import json
import os
from pathlib import Path
import re
import sys
import tempfile
from unittest.mock import patch

from tools.flight_log import flight_log
from tools.godot.run_checked import run_checked
from tools.vr import windows_edition


def verify_replay(path: Path, recording: Path, backend: str) -> dict:
    report = json.loads(path.read_text(encoding="utf-8"))
    first, last, _, _ = flight_log._validate_exact_replay_report(report, recording)
    if ((first, last) != (0, 1200) or report["current_stage_backend"]["backend"] != backend
            or report["baseline_stage_backend"] != report["current_stage_backend"]):
        raise ValueError("Expected exact replay of the same backend and all 1200 ticks")
    return {"report": str(path), "rows": report["rows"], "source_sha256": report["source_sha256"],
            "solver_sha256": report["current_solver_sha256"], "backend": backend}


REPLAY_MARKER = "FLIGHT_LOG_CLI_HOST verdict=pass"


def replay_args(recording: Path, dest: Path) -> list[str]:
    return ["--headless", "--audio-driver", "Dummy", "--xr-mode", "off", "--",
            "--quick-flight", "--flight-log-cli", f"--log={recording}", f"--csv={dest / 'flight.csv'}",
            f"--report={dest / 'replay.json'}", "--replay"]


def verify_export_replay(dest: Path, recording: Path, source: dict) -> dict:
    result = verify_replay(dest / "replay.json", recording, source["backend"])
    if any(result[key] != source[key] for key in ("solver_sha256", "source_sha256")):
        raise ValueError("VR export replay used a different solver or recording")
    csv = Path(source["report"]).with_name("flight.csv")
    if (dest / "flight.csv").read_bytes() != csv.read_bytes():
        raise ValueError("VR export replay differs from the source CSV")
    return result


def baseline(text: str) -> tuple[str, str]:
    flights = re.findall(r"^VR=(true|false) backend=(native|gdscript_reference) ticks=1200 ", text, re.M)
    digests = re.findall(r"^VR_FLIGHT numeric_sha256=([0-9a-f]{64})$", text, re.M)
    if ([vr for vr, _ in flights] != ["false", "true"] or flights[0][1] != flights[1][1]
            or len(digests) != 2 or digests[0] != digests[1]):
        raise ValueError("Expected matching desktop and simulated VR flights")
    return flights[0][1], digests[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--pack", required=True, type=Path, help="Trusted VR executable with embedded game data")
    parser.add_argument("--source", required=True, type=Path, help="Private imported source root for that build")
    parser.add_argument("--replay-pack", action="store_true",
                        help="Also run the embedded flight-log reader in newer VR debug packs")
    parser.add_argument("--replay-linux", action="store_true",
                        help="Also run the trusted Linux x86-64 executable directly and compare its CSV")
    args = parser.parse_args()
    if sys.platform != "linux":
        parser.error("Use Linux for the isolated XDG profiles")
    app = args.source.resolve(strict=True) / "app"
    pack = args.pack.resolve(strict=True)
    engine = str(args.godot.resolve(strict=True))
    scripts = Path(__file__).resolve().parent
    test = Path("app/tests/test_vr_flight.gd")
    if (scripts.parents[1] / test).read_bytes() != (app.parent / test).read_bytes():
        parser.error("The external pack probe and source must use the same paired flight test")
    Path("tmp").mkdir(exist_ok=True)
    out = Path(tempfile.mkdtemp(prefix="vr-match-", dir=Path("tmp").resolve()))
    print(f"Flight evidence in {out}", flush=True)

    def check(label, project, script, extra=(), markers=()):
        cmd = [engine, "--headless", "--audio-driver", "Dummy", "--xr-mode", "off",
               *project, "--script", str(script), *extra]
        result = run_checked(cmd, out / "checks", timeout=180, label=label, required=list(markers))
        if not result["complete"] or not result["ok"]:
            raise RuntimeError(f"Failed {label}. See {result['log']}")
        return Path(result["log"]).read_text(encoding="utf-8", errors="replace")

    env = {k: v for k, v in os.environ.items() if not k.startswith(("OPENRC_DEBUG_", "OPENRC_VR_", "XR_"))}
    env.update(OPENRC_TELEMETRY_DISABLE="1", OPENRC_SCENE_DETAIL="low", OPENRC_NATURAL_LIGHT="off",
               OPENRC_SCENERY="off", OPENRC_RUNWAY_MEADOW="off", OPENRC_LAKE_LIFE="0",
               OPENRC_SCENERY_BIRDS="off", OPENRC_SCENERY_AUDIO="off")
    for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
        (out / key).mkdir(mode=0o700)
        env[key] = str(out / key)
    markers = ["VR flight:", ", 0 failed"]
    source = ["--path", str(app)]
    with patch.dict(os.environ, env, clear=True):
        packed = check("pack", ["--main-pack", str(pack)], scripts / "check_edition_pack.gd",
                       markers=["VR_EDITION verified", *markers])
        backend, digest = baseline(packed)
        if list((out / "XDG_DATA_HOME").rglob("*.orfl")):
            raise ValueError("Unexpected recording before the source flight")
        with windows_edition.staged(app):
            paired = check("source", source, scripts / "record_edition.gd", markers=markers)
        if baseline(paired) != (backend, digest):
            raise ValueError("Source flight differs from the VR game data")
        recording, = (out / "XDG_DATA_HOME").rglob("*.orfl")
        if (out / "XDG_DATA_HOME" / windows_edition.PRODUCT) not in recording.parents:
            raise ValueError("Recording escaped the VR edition profile")
        report = out / "replay.json"
        check("replay", source, flight_log.GODOT_SCRIPT,
              ["--", f"--log={recording}", f"--csv={out / 'flight.csv'}", f"--report={report}", "--replay"])
        replay = verify_replay(report, recording, backend)
        readers = []
        if args.replay_pack:
            readers.append(("pack-replay", [engine, "--main-pack", str(pack)]))
        if args.replay_linux:
            if pack.name != windows_edition.LINUX_EXE or not os.access(pack, os.X_OK):
                parser.error("Expected an executable Linux VR edition")
            readers.append(("linux-replay", [str(pack)]))
        for label, reader in readers:
            dest = out / label
            dest.mkdir()
            cmd = [*reader, *replay_args(recording, dest)]
            checked = run_checked(cmd, out / "checks", timeout=180, label=label, required=[REPLAY_MARKER])
            if not checked["complete"] or not checked["ok"]:
                raise RuntimeError(f"Failed {label}. See {checked['log']}")
            verify_export_replay(dest, recording, replay)
            print(f"{label} matched the source replay CSV.")
        print(f"Matched {backend} digest {digest} and {replay['rows']} exact source replay rows.")


if __name__ == "__main__":
    main()
