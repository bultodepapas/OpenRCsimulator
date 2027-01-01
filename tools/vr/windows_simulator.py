"""X-PERC-9.2 Windows OpenXR flight and replay in an exclusive queue attempt."""

from __future__ import annotations

from concurrent.futures import Future, ThreadPoolExecutor
import ctypes
from hashlib import sha256
from io import BytesIO
import json
import math
import os
from pathlib import Path
import re
import struct
import sys
import time
from unittest.mock import patch
from zipfile import ZipFile

from tools.flight_log import flight_log
from tools.godot.run_checked import run_checked
from tools.testqueue import common
from tools.vr import check_stereo
from tools.vr.flight_match import REPLAY_MARKER, baseline, replay_args, verify_export_replay, verify_replay
from tools.vr.monado_motion import MOVES
from tools.vr.windows_edition import EXE, PRODUCT

ROOT = Path(__file__).resolve().parents[2]
PART = "vr-simulator"
RUNTIME = "OpenXR-Simulator-v1.7.1-windows"
ARCHIVE = Path(r"D:\OpenRC\tools\vr") / (RUNTIME + ".zip")
SHA256 = "8bc7039f9762cfebbec583884c1cec4abb3095733323230eb9ba741bc86f976a"
EYE_SIZE = (640, 704)
# The exported edition must select its own OpenXR route and renderer.
COLD_ARGS = ["--audio-driver", "Dummy", "--resolution", "1920x1080"]
COLD_SIMULATOR = Path(PRODUCT) / "simulator"
SOURCE_OVERRIDE = b"[xr]\nopenxr/startup_alert=false\nopenxr/reference_space=1\n"
MARKERS = [
    "OpenXR Simulator Runtime",
    "VR_PILOT ready tick=0", "VR_PILOT diagnostics ", "VR_PILOT location tick=0 flags=15",
    "VR_PROBE observed=lean ", "VR_PROBE centered_from_lean=", "VR_PROBE observed=away ",
    "VR_PROBE observed=return ", "VR_PROBE recenter before=",
    "VR_PROBE eye=0 size=", "VR_PROBE eye=1 size=", "VR_PROBE crossing tick=",
    "VR_PROBE flight ", "VR_PROBE log=", "VR_PROBE completed 1200 ticks, paused and restarted",
    "VR_PILOT request_exit result=0", "VR_PILOT exit stopping_seen=true running=false",
]


def drive_motion(flight: Future, log: Path, simulator: Path, *, focus=None) -> list[str]:
    """Follow the shared flight card using only this runtime's private command file."""
    command = simulator / "head_pose_command.json"
    deadline = time.monotonic() + 300
    sent = []
    offset = 0
    waiting = ""
    while len(sent) < len(MOVES) or command.exists():
        if flight.done() or time.monotonic() >= deadline:
            if flight.done():
                flight.result()  # Propagate a checked runner exception.
            if not sent and log.is_file():
                reason = startup_hold(log.read_text(encoding="utf-8", errors="replace"))
                if reason:
                    raise RuntimeError(f"Pilot still held at tick zero: {reason}. See {log}")
            raise RuntimeError(f"Simulator stopped responding after {sent}. See {log}")
        # The v1.7.1 watcher deletes each command on consumption. Never overwrite one.
        if not command.exists() and len(sent) < len(MOVES) and log.is_file():
            cue, x, degrees = MOVES[len(sent)]
            marker = "VR_PROBE " + cue
            text = log.read_text(encoding="utf-8", errors="replace")
            index = text.find(marker, offset)
            if not sent and index < 0:
                reason = startup_hold(text)
                if reason and reason != waiting:
                    if focus and reason == "Return to the OpenRC window" and "VR_PILOT ready tick=0" not in text:
                        print(PART, focus(text), flush=True)
                        focus = None
                    print(PART, "waiting at tick zero:", reason, flush=True)
                waiting = reason
            if index >= 0:
                offset = index + len(marker)
                # Absolute Stage metres and Euler radians, including the default eye height.
                common.write_json(command, dict(x=x, y=1.7, z=0, yaw=math.radians(degrees), pitch=0, roll=0))
                sent.append(cue.strip())
        time.sleep(0.02)
    return sent


def startup_hold(text: str) -> str:
    """Read the current tick-zero hold from Godot stdout or the cold launch bridge."""
    reason = ""
    for line in text.splitlines():
        if line.startswith("{") and "VR_PILOT " in line:
            try:
                record = json.loads(line)
            except ValueError:  # The bridge may still be writing the last line.
                continue
            if not isinstance(record, dict) or record.get("level") != "info":
                continue
            line = str(record.get("text", ""))
        if line.startswith("VR_PILOT hold tick=0 reason="):
            reason = line.partition(" reason=")[2]
        elif line.startswith(("VR_PILOT recovered tick=0 ", "VR_PILOT ready tick=0", "VR_PILOT resumed tick=0 ")):
            reason = ""
    return reason


def runtime_files(source: Path) -> dict[str, bytes]:
    # Read once so the bytes checked are exactly those loaded by the attempt.
    package = source.read_bytes()
    if sha256(package).hexdigest() != SHA256:
        raise ValueError(f"Unexpected simulator archive digest at {source}")
    with ZipFile(BytesIO(package)) as archive:
        return {name: archive.read(name) for name in ("openxr_simulator.dll", "openxr_simulator.json", "LICENSE")}


def unpack(folder: Path) -> Path:
    files = runtime_files(ARCHIVE)
    folder.mkdir()
    for name, data in files.items():
        (folder / name).write_bytes(data)
    return folder / "openxr_simulator.json"


def verify_rendered(text: str, backend: str, digest: str, eye_size) -> dict:
    diagnostics, = re.findall(r"^VR_PILOT diagnostics (.+)$", text, re.M)
    summary, = re.findall(r"^VR_PROBE flight (.+)$", text, re.M)
    xr, flight = json.loads(diagnostics), json.loads(summary)
    # Godot XR_PLAY_AREA_STAGE = 4, OpenXR FOCUSED = 5.
    if (xr["system"]["XRRuntimeName"] != "OpenXR Simulator Runtime" or xr["backend"] != backend
            or xr["renderer"] != "mobile" or xr["driver"] != "vulkan" or xr["view_count"] != 2
            or xr["use_xr"] is not True or xr["window_focused"] is not True
            or xr["space"] != 4 or xr["session"] != 5 or xr["eye_size"] != list(eye_size)
            or not 0.0639 < xr["eye_separation_m"] < 0.0641):
        raise ValueError("Unexpected renderer, stereo geometry, reference space or focus")
    if (flight["backend"] != backend or flight["backend_ok"] is not True
            or flight["accepted_ticks"] != 1200 or flight["native_ticks"] != (1200 if backend == "native" else 0)
            or flight["numeric_sha256"] != digest):
        raise ValueError("Rendered flight differs from the paired flights")
    if flight["aircraft_out_of_view"] is not True or flight["aircraft_reacquired"] is not True:
        raise ValueError("Expected the pilot to turn away and reacquire the aircraft")
    return {"gpu": xr["gpu"], "backend": backend, "digest": digest}


def verify_flight(text: str, profile: Path, backend: str, digest: str, *, eye_size=EYE_SIZE) -> dict:
    flight = verify_rendered(text, backend, digest, eye_size)
    eyes = sorted(profile.rglob("vr-*-*.png"))
    if (len(eyes) != 2 or not re.fullmatch(r"vr-\d+-0\.png", eyes[0].name)
            or eyes[1] != eyes[0].with_name(eyes[0].name.replace("-0.png", "-1.png"))):
        raise ValueError("Missing paired eye captures")
    # vr_eye_capture.gd rejects blank or identical layers before saving.
    for eye in eyes:
        with eye.open("rb") as stream:
            header = stream.read(24)
        if not header.startswith(b"\x89PNG\r\n\x1a\n") or struct.unpack(">II", header[16:]) != eye_size:
            raise ValueError(f"Unexpected eye image {eye}")
    return {**flight, "eyes": [str(p) for p in eyes]}


def require_attempt(directory: Path) -> None:
    if (sys.platform != "win32" or directory.drive.upper() not in {"D:", "F:", "U:"}
            or ROOT != directory / "source" or Path(os.environ["OPENRC_TESTQUEUE_ATTEMPT_DIR"]).resolve() != directory
            or not common.inherited("rendered") or not common.inherited("performance")):
        raise ValueError("Expected an exclusive Windows desktop attempt on a bulk drive")


def standard_command(exe: Path) -> list[str]:
    # The OpenXR loader can ignore private runtime paths in elevated processes.
    if sys.platform == "win32" and ctypes.windll.shell32.IsUserAnAdmin():
        return [sys.executable, "-B", "-m", "tools.vr.windows_simulator", str(exe)]
    return [str(exe)]


def _scene_env(profile: Path) -> dict:
    env = {k: v for k, v in os.environ.items()
           if not k.startswith(("XR_", "SIMXR_", "OPENRC_VR_", "OPENRC_DEBUG_"))}
    env.update(APPDATA=str(profile), LOCALAPPDATA=str(profile), OPENRC_TELEMETRY_DISABLE="1",
               OPENRC_SCENE_DETAIL="low", OPENRC_NATURAL_LIGHT="off", OPENRC_SCENERY="off",
               OPENRC_RUNWAY_MEADOW="off", OPENRC_LAKE_LIFE="0", OPENRC_SCENERY_BIRDS="off",
               OPENRC_SCENERY_AUDIO="off")
    return env


# Horizontal angles for each eye in OpenXR Simulator 1.7.1, kHeadsetSpecs.
# These are simulator inputs. No physical headset measurements are implied.
PROFILES = {
    "quest3": (64, (-54, 40), (-40, 54)),
    "quest2": (64, (-52, 45), (-45, 52)),
    "index": (63, (-54, 42.98), (-42.95, 54.06)),
    "pico4": (64, (-52, 52), (-52, 52)),
    "psvr2": (64, (-61.5, 43.45), (-43.45, 61.5)),
}


def _simulator(folder: Path, eye_size=EYE_SIZE, *, profile="quest3") -> None:
    folder.mkdir(parents=True)
    common.write_json(folder / "settings.json", {
        "headset_profile": profile, "ipd_mm": PROFILES[profile][0],
        "render_width": eye_size[0], "render_height": eye_size[1],
    })


def _cold(exe: Path, out: Path, env: dict, *, check_spotter=False, profile="quest3") -> dict:
    from .windows_cold import drive
    cold = out / "cold"
    private = cold / COLD_SIMULATOR
    _simulator(private, profile=profile)
    return drive(exe, cold, dict(env, SIMXR_DATA_DIR=str(private)), check_spotter=check_spotter)


def _verify_profile(profile: str, xr: dict) -> dict:
    """Refuse a silent fallback to default optics even if both images look plausible."""
    ipd, left, right = PROFILES[profile]
    measured = xr["eye_separation_m"] * 1000
    matrices = xr["projections"]["args"]
    if len(matrices) != 2 or not math.isclose(measured, ipd, abs_tol=0.05):
        raise ValueError(f"Unexpected eye separation or view count for {profile}")
    angles = []
    for matrix, expected in zip(matrices, (left, right)):
        p = matrix["args"]
        actual = [math.degrees(math.atan2(p[8] + side, p[0])) for side in (-1, 1)]
        if not all(math.isclose(a, b, abs_tol=0.05) for a, b in zip(actual, expected)):
            raise ValueError(f"Unexpected horizontal projection for {profile}: {actual}")
        angles.append(actual)
    return dict(ipd_mm=measured, horizontal_degrees=angles)


def _check_eyes(out: Path, evidence: dict) -> None:
    """Measure the saved pixels after shutdown so the checker can't affect flight timing."""
    export = evidence.get("export")
    try:
        if export is None:
            evidence["stereo"] = check_stereo.verify(out)
        else:
            captures = [export["arrival"], *export["projections"]]
            if "spotter" in export:
                captures.append(export["spotter"])
            export["stereo"] = check_stereo.verify_cold(out / "cold", captures=captures)
    except (ValueError, OSError, KeyError, TypeError, IndexError, ImportError) as error:
        stage = "source" if export is None else "export"
        evidence["failed"].append(f"{stage} stereo: {error}")


def _candidate_replay(exe: Path, out: Path) -> dict:
    """Use one locally recorded flight for the Windows editor and debug executable."""
    profile = out / "recording"
    profile.mkdir()
    editor = [os.environ["OPENRC_GODOT"], "--main-pack", str(exe)]

    def check(label, command, required, user_dir):
        # The standard-user EXE cannot rotate a log created by an elevated
        # editor under ProgramData. Share only the recording across readers.
        with patch.dict(os.environ, _scene_env(user_dir), clear=True):
            result = run_checked(command, out / "checks", timeout=180, label=label, required=required)
        if not result["complete"] or not result["ok"]:
            raise RuntimeError(f"Failed {label}. See {result['log']}")
        return Path(result["log"]).read_text(encoding="utf-8", errors="replace")

    text = check("paired", editor + ["--headless", "--audio-driver", "Dummy", "--xr-mode", "off",
                                     "--script", str(ROOT / "tools/vr/record_edition.gd")],
                 ["VR flight:", ", 0 failed"], profile)
    backend, digest = baseline(text)
    recording, = profile.rglob("*.orfl")
    reference, exported = out / "editor-replay", out / "export-replay"
    reference.mkdir()
    exported.mkdir()
    check("editor-replay", editor + replay_args(recording, reference), [REPLAY_MARKER], reference)
    source = verify_replay(reference / "replay.json", recording, backend)
    check("export-replay", standard_command(exe) + replay_args(recording, exported), [REPLAY_MARKER], exported)
    return dict(numeric_sha256=digest, editor=source, export=verify_export_replay(exported, recording, source))


def run_candidate(directory: Path) -> dict:
    """Exercise the pinned cross-export. Its embedded data is distinct from a source checkout."""
    from . import windows_candidate

    directory = directory.resolve()
    require_attempt(directory)
    kits = ARCHIVE.parent / "kits"
    exe, identity, pins = windows_candidate.verify(ROOT, kits)
    out = directory / "vr-cold"
    out.mkdir()
    development = identity.get("format") == windows_candidate.DEVELOPMENT_FORMAT
    replay = _candidate_replay(exe, out) if development and identity.get("compare_replay") is True else None
    manifest = unpack(out / "runtime")
    comparison = timing = None
    if replay and identity.get("compare_msaa") is True:
        from . import windows_silhouette
        comparison = windows_silhouette.compare(exe, out, manifest, replay, pins)
    elif replay and identity.get("time_spotter") is True:
        from . import windows_silhouette
        timing = windows_silhouette.time_spotter(exe, out, manifest, replay, pins)
    env = dict(_scene_env(out / "cold"), XR_RUNTIME_JSON=str(manifest), SIMXR_AUTOMATION_ONLY="1")
    check_spotter = development and identity.get("check_spotter", False)
    if not isinstance(check_spotter, bool):
        raise ValueError("Expected a boolean check_spotter option")
    export = _cold(exe, out, env, check_spotter=check_spotter)
    result = dict(partition="vr-cold", runtime_sha256=SHA256, binaries=pins,
                  export=export, failed=[] if export["arrival"]["aligned"] else ["start panel"])
    _check_eyes(out, result)
    profiles = ROOT / "tools/vr/pilot-profiles.json"
    if profiles.is_file():
        requested = json.loads(profiles.read_bytes())
        if (not isinstance(requested, list) or not requested
                or any(not isinstance(s, str) or s not in PROFILES or s == "quest3" for s in requested)
                or len(set(requested)) != len(requested)):
            raise ValueError("Expected distinct additional simulator profiles")
        result["profiles"] = {}
        for name in ["quest3", *requested]:
            trial = out if name == "quest3" else out / name
            run = export if trial == out else _cold(exe, trial, env, profile=name)
            if trial != out:
                failures = []
                _check_eyes(trial, dict(export=run, failed=failures))
                result["failed"].extend(f"{name} {error}" for error in failures)
                if not run["arrival"]["aligned"] or run["backend"] != export["backend"]:
                    result["failed"].append(f"{name} panel or backend")
            xr, _ = check_stereo.diagnostics(Path(run["log"]))
            result["profiles"][name] = dict(optics=_verify_profile(name, xr), export=run)
    if windows_candidate.verify(ROOT, kits) != (exe, identity, pins):
        raise ValueError("The VR candidate changed during the trial")
    if comparison is not None:
        result["silhouette"] = comparison
    if timing is not None:
        result["spotter_timing"] = timing
    if replay is not None:
        result["replay"] = replay
        if replay["editor"]["backend"] != export["backend"]:
            result["failed"].append("packaged backend")
    if development:
        result["development"] = identity
    else:
        result["pilot"] = identity
    return result


def run_partition(directory: Path, *, part=PART) -> dict:
    from . import pilot_source
    from . import windows_focus
    from tools.debug import debugctl
    from .windows_exit import build
    from .windows_export import export

    directory = directory.resolve()
    require_attempt(directory)
    if part not in (PART, "vr-source"):
        raise ValueError("Expected a Windows VR source or full simulator trial")
    templates = ARCHIVE.parent / "templates"
    for needed in [ARCHIVE.parent / "exit"] + ([templates] if part == PART else []):
        if not needed.is_dir():
            raise ValueError(f"Missing Windows VR test inputs at {needed}")
    receipt = ROOT / "tools/vr" / pilot_source.RECEIPT
    pilot = None
    missing_uids = set()
    if receipt.exists():
        pilot = json.loads(receipt.read_text(encoding="utf-8"))
        missing_uids = pilot_source.check_inputs(ROOT, pilot)
    out = directory / part
    out.mkdir()
    profile = out / "profile"
    profile.mkdir()
    simulator = out / "simulator"
    manifest = unpack(out / "runtime")
    build(ROOT, ARCHIVE.parent)
    _simulator(simulator)
    app = ROOT / "app"
    override = app / "override.cfg"
    with override.open("xb") as config:
        config.write(SOURCE_OVERRIDE)
        created = os.fstat(config.fileno())
    env = _scene_env(profile)
    command = [env["OPENRC_GODOT"], "--path", str(app), "--audio-driver", "Dummy"]
    evidence = {"partition": part, "runtime_sha256": SHA256, "checks": {}, "failed": []}

    def check(label, args, required=None, *, child_env=env, executable=command):
        with patch.dict(os.environ, child_env, clear=True):
            result = run_checked(executable + args, out / "checks", timeout=1200 if label == "import" else 300,
                                 label=label, required=required)
        evidence["checks"][label] = result["log"]
        print(part, label, result["reason"], result["log"], flush=True)
        if not result["complete"]:
            raise RuntimeError(f"Incomplete {label} check. See {result['log']}")
        if not result["ok"]:
            evidence["failed"].append(label)
        return Path(result["log"]).read_text(encoding="utf-8", errors="replace")

    check("import", ["--headless", "--import"])
    if evidence["failed"]:
        return evidence
    paired = check("paired", ["--headless", "--script", "res://tests/test_vr_flight.gd"], ["VR flight:", ", 0 failed"])
    if evidence["failed"]:
        return evidence
    backend, digest = baseline(paired)
    xr_env = dict(env, XR_RUNTIME_JSON=str(manifest), SIMXR_AUTOMATION_ONLY="1")
    port = debugctl.free_port()
    flight_env = dict(xr_env, SIMXR_DATA_DIR=str(simulator), OPENRC_VR_CAPTURE_EYES="1", OPENRC_VR_MOTION="1",
                      **windows_focus.bridge_env(profile, port))
    live = out / "motion.log"
    args = ["--log-file", str(live), "--resolution", "1920x1080", "--xr-mode", "on", "--rendering-method", "mobile",
            "--rendering-driver", "vulkan", "--script", "res://tests/probe_vr_runtime.gd",
            "--", "--vr-pilot", "--quick-flight", "--start=runway"]
    with ThreadPoolExecutor(max_workers=1) as pool:
        flight = pool.submit(check, "flight", args, MARKERS, child_env=flight_env,
                             executable=standard_command(Path(command[0])) + command[1:])
        evidence["motion"] = drive_motion(flight, live, simulator,
                                           focus=lambda log: windows_focus.source_focus(log, profile, port))
        text = flight.result()
    if not evidence["failed"]:
        evidence.update(verify_flight(text, profile, backend, digest))
    evidence["shutdown"] = re.findall(r"^VR_PILOT (?:exit|request_exit|timeout).*$", text, re.M)
    if "XR_ERROR_" in text or "OpenXR: Failed to end session" in text or "VR_PILOT timeout" in text:
        evidence["failed"].append("OpenXR")
    if not evidence["failed"]:
        _check_eyes(out, evidence)
    if evidence["failed"]:
        return evidence
    recording, = profile.rglob("*.orfl")
    replay = out / "replay"
    replay.mkdir()
    report = replay / "replay.json"
    check("replay", ["--headless", "--script", flight_log.GODOT_SCRIPT, "--", f"--log={recording}",
                     f"--csv={replay / 'flight.csv'}", f"--report={report}", "--replay"])
    if not evidence["failed"]:
        evidence["replay"] = verify_replay(report, recording, backend)
        if part == "vr-source":
            return evidence
        # No source-only simulator settings may leak into either export.
        if not os.path.samestat(created, override.lstat()) or override.read_bytes() != SOURCE_OVERRIDE:
            raise ValueError("The simulator override changed during the source flight")
        override.unlink()
        exe = export(ROOT, templates, out, env, pilot, missing_uids)
        dest = out / "export-replay"
        dest.mkdir()
        check("export-replay", replay_args(recording, dest), [REPLAY_MARKER], executable=standard_command(exe))
        if evidence["failed"]:
            return evidence
        evidence["export_replay"] = verify_export_replay(dest, recording, evidence["replay"])
        evidence["export"] = _cold(exe, out, xr_env)
        _check_eyes(out, evidence)
        if not evidence["export"]["arrival"]["aligned"]:
            evidence["failed"].append("start panel")
        if evidence["export"]["backend"] != backend:
            evidence["failed"].append("packaged backend")
        if pilot is not None and not evidence["failed"]:
            evidence["pilot"] = pilot
    return evidence


def _check_child(attempt: Path, command: list[str]) -> None:
    require_attempt(attempt)
    request = json.loads((attempt / "request.json").read_text(encoding="utf-8"))
    if request["preset"] == "suite" and request["environment"] == {"OPENRC_TEST_PART": "vr-cold"}:
        from . import windows_candidate
        exe, identity, _ = windows_candidate.verify(ROOT, ARCHIVE.parent / "kits")
        if (identity.get("format") == windows_candidate.DEVELOPMENT_FORMAT
                and identity.get("compare_replay") is True):
            out = attempt / "vr-cold"
            if identity.get("compare_msaa") is True or identity.get("time_spotter") is True:
                from . import windows_silhouette
                labels = (windows_silhouette.TIMING,) if identity.get("time_spotter") else windows_silhouette.RUNS
                if any(command == windows_silhouette.command(exe, out / label) for label in labels):
                    return
            recordings = list((out / "recording").rglob("*.orfl"))
            if len(recordings) == 1 and command == [str(exe), *replay_args(recordings[0], out / "export-replay")]:
                return
        if command != [str(exe), *COLD_ARGS]:
            raise ValueError("Expected this attempt's pinned VR candidate and fixed launch options")
    elif Path(command[0]) != Path(os.environ["OPENRC_GODOT"]):
        out = attempt / PART
        exe = str(out / "windows" / EXE)
        if command == [exe, *COLD_ARGS]:
            return
        recordings = list((out / "profile").rglob("*.orfl"))
        if (request["preset"] != "suite" or request["environment"] != {"OPENRC_TEST_PART": PART}
                or len(recordings) != 1 or command != [exe, *replay_args(recordings[0], out / "export-replay")]):
            raise ValueError("Expected the registered editor or this attempt's Windows VR debug export")


if __name__ == "__main__":
    from tools.graphics.raytracing.standard_editor import run_standard_user

    _check_child(Path(os.environ["OPENRC_TESTQUEUE_ATTEMPT_DIR"]).resolve(), sys.argv[1:])
    raise SystemExit(run_standard_user(sys.argv[1:]))
