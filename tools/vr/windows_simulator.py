"""X-PERC-9.2 stationary Windows OpenXR flight in an exclusive queue attempt."""

from __future__ import annotations

import ctypes
from hashlib import sha256
from io import BytesIO
import json
import os
from pathlib import Path
import re
import struct
import sys
from unittest.mock import patch
from zipfile import ZipFile

from tools.godot.run_checked import run_checked
from tools.testqueue import common

ROOT = Path(__file__).resolve().parents[2]
PART = "vr-simulator"
ARCHIVE = Path(r"D:\OpenRC\tools\vr\OpenXR-Simulator-v1.7.1-windows.zip")
SHA256 = "8bc7039f9762cfebbec583884c1cec4abb3095733323230eb9ba741bc86f976a"
EYE_SIZE = (640, 704)
MARKERS = [
    "OpenXR Simulator Runtime",
    "VR_PILOT ready tick=0", "VR_PILOT diagnostics ",
    "VR_PROBE eye=0 size=", "VR_PROBE eye=1 size=", "VR_PROBE crossing tick=",
    "VR_PROBE flight ", "VR_PROBE log=", "VR_PROBE completed 1200 ticks, paused and restarted",
    "VR_PILOT request_exit result=0", "VR_PILOT exit stopping_seen=true running=false",
]


def unpack(folder: Path) -> Path:
    # Read once so the bytes checked are exactly those loaded by the attempt.
    package = ARCHIVE.read_bytes()
    if sha256(package).hexdigest() != SHA256:
        raise ValueError(f"Unexpected simulator archive digest at {ARCHIVE}")
    folder.mkdir()
    with ZipFile(BytesIO(package)) as archive:
        for name in ("openxr_simulator.dll", "openxr_simulator.json", "LICENSE"):
            (folder / name).write_bytes(archive.read(name))
    return folder / "openxr_simulator.json"


def baseline(text: str) -> tuple[str, str]:
    flights = re.findall(r"^VR=(true|false) backend=(native|gdscript_reference) ticks=1200 ", text, re.M)
    digests = re.findall(r"^VR_FLIGHT numeric_sha256=([0-9a-f]{64})$", text, re.M)
    if ([vr for vr, _ in flights] != ["false", "true"] or flights[0][1] != flights[1][1]
            or len(digests) != 2 or digests[0] != digests[1]):
        raise ValueError("Expected matching desktop and simulated VR flights")
    return flights[0][1], digests[0]


def verify_flight(text: str, profile: Path, backend: str, digest: str) -> dict:
    diagnostics, = re.findall(r"^VR_PILOT diagnostics (.+)$", text, re.M)
    summary, = re.findall(r"^VR_PROBE flight (.+)$", text, re.M)
    xr, flight = json.loads(diagnostics), json.loads(summary)
    # Godot XR_PLAY_AREA_STAGE = 4, OpenXR FOCUSED = 5.
    if (xr["system"]["XRRuntimeName"] != "OpenXR Simulator Runtime" or xr["backend"] != backend
            or xr["renderer"] != "mobile" or xr["driver"] != "vulkan" or xr["view_count"] != 2
            or xr["use_xr"] is not True or xr["window_focused"] is not True
            or xr["space"] != 4 or xr["session"] != 5 or xr["eye_size"] != list(EYE_SIZE)
            or not 0.0639 < xr["eye_separation_m"] < 0.0641):
        raise ValueError("Unexpected renderer, stereo geometry, reference space or focus")
    if (flight["backend"] != backend or flight["backend_ok"] is not True
            or flight["accepted_ticks"] != 1200 or flight["native_ticks"] != (1200 if backend == "native" else 0)
            or flight["numeric_sha256"] != digest):
        raise ValueError("Rendered flight differs from the paired flights")
    eyes = sorted(profile.rglob("vr-*-*.png"))
    if (len(eyes) != 2 or not re.fullmatch(r"vr-\d+-0\.png", eyes[0].name)
            or eyes[1] != eyes[0].with_name(eyes[0].name.replace("-0.png", "-1.png"))):
        raise ValueError("Missing paired eye captures")
    # vr_eye_capture.gd rejects blank or identical layers before saving.
    for eye in eyes:
        with eye.open("rb") as stream:
            header = stream.read(24)
        if not header.startswith(b"\x89PNG\r\n\x1a\n") or struct.unpack(">II", header[16:]) != EYE_SIZE:
            raise ValueError(f"Unexpected eye image {eye}")
    return {"gpu": xr["gpu"], "backend": backend, "digest": digest, "eyes": [str(p) for p in eyes]}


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


def run_partition(directory: Path) -> dict:
    from .windows_exit import build
    from .windows_export import export

    directory = directory.resolve()
    require_attempt(directory)
    templates = ARCHIVE.parent / "templates"
    for needed in (ARCHIVE.parent / "exit", templates):
        if not needed.is_dir():
            raise ValueError(f"Missing Windows VR test inputs at {needed}")
    out = directory / PART
    out.mkdir()
    profile = out / "profile"
    profile.mkdir()
    simulator = out / "simulator"
    manifest = unpack(out / "runtime")
    build(ROOT, ARCHIVE.parent)
    simulator.mkdir()
    common.write_json(simulator / "settings.json", {
        "headset_profile": "quest3", "ipd_mm": 64, "render_width": EYE_SIZE[0], "render_height": EYE_SIZE[1],
    })
    app = ROOT / "app"
    with (app / "override.cfg").open("x", encoding="ascii") as config:
        config.write("[xr]\nopenxr/startup_alert=false\nopenxr/reference_space=1\n")
    env = {k: v for k, v in os.environ.items() if not k.startswith(("XR_", "SIMXR_", "OPENRC_VR_"))}
    env.update(APPDATA=str(profile), LOCALAPPDATA=str(profile), OPENRC_TELEMETRY_DISABLE="1",
               OPENRC_SCENE_DETAIL="low", OPENRC_NATURAL_LIGHT="off", OPENRC_SCENERY="off",
               OPENRC_RUNWAY_MEADOW="off", OPENRC_LAKE_LIFE="0", OPENRC_SCENERY_BIRDS="off",
               OPENRC_SCENERY_AUDIO="off")
    command = [env["OPENRC_GODOT"], "--path", str(app), "--audio-driver", "Dummy"]
    evidence = {"partition": PART, "runtime_sha256": SHA256, "checks": {}, "failed": []}

    def check(label, args, required=None):
        with patch.dict(os.environ, env, clear=True):
            result = run_checked(command + args, out / "checks", timeout=1200 if label == "import" else 300,
                                 label=label, required=required)
        evidence["checks"][label] = result["log"]
        print(PART, label, result["reason"], result["log"], flush=True)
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
    export_env = env.copy()
    env.update(XR_RUNTIME_JSON=str(manifest), SIMXR_DATA_DIR=str(simulator), SIMXR_AUTOMATION_ONLY="1",
               OPENRC_VR_CAPTURE_EYES="1")
    command = standard_command(Path(command[0])) + command[1:]
    text = check("flight", ["--resolution", "1920x1080", "--xr-mode", "on", "--rendering-method", "mobile",
                            "--rendering-driver", "vulkan", "--script", "res://tests/probe_vr_runtime.gd",
                            "--", "--vr-pilot", "--quick-flight", "--start=runway"], MARKERS)
    if not evidence["failed"]:
        evidence.update(verify_flight(text, profile, backend, digest))
    evidence["shutdown"] = re.findall(r"^VR_PILOT (?:exit|request_exit|timeout).*$", text, re.M)
    if "XR_ERROR_" in text or "OpenXR: Failed to end session" in text or "VR_PILOT timeout" in text:
        evidence["failed"].append("OpenXR")
    if not evidence["failed"]:
        from .windows_cold import drive
        exe = export(ROOT, templates, out, export_env)
        cold = out / "cold"
        cold.mkdir()
        env.pop("OPENRC_VR_CAPTURE_EYES")
        env["SIMXR_DATA_DIR"] = str(cold)
        (cold / "settings.json").write_bytes((simulator / "settings.json").read_bytes())
        evidence["export"] = drive(exe, cold, env)
        if evidence["export"]["backend"] != backend:
            evidence["failed"].append("packaged backend")
    return evidence


if __name__ == "__main__":
    from tools.graphics.raytracing.standard_editor import run_standard_user

    attempt = Path(os.environ["OPENRC_TESTQUEUE_ATTEMPT_DIR"]).resolve()
    require_attempt(attempt)
    allowed = (Path(os.environ["OPENRC_GODOT"]), attempt / PART / "windows/OpenRC Simulator.exe")
    if Path(sys.argv[1]) not in allowed:
        raise ValueError("Expected the registered editor or this attempt's Windows debug export")
    raise SystemExit(run_standard_user(sys.argv[1:]))
